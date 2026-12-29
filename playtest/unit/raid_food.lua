-- E05: food at the raid retreat while a giant sleeps at the hearth.
-- Run with Lua 5.1 from the project root.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local function yes() return true end
local function no() return false end
Vector3=function(x,y,z)
    local v={x=x,y=y,z=z}
    return setmetatable(v,{__index={
        DistSq=function(a,b) return (a.x-b.x)^2+(a.z-b.z)^2 end,
        Dist=function(a,b) return math.sqrt((a.x-b.x)^2+(a.z-b.z)^2) end},
        __add=function(a,b) return Vector3(a.x+b.x,0,a.z+b.z) end,
        __sub=function(a,b) return Vector3(a.x-b.x,0,a.z-b.z) end,
        __mul=function(a,k) return Vector3(a.x*k,0,a.z*k) end})
end
ACTIONS={PICK={}}
TheWorld={state={isnight=false}}
local world={}
TheSim={FindEntities=function() return world end}
package.loaded["robot/homeostasis"]={Hunger={LOW=.4}}
package.loaded.wicker_field_safety={SafePoint=yes}
package.loaded.wicker_raid={AllowsApproach=function(raid,from,to) return to.x<20 end}
package.loaded.wicker_meals={EmergencyFood=function(_,v) return v.prefab~="spoiled_food" end}
local Food=require("wicker_raid_food")

local hunger=.3
local carried={}
local actor={components={hunger={GetPercent=function() return hunger end},
    inventory={FindItems=function(_,fn) local out={} for _,v in ipairs(carried) do if fn(v) then out[#out+1]=v end end return out end}},
    GetPosition=function() return Vector3(0,0,0) end}
local picked,check,settled,cursor
local inv=actor.components.inventory
function inv:Has() return cursor~=nil or #carried>0,#carried+(cursor and 1 or 0) end
function inv:GetActiveItem() return cursor end
local h={actor=actor,available=yes,canReceive=yes,
    action=function(_,v,act,_,needed,receipt) picked,check,settled=v,needed,receipt; assert(needed()); return true end,
    pickup=function(_,v,needed) picked=v; assert(needed()); return true end}
local function ent(prefab,x,c)
    local v={prefab=prefab,components=c or {},IsValid=yes,IsInLimbo=no}
    v.GetPosition=function() return Vector3(x,0,0) end
    world[#world+1]=v
    return v
end
local function bush(x,product) return ent("berrybush",x,{pickable={caninteractwith=true,CanBePicked=yes,product=product}}) end

local raid={}
local far=bush(25,"berries")         -- beyond the giant's side of the route
local cactus=bush(3,"cactus_meat")   -- harmful product: not on the list
local near=bush(8,"berries")
assert(Food.Work(h,raid) and picked==near,"picks the nearest safe food plant")

cursor={prefab="berries",components={}}
assert(not settled(),"cursor overflow is not a packed meal")
cursor=nil
carried={{prefab="berries",components={}}}
assert(settled())
carried={}
local drops=0
package.loaded.wicker_meals.MakeRoom=function() drops=drops+1;return true end
h.canReceive=no
assert(not check(),"another item took the last slot on the walk")
picked=nil
assert(Food.Work(h,raid) and not picked and drops==1,"make room before picking")
TheWorld.state.isnight=true
assert(not Food.Work(h,raid),"no foraging walks at night")
assert(drops==1,"no drop for inaccessible food")
TheWorld.state.isnight=false
h.canReceive=yes

carried={{prefab="meat",components={edible={GetHunger=function() return 25 end}}}}
assert(not Food.Wanted(h),"travel food comes first")
carried={}
hunger=.6
assert(not Food.Wanted(h),"not hungry: keep to the retreat")
hunger=.3

world={}
local drop=ent("carrot",5,{inventoryitem={},edible={GetHunger=function() return 12.5 end}})
ent("spoiled_food",2,{inventoryitem={},edible={GetHunger=function() return 1 end}})
h.canReceive=function(_,name) return name==drop.prefab end
assert(Food.Work(h,raid) and drops==1 and picked==drop,"takes edible food from the ground, not spoiled food")
print("PASS raid retreat forages nearby safe food when travel food runs out")
