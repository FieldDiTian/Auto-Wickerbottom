-- lua playtest/darkness.lua (no dedicated process).
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local function yes() return true end
local function no() return false end
local pt={};pt.__index=pt
function Vector3(x,y,z)return setmetatable({x=x,y=y,z=z},pt) end
function pt:Get()return self.x,self.y,self.z end
function pt.__add(a,b)return Vector3(a.x+b.x,0,a.z+b.z) end
function pt.__sub(a,b)return Vector3(a.x-b.x,0,a.z-b.z) end
function pt.__mul(a,n)return Vector3(a.x*n,0,a.z*n) end
function pt:LengthSq()return self.x*self.x+self.z*self.z end
function pt:GetNormalized()return self*(1/math.sqrt(self:LengthSq())) end
function pt:DistSq(q)return (self-q):LengthSq() end
function pt:Dist(q)return math.sqrt(self:DistSq(q)) end
local here=Vector3(0,0,0)
local now=0
function GetTime()return now end
local dark=require("wicker_dark")
local craft=false
package.loaded.wicker_knowledge={Craft=function(_,name,now) assert(name=="torch" and now); return craft end}
local forage=package.loaded.wicker_foraging
forage.TorchMaterial=no
local survival=require("wicker_survival")
ACTIONS={WALKTO={},PICKUP={},EQUIP={},ADDFUEL={}}
TUNING={TOTAL_DAY_TIME=480,NIGHT_SEGS_DEFAULT=2,DUSK_SEGS_DEFAULT=4,SEG_TIME=30}
function BufferedAction(_,_,act,_,q)
    return {action=act,point=q,AddSuccessAction=function(self,f) self.succeed=f end,
        AddFailAction=function(self,f) self.fail=f end}
end
local items,world={},{}
local function ent(name,x,tags)
    local v={prefab=name,pt=Vector3(x,0,0),tags=tags or {},components={},IsValid=yes}
    function v:GetPosition() return self.pt end
    function v:HasTag(k)return self.tags[k] end
    function v:HasOneOfTags(...) for _,k in ipairs({...}) do if self:HasTag(k) then return true end end end
    v.IsInLimbo=no
    world[#world+1]=v
    return v
end
local illumination=no
TheSim={GetLightAtPoint=function(_,x,_,z) return illumination(x,z) and .3 or 0 end,
    FindEntities=function(_,x,_,z,r,must,omit,any)
        local list={}
        for _,v in ipairs(world) do
            local accept=(x-v.pt.x)^2+(z-v.pt.z)^2<=r*r
            for _,tag in ipairs(must or {}) do if not v:HasTag(tag) then accept=false end end
            for _,tag in ipairs(omit or {}) do if v:HasTag(tag) then accept=false end end
            if any then
                local match=false
                for _,tag in ipairs(any) do match=match or v:HasTag(tag) end
                accept=accept and match
            end
            if accept then list[#list+1]=v end
        end
        return list
    end}
TheWorld={state={isnight=true},components={},Pathfinder={IsClear=yes},
    Map={IsAboveGroundAtPoint=yes,IsPassableAtPoint=yes,IsPointNearHole=no}}
local inv={equipslots={},Has=no,CanAcceptCount=function()return 1 end}
function inv:FindItems(fn)
    local out={}
    for _,v in ipairs(items) do if fn(v) then out[#out+1]=v end end
    return out
end
local grue={level=0,nextHitTime=6}
local actor={components={grue=grue,combat={IsAlly=no},health={GetPercentWithPenalty=function() return 1 end},
    temperature={GetCurrent=function() return 20 end},
    locomotor={GetRunSpeed=function()return 6 end},inventory=inv},GetPosition=function() return here end}
function actor:IsInLight() return illumination(here.x,here.z) end
function actor:GetDistanceSqToInst(v)return here:DistSq(v:GetPosition()) end
actor.Transform={GetWorldPosition=function()return here:Get() end}
local action
local h={actor=actor,held=function() end,available=yes,reserved=function()return 0 end,failed=function()end,
    submit=function(a) action=a end,craft=no,eachStock=function()end}
function GetValidRecipe()return nil end
TheWorld.state.isnight=false
assert(dark.Unsafe(actor),"underground darkness despite daytime on the surface")
TheWorld.state.isnight=true;grue.level=nil
assert(not dark.Unsafe(actor),"native night vision or other Grue immunity")
grue.level=0
local acted,reason,delay,signal=survival.Emergency(h,"dark")
assert(not acted and signal=="dark_light" and delay==1 and reason:find("torch"))
-- The closer fire pit is extinguished. A light field without a selectable
-- emitter remains available behind it.
ent("firepit",2,{structure=true})
illumination=function(x,z)return x>=7 and x<=12 and math.abs(z)<3 end
assert(survival.Emergency(h,"dark") and action.wickerStep=="REACH_LIGHT")
assert(action.validfn()); local dest=action.point
now=2; assert(not action.validfn(),"select another usable light before a blocked walk outlasts the Grue countdown")
assert(dark.WalkToLight(h))
illumination=no; assert(not action.validfn(),"destination faded before arrival")
illumination=function(x,z)return x>=7 and x<=12 and math.abs(z)<3 end
TheWorld.Pathfinder.IsClear=no; assert(not dark.WalkToLight(h))
TheWorld.Pathfinder.IsClear=yes; here=dest; action.succeed()
assert(action.wickerEffect and not dark.Unsafe(actor))
here=Vector3(0,0,0); illumination=no
local torch=ent("torch",3,{_inventoryitem=true})
torch.components.inventoryitem={canbepickedup=true}
torch.components.fueled={currentfuel=40,rate=1,rate_modifiers={Get=function()return 1 end},IsEmpty=no}
torch.components.equippable={IsEquipped=no,IsRestricted=no}
function h:pickup(v,valid) assert(v==torch and valid()); self.picked=v; return true end
assert(survival.Emergency(h,"dark") and h.picked==torch)
torch.components.inventoryitem.owner=actor;items={torch}
function h:inventoryAction(v,act)assert(act==ACTIONS.EQUIP and v==torch);self.equipped=v;return true end
assert(survival.Emergency(h,"dark") and h.equipped==torch)
items={};world={};craft=true
-- A just-woken worn miner light is real native light, but the LightWatcher
-- receives it on its next simulation update. Don't spend materials in between.
actor._wickerSettlingLamp={IsValid=yes,IsAsleep=no,entity={GetParent=function()return actor end},
    Light={IsEnabled=yes,GetRadius=function()return 2.5 end}}
actor._wickerLampSettleUntil=now+.6
local waiting,_,retry,kind=survival.Emergency(h,"dark")
assert(not waiting and retry==.6 and kind=="lamp_waking")
now=now+1
assert(survival.Emergency(h,"dark"),"craft in place with carried supplies")
TheWorld.state={isdusk=true}
assert(survival.Prepare(h,nil,true),"preserve and craft the torch before feeding its ingredients to the fire")
-- Stock Builder equips a new torch when the hand was empty. Save it for
-- nightfall while both sides of the actor's own light are independently lit.
TUNING.TORCH_RADIUS={2,3,4,5}
ACTIONS.UNEQUIP={id="UNEQUIP"}
function GetGameModeProperty() return false end
TheWorld.HasTag=no
torch.components.inventoryitem.cangoincontainer=true
inv.equipslots.hands=torch
illumination=yes; craft=false
actor.components.playeractionpicker={GetInventoryActions=function() return {{action=ACTIONS.UNEQUIP,AddFailAction=function() end}} end}
h.findAction=function(actions,wanted) return actions[1].action==wanted and actions[1] end
-- Use the same stock action picker and buffered validity as the running house.
package.loaded.cooking={}
package.loaded["prefabs/farm_plant_defs"]={PLANT_DEFS={}}
h.inventoryAction=require("wicker_housework").inventoryAction
assert(survival.PreparationReason(h,nil)=="save torch fuel for nightfall")
assert(survival.Prepare(h,nil) and action.action==ACTIONS.UNEQUIP and action.validfn())
illumination=function(x,z) return x*x+z*z<25 end
assert(not action.validfn(),"the held torch cannot justify extinguishing itself")
illumination=yes
inv.CanAcceptCount=function() return 0 end
assert(not action.validfn(),"a full pack must not drop the torch")
inv.CanAcceptCount=function() return 1 end
TheWorld.HasTag=yes
assert(not action.validfn(),"surface dusk cannot authorize stowing a cave light")
TheWorld.HasTag=no
TheWorld.state.timeinphase=.98
assert(not action.validfn(),"keep the torch during the transition into darkness")
TheWorld.state={isnight=true}
assert(not action.validfn(),"stowing expires if the action crosses into night")
inv.equipslots.hands=nil; items={torch}; world={}
illumination=yes;items={}
assert(not survival.HoldNightLight(actor),"fading dusk with an empty hand is not shelter from the coming darkness")
items={torch}
assert(survival.PreparationReason(h,here)=="insufficient light for the return trip",
    "forty seconds of portable light do not cover a sixty-second night at an unlit hearth")
local pit=ent("firepit",1)
pit.components.fueled={currentfuel=180,rate=1,rate_modifiers={Get=function() return 1 end},IsEmpty=no}
local emitter={IsValid=yes,IsAsleep=no,Light={IsEnabled=yes,GetCalculatedRadius=function() return 6 end}}
pit.components.burnable={IsBurning=yes,fxchildren={{components={firefx={light=emitter}}}}}
h.nearby={pit}
assert(not survival.PreparationReason(h,here),"a fueled base fire covers the rest of the night")
emitter.IsAsleep=yes
assert(survival.PreparationReason(h,here)=="insufficient light for the return trip","fuel without a working light cannot cover the night")
emitter.IsAsleep=no
-- A single native unequip per observation also handles both occupied slots.
SEASONS={SUMMER="summer"}
local t=actor.components.temperature
t.overheattemp,t.delta=70,0
local function cover(name,slot)
    local it=ent(name,0)
    it.components.inventoryitem={cangoincontainer=true}
    it.components.equippable={equipslot=slot}
    it.components.insulator={IsType=function(_,season) return season==SEASONS.SUMMER end}
    return it
end
items={};illumination=yes
local umbrella=cover("umbrella","hands")
local eye=cover("eyebrellahat","head")
inv.equipslots={hands=umbrella,head=eye}
TUNING.DAY_SEGS_DEFAULT=10
TheWorld.state={isday=true}
assert(survival.PreparationReason(h,nil)=="pack unused rain gear")
assert(survival.Prepare(h,nil) and action.wickerStep=="STOW_UNUSED_GEAR" and action.validfn())
TheWorld.state.israining=true
assert(not action.validfn(),"rain starting again cancels the queued stow")
TheWorld.state.israining=false;t.delta=51
assert(not action.validfn(),"equilibrium above overheating justifies keeping sun protection")
t.delta=0
assert(action.validfn())
inv.equipslots.hands=nil
assert(not action.validfn(),"a replaced hand item must not settle twice")
assert(survival.Prepare(h,nil) and action.validfn(),"reobserve and stow the remaining Eyebrella")
inv.equipslots.head=nil
local miner=cover("minerhat","head")
inv.equipslots={hands=torch,head=miner}
assert(survival.Prepare(h,nil) and action.validfn())
inv.equipslots.hands=nil
assert(not action.validfn(),"first stow expired")
assert(survival.Prepare(h,nil) and action.validfn())
TheWorld.HasTag=yes
assert(not action.validfn(),"do not remove a miner hat underground")
TheWorld.HasTag=no;inv.equipslots={}
print("PASS paired daylight gear, idle umbrellas, rain returning and native summer insulation")
-- Leave the cold hearth alone through every lit twilight tick. At night
-- ration the missing burn time, then recheck at the native animation frame.
TUNING.DAY_SEGS_DEFAULT=10
FUELTYPE={BURNABLE="burnable"}
ACTIONS.ADDWETFUEL={id="ADDWETFUEL"}
function pit.components.fueled:GetPercent() return self.currentfuel/120 end
pit.components.fueled.fueltype=FUELTYPE.BURNABLE
pit.components.fueled.CanAcceptFuelItem=yes
pit.components.fueled.currentfuel=0
pit.components.burnable.IsBurning=function()return pit.components.fueled.currentfuel>0 end
local fuelAction
function h:action(v,act,it,check,settled)
    assert(v==pit and (act==ACTIONS.ADDFUEL or act==ACTIONS.ADDWETFUEL))
    assert(check()); fuelAction={item=it,valid=check,settled=settled};return true
end
local function wood(id,n)
    local it=ent(id,0)
    it.components.fuel={fuelvalue=n}
    it.components.inventoryitem={GetGrandOwner=function()return actor end}
    it.GetIsWet=no
    return it
end
local log=wood("log",90)
local sticks=wood("twigs",15)
items={log,sticks};illumination=no
world={pit};h.nearby={pit}
local function neverFuel(state)
    fuelAction=nil;TheWorld.state=state
    survival.Prepare(h,here)
    assert(not fuelAction,"premature ADDFUEL")
end
neverFuel({isday=true})
neverFuel({isdusk=true,timeinphase=0})
neverFuel({isdusk=true,timeinphase=.999})
TheWorld.state={isnight=true,timeinphase=.85}
assert(survival.Prepare(h,here) and fuelAction and fuelAction.item==sticks,"choose a twig for nine seconds of night")
pit.components.fueled.currentfuel=10
assert(not fuelAction.valid(),"teammate already supplied the rest of the night")
assert(fuelAction.settled())
pit.components.fueled.currentfuel=0
TheWorld.state={isday=true}
assert(not fuelAction.valid(),"the queued action expires at dawn")
TheWorld.state={isnight=true}
assert(survival.Prepare(h,here) and fuelAction.item==log,"use sufficient wood for a full dark night")
TheWorld.state.isfullmoon=true;illumination=yes
assert(not fuelAction.valid(),"a lit surface full moon needs no fuel")
TheWorld.state.isfullmoon=false;illumination=no
torch.components.fueled.currentfuel=61;items={log,sticks,torch}
assert(not fuelAction.valid(),"native portable light covers the rest of tonight")
print("PASS no fire fuel through dusk, near-dawn fuel sizing, queued action at dawn, teammate top-up, moon and portable light")
items={sticks};fuelAction=nil
pit.components.fueled.currentfuel=2
emitter.IsAsleep=yes
assert(not survival.Emergency(h,"dark") and not fuelAction,"burning fire without a real emitter receives no emergency fuel")
pit.components.fueled.currentfuel=0
assert(survival.Emergency(h,"dark") and fuelAction,"native fuel may relight an extinguished pit")
pit.components.fueled.currentfuel=5
assert(fuelAction.settled(),"actual fuel added")
emitter.IsAsleep=no
fuelAction=nil
illumination=function(x,z) return x>=7 and x<=12 and math.abs(z)<3 end
assert(survival.Emergency(h,"dark") and action.wickerStep=="REACH_LIGHT" and not fuelAction,
    "even a visible emitter that fails to illuminate the actor must yield to the measured alternative after refuelling")
local fridge=ent("icebox",10)
function fridge:GetPhysicsRadius() return .6 end
function actor:GetPhysicsRadius() return .5 end
TheWorld.state={isnight=true}
illumination=function(x) return x<2 or x>7 end
items={};inv.equipslots={}
assert(not dark.WorkAccess(actor,fridge),"a lit firepit and fridge with darkness between them cannot support a food trip")
torch.components.equippable={IsEquipped=no,IsRestricted=no}
items={torch}
local access,needed=dark.WorkAccess(actor,fridge)
assert(not access and needed==torch,"equip the pocket torch before leaving the firelight")
items={}
illumination=yes
assert(dark.WorkAccess(actor,fridge),"a lit corridor permits a trip even without a torch")
print("PASS native darkness/immunity, held and dropped lamp, immediate torch, alternate lit patch, failed routes, darkness wait")
