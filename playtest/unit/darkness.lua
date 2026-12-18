-- lua playtest/unit/darkness.lua (no dedicated process).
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
package.loaded.wicker_knowledge={Craft=function(_,name,now) assert(name=="torch" and now); return craft end,
    Plan=function(_,name,onHand) return name=="torch" and onHand and craft and {kind="craft"} or nil end}
local forage=require("wicker_field_safety")
require("wicker_foraging").TorchMaterial=no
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
TheWorld={state={isnight=true},components={},Pathfinder={IsClear=yes},HasTag=no,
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
-- The lit patch is behind an obstacle but there is time for two short legs.
TheWorld.Pathfinder.IsClear=function(_,x,_,z,u,_,v) return v>2.9 end
local fieldRoute=forage.FieldRoute
forage.FieldRoute=function(_,_,q) return {Vector3(3,0,3),q} end
assert(dark.WalkToLight(h) and action.point.z==3 and action.validfn())
grue.nextHitTime=1
assert(not dark.WalkToLight(h),"the detour exceeds the native darkness timer")
grue.nextHitTime=6
forage.FieldRoute=fieldRoute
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
EQUIPSLOTS={HANDS="hands",HEAD="head",BODY="body"}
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
-- Light gear comes off only after the shared judgement has said "not
-- needed" for wicker_light_control.IDLE seconds of regular decisions.
local function settledReason()
    local r
    for _=1,7 do r=survival.PreparationReason(h,nil); now=now+1 end
    return r
end
assert(settledReason()=="save torch fuel for nightfall")
do
    -- At night a campfire may take over from the torch only with 30 s of
    -- fuel left, and never right after the torch went on against darkness.
    local before=TheWorld.state
    TheWorld.state={isnight=true}
    actor._wickerDarkLampAt=nil
    local fire=ent("campfire",1,{structure=true,campfire=true})
    local glow={IsValid=yes,IsAsleep=no,Light={IsEnabled=yes,GetCalculatedRadius=function() return 6 end}}
    fire.components.burnable={IsBurning=yes,fxchildren={{components={firefx={light=glow}}}}}
    fire.components.fueled={currentfuel=100,rate=1,rate_modifiers={Get=function() return 1 end},consuming=true,
        IsEmpty=function(f) return f.currentfuel<=0 end,GetPercent=function(f) return f.currentfuel/180 end}
    local r=settledReason()
    assert(r=="save torch fuel for nightfall","a lasting fire covers her: "..tostring(r))
    fire.components.fueled.currentfuel=10
    assert(settledReason()~="save torch fuel for nightfall","a dying fire cannot replace the torch")
    fire.components.fueled.currentfuel=100
    actor._wickerDarkLampAt=now
    assert(settledReason()~="save torch fuel for nightfall","a lamp just equipped against darkness stays on")
    actor._wickerDarkLampAt=now-31
    assert(settledReason()=="save torch fuel for nightfall")
    actor._wickerDarkLampAt=nil
    -- A lamp put on for a dark walk to a far fridge stays on beside the
    -- fire until she reaches the fridge (Scaled Furnace loop).
    local fridge=ent("icebox",20)
    require("wicker_light_control").Request(actor,fridge)
    assert(settledReason()~="save torch fuel for nightfall","the dark walk keeps its lamp")
    fridge.pt=Vector3(3,0,0)
    assert(settledReason()=="save torch fuel for nightfall","arrived: the fire covers her again")
    assert(actor._wickerLampWalk==nil)
    require("wicker_light_control").Request(actor,fridge)
    fridge.pt=Vector3(20,0,0)
    now=now+61
    assert(settledReason()=="save torch fuel for nightfall","the hold ends after a minute")
    for k,v in ipairs(world) do if v==fridge then table.remove(world,k) break end end
    for k,v in ipairs(world) do if v==fire then table.remove(world,k) break end end
    -- A teammate's miner hat lights her spot like any other light. Someone
    -- only walking past does not take her lamp off; one who stays does, and
    -- she needs her own again once they leave.
    local visitor=ent("wilson",1,{player=true})
    visitor.components.locomotor={}
    local hat={IsValid=yes,IsAsleep=no,tags={},HasTag=function() return false end,
        entity={GetParent=function() return visitor end},components={},
        Light={IsEnabled=yes,GetCalculatedRadius=function() return 8 end}}
    visitor.entity={GetParent=function() end}
    hat.pt=visitor.pt
    hat.GetPosition=function() return visitor.pt end
    function visitor:HasTag(k) return self.tags[k] end
    assert(survival.PreparationReason(h,nil)~="save torch fuel for nightfall","the fire is gone: dark again")
    now=now+1
    world[#world+1]=hat
    assert(dark.ExternalEmitterAt(actor,actor:GetPosition()),"a teammate's hat is a light source")
    for _=1,2 do
        assert(survival.PreparationReason(h,nil)~="save torch fuel for nightfall","a teammate walking past")
        now=now+1
    end
    world[#world]=nil
    assert(survival.PreparationReason(h,nil)~="save torch fuel for nightfall")
    now=now+1
    world[#world+1]=hat
    assert(settledReason()=="save torch fuel for nightfall","a teammate's light that stays lets her save fuel")
    world[#world]=nil
    assert(require("wicker_light_control").NeedOwn(actor),"the teammate left: she needs her own light again")
    local dropped=ent("lantern",1)
    dropped.components.inventoryitem={owner=nil,GetGrandOwner=function() end}
    dropped.entity={GetParent=function() end}
    dropped.IsAsleep=no
    dropped.Light={IsEnabled=yes,GetCalculatedRadius=function() return 8 end}
    assert(dark.ExternalEmitterAt(actor,actor:GetPosition()),"a lantern standing on the ground is a fixed light")
    for k,v in ipairs(world) do if v==dropped or v==visitor then table.remove(world,k) end end
    for k,v in ipairs(world) do if v==dropped or v==visitor then table.remove(world,k) end end
    TheWorld.state=before
end
settledReason()
assert(survival.Prepare(h,nil) and action.action==ACTIONS.UNEQUIP and action.validfn())
illumination=function(x,z) return x*x+z*z<25 end
assert(not action.validfn(),"the held torch cannot justify extinguishing itself")
illumination=yes
inv.CanAcceptCount=function() return 0 end
assert(not action.validfn(),"a full pack must not drop the torch")
inv.CanAcceptCount=function() return 1 end
TheWorld.HasTag=yes
local function settledValid()
    local ok
    for _=1,7 do ok=action.validfn(); now=now+1 end
    return ok
end
assert(settledValid(),"an independently illuminated cave area permits stowing")
illumination=no;assert(not action.validfn(),"a dark cave still requires the lamp");illumination=yes
TheWorld.HasTag=no
TheWorld.state.timeinphase=.98
assert(not action.validfn(),"keep the torch during the transition into darkness")
TheWorld.state={isnight=true}
assert(not action.validfn(),"stowing expires if the action crosses into night")
inv.equipslots.hands=nil; items={torch}; world={}
illumination=yes;items={}
assert(not survival.HoldNightLight(actor),"fading dusk with an empty hand is not shelter from the coming darkness")
items={torch}
illumination=function(x,z) return x*x+z*z<1 end
assert(not survival.PreparationReason(h,here),"a small independently lit spot needs no fire")
illumination=no
assert(survival.PreparationReason(h,here)=="insufficient light for the return trip",
    "forty seconds of portable light do not cover a sixty-second night at an unlit hearth")
local pit=ent("firepit",1)
pit.components.fueled={currentfuel=180,rate=1,rate_modifiers={Get=function() return 1 end},IsEmpty=no}
local emitter={IsValid=yes,IsAsleep=no,Light={IsEnabled=yes,GetCalculatedRadius=function() return 6 end}}
pit.components.burnable={IsBurning=yes,fxchildren={{components={firefx={light=emitter}}}}}
h.nearby={pit}
assert(not survival.PreparationReason(h,here),"a fueled base fire covers the rest of the night")
do
    -- Summer trial 2026-12-17: a creature near a fuelled fire at night can
    -- make the spot "unsafe" for refuge, so the hold lapsed and return_home
    -- walked into the dark. Actual attacks are survival work; the hold stays.
    local savedItems,savedState,savedLight=items,TheWorld.state,illumination
    items={}; TheWorld.state={isnight=true,moonphase="new"}; illumination=yes
    world[#world+1]=pit; pit.tags.campfire=true; pit.components.fueled.consuming=true
    local Lit=require("wicker_dark")
    local ambient=Lit.AmbientLit; Lit.AmbientLit=no
    local pig=ent("frog",2,{hostile=true}); pig.components.combat={}
    assert(survival.HoldNightLight(actor),"a lasting fire holds her at night even with a hostile creature nearby")
    TheWorld.state={isdusk=true}
    illumination=function(x) return x<4 end
    assert(survival.KeepDuskLight(actor,Vector3(45,0,0)),"dusk at a lasting fire: do not walk to an unlit home")
    assert(not survival.KeepDuskLight(actor,Vector3(2,0,0)),"home lies inside the same light: walking there is fine")
    TheWorld.state={isday=true}
    assert(not survival.KeepDuskLight(actor,Vector3(45,0,0)),"daytime walks home are not restricted")
    TheWorld.state={isnight=true,moonphase="new"}; illumination=yes
    for k,v in ipairs(world) do if v==pig then table.remove(world,k) end end
    for k,v in ipairs(world) do if v==pit then table.remove(world,k) end end
    assert(not survival.HoldNightLight(actor) or Lit.AtRainRefuge(actor),"no fire: no hold")
    pit.tags.campfire=nil; pit.components.fueled.consuming=nil; Lit.AmbientLit=ambient
    items,TheWorld.state,illumination=savedItems,savedState,savedLight
end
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
settledReason()
assert(survival.Prepare(h,nil) and action.validfn())
inv.equipslots.hands=nil
assert(not action.validfn(),"first stow expired")
assert(survival.Prepare(h,nil) and action.validfn())
TheWorld.HasTag=yes
illumination=function(x,z) return x*x+z*z<25 end
assert(not action.validfn(),"do not remove the only source of cave light")
TheWorld.HasTag=no
illumination=yes
TheWorld.state={isnight=true,timeinphase=.5,moonphase="new"}
TheWorld.net={components={clock={GetTimeUntilPhase=function() return 50 end}}}
assert(settledValid(),"independent lighting can save portable fuel on an ordinary night")
TheWorld.net=nil
inv.equipslots={}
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
sticks.components.edible={GetHunger=function() return 5 end}
actor.components.eater={PrefersToEat=no}
actor.components.hunger={GetPercent=function() return .2 end}
items={sticks}
assert(survival.UseFuel(h,pit,false,true,function() return 15 end,true),
    "a hungry Wickerbottom can use cattle roughage as fuel")
actor.components.eater.PrefersToEat=yes
assert(not survival.UseFuel(h,pit,false,true,function() return 15 end,true),
    "reserve genuine food for a hungry resident")
actor.components.eater.PrefersToEat=no
do
    local nitre=wood("nitre",60)
    nitre.components.fuel.fueltype="chemical"
    items={nitre}
    local fire=pit.components.fueled
    fire.secondaryfueltype="chemical"
    assert(survival.UseFuel(h,pit,false,true,function() return 55 end,true),
        "endothermic pits accept their native chemical fuel")
    fire.secondaryfueltype=nil
    assert(not survival.UseFuel(h,pit,false,true,function() return 55 end,true),
        "an ordinary wood fire cannot use nitre")
    items={sticks}
end
do
    local recipe,has,each,fetch,counts=GetValidRecipe,inv.Has,h.eachStock,h.fetch,h.counts
    function GetValidRecipe() return {ingredients={{type="twigs",amount=2}}} end
    function RoundBiasedUp(n) return math.ceil(n) end
    actor.components.builder={ingredientmod=1}
    inv.Has=function(_,id,n) return id=="twigs" and n<=1,1 end
    h.counts=function() return {twigs=148} end
    h.eachStock=function(_,visit) visit(sticks,false) end
    h.fetch=function(_,id,total,valid,eligible)
        return id=="twigs" and total==10 and valid() and eligible(sticks)
    end
    assert(survival.UseFuel(h,pit,true,true,function() return 60 end),
        "fetch enough fuel for repeated top-ups plus two torch twigs even when only one is carried")
    GetValidRecipe,inv.Has,h.eachStock,h.fetch,h.counts=recipe,has,each,fetch,counts
end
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
local light=require("wicker_equipped_light")
local active=light.Active
local worn=ent("torch",0)
worn.components.fueled=torch.components.fueled
worn.components.equippable={IsEquipped=yes,IsRestricted=no}
inv.equipslots={hands=worn}
light.Active=function(_,item) return item==worn end
TheWorld.Pathfinder.IsClear=no
access,needed=dark.WorkAccess(actor,fridge)
assert(not access and not needed,"a blocked route must not swap two adequate torches")
TheWorld.Pathfinder.IsClear=yes
light.Active=active
inv.equipslots={}
items={}
illumination=yes
assert(dark.WorkAccess(actor,fridge),"a lit corridor permits a trip even without a torch")
print("PASS native darkness/immunity, held and dropped lamp, immediate torch, alternate lit patch, failed routes, darkness wait")

-- A celestial storm locks the surface moon to full even outside its storm nodes.
TheWorld.HasTag=no;TheWorld.state={isnight=true,moonphase="full",timeinphase=.5}
TheWorld.net={components={clock={GetTimeUntilPhase=function()return 30 end}}}
inv.equipslots={};illumination=yes
assert(not dark.RequiresLight(actor) and select(2,survival.NightWindow(actor))==0)
TheWorld.state.moonphase="new"
assert(not dark.RequiresLight(actor) and select(2,survival.NightWindow(actor))==0,"independent area light on an ordinary night")
illumination=no
assert(dark.RequiresLight(actor) and select(2,survival.NightWindow(actor))==30)
TheWorld.state.moonphase="full";TheWorld.HasTag=yes
assert(dark.RequiresLight(actor),"surface moonlight cannot illuminate a dark cave")
print("PASS local light, fading emitters, bright storm nights and dark caves")

-- Book-grown produce can be visible beyond a firepit's illuminated area.
-- Keep the batch when blocked and recheck the same target as the sky fades.
do
    world={}
    local plant=ent("carrot",10,{_inventoryitem=true})
    plant.GUID=210
    plant.GetPhysicsRadius=fridge.GetPhysicsRadius
    plant.components.inventoryitem={}
    local owner={}
    local harvest=require("wicker_book_harvest")
    TheWorld.components.wicker_survivor=owner
    TheWorld.HasTag=no
    TheWorld.state={isnight=true,moonphase="new",timeinphase=.5}
    package.loaded.wicker_giant_harvest={LeaveMixed=no}
    harvest.Start(owner,{products={carrot=2},targets={{x=10,z=0,prefab="farm_plant_carrot",product="carrot"}}},here,20)
    local scene={home=here,counts={}}
    local worker={actor=actor,canReceive=yes,available=yes,reserved=h.reserved,
        target=function(_,_,n)return n end,counts=function()return {} end}
    illumination=function(x)return x<2 or x>7 end
    assert(not harvest.Observe(worker,scene) and owner.bookHarvest,"do not cross darkness or drop the batch")
    illumination=yes
    TheWorld.state.timeinphase=.01
    assert(not harvest.Observe(worker,scene) and owner.bookHarvest,"fading dusk is not permanent light")
    assert(not dark.WorkAccess(actor,fridge),"ambient light during the fade cannot cover a storage trip")
    items={torch}
    local lit,lamp=dark.WorkAccess(actor,fridge)
    assert(not lit and lamp==torch,"a carried lamp is a prerequisite before leaving the hearth")
    items={}
    TheWorld.state={isdusk=true,moonphase="new"}
    TheWorld.net.components.clock.GetTimeUntilPhase=function()return 3 end
    assert(not dark.WorkAccess(actor,fridge),"a late dusk trip needs a safe return")
    TheWorld.net.components.clock.GetTimeUntilPhase=function()return 30 end
    assert(dark.WorkAccess(actor,fridge),"there is time for the round trip")
    print("PASS storage and harvest share a fading-light window and lamp prerequisite")
    TheWorld.state={isday=true}
    local plan=assert(harvest.Observe(worker,scene))
    assert(plan.entity==plant)
    local allowed
    function worker:pickup(v,check)assert(v==plant);allowed=check;return true end
    local has=inv.Has
    inv.Has=function()return false,0 end
    assert(harvest.Work(worker,scene,plan) and allowed())
    TheWorld.state={isnight=true,moonphase="new",timeinphase=.5}
    illumination=function(x)return x<2 or x>7 end
    assert(not allowed() and owner.bookHarvest,"a lost corridor must cancel the pending pickup")
    inv.Has=has
    print("PASS book harvest waits for a lit route, resumes and cancels a stale pickup")
end
