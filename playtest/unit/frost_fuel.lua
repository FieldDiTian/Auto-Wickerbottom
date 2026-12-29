-- D266: a cold ward plant covered the fuel chests but not the machine.
package.path="autonomous_wickerbottom/scripts/?.lua;"..os.getenv("DST_SCRIPTS").."/?.lua;"..package.path
require("vector3")
TUNING={LUNARTHRALL_PLANT_RANGE=12,SEG_TIME=30}
TheWorld={state={isday=true},components={}}
local function yes() return true end
local function no() return false end
local clock=10
function GetTime() return clock end
do
    local shade=require("wicker_brightshade")
    local f={IsFrozen=no}
    local plant={prefab="lunarthrall_plant",components={freezable=f},HasTag=yes}
    shade.Waive(plant,4)
    assert(shade.Radius(plant)==6 and shade.Radius(plant,"box")==12,
        "a staff approach must not make crafting materials available")
    f.IsFrozen=yes
    assert(shade.Radius(plant,"box")==5,"native freeze opens the outer chests")
end
local roots={}
local waived=false
package.loaded.wicker_brightshade={
    VisitNearby=function(_,_,fn) for _,root in ipairs(roots) do fn(root) end end,
    Waived=function() return waived end,Waive=function() waived=true end
}
local active=true
local tower={ice={}}
package.loaded.wicker_keepout={Any=no,IceAt=function()return active and tower or nil end}
package.loaded.wicker_land_navigation={}
TheWorld.components.wicker_hearth={GetHome=function()return Vector3(0,0,0)end}
package.loaded.wicker_inventory={Openable=function(_,box)return box.open end}
package.loaded.wicker_route_hazards={At=function()return nil end}
for _,name in ipairs({"garden","thorns","spare_gear"}) do package.loaded["wicker_"..name]={} end
local Frost=require("wicker_frost_harvest")
local function entity(name,x)
    return {prefab=name,components={},IsValid=yes,HasTag=no,GetPosition=function()return Vector3(x,0,0) end}
end
local root=entity("lunarthrall_plant",0)
root.GetPhysicsRadius=function()return 0 end
local box=entity("dragonflychest",8.73)
box.open=true
roots[1]=root
local left=0
local f={IsFrozen=function()return left>0 end,IsThawing=yes,GetTimeToWearOff=function()return left end,
    coldness=4.2,ResolveResistance=function()return 6 end}
root.components.freezable=f
root.components.health={IsDead=no}
local actor=entity("wickerbottom",9)
local full={GetPercent=function()return 1 end}
local staff=entity("icestaff",9)
local uses=5
staff.GUID=1
staff.components={inventoryitem={},finiteuses={GetUses=function()return uses end},weapon={attackrange=8},equippable={IsEquipped=yes}}
actor.components={health=full,hunger=full,temperature={IsFreezing=no,IsOverheating=no},combat={attackrange=2},
    inventory={equipslots={hands=staff},FindItem=no},locomotor={GetRunSpeed=function()return 2 end}}
local submitted
TheSim={FindEntities=function()return {} end}
local h={actor=actor,eachStockOf=no,retry={},freeSlots=function()return 1 end,submit=function(a)submitted=a end}
ACTIONS={ATTACK="attack"}
function BufferedAction(_,target,verb)
    assert(target==root and verb==ACTIONS.ATTACK)
    return {AddSuccessAction=function(self,fn) self.success=fn end}
end
assert(not Frost.StockAccess(h,box))
assert(Frost.OpenStock(h,root,box,yes,true) and not submitted and not waived)
do
    local inv=actor.components.inventory
    local find,tag=TheSim.FindEntities,actor.HasTag
    local worn=nil
    inv.equipslots.hands=nil
    inv.GetEquippedItem=function() return worn end
    actor.HasTag=function(_,k) return k=="player" end
    staff.components.equippable.IsRestricted=no
    TheSim.FindEntities=function() return {staff} end
    package.loaded.wicker_spare_gear.Unclaimed=yes
    assert(Frost.OpenStock(h,root,box,yes,true),"empty hands leave the one pack slot for fuel")
    worn={}
    assert(not Frost.OpenStock(h,root,box,yes,true),"the previous tool also needs a slot")
    worn=nil
    staff.components.equippable.IsRestricted=yes
    assert(not Frost.OpenStock(h,root,box,yes,true))
    inv.equipslots.hands=staff
    inv.GetEquippedItem=nil
    TheSim.FindEntities,actor.HasTag=find,tag
    staff.components.equippable.IsRestricted=no
end
assert(Frost.OpenStock(h,root,box,yes,false)=="continue" and not submitted,"4.2 plus 1 cannot freeze this plant")
assert(not Frost.OpenStock(h,root,box,no,false),"fuel demand ended while waiting")
clock=clock+2
assert(not Frost.OpenStock(h,root,box,yes,false) and not submitted,"no endless wait or second charge")
assert(not Frost.OpenStock(h,root,entity("icebox",9),yes,false),"a different box cannot restart the timer")
f.coldness=5
uses=0
assert(not Frost.OpenStock(h,root,box,yes,false),"empty staff")
uses=5
box.open=false
assert(not Frost.OpenStock(h,root,box,yes,false))
box.open=true
assert(Frost.OpenStock(h,root,box,yes,false) and submitted.wickerStep=="FREEZE_KEPT_SHADE")
assert(submitted.validfn() and waived and not Frost.StockAccess(h,box),"movement permission cannot unlock a chest")
f.coldness=4.9
assert(not submitted.validfn(),"coldness decayed while aiming")
f.coldness=5
active=false
assert(not submitted.validfn(),"the eye was removed")
active=true
staff.components.equippable.IsEquipped=no
assert(not submitted.validfn(),"no fallback to a melee hit")
staff.components.equippable.IsEquipped=yes
left=3
assert(not submitted.validfn() and not Frost.StockAccess(h,box),"reserve enough time to leave")
left=12
assert(Frost.StockAccess(h,box) and not Frost.OpenStock(h,root,box,yes,false))
roots[2]=entity("lunarthrall_plant",18)
assert(not Frost.StockAccess(h,box),"overlapping roots")
roots[2]=nil
assert(not Frost.StockAccess(h,entity("icebox",5.9)))
left=0
active=false
assert(not Frost.OpenStock(h,root,box,yes,false))
print("PASS protected fuel chest requires an actual freeze and a safe exit")

-- Empty machine: the guarded box is the only source. Exercise the real
-- plan and worker, with a separate simulated completion for each action.
active,submitted,waived=true,nil,false
local shade=package.loaded.wicker_brightshade
shade.Present,shade.Near=yes,no
local flinger=require("wicker_flingomatic")
local refuel=require("wicker_fire_fuel").UseFuel
TheWorld.state.issummer,TheWorld.state.temperature,TheWorld.state.wetness=true,90,0
TheWorld.HasTag=no
TUNING.FIRE_DETECTOR_RANGE=15
FUELTYPE={BURNABLE="burnable"}
ACTIONS.ADDFUEL="fuel"
local machine=entity("firesuppressor",16)
local tank={CanAcceptFuelItem=yes,fueltype="burnable",currentfuel=0,maxfuel=2400,bonusmult=5,
    GetPercent=function(self)return self.currentfuel/self.maxfuel end,IsEmpty=function(self)return self.currentfuel==0 end}
machine.components={fueled=tank,machine={IsOn=no,CanInteract=yes}}
machine.HasOneOfTags=no
local home=machine:GetPosition()
local smoke
TheSim={FindEntities=function(_,x,_,z,r,must,_,any)
    if must and must[1]=="hasemergencymode" then return {machine} end
    if smoke and any and any[1]=="fire" then return {{components={burnable={IsBurning=yes}}}} end
    return {}
end}
local rot=entity("spoiled_food",9)
box.components.container={}
rot.components={inventoryitem={owner=box,GetGrandOwner=function(self)return self.owner end},fuel={fueltype="burnable",fuelvalue=15}}
rot.components.stackable={StackSize=function() return 30 end}
rot.GetIsWet=no
actor.Transform={GetWorldPosition=function()return 9,0,0 end}
local held
actor.components.inventory.FindItems=function(_,fn) return held and fn(held) and {held} or {} end
h.materialHome,h.available,h.reserved=home,yes,function()return 0 end
function h:counts() return {spoiled_food=30} end
function h:eachStockOf(name,fn,accessible)
    if name=="spoiled_food" and (not accessible or left>0 or held==rot) then fn(rot,held==rot) end
    if held and held~=rot and name==held.prefab then fn(held,true) end
end
function h:eachStock(fn,accessible) self:eachStockOf("spoiled_food",fn,accessible) end
local function plan() return flinger.Plan(h,home,refuel,nil,true) end
local function work(p) return flinger.Work(h,home,p,refuel) end
local p=plan()
assert(p and p.kind=="fuel" and not submitted and not waived,"empty machine must see its only source")
smoke=true
assert(not work(p) and not submitted)
smoke=false
roots[2]=entity("lunarthrall_plant",18)
assert(not plan())
roots[2]=nil
held=entity("log",9)
held.components={fuel={fueltype="burnable",fuelvalue=45},inventoryitem={GetGrandOwner=function()return actor end}}
held.GetIsWet=no
function h:action(v,act,item,valid,done)
    assert(v==machine and item==held and act==ACTIONS.ADDFUEL and valid() and not done())
    tank.currentfuel=tank.currentfuel+item.components.fuel.fuelvalue*tank.bonusmult
    return done()
end
assert(work(plan()) and tank.currentfuel==225 and not submitted,"immediate safe fuel before staff")
held,tank.currentfuel=nil,0
assert(work(plan()) and submitted and submitted.validfn())
local thaw
function root:ListenForEvent(e,fn) assert(e=="unfreeze");thaw=fn end
function root:RemoveEventCallback(e,fn) assert(e=="unfreeze" and fn==thaw);thaw=nil end
submitted.success()
assert(not plan() and not submitted.wickerEffect,"launch is not freeze confirmation, no second shot")
left=12
assert(not submitted.validfn())
function h:fetch(name,n,needed,eligible)
    assert(name=="spoiled_food" and n==4 and needed() and eligible(rot))
    held,rot.components.inventoryitem.owner=rot,actor
    return true
end
assert(work(plan()) and held==rot and tank.currentfuel==0)
assert(work(plan()) and tank.currentfuel==75)
held,left,tank.currentfuel,rot.components.inventoryitem.owner=nil,0,0,box
thaw(root)
assert(plan(),"a real thaw starts a new cycle")
TheWorld.components.hounded={GetWarning=yes}
assert(not plan())
print("PASS empty flinger, guarded rot, emergency log, fire and pack veto")
