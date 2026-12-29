-- Exercise the normal supply planner with no heat emergency.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
GetTime=function()return 1 end
TUNING={TOTAL_DAY_TIME=480,BOAT={MAX_FORCE_VELOCITY=5}}
TheWorld={components={},state={cycles=1,time=0,season="summer",issummer=true}}
local receipt
package.loaded.wicker_recorder={Note=function(kind,data) if kind=="search" then receipt=data end end}
local function at(x)
    return {x=x,z=0,Dist=function(_,p)return math.abs(p.x-x)end,DistSq=function(_,p)return (p.x-x)^2 end}
end
local function entity(guid,prefab,x)
    return {GUID=guid,prefab=prefab,components={},IsValid=function()return true end,GetPosition=function()return at(x)end}
end
local a=entity(1,"wickerbottom",0)
function a:GetDistanceSqToInst(v)return self:GetPosition():DistSq(v:GetPosition())end
local held={}
a.components.inventory={Has=function(_,name)return held[name] or false,0 end}
local w=require("robot/world").New("local",1,{season="summer",x=0,z=0})
w.closed.bag,w.closed.store,w.closed.ground=true,true,true
w.free=0
local s={world=w,home=at(0),speed=6}
local h={actor=a,context=s,available=function()return true end}
local prep=require("robot/preparation")
for _,kind in ipairs({"swap","pickup","chill","take","stone_space"}) do
    local box=entity(2,"icebox",6)
    local item=entity(3,"heatrock",4)
    local row={kind="summer",plan={kind=kind,box=box,item=item,start=kind=="stone_space",reason="rotate stones"}}
    receipt=nil
    local result=prep.Select(h,s,{row})
    assert(result==row and receipt and receipt.status=="found",kind.." must have an executable preparation path")
end
local slots,protected
package.loaded.wicker_storage={ShedGear=function(_,needed,what,n,_,keep)
    assert(what=="heatrock" and needed())
    slots,protected=n,keep
    return true
end}
GetValidRecipe=function()
    return {ingredients={{type="rocks"},{type="pickaxe"},{type="flint"}}}
end
local gear=require("wicker_season_gear")
local function needed()return true end
assert(gear.RoomForRecipe(h,"heatrock",needed) and slots==3)
held.flint=true
assert(gear.RoomForRecipe(h,"heatrock",needed) and slots==2 and protected.flint)
held.rocks,held.pickaxe=true,true
assert(not gear.RoomForRecipe(h,"heatrock",needed))
do
    local original=package.loaded.wicker_knowledge
    h.materialHome=s.home
    held.pickaxe,held.rocks=nil,nil
    package.loaded.wicker_knowledge={Plan=function()
        return {kind="fetch",recipe={ingredients={{type="twigs"},{type="flint"}}}}
    end}
    assert(gear.RoomForRecipe(h,"heatrock",needed) and slots==2)
    assert(protected.twigs and protected.flint and protected.rocks and protected.pickaxe)
    held.flint=nil
    assert(gear.RoomForRecipe(h,"heatrock",needed) and slots==3,"allow the full bill to fit")
    held.flint=true
    held.twigs=true
    assert(not gear.RoomForRecipe(h,"heatrock",needed),"craft the pickaxe before making room for the final bill")
    h.materialHome,package.loaded.wicker_knowledge=nil,original
end
do
    local root=entity(4,"lunarthrall_plant",12)
    local target=root
    package.loaded.wicker_summer={Recipe=function()return "umbrella",{root=target} end}
    local supplies=require("wicker_provisions")
    a._wickerFrostDash,a._wickerFrostRoot=5,root
    assert(not supplies.Reason({},h,s.home),"do not interrupt a harvest or refuelling cast")
    h.summerCast=5
    local _,urgent,kind=supplies.Reason({},h,s.home)
    assert(urgent and kind=="exposure","keep the staff job over a routine meal while in range")
    target=entity(5,"lunarthrall_plant",12)
    assert(not supplies.Reason({},h,s.home),"do not transfer an approach to another plant")
end
print("PASS normal summer preparation can exchange, recover and chill stones and make room for their bill")
