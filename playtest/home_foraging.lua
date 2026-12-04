-- lua playtest/home_foraging.lua, from the project root. No server process.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local Forage=require("wicker_foraging")
local function yes() return true end
local function no() return false end
local Vec={}
Vec.__index=Vec
function Vector3(x,y,z) return setmetatable({x=x,y=y,z=z},Vec) end
function Vec:Get() return self.x,self.y,self.z end
function Vec.__add(a,b) return Vector3(a.x+b.x,0,a.z+b.z) end
function Vec.__sub(a,b) return Vector3(a.x-b.x,0,a.z-b.z) end
function Vec.__mul(v,k) return Vector3(v.x*k,0,v.z*k) end
function Vec:DistSq(v) return (self.x-v.x)^2+(self.z-v.z)^2 end
function Vec:Dist(v) return math.sqrt(self:DistSq(v)) end
local function pos(x,z)return Vector3(x,0,z or 0) end
local clock,daylight,warning,base,here,food,world,space,blocked,illuminated,need,action,keep
function GetTime() return clock end
TUNING={TOTAL_DAY_TIME=480}
DEGREES=math.pi/180
VEGGIES={berries={hunger=9,health=0,sanity=0},carrot={hunger=12.5,health=1,sanity=0}}
ACTIONS={PICK={id="PICK"},PICKUP={id="PICKUP"},WALKTO={id="WALKTO"}}
function BufferedAction(a,_,id,__,where)
    return {action=id,point=where,AddSuccessAction=function(self,f) self.succeed=f end,
        AddFailAction=function(self,f) self.fail=f end}
end
local inv={}
function inv:FindItems()
    error("reserved carried food must not suppress emergency home foraging")
end
function inv:Has(id,n)return (food[id] or 0)>=n,food[id] or 0 end
function inv:CanAcceptCount() return space and 1 or 0 end
local health={currenthealth=100}
local hunger={current=40,max=100,hungerrate=.25,burnrate=1,burnratemodifiers={Get=function()return 1 end},
    GetPercent=function(self)return self.current/self.max end,hurtrate=1}
local actor={components={hunger=hunger,health=health,eater={hungerabsorption=1,PrefersToEat=yes},inventory=inv,
    combat={IsAlly=no},locomotor={GetRunSpeed=function()return 4 end,pathcaps={}}},GetPosition=function()return here end,
    Transform={GetRotation=function()return 0 end},IsInLight=function()return illuminated(here.x,here.z) end}
function actor:GetDistanceSqToInst(v)return here:DistSq(v:GetPosition()) end
local house={actor=actor,available=yes,reserved=function(_,id)return keep[id] or 0 end,counts=function()return food end,
    canReceive=function()return space end,submit=function(a)action=a end}
function house:action(v,id,item,valid,confirm)
    assert(id==ACTIONS.PICK and not item)
    if not valid() then return false end
    action={entity=v,id=id,valid=valid,confirm=confirm};return true
end
function house:pickup(v,valid)
    if not valid() then return false end
    action={entity=v,id=ACTIONS.PICKUP,valid=valid};return true
end
TheWorld={components={wicker_hearth={GetHome=function()return base end},hounded={GetWarning=function()return warning end,GetAttacking=no}},
    HasTag=no,Map={IsAboveGroundAtPoint=yes,IsPointNearHole=no,IsPassableAtPoint=yes},
    Pathfinder={IsClear=function(_,x,_,z,u,_,v)return not blocked(x,z,u,v) end}}
TheSim={GetLightAtPoint=function(_,x,_,z)return illuminated(x,z) and .25 or 0 end}
function TheSim:FindEntities(x,y,z,r,must,omit,any)
    local found={}
    for _,v in ipairs(world) do
        local ok=v:IsValid() and v.p:DistSq(pos(x,z))<=r*r
        for _,tag in ipairs(must or {}) do ok=ok and v:HasTag(tag) end
        for _,tag in ipairs(omit or {}) do ok=ok and not v:HasTag(tag) end
        if any then
            local one=false;for _,tag in ipairs(any)do one=one or v:HasTag(tag) end
            ok=ok and one
        end
        if ok then found[#found+1]=v end
    end
    return found
end
package.loaded.wicker_survival={NightWindow=function()return daylight,30 end}
package.loaded.wicker_meals={NeedsFood=function()return need end}
local function reset()
    clock,daylight,warning,base,here,food,world,space,blocked,illuminated,need,action,keep=
        0,120,false,pos(0),pos(0),{berries=13},{},true,no,yes,"hunger",nil,{berries=13}
    house.searchCells,house.searchBearing=nil,nil
    hunger.current,hunger.burnrate,health.currenthealth=40,1,100
    TheWorld.state={isday=true,isnight=false,isdusk=false,israining=false}
end
local function observe()
    return Forage.Observe(house,{home=base,need=need,untilDark=daylight,hounds=warning,full=not space},true)
end
local function entity(name,x,z,tags)
    local v={prefab=name,GUID=#world+1,p=pos(x,z),tags=tags,components={},valid=true,IsInLimbo=no}
    function v:IsValid()return self.valid end
    function v:HasTag(k)return self.tags[k] end
    function v:GetPosition()return self.p end
    world[#world+1]=v;return v
end
local function bush(x,z)
    local v=entity("berrybush",x,z,{pickable=true})
    v.components.pickable={caninteractwith=true,product="berries",ripe=true,CanBePicked=function(c)return c.ripe end}
    return v
end
local function drop(x,z)
    local v=entity("carrot",x,z,{_inventoryitem=true})
    v.components.inventoryitem={}
    v.components.edible={GetHunger=function()return 12.5 end,GetHealth=function()return 1 end,GetSanity=function()return 0 end}
    return v
end

reset()
local shrub=bush(6);local plan=assert(observe())
assert(plan.entity==shrub and plan.kind=="pick" and plan.home==base and plan.roundTrip>2,
    "despite a large reserved stack, select an unreserved serving in the field")
assert(Forage.Work(house,nil,plan) and action.valid())
house.currentHome=function() return nil end
assert(not action.valid(),"the active home disappeared while a previous firepit still exists")
house.currentHome=function() return plan.home end
assert(action.valid(),"the live home provider determines the operating centre")
house.currentHome=nil
need=nil;assert(not action.valid(),"stop once a teammate feeds her")
need="hunger";space=false;assert(not action.valid(),"space for the picked product changed")
space=true;shrub.components.pickable.ripe=false
assert(not action.valid() and not action.confirm(),"teammate already harvested the plant")
shrub.components.pickable.ripe=true;assert(action.valid())
food.berries=14
assert(action.confirm(),"PICK confirmed only after physical product arrives")
local old=base;base=pos(22)
assert(not action.valid(),"the old anchor was removed or replaced")
base=old

reset()
local owned=drop(1);owned.components.inventoryitem.owner={}
local loose=drop(2)
plan=assert(observe());assert(plan.kind=="pickup" and plan.entity==loose and Forage.Work(house,nil,plan))
loose.components.inventoryitem.owner={}
assert(not action.valid(),"teammate picked the exact drop up first")

reset()
here=pos(26);shrub=bush(29)
daylight=11
assert(not observe(),"outbound leg fits before night but the return journey does not")
daylight=100;blocked=function(x,z,u,v) return x>20 and u<5 end
local alternate=observe()
assert(not alternate or alternate.entity~=shrub,"unsafe or blocked return leg cannot be funded by a safe outward approach")
blocked=no
local threat=entity("hound",14,0,{hostile=true});threat.components.combat={}
alternate=observe()
assert(not alternate or alternate.entity~=shrub,"hostile on the way back, clear outward route")
threat.valid=false
warning=true;assert(not observe(),"hound warning pauses departures")
warning=false;plan=assert(observe());assert(plan.entity==shrub and Forage.Work(house,nil,plan))
warning=true;assert(not action.valid(),"warning arrived during the approach")
warning=false
TheWorld.state.isday=false;TheWorld.state.isnight=true
assert(not observe() and not action.valid(),"no long night walk, even when spare light exists")
here=pos(0);local close=bush(2)
illuminated=no;assert(not observe(),"no picking in darkness")
illuminated=yes;assert(observe().entity==close,"a nearby lit patch can still yield supper")

reset()
world={};hunger.current=1
assert(not observe(),"do not explore without hunger for the complete round trip")
shrub=bush(2);hunger.current=0;health.currenthealth=12
assert(observe().entity==shrub,"a reachable, edible serving can keep a starving actor alive on the way back")
keep.berries=20
assert(not observe(),"the only yield would still belong to the team reserve")
keep.berries=13;health.currenthealth=1
assert(not observe(),"starvation would kill her before the new food can be eaten")

reset()
here=pos(44)
plan=assert(observe())
assert(plan.kind=="explore" and plan.point:Dist(base)<=48 and plan.distance==16 and plan.roundTrip>12)
assert(Forage.Work(house,nil,plan) and action.validfn() and action.wickerStep=="SEARCH_HOME_FOOD")
here=plan.point;action.succeed()
assert(action.wickerEffect)
plan=assert(observe())
assert(plan.point:Dist(base)<=48 and plan.point:Dist(here)>1,"search remains local across steps")
assert(Forage.Work(house,nil,plan))
daylight=.1;assert(not action.validfn(),"weather and daylight rechecked at the native walk")
daylight=120;TheWorld.state.israining=true;assert(not observe(),"do not start a blind search during rain")
reset();world={};need=nil;assert(not observe(),"an established home with no personal food deficit does not forage")
print("PASS home foraging: reserved inventory, native harvest evidence, alternate sources, bounded search, hunger, night, return route and interruption")
