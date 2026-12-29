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
do -- a torch made with a tool in hand went to the pack: light it, not make another
    local spare={prefab="torch",GUID=7,components={fueled={GetPercent=function()return 1 end,IsEmpty=no,rate=1,currentfuel=75,maxfuel=75},
        equippable={equipslot="hands",IsEquipped=no}},IsValid=yes,HasTag=no}
    local put,kept,taken=h.inventoryAction,craft
    items[#items+1]=spare;craft=true
    h.inventoryAction=function(_,item) taken=item return true end
    assert(survival.Emergency(h,"dark") and taken==spare,"the torch in the pack is lit first")
    taken,actor._wickerDarkLampAt=nil,nil
    local policy=require("wicker_survival_policy")
    local prepare=policy.Prepare
    policy.Prepare=function() return false,"no lit return route",1,"dark_light" end
    assert(survival.Prepare(h,nil,true) and taken==spare,"a refused walk cannot leave her in the dark")
    policy.Prepare=prepare
    h.inventoryAction=put;craft=kept;items[#items]=nil;actor._wickerDarkLampAt=nil
end
-- The closer fire pit is extinguished. A light field without a selectable
-- emitter remains available behind it.
ent("firepit",2,{structure=true})
illumination=function(x,z)return x>=7 and x<=12 and math.abs(z)<3 end
craft=true
assert(survival.Emergency(h,"dark") and action and action.wickerStep=="REACH_LIGHT","walk to light before crafting")
do -- twigs and grass in the pack: no long dark walk to a pit that may go out
    local recipe=GetValidRecipe
    GetValidRecipe=function(n) return n=="torch" and {name=n,ingredients={}} or nil end
    actor.components.builder={HasIngredients=yes}
    local walked=action;action=nil
    assert(survival.Emergency(h,"dark") and not action,"the torch comes first")
    GetValidRecipe=recipe;actor.components.builder=nil;action=walked
end
craft=false
assert(action.validfn()); local dest=action.point
now=2; assert(not action.validfn(),"select another usable light before a blocked walk outlasts the Grue countdown")
assert(dark.WalkToLight(h))
illumination=no; assert(not action.validfn(),"destination faded before arrival")
illumination=function(x,z)return x>=7 and x<=12 and math.abs(z)<3 end
TheWorld.Pathfinder.IsClear=no; assert(not dark.WalkToLight(h))
TheWorld.Pathfinder.IsClear=yes
do
    local safe=forage.SafePoint
    forage.SafePoint=no
    assert(dark.WalkToLight(h) and action.validfn(),"run past frogs rather than wait for Charlie")
    local hazard=require("wicker_route_hazards")
    local old=hazard.At
    hazard.At=function() return "brightshade" end
    assert(not dark.WalkToLight(h),"a destination rejected by navigation cannot save her from darkness")
    hazard.At=old
    grue.nextHitTime=1
    assert(not dark.WalkToLight(h),"but only when the light is within reach in time")
    grue.nextHitTime=6
    forage.SafePoint=safe
end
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
do
    local saved=world
    world={}
    local flies=ent("fireflies",4,{firefly=true})
    flies.Light={IsEnabled=yes}
    flies.components.playerprox={near=3}
    illumination=function(x,z) return math.abs(x-4)<1 and math.abs(z)<1 end
    assert(not dark.WalkToLight(h),"a field sample on fireflies fades on approach")
    local furnace=ent("dragonflyfurnace",4,{structure=true,HASHEATER=true})
    furnace.Light={IsEnabled=yes,GetCalculatedRadius=function() return 6 end}
    furnace.IsAsleep=no
    furnace.GetPhysicsRadius=function() return 1 end
    assert(dark.WalkToLight(h) and action.wickerLightKey,"a real overlapping refuge still works")
    world={furnace}
    furnace.pt=Vector3(11,0,0)
    illumination=function(x,z) return x>=2 and math.abs(z)<2 end
    assert(dark.WalkToLight(h,20) and action.point.x>8,"walk inside the fixed light instead of chasing the shrinking edge")
    assert(dark.WalkToLight(h,4) and action.point.x<=4,"the native deadline overrides the preferred refuge")
    TheWorld.Pathfinder.IsClear=function(_,x,y,z,u) return u<6 end
    assert(dark.WalkToLight(h,20) and action.point.x<6,"blocked inner refuge retains a short escape")
    TheWorld.Pathfinder.IsClear=yes
    world={}
    illumination=function(x,z) return math.abs(z)<1 and (x==4 or x==-8) end
    local raid=require("wicker_raid")
    local check=raid.AllowsApproach
    h.context={raid={}}
    raid.AllowsApproach=function(_,_,q) return q.x<0 end
    assert(dark.WalkToLight(h) and action.point.x<0,"skip the nearer light if the raid will reject its route")
    h.context=nil
    raid.AllowsApproach=check
    world=saved
    illumination=no
end
local torch=ent("torch",3,{_inventoryitem=true})
torch.components.inventoryitem={canbepickedup=true}
torch.components.fueled={currentfuel=40,rate=1,rate_modifiers={Get=function()return 1 end},IsEmpty=no}
torch.components.equippable={IsEquipped=no,IsRestricted=no}
function h:pickup(v,valid) assert(v==torch and valid()); self.picked=v; return true end
assert(survival.Emergency(h,"dark") and h.picked==torch)
torch.components.inventoryitem.owner=actor;items={torch}
function h:inventoryAction(v,act)assert(act==ACTIONS.EQUIP and v==torch);self.equipped=v;return true end
-- A light a second away is walked to; a torch in the pack answers a farther one.
illumination=function(x,z)return x>=4 and x<=12 and math.abs(z)<3 end
action=nil
assert(survival.Emergency(h,"dark") and action and action.wickerStep=="REACH_LIGHT" and not h.equipped)
illumination=function(x,z)return x>=7 and x<=12 and math.abs(z)<3 end
assert(survival.Emergency(h,"dark") and h.equipped==torch)
h.equipped=nil
illumination=no
assert(survival.Emergency(h,"dark") and h.equipped==torch)
items={};world={};craft=true
-- A just-woken worn miner light is real native light, but the LightWatcher
-- receives it on its next simulation update. Don't spend materials in between.
actor._wickerSettlingLamp={IsValid=yes,IsAsleep=no,entity={GetParent=function()return actor end},
    Light={IsEnabled=yes,GetRadius=function()return 2.5 end}}
actor._wickerLampSettleUntil=now+.6
local waiting,_,retry,kind=survival.Emergency(h,"dark")
assert(not waiting and retry==.6 and kind=="lamp_waking")
items={torch}; h.equipped=nil
assert(not survival.RaidLight(h) and not h.equipped,"pursuit must not swap a settling lamp for a spare")
assert(not survival.ReturnGear(h) and not h.equipped,"the return walk must not cycle through spare torches either")
items={}
now=now+1
assert(survival.Emergency(h,"dark"),"craft in place with carried supplies")
-- Three paces outside the light with hounds on her, she tried eleven times to
-- make a torch where she stood and died (E05). The light comes first.
do
    local K=require("wicker_knowledge")
    local saved,made=K.Craft,0
    K.Craft=function() made=made+1;return true end
    local lit=illumination
    actor._wickerSettlingLamp=nil;h.torchTried=nil
    illumination=function(x,z) return x>=3 and x<=5 and math.abs(z)<3 end
    action=nil
    assert(survival.RaidLight(h) and action and action.wickerStep=="REACH_LIGHT" and made==0,"a step back into the light")
    illumination=no;action=nil
    assert(survival.RaidLight(h) and made==1 and h.torchTried,"no light near: make one")
    h.retry={}
    illumination=function(x,z) return x>=10 and x<=15 and math.abs(z)<4 end
    action=nil
    assert(survival.RaidLight(h) and action and made==1,"broken off once: run for the farther light")
    now=now+6;action=nil
    assert(survival.RaidLight(h) and made==2,"later, in peace, she may try again")
    K.Craft,illumination,h.torchTried=saved,lit,nil
end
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
do
    local before,net=TheWorld.state,TheWorld.net
    TheWorld.state={isnight=true,timeinphase=.01,moonphase="new",season="spring"}
    TheWorld.net={components={clock={GetTimeUntilPhase=function() return 59 end}}}
    assert(survival.NeedsNightSupplies(h,here),"nightfall afterglow must not cancel fire refuelling")
    TheWorld.state.timeinphase=.5
    assert(not survival.NeedsNightSupplies(h,here),"stable independent light still counts")
    local urgent,supply,goal,needsCover,back=survival.NightBudget(h,here)
    local worn=dark.WornLightSeconds
    local remaining=67
    dark.WornLightSeconds=function() return remaining end
    assert(back==18 and dark.TransferLight(actor,back))
    remaining=back
    assert(dark.TransferLight(actor,back))
    remaining=13
    assert(not dark.TransferLight(actor,back))
    dark.WornLightSeconds=worn
    assert(not urgent and needsCover and supply<goal,"reaching cover must not release a departure needing the missing fuel")
    do
        local f=torch.components.fueled
        local old,charge,clock=GetTaskRemaining,f.currentfuel,TheWorld.net.components.clock
        local timeToDawn=44.916
        clock.GetTimeUntilPhase=function() return timeToDawn end
        f.currentfuel,f.consuming,f.period,f.task=48.983,true,1,{left=.1}
        GetTaskRemaining=function(task) return task.left end
        items={torch}
        local urgent,before,goal,stay=survival.NightBudget(h,here)
        assert(stay and not urgent and before<goal,"do not leave cover on credit before a fuel tick")
        f.currentfuel,f.task.left,timeToDawn=47.983,1,44.816
        local _,after,afterGoal,held=survival.NightBudget(h,here)
        assert(held and math.abs((before-goal)-(after-afterGoal))<.001,"the fuel tick cannot change the departure decision")
        f.currentfuel,f.task.left,timeToDawn=48.983,.1,44.916
        f.consuming=false
        assert(not select(4,survival.NightBudget(h,here)),"a packed spare owes no burn")
        f.consuming,f.currentfuel=true,50
        assert(not select(4,survival.NightBudget(h,here)),"enough for dawn and the original margin")
        f.firstperioddt=1
        assert(select(4,survival.NightBudget(h,here)),"first equip burn is still pending")
        f.firstperioddt,f.task,f.period,f.consuming,f.currentfuel=nil,nil,nil,nil,charge
        GetTaskRemaining,items=old,{}
        clock.GetTimeUntilPhase=function() return 59 end
    end
    local due=survival.NightReturnDue
    local base=Vector3(16,0,0)
    assert(not due(actor,base,nil,227),"an early dusk shortage does not require a walk to the centre")
    assert(due(actor,base,nil,2),"the same hoe trip must end before dark")
    assert(not due(actor,base,{distance=15},74),"do not return to the furnace after each harvest")
    assert(due(actor,base,{distance=15},20.5),"allow time to reach the actual lamp")
    assert(not due(actor,base,{distance=3},20.5),"a closer lamp needs less time")
    assert(due(actor,Vector3(60,0,0),nil,74),"outside the home stores, preserve the early return")
    local lamp={source={},point=base,distance=16}
    local field=Vector3(32,0,0)
    assert(not due(actor,field,lamp,183),"the same lamp serves the outer end of the row")
    assert(due(actor,field,nil,183) and due(actor,field,lamp,20),"no verified refuge or no daylight")
    assert(due(actor,Vector3(60,0,0),lamp,183),"a lamp in the wilderness is not a home field")
    assert(due(actor,base,nil,nil),"night needs immediate shelter")
    TheWorld.state,TheWorld.net=before,net
end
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
    local state,net,lit=TheWorld.state,TheWorld.net,illumination
    local dusk=5
    TheWorld.state={isdusk=true,season="spring",moonphase="new"}
    TheWorld.net={components={clock={GetTimeUntilPhase=function(_,phase) return phase=="night" and dusk or dusk+60 end}}}
    illumination=yes
    local urgent,supply,goal,stay=survival.NightBudget(h,here)
    assert(not urgent and supply>=goal and stay,"pit time covers the shortfall only if she stays")
    dusk=74
    assert(not select(4,survival.NightBudget(h,here)),"the field is still open early in dusk")
    dusk=5
    local fuel=torch.components.fueled.currentfuel
    torch.components.fueled.currentfuel=70
    assert(not select(4,survival.NightBudget(h,here)),"portable light alone lasts to dawn")
    torch.components.fueled.currentfuel=fuel
    emitter.Light.GetCalculatedRadius=function() return .5 end
    assert(not select(4,survival.NightBudget(h,here)),"a distant pit cannot hold her in place")
    emitter.Light.GetCalculatedRadius=function() return 6 end
    TheWorld.state,TheWorld.net,illumination=state,net,lit
end
do
    -- Summer trial 2026-12-17: a creature near a fuelled fire at night can
    -- make the spot "unsafe" for refuge, so the hold lapsed and return_home
    -- walked into the dark. Actual attacks are survival work; the hold stays.
    local savedItems,savedState,savedLight=items,TheWorld.state,illumination
    items={}; TheWorld.state={isnight=true,moonphase="new"}; illumination=yes
    world[#world+1]=pit; pit.tags.campfire=true; pit.components.fueled.consuming=true
    local Lit=require("wicker_dark")
    local net=TheWorld.net
    TheWorld.net={components={clock={GetTimeUntilPhase=function() return 59 end}}}
    TheWorld.state.timeinphase=.01
    assert(Lit.NightCover(actor),"a lit pit already covering her remains shelter while daylight fades")
    TheWorld.net=net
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
-- A weapon picked up for its place in the kit lands in her empty hand. Out of
-- danger one that drains sanity goes to the pack, a plain one may stay.
do
    local sword=ent("nightsword",0)
    sword.components.inventoryitem={cangoincontainer=true}
    sword.components.weapon={}
    local drain=-.1
    sword.components.equippable={equipslot="hands",GetDapperness=function() return drain end}
    inv.equipslots={hands=sword}
    local Sanity=require("wicker_sanity")
    local original=Sanity.CanStowDraining
    local quiet=true
    Sanity.CanStowDraining=function(_,v) return quiet and v.components.equippable:GetDapperness()<0 end
    assert(survival.Prepare(h,nil) and action.wickerStep=="STOW_UNUSED_GEAR" and action.validfn(),"put the idle night sword away")
    quiet=false
    assert(not action.validfn(),"a raid or an attacker keeps it in her hand")
    quiet,drain=true,0
    assert(not action.validfn(),"a plain weapon is not worth the swap")
    drain=-.1;sword.components.equippable.dapperness=0
    assert(not action.validfn(),"a wet hoe drains, and is still wanted")
    -- Held for two rainy days it cost 48 sanity a day.
    sword.components.weapon,sword.components.tool,sword.components.farmtiller=nil,nil,{}
    sword.GetIsWet=function() return true end
    local mind=h.actor.components.sanity
    h.actor.components.sanity={GetPercent=function() return .5 end}
    sword._wickerEquippedAt=GetTime()
    assert(survival.PreparationReason(h,nil)~="put away gear that drains sanity","just taken up for the beds")
    sword._wickerEquippedAt=GetTime()-61
    local held=inv.CanAcceptCount
    inv.CanAcceptCount=function() return 1 end
    assert(survival.PreparationReason(h,nil)=="put away gear that drains sanity","a wet hoe nobody uses")
    local saved,originalAction=items,h.inventoryAction
    local spear=cover("spear","hands")
    spear.components.weapon={}
    local spare=spear.components.equippable
    spare.IsRestricted=no
    spare.GetDapperness=function() return 0 end
    sword.components.weapon,sword.components.farmtiller={},nil
    sword.components.equippable.dapperness=-1
    inv.CanAcceptCount=function()return 0 end
    items={spear}
    local still
    h.inventoryAction=function(_,v,act,valid,label)
        assert(v==spear and act==ACTIONS.EQUIP and label=="STOW_DRAINING_GEAR" and valid())
        still=valid
        return true
    end
    assert(survival.Prepare(h,nil) and still(),"full pack swaps weapons after combat")
    quiet=false
    assert(not still(),"a new attacker cancels the swap")
    quiet=true
    spare.GetDapperness=function()return -1 end
    assert(not still(),"another draining weapon cannot help")
    items,h.inventoryAction=saved,originalAction
    inv.CanAcceptCount=held
    h.actor.components.sanity=mind
    Sanity.CanStowDraining=original
    inv.equipslots={}
end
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
illumination=yes
TheWorld.components.wicker_shard_travel={trip={kind="bulbs",phase="collect",lighting=true}}
assert(not settledValid() and not survival.IdleLamp(h),"the cave return budget owns the lamp even in a lit entrance")
TheWorld.components.wicker_shard_travel=nil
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
        -- Twenty for the night (E05: the pit died with 196 left in the chest) and two for a torch.
        return id=="twigs" and total==22 and valid() and eligible(sticks)
    end
    assert(survival.UseFuel(h,pit,true,true,function() return 60 end),
        "fetch enough fuel for repeated top-ups plus two torch twigs even when only one is carried")
    GetValidRecipe,inv.Has,h.eachStock,h.fetch,h.counts=recipe,has,each,fetch,counts
end
items={log,sticks};illumination=no
world={pit};h.nearby={pit}
require("wicker_raid_response").Arsenal=function() end -- armed all year; not what is tested here
local function neverFuel(state)
    fuelAction=nil;TheWorld.state=state
    survival.Prepare(h,here)
    assert(not fuelAction,"premature ADDFUEL")
end
neverFuel({isday=true})
neverFuel({isdusk=true,timeinphase=0})
craft=true
assert(not survival.DuskTorch(h,here),"existing pit and real fuel beat a pre-emptive torch")
craft=false
neverFuel({isdusk=true,timeinphase=.999})
TheWorld.state={isnight=true,timeinphase=.85}
survival.DAWN_SPARE=0
do
    local refuge=dark.RefugeAt
    dark.RefugeAt=function(_,point,seconds)
        assert(point:DistSq(pit:GetPosition())==0 and seconds>=8)
        return emitter
    end
    assert(not survival.NightFireLow(h,here),"a cold pit under lasting light must not call her away from work")
    dark.RefugeAt=refuge
end
assert(survival.Prepare(h,here) and fuelAction and fuelAction.item==sticks,"choose a twig for nine seconds of night")
do
    local machine=require("wicker_flingomatic")
    local covers,range,queued=machine.Covers,TUNING.FIRE_DETECTOR_RANGE,fuelAction
    local active=false
    machine.Covers=function() return active end
    TUNING.FIRE_DETECTOR_RANGE=15
    assert(survival.UseFuel(h,pit,false,false,yes) and fuelAction.valid())
    active=true
    assert(not fuelAction.valid(),"switching on during the approach invalidates the fuel action")
    assert(not survival.UseFuel(h,pit,false,false,yes,true),"no approach to a pit we cannot relight")
    assert(not survival.UseFuel(h,pit,false,false,yes),"do not refuel an existing fire under a live detector")
    active=false
    assert(survival.UseFuel(h,pit,false,false,yes,true),"reconsider the pit as soon as it is available")
    machine.Covers,TUNING.FIRE_DETECTOR_RANGE,fuelAction=covers,range,queued
end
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
craft=true
do
    local hazards=require("wicker_route_hazards")
    local old=hazards.At
    local function blocked(x,z)
        if x==pit:GetPosition().x and z==pit:GetPosition().z then return "contact hazard" end
        return old(x,z)
    end
    hazards.At=blocked
    assert(survival.Emergency(h,"dark") and not fuelAction,
        "an unreachable pit cannot consume the darkness response when a torch is possible")
    hazards.At=old
    assert(survival.Emergency(h,"dark") and fuelAction,"native fuel may relight an extinguished pit")
    hazards.At=blocked
    assert(not fuelAction.valid(),"a new hazard invalidates a queued approach to the fire")
    hazards.At=old
    assert(fuelAction.valid(),"the hazard does not permanently exclude the hearth")
    -- A shadow hand put out the hearth under her feet. The distant
    -- patch of light disappeared during a four-second run (winter).
    craft=false
    illumination=function(x,z) return x>=7 and x<=12 and math.abs(z)<3 end
    action,fuelAction=nil,nil
    hazards.At=blocked
    assert(survival.Emergency(h,"dark") and action.wickerStep=="REACH_LIGHT" and not fuelAction)
    hazards.At=old
    items={};action=nil
    assert(survival.Emergency(h,"dark") and action.wickerStep=="REACH_LIGHT" and not fuelAction)
    items={sticks};action=nil
    assert(survival.Emergency(h,"dark") and fuelAction and not action,"relight the near pit before chasing unproven distant light")
    illumination=no
end
craft=false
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
do
    TUNING.SANITY_BECOME_ENLIGHTENED_THRESH=.85
    local sanity=.85
    actor.components.sanity={GetPercent=function() return sanity end,GetPercentWithPenalty=function() return sanity end}
    local crown=ent("alterguardianhat",0)
    crown.components.inventoryitem={GetGrandOwner=function() return actor end}
    crown.components.equippable=torch.components.equippable
    items={crown}
    assert(survival.LightSupply(actor)==0 and not select(2,dark.WorkAccess(actor,fridge)))
    sanity=.86
    assert(not survival.LightSupply(actor) and select(2,dark.WorkAccess(actor,fridge))==crown)
    actor.components.sanity=nil
    items={torch}
end
local access,needed=dark.WorkAccess(actor,fridge)
assert(not access and needed==torch,"equip the pocket torch before leaving the firelight")
do
    local nav=require("wicker_land_navigation")
    local hazards=require("wicker_route_hazards")
    local check,blocked,hole,hazard=dark.WorkAccess,TheWorld.Map.IsGroundTargetBlocked,nav.NearHole,hazards.At
    TheWorld.Map.IsGroundTargetBlocked,nav.NearHole,hazards.At=no,no,no
    local send
    local house={actor=actor,submit=function(act) send=act end}
    local homeward=require("wicker_native_actions").homeward
    dark.WorkAccess=function(_,_,point) return math.abs(point.z)>1 end
    assert(homeward(house,fridge:GetPosition()) and send and math.abs(send.point.z)>1,
        "try the side of the hearth when a direct approach is obstructed")
    send=nil
    dark.WorkAccess=no
    local sent,_,_,reason=homeward(house,fridge:GetPosition())
    assert(not sent and not send and reason=="dark_light","no safe side means no blind walk")
    -- A torch good for one way home is enough to go home on.
    do
        local worn,fixed=dark.WornLightSeconds,dark.FixedLightAt
        local left=0
        dark.WornLightSeconds=function() return left end
        dark.FixedLightAt=function() end
        local was=TheWorld.state.isnight
        TheWorld.state.isnight=true
        assert(not dark.OneWay(actor,fridge:GetPosition()),"a dead torch takes her nowhere")
        local saved=items
        local function lamp(seconds,worn)
            local v=ent("torch",0)
            v.components.inventoryitem={owner=actor}
            v.components.equippable={equipslot=EQUIPSLOTS.HANDS,IsEquipped=worn and yes or no,IsRestricted=no}
            v.components.fueled={currentfuel=seconds,rate=1,IsEmpty=no}
            return v
        end
        local burning,second,third=lamp(4,true),lamp(10.48),lamp(13.48)
        items={burning,second,third}
        local base=Vector3(102,0,0)
        assert(not dark.OneWay(actor,base),"the first light must already shine")
        left=4
        assert(dark.OneWay(actor,base),"chain usable pocket lights on the way home")
        local oneWay=dark.OneWay
        dark.WorkAccess=function() return false,second end
        dark.OneWay=function(_,point) if math.abs(point.z)>1 then return point end end
        assert(homeward(house,base) and send and send.wickerStep=="WALK_HOME_ON_TORCH" and math.abs(send.point.z)>1,
            "follow a lit side approach before swapping pocket torches")
        dark.OneWay,dark.WorkAccess,send=oneWay,no,nil
        local direct,itinerary=TheWorld.Pathfinder.IsClear,nav.Itinerary
        TheWorld.Pathfinder.IsClear=function(_,_,_,_,x) return x~=base.x end
        nav.Itinerary=function() return {Vector3(0,0,50),base} end
        assert(not dark.OneWay(actor,base),"the full detour has to fit the light budget")
        TheWorld.Pathfinder.IsClear,nav.Itinerary=direct,itinerary
        third.components.inventoryitem.islockedinslot=true
        assert(not dark.OneWay(actor,base),"locked light cannot cover the return")
        third.components.inventoryitem.islockedinslot=false
        third.components.equippable.IsRestricted=yes
        assert(not dark.OneWay(actor,base),"unwearable light is no reserve")
        third.components.equippable.IsRestricted=no
        third.components.fueled.currentfuel=12
        assert(not dark.OneWay(actor,base),"budget the changes and never count the active torch twice")
        items=saved
        left=400
        assert(dark.OneWay(actor,fridge:GetPosition()),"a torch that outlasts the walk does")
        dark.FixedLightAt=function() return fridge end
        assert(not dark.OneWay(actor,fridge:GetPosition()),"a lit refuge is not left on it")
        items={}
        left=16.98
        assert(not dark.OneWay(actor,Vector3(124,0,0),true),"a short first leg is not a lit return")
        left=45
        assert(dark.OneWay(actor,Vector3(137,0,0),true),"enough for the whole walk")
        items=saved
        TheWorld.state.isnight=was
        dark.WornLightSeconds,dark.FixedLightAt=worn,fixed
    end
    dark.WorkAccess,TheWorld.Map.IsGroundTargetBlocked,nav.NearHole,hazards.At=check,blocked,hole,hazard
end
do
    local control=require("wicker_light_control")
    local library=require("wicker_native_actions")
    local held=ent("lantern",0)
    held.components.fueled=torch.components.fueled
    held.components.equippable=torch.components.equippable
    items={held}
    local chosen
    local function equip(_,v,act,valid)
        assert(act==ACTIONS.EQUIP and valid())
        chosen=v
        return true
    end
    local house={actor=actor,available=yes,inventoryAction=equip}
    for _,id in ipairs({"PICK","FERTILIZE","PLANTSOIL","INTERACT_WITH"}) do
        chosen=nil
        ACTIONS[id]={id=id}
        assert(library.action(house,fridge,ACTIONS[id],nil,yes) and chosen==held,id.." should equip first")
    end
    local drop={id="DROP"}
    local previous,picker=ACTIONS.DROP,actor.components.playeractionpicker
    ACTIONS.DROP=drop
    local sent
    local native={AddSuccessAction=no,AddFailAction=no}
    actor.components.playeractionpicker={GetPointActions=function() return {native} end}
    house.findAction=function() return native end
    house.submit=function(act) sent=act end
    chosen=nil
    assert(library.point(house,fridge:GetPosition(),nil,drop,yes) and chosen==held and not sent,
        "ground storage requires light on the whole route")
    items={}
    assert(not library.point(house,fridge:GetPosition(),nil,drop,yes) and not sent,"defer without a lamp")
    illumination=yes
    assert(library.point(house,fridge:GetPosition(),nil,drop,yes) and sent and sent.validfn())
    illumination=no
    assert(not sent.validfn(),"a fading route cancels a pending drop")
    actor.components.playeractionpicker,ACTIONS.DROP=picker,previous
    items={held}
    inv.equipslots={hands=held}
    illumination=yes
    assert(control.Walking(actor) and dark.NeedsEquippedLight(actor,held,nil),"keep light until arrival")
    actor._wickerLampWalk=nil
    items={torch}
    inv.equipslots={}
    illumination=function(x) return x<2 or x>7 end
end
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
-- The field remains lit only until the hoe takes the hand slot.
do
    local lamp=ent("lantern",0)
    lamp.components.equippable={equipslot=EQUIPSLOTS.HANDS,IsEquipped=yes,IsRestricted=no}
    lamp.components.fueled=torch.components.fueled
    inv.equipslots={hands=lamp}
    light.Active=function(_,item) return item==lamp end
    items={}
    illumination=yes
    assert(dark.WorkAccess(actor,nil,fridge:GetPosition()))
    local ok,choice=dark.WorkAccess(actor,nil,fridge:GetPosition(),EQUIPSLOTS.HANDS)
    assert(not ok and not choice,"a hand lantern cannot light its own replacement")
    local hat=ent("minerhat",0)
    hat.components.equippable={equipslot=EQUIPSLOTS.HEAD,IsEquipped=no,IsRestricted=no}
    hat.components.fueled=lamp.components.fueled
    items={hat}
    assert(select(2,dark.WorkAccess(actor,nil,fridge:GetPosition(),EQUIPSLOTS.HANDS))==hat)
    inv.equipslots.head=hat
    light.Active=function(_,item) return item==hat or item==lamp end
    assert(dark.WorkAccess(actor,nil,fridge:GetPosition(),EQUIPSLOTS.HANDS))
    inv.equipslots.head=nil
    items={}
    local fixed=dark.FixedLightAt
    dark.FixedLightAt=yes
    assert(dark.WorkAccess(actor,nil,fridge:GetPosition(),EQUIPSLOTS.HANDS))
    dark.FixedLightAt=function(_,pt) return pt.x<2 or pt.x>7 end
    assert(not dark.WorkAccess(actor,nil,fridge:GetPosition(),EQUIPSLOTS.HANDS))
    dark.FixedLightAt=fixed
end
light.Active=active
inv.equipslots={}
items={}
illumination=yes
assert(dark.WorkAccess(actor,fridge),"a lit corridor permits a trip even without a torch")
do
    local fixed=dark.FixedLightAt
    dark.FixedLightAt=function(_,p) return p.x<4 end
    assert(not dark.WorkAccess(actor,nil,fridge:GetPosition(),nil,true),
        "the outer glow of a shrinking fire is not cover for a routine walk")
    local combat=actor.components.combat
    local nav=require("wicker_land_navigation")
    local oldLeg,prior=nav.Leg,world
    nav.Leg,world=yes,{}
    local enemy=ent("hound",10,{hostile=true})
    enemy.components.combat={}
    actor.components.combat={IsAlly=no,CalcAttackRangeSq=function() return 4 end}
    local hat=ent("minerhat",0)
    hat.components.equippable={equipslot=EQUIPSLOTS.HEAD,IsEquipped=yes,IsRestricted=no}
    hat.components.fueled=torch.components.fueled
    light.Active=function(_,v) return v==hat end
    inv.equipslots.head=hat
    assert(dark.StrikeAccess(actor,enemy),"the actual opponent cannot block its own approach under a headlamp")
    inv.equipslots.head=nil
    hat.components.equippable.equipslot=EQUIPSLOTS.HANDS
    inv.equipslots.hands=hat
    assert(not dark.StrikeAccess(actor,enemy,true),"a lamp that must leave the hand is no light")
    assert(dark.StrikeAccess(actor,enemy,true,true),"a bird is struck with the lamp still in hand")
    inv.equipslots.hands=nil
    hat.components.equippable.equipslot=EQUIPSLOTS.HEAD
    inv.equipslots.head=hat
    FRAMES=1/30
    local movement=require("wicker_combat_movement")
    local swing={stage="attack",target=enemy}
    local chase={stage="space",point=Vector3(8,0,0),target=enemy}
    assert(movement.LitApproach(actor,swing) and movement.LitApproach(actor,chase),"headlamp covers both attack and spacing")
    local second=ent("spider",6,{hostile=true})
    second.components.combat={}
    assert(not dark.StrikeAccess(actor,enemy),"a second enemy blocks a lit approach")
    inv.equipslots.head=nil
    local partial=dark.FixedLightAt
    dark.FixedLightAt=yes
    assert(not dark.StrikeAccess(actor,enemy),"fixed light must not hide a second enemy")
    light.Active,world,dark.FixedLightAt=active,{enemy},partial
    assert(not dark.StrikeAccess(actor,enemy),"do not approach beyond the lit striking position")
    assert(not movement.LitApproach(actor,swing) and not movement.LitApproach(actor,chase))
    assert(not movement.LitApproach(actor,{stage="approach",point=chase.point},enemy))
    assert(movement.LitApproach(actor,{stage="dodge",point=chase.point},enemy))
    assert(movement.LitApproach(actor,{stage="space",point=Vector3(-6,0,0)},enemy),"do not trap a defensive withdrawal")
    TheWorld.state.isnight=false
    assert(movement.LitApproach(actor,swing),"daylight does not need portable light")
    TheWorld.state.isnight=true
    enemy.pt=Vector3(5,0,0)
    assert(dark.StrikeAccess(actor,enemy),"the target can be outside if the striking position stays lit")
    dark.FixedLightAt=no
    enemy.pt=Vector3(2,0,0)
    assert(dark.StrikeAccess(actor,enemy),"defend in place at native reach")
    assert(movement.LitApproach(actor,swing))
    illumination=no
    assert(movement.LitApproach(actor,swing),"an engaged defender can hit without stepping farther into dark")
    assert(not dark.StrikeAccess(actor,enemy),"a fresh interception still requires light")
    do
        local parts,mark=enemy.components,actor.components.grue
        enemy.components=setmetatable({combat={target=actor}},{__index=parts});actor.components.grue={level=0}
        assert(dark.StrikeAccess(actor,enemy),"what bites her in the dark is struck back")
        enemy.components,actor.components.grue=parts,mark
    end
    illumination=yes
    enemy.pt=Vector3(10,0,0)
    assert(not movement.LitApproach(actor,swing),"recheck an attack when the target moves")
    local grue,tagged=actor.components.grue,enemy.HasTag
    actor.components.grue={}
    assert(not movement.LitApproach(actor,swing),"no dip into the dark for a hound")
    enemy.HasTag=function(_,t) return t=="epic" end
    assert(movement.LitApproach(actor,swing),"one blow at a giant at the edge of the light")
    enemy.pt=Vector3(30,0,0)
    assert(not movement.LitApproach(actor,swing),"too far out to be back in time")
    enemy.pt=Vector3(10,0,0)
    actor.components.grue={level=1}
    assert(not movement.LitApproach(actor,swing),"not while she already stands in the dark")
    actor.components.grue,enemy.HasTag=grue,tagged
    actor.components.combat=combat
    nav.Leg,world=oldLeg,prior
    dark.FixedLightAt=yes
    assert(dark.WorkAccess(actor,nil,fridge:GetPosition(),nil,true),"overlapping lights cover the trip")
    dark.FixedLightAt=fixed
end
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
    local allowed,spare=dark.WorkAccess(actor,fridge,nil,nil,true,worker,true)
    assert(not allowed and not spare,"a short torch cannot authorize leaving required shelter for chores")
    do
        local trip=package.loaded.wicker_bulb_expedition
        local run={origin={source="local"}}
        local charge=ent("lantern",0)
        charge.components.equippable={equipslot=EQUIPSLOTS.HANDS,IsEquipped=no,IsRestricted=no}
        charge.components.fueled={currentfuel=39.5,rate=1,IsEmpty=no}
        owner.actor,owner.machine=actor,{current=run}
        items={charge,torch}
        package.loaded.wicker_bulb_expedition={ProtectCharge=function(h,seconds)
            assert(h==worker and seconds>0)
            return true
        end}
        local ready,choice=dark.WorkAccess(actor,fridge,nil,nil,nil,worker)
        assert(not ready and not choice,"routine work cannot spend the resupply reserve or substitute a torch")
        run.origin.source="survival"
        assert(select(2,dark.WorkAccess(actor,fridge,nil,nil,nil,worker))==charge,"an urgent meal still has light")
        run.origin.source="local"
        owner.playerOrder={}
        assert(select(2,dark.WorkAccess(actor,fridge,nil,nil,nil,worker))==charge,"keep orders executable")
        owner.playerOrder=nil
        local fixed=dark.FixedLightAt
        TheWorld.state.timeinphase=.5
        dark.FixedLightAt=no
        assert(not dark.WorkAccess(actor,fridge,nil,nil,nil,worker),
            "a bright sample after dusk cannot promise coverage for a return with no spare charge")
        dark.FixedLightAt=yes
        assert(dark.WorkAccess(actor,fridge,nil,nil,nil,worker),"a fully lit trip does not spend portable light")
        run.origin.source="survival";worker.cookJob={intent="sanity"}
        dark.FixedLightAt=function(_,p) return p:Dist(actor:GetPosition())<2 end
        assert(select(2,dark.WorkAccess(actor,fridge,nil,nil,nil,worker))==charge,
            "a bright instant between hearths cannot guarantee the ingredient trip")
        local container=fridge.components.container
        items={charge}
        run.id,fridge.components.container,worker.pantryReturn="self_meal",{},18
        assert(select(2,dark.WorkAccess(actor,fridge,nil,nil,nil,worker))==charge)
        worker.pantryReturn=40
        assert(not select(2,dark.WorkAccess(actor,fridge,nil,nil,nil,worker)),"protect the return reserve before opening a distant chest")
        run.id,fridge.components.container,worker.pantryReturn=nil,container,nil
        items={charge,torch}
        worker.cookJob=nil;run.origin.source="local"
        TheWorld.state.timeinphase=.01
        dark.FixedLightAt=fixed
        owner.actor,owner.machine=nil,nil
        package.loaded.wicker_bulb_expedition=trip
    end
    items={}
    TheWorld.state={isdusk=true,moonphase="new"}
    TheWorld.net.components.clock.GetTimeUntilPhase=function()return 3 end
    assert(not dark.WorkAccess(actor,fridge),"a late dusk trip needs a safe return")
    local hat=ent("minerhat",0)
    hat.components.fueled={currentfuel=90,rate=1,IsEmpty=no}
    local replacement={prefab="winterhat",components={}}
    inv.equipslots={head=hat}
    assert(dark.NeedsEquippedLight(actor,hat,replacement),"keep the lamp through imminent nightfall")
    TheWorld.state={isnight=true,timeinphase=.01,moonphase="new"}
    assert(dark.NeedsEquippedLight(actor,hat,replacement),"early night glow cannot justify a hat swap")
    TheWorld.state={isdusk=true,moonphase="new"}
    inv.equipslots={}
    TheWorld.net.components.clock.GetTimeUntilPhase=function()return 30 end
    assert(not dark.NeedsEquippedLight(actor,hat,replacement),"allow insulation in stable daylight")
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
-- A fight that runs into the night: a cold pit within reach and twigs in the
-- pack, and she died in the dark beside it.
do
    world={}
    TheWorld.net.components.clock.GetTimeUntilPhase=function() return 30 end
    TheWorld.state={isdusk=true,moonphase="new"}
    illumination=no
    inv.equipslots={}
    local fixed,moon,bright=dark.FixedLightAt,dark.Moonlit,dark.BrightNightForecast
    dark.FixedLightAt=function() end;dark.Moonlit=no;dark.BrightNightForecast=no
    local twigs={prefab="twigs",IsValid=yes,HasTag=no,GetIsWet=no,components={fuel={fuelvalue=30,fueltype="BURNABLE"},stackable={StackSize=function() return 24 end}}}
    items={twigs}
    local find=inv.FindItem
    function inv:FindItem(f) for _,v in ipairs(items) do if f(v) then return v end end end
    local pit=ent("firepit",13,{structure=true})
    local level=0
    pit.components={burnable={IsBurning=no},fueled={GetPercent=function() return level end,CanAcceptFuelItem=function(_,i) return i==twigs end,maxfuel=360,currentfuel=0}}
    local fed
    local house={actor=actor,reserved=function() return 0 end,eachStock=function(_,f) f(twigs,true) end,available=yes,
        action=function(_,v,act) fed=v;assert(act==ACTIONS.ADDFUEL);return true end}
    actor._wickerDarkFuel=nil
    assert(survival.FightPit(house) and fed==pit,"before nightfall a pit thirteen paces off is fed")
    fed=nil;pit.pt=Vector3(31,0,0);assert(not survival.FightPit(house) and not fed,"too far to run in a fight")
    pit.pt=Vector3(13,0,0)
    TheWorld.net.components.clock.GetTimeUntilPhase=function() return 90 end
    assert(not survival.FightPit(house),"dusk has time to finish the fight first")
    TheWorld.state={isnight=true,moonphase="new"}
    actor._wickerDarkFuel=nil
    level=.5;assert(not survival.FightPit(house),"a fed pit needs nothing")
    level=0;dark.FixedLightAt=function() return pit end;assert(not survival.FightPit(house),"standing in light she keeps fighting")
    dark.FixedLightAt=function() end
    do
        local hound={IsValid=yes,HasTag=no}
        local near,unsafe,isnear=true,dark.Unsafe,actor.IsNear
        actor.IsNear=function() return near end;dark.Unsafe=no
        assert(not survival.FightPit(house,hound),"a hound at her heels comes first while she can see")
        near=false;assert(survival.FightPit(house,hound),"far off there is time")
        local boss={IsValid=yes,HasTag=function(_,tag) return tag=="epic" end}
        local state,untilNight=TheWorld.state,TheWorld.net.components.clock.GetTimeUntilPhase
        TheWorld.state={isdusk=true,moonphase="new"}
        TheWorld.net.components.clock.GetTimeUntilPhase=function() return 30 end
        local recipe,oldBuilder,oldCraft=GetValidRecipe,actor.components.builder,craft
        GetValidRecipe=function(n) return n=="torch" and {name=n,ingredients={}} or nil end
        actor.components.builder={HasIngredients=yes}
        craft,fed=true,nil
        assert(survival.FightPit(house,boss) and not fed,"keep the mobile light for a dusk pursuit")
        boss.sg={HasStateTag=yes}; near=true
        assert(not survival.FightPit(house,boss) and not fed,"an incoming blow leaves no time to craft")
        GetValidRecipe,actor.components.builder,craft=recipe,oldBuilder,oldCraft
        local flinger=require("wicker_flingomatic")
        local pause=flinger.PauseForPit
        flinger.PauseForPit=function(_,v,inspect,lighting) return v==pit and not inspect and lighting end
        near=false
        assert(survival.FightPit(house,boss) and not fed,"pause a covering machine before committing fuel")
        flinger.PauseForPit=pause
        local guard,covers=flinger.Guarding,flinger.Covers
        flinger.Guarding,flinger.Covers=yes,yes
        assert(not survival.FightPit(house,boss) and not fed,"no pit light under active hound protection")
        flinger.Guarding,flinger.Covers=guard,covers
        TheWorld.state,TheWorld.net.components.clock.GetTimeUntilPhase=state,untilNight
        near=true;actor._wickerDarkFuel=nil;dark.Unsafe=yes;assert(survival.FightPit(house,hound),"in the dark light comes first")
        dark.Unsafe,actor.IsNear=unsafe,isnear;actor._wickerDarkFuel=nil
    end
    items={};assert(not survival.FightPit(house),"no fuel, no trip")
    TheWorld.state={isday=true};items={twigs};assert(not survival.FightPit(house))
    dark.FixedLightAt,dark.Moonlit,dark.BrightNightForecast,inv.FindItem=fixed,moon,bright,find
    print("PASS a fight that runs into the night lights the pit within reach")
end
do
    -- At the raid post the campfire lights her: the torch is saved for the walk.
    local raid,fixed=package.loaded.wicker_raid,dark.FixedLightAt
    local lit,seen,done=true,true,nil
    package.loaded.wicker_raid={LitSite=function() return lit end}
    dark.FixedLightAt=function() return seen and {} or nil end
    EQUIPSLOTS=EQUIPSLOTS or {HANDS="hands"}
    ACTIONS.UNEQUIP=ACTIONS.UNEQUIP or {}
    local held={prefab="torch"}
    local h={actor={GetPosition=function() return here end,components={inventory={GetEquippedItem=function() return held end}}},
        inventoryAction=function(_,item,act,valid,label) done=valid() and act==ACTIONS.UNEQUIP and item==held and label;return true end}
    assert(survival.SavePostTorch(h,{}) and done=="SAVE_POST_TORCH","put out in the campfire's light")
    seen=false
    assert(not survival.SavePostTorch(h,{}),"kept where the fire does not reach")
    seen,lit=true,false
    assert(not survival.SavePostTorch(h,{}),"kept when the fire is out")
    lit,held=true,{prefab="nightsword"}
    assert(not survival.SavePostTorch(h,{}))
    package.loaded.wicker_raid,dark.FixedLightAt=raid,fixed
end
