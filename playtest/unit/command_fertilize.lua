-- The Guide's fertilize order picks its mode from the mark: farm soil keeps
-- the soil-nutrient worker; elsewhere she restores withered or barren wild
-- plants (stone fruit, grass, berry bushes...) with vanilla FERTILIZE.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
TILE_SCALE=4; WORLD_TILES={FARMING_SOIL=10}
ACTIONS={FERTILIZE={id="FERTILIZE"}}
local V={}; V.__index=V
function Vector3(x,y,z)return setmetatable({x=x,y=y,z=z},V) end
function V:Get()return self.x,0,self.z end
function V:DistSq(q)return (self.x-q.x)^2+(self.z-q.z)^2 end
local function yes()return true end
local entities={}
local function entity(name,x,z,tags)
    local v={prefab=name,pos=Vector3(x,0,z),tags=tags or {},components={},GUID=#entities+1,alive=true}
    function v:IsValid()return self.alive end
    function v:IsInLimbo()return false end
    function v:GetPosition()return self.pos end
    function v:HasTag(t)return self.tags[t]==true end
    function v:HasOneOfTags(list)
        for _,t in ipairs(list) do if self.tags[t] then return true end end
        return false
    end
    entities[#entities+1]=v
    return v
end
-- Vanilla Pickable:CanBeFertilized is barren (no cycles left) or withered.
local function plant(name,x,z,state)
    local v=entity(name,x,z,{plant=true})
    local p={max_cycles=3,cycles_left=3}
    function p:IsBarren()return self.cycles_left==0 end
    function p:CanBeFertilized()return self:IsBarren() or v.tags.withered==true end
    v.components.pickable=p
    if state=="barren" then p.cycles_left=0;v.tags.barren=true end
    if state=="withered" then p.cycles_left=0;v.tags.barren=true;v.tags.withered=true end
    return v
end
local soilTiles={}
TheWorld={Map={GetTileAtPoint=function(_,x,_,z)
    return soilTiles[math.floor((x+2)/4)..","..math.floor((z+2)/4)] and 10 or 1
end}}
TheSim={}
function TheSim:FindEntities(x,_,z,r,must,cant,one)
    local list={}
    for _,v in ipairs(entities) do
        if v.alive and v.pos:DistSq(Vector3(x,0,z))<=r^2 and not v:HasOneOfTags(cant or {})
            and (not one or v:HasOneOfTags(one)) then list[#list+1]=v end
    end
    return list
end
package.loaded.wicker_field_safety={SafeAt=yes}
local inspected
package.loaded.wicker_command_field={LightAt=function()end,
    VisitForInspection=function() inspected=true end}
local Fertilize=require("wicker_command_fertilize")

-- Mode: farm soil under the mark, else the nearest candidate decides.
soilTiles["0,0"]=true
assert(Fertilize.Mode(0,0)=="farm","the mark is on farm soil")
local crop=entity("farm_plant_potato",4,0,{farm_plant=true})
soilTiles["1,0"]=true
local farAvocado=plant("rock_avocado_bush",15,0)
assert(Fertilize.Mode(7,0)=="farm","nearest candidate is a farm crop on soil")
crop.alive=false
assert(Fertilize.Mode(7,0)=="wild","nearest candidate is a stone fruit bush")
farAvocado.alive=false
assert(Fertilize.Mode(40,40)=="wild","no farm soil or crop at the mark")
local tree=entity("evergreen",41,40,{plant=true})
assert(Fertilize.Mode(40,40)=="wild" and tree)
tree.alive=false
print("PASS fertilize mode follows the mark")

-- Wild worker: two barren plants inside, one outside, one healthy bush.
local actorPos=Vector3(0,0,30)
local actor={components={inventory={Has=function()return false,0 end}},GetPosition=function()return actorPos end}
function actor:GetDistanceSqToInst(v)return actorPos:DistSq(v.pos) end
local avocado=plant("rock_avocado_bush",3,30,"barren")
local grass=plant("grass",8,30,"withered")
plant("berrybush",1,30)                       -- healthy, not fertilizable
local outside=plant("sapling",16.5,30,"barren")    -- beyond the four-turf radius
local farmGrown=plant("farm_plant_tomato",2,30,"barren");farmGrown.tags.farm_plant=true
local function stock(name,n)
    return {prefab=name,n=n,components={fertilizer={},stackable={StackSize=function()return n end}},IsValid=yes}
end
local pantry={stock("poop",4),stock("spoiled_food",2),stock("treegrowthsolution",5)}
local held={}
local action,fetched
local h={actor=actor,available=yes,reserved=function(_,name)return name=="poop" and 0 or 0 end}
function h:counts()
    local c={}
    for _,v in ipairs(pantry) do c[v.prefab]=(c[v.prefab] or 0)+v.n end
    return c
end
function h:eachStock(visit) for _,v in ipairs(pantry) do visit(v,false) end end
function h:held(name)return held[name] end
function h:fetch(name,n,valid)
    assert(valid(),"fetching must still be needed");fetched={name=name,n=n};return true
end
function h:action(target,act,item,valid,settled,label)
    assert(act==ACTIONS.FERTILIZE and valid() and label=="FERTILIZE_MARKED_PLANT")
    action={target=target,item=item,valid=valid,settled=settled};return true
end
local order={kind="fertilize",id=4,x=0,z=30,mode="wild"}
h.playerOrder=order
local Command=require("wicker_command_manure")
assert(Command.Work(h,{},order)==true and fetched.name=="spoiled_food" and fetched.n==2,
    "rot is spent before manure, growth formula never, and one trip carries enough for both plants")
held.spoiled_food=pantry[2]
assert(Command.Work(h,{},order)==true and action.target==avocado and action.item==pantry[2],
    "nearest barren stone fruit bush first")
assert(action.settled()==false,"no credit while the bush is still barren")
avocado.components.pickable.cycles_left=3;avocado.tags.barren=nil
assert(not action.valid() and action.settled()==true and order.fertilized==1)
assert(Command.Work(h,{},order)==true and action.target==grass,"withered grass next")
grass.tags.withered=nil;grass.tags.barren=nil;grass.components.pickable.cycles_left=20
assert(action.settled() and order.fertilized==2)
inspected=false
local result,why=Command.Work(h,{},order)
assert(result=="done" and inspected and why:find("2",1,true),"done after inspecting the area: "..tostring(why))
assert(outside.tags.barren and farmGrown.tags.barren,"outside and farm plants were left alone")
print("PASS barren stone fruit and withered grass restored with cheap fertilizer")

-- Nothing to fertilize, and no fertilizer while a plant needs it.
local empty={kind="fertilize",id=5,x=0,z=60,mode="wild"}
h.playerOrder=empty
result,why=Command.Work(h,{},empty)
assert(result=="done" and why:find("withered or barren",1,true))
local berry=plant("berrybush2",0,60,"barren")
pantry={stock("treegrowthsolution",5)}
held={}
result,why=Command.Work(h,{},empty)
assert(result=="failed" and why:find("none is in her pack or home storage",1,true),why)
pantry={stock("poop",1)}
h.reserved=function(_,name)return name=="poop" and 1 or 0 end
result,why=Command.Work(h,{},empty)
assert(result=="failed","the household reserve is not spent")
assert(berry.tags.barren)
print("PASS clear reports for an empty area and missing fertilizer")

-- Status names the mode; orders without a mode stay farm orders.
assert(Fertilize.ModeName("wild"):find("Wild plants",1,true) and Fertilize.ModeName(nil):find("Farm",1,true))
TheWorld.components={}
local _,farmWhy=Command.Work(h,{},{kind="fertilize",id=6,x=0,z=0})
assert(farmWhy:find("farm soil",1,true),"a mode-less order uses the farm worker: "..tostring(farmWhy))
print("PASS fertilize status mode and farm fallback")
