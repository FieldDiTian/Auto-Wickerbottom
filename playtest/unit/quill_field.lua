-- Exercise the field executor with the real farm geometry, live target guards
-- and action settlement callbacks, including a teammate changing the field.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
TILE_SCALE=4; WORLD_TILES={FARMING_SOIL=10}; EQUIPSLOTS={HANDS=1}
TUNING={FARM_PANT_OVERCROWDING_MAX_PLANTS=9,NIGHT_SEGS_DEFAULT=2,TOTAL_DAY_TIME=480,
    SOIL_MAX_MOISTURE_VALUE=100,WATERINGCAN_WATER_AMOUNT=25,SOIL_RAIN_MOD=1.5,
    SOIL_MIN_DRYING_TEMP=0,SOIL_MAX_DRYING_TEMP=70,SOIL_MIN_TEMP_DRY_RATE=0,SOIL_MAX_TEMP_DRY_RATE=-.05}
function GetTemperatureAtXZ() return 20 end
ACTIONS={}
for _,id in ipairs({"WALKTO","PICK","TILL","PLANTSOIL","INTERACT_WITH","HARVEST","EQUIP"}) do ACTIONS[id]={id=id} end
local vec={}
vec.__index=vec
function Vector3(x,y,z)return setmetatable({x=x,y=y,z=z},vec) end
function vec.__add(a,b)return Vector3(a.x+b.x,0,a.z+b.z) end
function vec:DistSq(p)return (self.x-p.x)^2+(self.z-p.z)^2 end
function vec:Get()return self.x,0,self.z end
function GetFarmTillSpacing()return 1.2 end
function GetTime()return 1 end
local function yes()return true end
local function no()return false end
local function near(v,p) return v.pos:DistSq(p)<.001 end
local origin=Vector3(0,0,0)
local actorPos=origin
local entities={}
local function entity(name,x,z,tags)
    local v={prefab=name,pos=Vector3(x,0,z),tags=tags or {},components={},GUID=#entities+1,
        IsValid=function(self)return not self.gone end,IsInLimbo=no,GetPosition=function(self)return self.pos end,
        HasTag=function(self,t)return self.tags[t] or false end,ListenForEvent=function()end}
    function v:HasOneOfTags(...) for _,t in ipairs({...})do if self:HasTag(t) then return true end end end
    entities[#entities+1]=v
    return v
end
local potato={seed="potato_seeds",product="potato",product_oversized="potato_oversized"}
package.loaded["prefabs/farm_plant_defs"]={PLANT_DEFS={potato=potato,randomseed={seed="seeds",is_randomseed=true}}}
local moisture={}
local map={}
function map:GetTileCoordsAtPoint(x,y,z)return math.floor((x+2)/4),math.floor((z+2)/4) end
function map:GetTile(x,z)return z==0 and x>=1 and x<=6 and 10 or 1 end
function map:GetTileAtPoint(x,y,z)return self:GetTile(self:GetTileCoordsAtPoint(x,y,z)) end
function map:GetTileCenterPoint(x,z)return x*4,0,z*4 end
function map:GetEntitiesOnTileAtPoint(x,y,z)
    local cx,cz=self:GetTileCoordsAtPoint(x,y,z)
    local list={}
    for _,v in ipairs(entities) do
        local vx,vz=self:GetTileCoordsAtPoint(v.pos:Get())
        if not v.gone and vx==cx and vz==cz then list[#list+1]=v end
    end
    return list
end
map.CanTillSoilAtPoint=no; map.IsPassableAtPoint=yes; map.IsDeployPointClear=yes
TheWorld={ismastersim=true,Map=map,state={season="autumn",remainingdaysinseason=10,time=0},components={wicker_survivor={},wicker_hearth={farmPlans={active={}}},
    farming_manager={IsSoilMoistAtPoint=function(_,x,y,z)return (moisture[map:GetTileCoordsAtPoint(x,y,z)] or 0)>0 end}}}
TheSim={}
function TheSim:FindEntities(x,y,z,r,must,cant,one)
    local list={}
    for _,v in ipairs(entities) do
        local ok=v:IsValid() and v.pos:DistSq(Vector3(x,0,z))<=r^2
        if ok and cant and v:HasOneOfTags(unpack(cant)) then ok=false end
        if ok and one then ok=v:HasOneOfTags(unpack(one)) end
        for _,t in ipairs(must or {}) do if not v:HasTag(t) then ok=false end end
        if ok then list[#list+1]=v end
    end
    return list
end
function BufferedAction(a,t,action,item,p)return {action=action,target=t,point=p} end
local action
package.loaded.wicker_farm_water={Work=function(h,tile,needed,done)
    action={action="POUR",point=tile,valid=needed,settled=done};return true
end}
package.loaded.wicker_books={Rules={book_silviculture=true}}
package.loaded.wicker_field_safety={SafeAt=yes}
package.loaded.wicker_dark={WorkAccess=yes}
local Field=require("wicker_command_field")
local actor={components={inventory={GetNumSlots=function()return 0 end,GetOverflowContainer=function()end}},
    ListenForEvent=function()end,GetPosition=function()return actorPos end}
function actor:GetDistanceSqToInst(v)return actorPos:DistSq(v.pos) end
local seed={prefab="potato_seeds",IsValid=yes,HasTag=function(_,t)return t=="deployedfarmplant" end,
    components={farmplantable={},inventoryitem={GetGrandOwner=function()return actor end}}}
local carried=1 -- potato seeds in her pack
local h={actor=actor,available=yes,canReceive=yes,freeSlots=function()return 3 end,
    held=function(_,name)if name=="potato_seeds" then return seed end end,
    reserved=function()return 0 end,counts=function()return {} end,
    eachStock=function(_,visit) if carried>0 then visit(seed,true) end end,
    submit=function(a)action=a end,action=function(_,v,act,item,valid,settled)
        assert(valid());action={target=v,action=act,valid=valid,settled=settled};return true
    end}
local s={home=origin}
assert(Field.IsSeed(seed) and not Field.IsSeed({prefab="seeds",components={farmplantable={}}}))
local function plant(x,tags)
    local v=entity("farm_plant_potato",x,0,tags or {})
    v.tags.farm_plant=true;v.plant_def=potato;return v
end
local a=plant(5,{tendable_farmplant=true})
local b=plant(22,{tendable_farmplant=true}) -- exactly sixteen world units from the mark at x=6
local c=plant(22.01,{tendable_farmplant=true})
local order={kind="tend",id=1,x=6,z=0}
assert(Field.Work(h,s,order) and action.target==a)
a.tags.tendable_farmplant=nil;assert(action.settled())
assert(Field.Work(h,s,order) and action.target==b)
b.pos=Vector3(22.01,0,0);assert(not action.valid())
assert(Field.Work(h,s,order)=="done" and c.tags.tendable_farmplant)
actorPos=Vector3(60,0,0)
assert(Field.Work(h,s,order)==true and action.action==ACTIONS.WALKTO)
actorPos=Vector3(6,0,0)
assert(Field.Work(h,s,order)=="done")
b.pos.x=22
order={kind="water",id=2,x=6,z=0}
local soil=require("wicker_field_moisture")
local function soilOverlay(x)
    local tile=map:GetTileCoordsAtPoint(x,0,0)
    local overlay={Transform={GetWorldPosition=function()return x,0,0 end},ListenForEvent=function()end,
        UpdateMoisture=function(_,fraction)moisture[tile]=fraction end}
    soil.Track(overlay)
    return overlay
end
local first,second=soilOverlay(4),soilOverlay(24)
first:UpdateMoisture(0);second:UpdateMoisture(.2)
assert(Field.Work(h,s,order) and action.action=="POUR" and near(a,Vector3(5,0,0)) and action.point.x==4)
assert(action.valid());first:UpdateMoisture(.25)
assert(action.valid() and Field.Work(h,s,order) and action.point.x==4,"one pour leaves this tile under the target")
first:UpdateMoisture(.50)
assert(not action.valid(),"a sufficiently wet tile should release its action")
assert(Field.Work(h,s,order) and action.action=="POUR" and action.point.x==24)
second:UpdateMoisture(.45)
assert(action.valid(),"team watering still leaves a partially wet tile")
b.tags.pickable=true
assert(not action.valid(),"the marked crop ripened before the pour")
b.tags.pickable=nil
TheWorld.state.israining,TheWorld.state.precipitationrate=true,1
assert(Field.Work(h,s,order)==false,"rain can finish this tile; keep the order open")
TheWorld.state.israining=false
assert(Field.Work(h,s,order) and action.point.x==24,"rain stopped before the tile was ready")
second:UpdateMoisture(1)
assert(not action.valid() and Field.Work(h,s,order)=="done")
b.pos.x,c.pos.x=22,22.01 -- harvesting covers four turf from the same mark
order={kind="harvest",id=3,x=6,z=0}
a.tags.pickable=true;a.components.pickable={caninteractwith=true,CanBePicked=yes}
b.tags.pickable=true;b.components.pickable=a.components.pickable
c.tags.pickable=nil;c.components.pickable=a.components.pickable -- unripe just outside the marked circle
assert(Field.Work(h,s,order) and action.target==a and action.action==ACTIONS.PICK)
a.gone=true;assert(action.settled({wickerPicked=true}))
assert(Field.Work(h,s,order) and action.target==b)
b.gone=true;assert(action.settled({wickerPicked=true}))
assert(Field.Work(h,s,order)=="done" and c:IsValid())
local nearHole=entity("farm_soil",8,0,{soil=true})
local farHole=entity("farm_soil",24,0,{soil=true})
order={kind="plant",id=4,x=6,z=0}
assert(Field.Work(h,s,order) and action.target==nearHole and not order.sown,"the seeds in her pack go in first")
nearHole.gone=true
assert(not action.valid() and not action.settled(),"a lost mound counts no planting")
nearHole.gone=false
assert(Field.Work(h,s,order) and action.action==ACTIONS.PLANTSOIL)
nearHole.gone=true;plant(8)
carried=0
local finished,why=Field.Work(h,s,order)
assert(action.settled() and order.sown==1 and finished=="done" and why:find("Out of seeds"),"no seed left in the pack or at home")
assert(farHole:IsValid() and Field.Work(h,{danger="hot"},order)==false)
carried=1
order={kind="plant",id=5,x=7.99,z=0}
assert(not Field.Work(h,s,order),"a mound 16.01 away must stay untouched")
order.x=8
assert(Field.Work(h,s,order) and action.target==farHole,"a mound exactly 16 away is included")
-- With nothing in her pack she brings seeds from home stock for the plot.
carried=0
local fetched
h.counts=function()return {potato_seeds=5} end
h.fetch=function(_,name,n,valid) fetched=name.."x"..n;return valid() end
h.target=function(_,_,n) return n end
TheWorld.state.season="autumn"
potato.good_seasons={autumn=true};potato.grow_time={seed={1,1},sprout={1,1},small={1,1},med={1,1}}
assert(Field.Work(h,s,order) and fetched=="potato_seedsx5","home seeds are fetched when the pack has none")
carried=1;h.counts=function()return {} end;h.fetch=nil
local dense=soilOverlay(12)
for i=1,9 do
    local crop=plant(11+i*.2)
    crop.components.farmsoildrinker={GetMoistureRate=function()return -.035 end}
end
local tile=Vector3(12,0,0)
dense:UpdateMoisture(.55)
assert(soil.Needs(tile),"a dense thirsty plot needs a larger reserve")
TheWorld.state.israining,TheWorld.state.precipitationrate=true,.05
assert(soil.Needs(tile),"drizzle cannot replace nine thirsty crops' consumption")
TheWorld.state.israining=false
dense:UpdateMoisture(.75)
assert(not soil.Needs(tile))
print("PASS four-turf tending, watering, harvesting and sowing boundaries, teammate changes, confirmed seed budget, complete watering with rain and demand-based soil reserves")

-- Over-delivering seeds must release the order after inspecting a full plot.
-- Preserve a temporarily blocked or tillable job even when it has no ready mound.
local priorMap,priorPos=map.GetTile,actorPos
function map:GetTile(x,z) return x==3 and z==0 and WORLD_TILES.FARMING_SOIL or 1 end
order={kind="plant",id=6,x=12,z=0,sown=9}
actorPos=Vector3(45,0,0)
assert(Field.Work(h,s,order)==true and action.action==ACTIONS.WALKTO)
actorPos=tile
local settled,reason=Field.Work(h,s,order)
assert(settled=="done" and reason:find("full") and order.sown==9)
local oneCrop=map:GetEntitiesOnTileAtPoint(tile:Get())[1]
oneCrop.gone=true
assert(Field.Work(h,s,order)==false,"a temporary native till blocker does not prove occupancy")
local hole=entity("farm_soil",13,1,{soil=true})
h.available=no
assert(Field.Work(h,s,order)==false,"an occupied interaction spot still needs to be planted")
h.available=yes
assert(Field.Work(h,s,order) and action.target==hole)
hole.gone=true
local till=Field.TillPoint
map.CanTillSoilAtPoint=function(_,x,y,z) return x>13 and z>1 end
Field.TillPoint=function(_,p,needed) assert(p.x>13 and p.z>1 and needed());return true end
assert(Field.Work(h,s,order)==true and order.sown==9)
Field.TillPoint,map.CanTillSoilAtPoint,map.GetTile,actorPos=till,no,priorMap,priorPos
print("PASS an inspected full sowing area ends the order; interrupted and tillable plots stay active")

-- Standalone tilling may not collapse the team's existing mounds. The native
-- game's CanTillSoilAtPoint deliberately ignores soil, including neighbouring tiles.
local Landwork=require("wicker_command_landwork")
for _,v in ipairs(entities) do v.gone=true end
function map:GetTile(x,z) return z==0 and (x==1 or x==2 or x==9) and WORLD_TILES.FARMING_SOIL or 1 end
function map:CanTillSoilAtPoint(x,y,z) return self:GetTileAtPoint(x,y,z)==WORLD_TILES.FARMING_SOIL end
actorPos=Vector3(4,0,0)
local firstCrop=plant(4)
local protected=entity("farm_soil",6.05,4/3,{soil=true})
local hoe={prefab="farm_hoe",components={farmtiller={},equippable={IsRestricted=no},inventoryitem={}}}
local carried=false
actor.components.inventory.GetEquippedItem=function() return carried and hoe end
h.eachStock=function() end
h.craft=function(_,name,stillNeeded) assert(name=="farm_hoe" and stillNeeded());action={craft=name};return true end
h.point=function(_,p,item,native,valid,settled,label)
    assert(item==hoe and native==ACTIONS.TILL and valid())
    action={p=p,valid=valid,settled=settled,label=label};return true
end
order={kind="till",id=6,x=4,z=0}
assert(Landwork.Work(h,s,order)==true and action.craft=="farm_hoe")
carried=true
assert(Landwork.Work(h,s,order)==true and action.label=="TILL_MARKED_PLOT")
local changed=entity("farm_soil",action.p.x,action.p.z,{soil=true})
assert(not action.valid(),"another player tilled this spot during the approach")
local n=0
while true do
    local step=Landwork.Work(h,s,order)
    if step=="done" then break end
    assert(step==true and action.valid() and not action.settled() and n<18)
    assert(action.p:DistSq(protected.pos)>GetFarmTillSpacing()^2 and
        action.p:DistSq(firstCrop.pos)>GetFarmTillSpacing()^2)
    entity("farm_soil",action.p.x,action.p.z,{soil=true})
    assert(action.settled() and not action.valid() and action.p.x<16)
    n=n+1
end
assert(n>=10 and protected:IsValid() and changed:IsValid())
assert(Landwork.Work(h,{danger="cold"},order)==false)
ACTIONS.CHOP={id="CHOP"}
local function tree(x,tags)
    local v=entity("evergreen",x,0,tags or {})
    v.tags.tree=true
    v.components.workable={GetWorkAction=function() return ACTIONS.CHOP end,CanBeWorked=yes}
    return v
end
local one,two,outside=tree(3),tree(20),tree(20.01)
local burnt,stump,guardian=tree(4,{burnt=true}),tree(4,{stump=true}),tree(5)
guardian.components.combat={}
h.work=function(_,v,act,recipe,stillNeeded)
    assert(act==ACTIONS.CHOP and recipe=="axe" and stillNeeded());action={v=v,valid=stillNeeded};return true
end
-- Before the first tree she packs the shovel for the stumps. Getting one
-- can take two steps (withdraw flint, then craft); both run before the axe.
local packed=0
local realPack=Landwork.PackTools
Landwork.PackTools=function(_,kind) packed=packed+1;assert(kind=="chop");return packed<=2 end
action=nil
order={kind="chop",id=7,x=4,z=0}
assert(Landwork.Work(h,s,order)==true and packed==1 and not action,"bring the shovel before the first tree")
assert(Landwork.Work(h,s,order)==true and packed==2 and not action,"the second tool step also comes first")
assert(Landwork.Work(h,s,order)==true and action.v==one and packed==3,"chopping starts once the shovel is packed")
Landwork.PackTools=realPack
assert(Landwork.Work(h,s,order)==true and packed==3,"tools are checked once per order")
-- A transformed or burning tree invalidates the accepted swing.
one.tags.smolder=true;assert(not action.valid())
assert(Landwork.Work(h,s,order)==true and action.v==two)
two.tags.stump=true;assert(not action.valid())
one.tags.smolder=nil;assert(Landwork.Work(h,{retreat=true},order)==false)
assert(Landwork.Work(h,s,order)==true and action.v==one)
one.tags.stump=true
actorPos=Vector3(60,0,0)
assert(Landwork.Work(h,s,order)==true and action.action==ACTIONS.WALKTO)
actorPos=Vector3(4,0,0)
assert(Landwork.Work(h,s,order)=="done" and outside:IsValid() and burnt:IsValid() and stump:IsValid() and guardian:IsValid())
print("PASS area tilling preserves neighbouring holes and crops, prepares every vacant site; area chopping rechecks standing safe targets through interruption")
do
    -- PackTools: a held shovel needs nothing; one at home is fetched; with
    -- none anywhere she crafts one. Other area orders carry one tool only.
    local saved=package.loaded.wicker_knowledge
    local found
    package.loaded.wicker_knowledge={FindTool=function(_,act,target)
        assert(act==ACTIONS.DIG and target==nil,"any shovel digs a stump; never ask about the tree")
        return found and found.tool,found and found.held,found and found.ground end}
    local calls={}
    local hh={actor={components={inventory={GetEquippedItem=function() end,Has=function() return false,0 end}}},
        fetch=function(_,name) calls[#calls+1]="fetch "..name;return true end,
        craft=function(_,name) calls[#calls+1]="craft "..name;return true end}
    found={tool={prefab="shovel"},held=true}
    assert(Landwork.PackTools(hh,"chop",one)==false)
    found={tool={prefab="shovel"},held=false}
    assert(Landwork.PackTools(hh,"chop",one)==true and calls[1]=="fetch shovel")
    found=nil
    assert(Landwork.PackTools(hh,"chop",one)==true and calls[2]=="craft shovel")
    assert(Landwork.PackTools(hh,"mine",one)==false and #calls==2)
    package.loaded.wicker_knowledge=saved
end
print("PASS an area chop packs its shovel before the first tree")

-- Native felling switches the same entity to DIG and throws logs onto the ground.
-- Keep the order open for both the original loot and the additional stump log.
ACTIONS.DIG={id="DIG"}
local function logAt(x)
    local v=entity("log",x,0,{_inventoryitem=true})
    v.components.inventoryitem={}
    return v
end
local first=logAt(3)
local outsideLog=logAt(21)
one.tags.DIG_workable=true
one.components.workable.GetWorkAction=function() return ACTIONS.DIG end
h.counts=function()return {log=100} end
h.pickup=function(_,item,needed)
    assert(needed());action={target=item,valid=needed};return true
end
h.work=function(_,v,act,tool,needed)
    assert(act==ACTIONS.DIG and tool=="shovel" and needed());action={target=v,valid=needed};return true
end
assert(Landwork.Work(h,s,order) and action.target==first)
first.components.inventoryitem.owner=actor;assert(not action.valid())
assert(Landwork.Work(h,s,order) and action.target==one)
one.gone=true;assert(not action.valid())
local extra=logAt(3)
assert(Landwork.Work(h,s,order) and action.target==extra)
local room=false
h.canReceive=function()return room end
h.needRoom=function(_,v)assert(v==extra)end
assert(Landwork.Work(h,s,order)==false)
room=true;extra.gone=true
assert(Landwork.Work(h,s,order)=="done" and not outsideLog.gone)
print("PASS marked logging clears the stump and both drops with full wood stock, a full pack and a teammate taking a stack")

do
    -- Greedy chop: every standing tree with the axe in hand first, then all
    -- stumps in one shovel pass, instead of swapping tools per tree.
    local stumpy=tree(5);stumpy.tags.stump=true;stumpy.tags.DIG_workable=true
    stumpy.components.workable.GetWorkAction=function() return ACTIONS.DIG end
    local standing=tree(9)
    h.work=function(_,v,act) action={target=v,act=act};return true end
    local o2={kind="chop",id=9,x=4,z=0,toolsChecked=true}
    assert(Landwork.Work(h,s,o2) and action.target==standing and action.act==ACTIONS.CHOP,"trees before stumps")
    standing.gone=true
    assert(Landwork.Work(h,s,o2) and action.target==stumpy and action.act==ACTIONS.DIG,"then the stumps")
    -- No shovel came along (crafting failed earlier): get one now instead
    -- of waiting at the stumps forever.
    local realWork,realPack,asked=h.work,Landwork.PackTools,0
    h.work=function() return false end
    Landwork.PackTools=function(_,kind) asked=asked+1;assert(kind=="chop");return true end
    action=nil
    assert(Landwork.Work(h,s,o2)==true and asked==1,"fetch a shovel for the stumps")
    h.work,Landwork.PackTools=realWork,realPack
    stumpy.gone=true
end
print("PASS an area chop fells every tree before one shovel pass over the stumps")

-- Guide mining/digging must finish a circle even after interruption and a native
-- ground-stack merge. Ground material and the team garden have separate rules.
for _,v in ipairs(entities) do v.gone=true end
ACTIONS.MINE={id="MINE"}
local function workable(name,x,act,tags)
    local v=entity(name,x,0,tags or {})
    v.tags[act.id.."_workable"]=true
    v.components.workable={CanBeWorked=yes,GetWorkAction=function()return act end}
    return v
end
local rock=workable("rock2",44,ACTIONS.MINE)
local edge=workable("rock1",60,ACTIONS.MINE)
local far=workable("rock2",60.01,ACTIONS.MINE)
local statue=workable("statueglommer",43,ACTIONS.MINE)
local protectedSign=workable("minisign",44,ACTIONS.DIG)
local protectedCrop=workable("farm_plant_potato",43,ACTIONS.DIG,{farm_plant=true})
local debris=workable("farm_soil_debris",46,ACTIONS.DIG,{farm_debris=true})
local root=workable("sapling",50,ACTIONS.DIG);root.components.pickable={}
local planted=workable("sapling",47,ACTIONS.DIG);planted.components.pickable={transplanted=true}
local homeGrass=workable("grass",28,ACTIONS.DIG);homeGrass.components.pickable={}
local fixtureGrass=workable("grass",28.5,ACTIONS.DIG,{wicker_test_garden_plant=true});fixtureGrass.components.pickable={}
actorPos=Vector3(44,0,0);h.canReceive=yes
local loot=require("wicker_landwork_loot")
local working
function actor:ListenForEvent(event,listener)assert(event=="working");working=listener end
function actor:GetBufferedAction()return action end
h.work=function(_,v,act,tool,needed,o)
    assert(needed() and ((act==ACTIONS.MINE and tool=="pickaxe") or (act==ACTIONS.DIG and tool=="shovel")))
    action={target=v,action=act,valid=needed,AddSuccessAction=function(self,fn)self.settled=fn end}
    loot.Track(actor,action,o)
    return true
end
local function material(name,x,n)
    local v=entity(name,x,0,{_inventoryitem=true});v.components.inventoryitem={}
    v.components.stackable={StackSize=function()return v.size end};v.size=n
    function v:AddComponent(id) v.components[id]={} end
    return v
end
order={kind="mine",id=8,x=44,z=0}
local foreign=material("goldnugget",43,3)
local distantStack=material("flint",58,6)
local rocks=material("rocks",45,8)
assert(Landwork.Work(h,s,order)==true and action.target==rock)
working(actor,{target=rock})
rock.gone=true
local gain=material("goldnugget",45,1);rocks.size=10
local struckFlint=material("flint",44,1)
action.settled()
assert(order.lootSites["44.00/0.00"].remaining.rocks==2)
struckFlint.gone=true;distantStack.size=7 -- Auto Stack can move the drop into a distant older pile
h.pickup=function(_,v,needed,onGain)
    assert(needed())
    action={target=v,valid=needed,settled=onGain}
    return true
end
assert(Landwork.Work(h,{danger="hot"},order)==false)
assert(Landwork.Work(h,s,order)==true and action.target==rocks)
action.settled(10);rocks.gone=true
assert(Landwork.Work(h,s,order)==true and action.target==gain)
gain.components.inventoryitem.owner=actor;assert(not action.valid())
assert(Landwork.Work(h,s,order)==true and action.target==distantStack)
action.settled(7);distantStack.gone=true
assert(Landwork.Work(h,s,order)==true and action.target==edge)
edge.pos.x=60.01;assert(not action.valid())
assert(Landwork.Work(h,s,order)=="done" and statue:IsValid() and foreign:IsValid() and far:IsValid())
order={kind="dig",id=9,x=44,z=0}
assert(Landwork.Work(h,s,order)==true and action.target==debris)
debris.gone=true
assert(Landwork.Work(h,s,order)==true and action.target==root)
root.components.pickable.transplanted=true;assert(not action.valid())
assert(Landwork.Work(h,s,order)==true and action.target==homeGrass,"explicit digging includes wild plants near the hearth")
homeGrass.gone=true
assert(Landwork.Work(h,s,order)=="done" and planted:IsValid() and protectedCrop:IsValid() and protectedSign:IsValid() and fixtureGrass:IsValid())
print("PASS marked mining/digging, outputs after stack merges and teammate pickup, exact limits and protected home transplants/crops/statues")
