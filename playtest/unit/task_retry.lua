-- Run with Lua 5.1 from the project root. Use the live scheduler and state
-- machine, with native actions resolved separately from candidate selection.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local function noop() end
local function yes() return true end
local function no() return false end
local function zero() return 0 end
local t,danger,bag,hunger=0,"dark",{},1
function GetTime() return t end
ACTIONS={PICK={id="PICK"},RUMMAGE={id="RUMMAGE"}}
local pos={x=0,z=0}
local actor={GetPosition=function() return pos end,Transform={GetWorldPosition=function() return 0,0,0 end},ListenForEvent=noop,
    HasTag=no,GetBufferedAction=noop,ClearBufferedAction=noop, sg={HasStateTag=no},
    components={inventory={equipslots={}},health={IsDead=no},hunger={GetPercent=function() return hunger end},
        sanity={},temperature={GetCurrent=zero},moisture={GetMoisture=zero},
        playercontroller={IsEnabled=yes,IsBusy=no},locomotor={Stop=noop,Clear=noop}}}
local world={wicker_survivor={actor=actor},wicker_experience={Predict=function(_,key,metric,default) return default end}}
TheWorld={state={phase="night"},components=world}
local sources={}
TheSim={FindEntities=function() return sources end}
local Machine=require("wicker_task_state")
local log={}
local function record(event,task,reason) log[#log+1]={event=event,id=task.id,reason=reason} end
local function count(id,event)
    local n=0
    for _,v in ipairs(log) do if v.id==id and v.event==event then n=n+1 end end
    return n
end
local m=Machine.new(function() return t end,record)
local brain
local function native(id)
    local token=m:BeginStep(id,nil,0)
    brain.flight={token=token,observe=yes,action={action={id=id},GetActionPoint=noop,IsValid=yes}}
    return true
end
for _,name in ipairs({"approach","farm","housework","trade","beefalo_feed"}) do package.loaded["wicker_"..name]={} end
package.loaded.wicker_trade.Remember=noop
local history=require("wicker_history")
history.Pack=function() return bag end
history.Key=function(option) return option.id end
package.loaded.wicker_meals={Estimate=function(_,id,default) return default end,
    EatDuringPursuit=noop,
    EatCarriedInDanger=function() return bag.meatballs and native("EAT") end}
package.loaded.wicker_dragonpie={Observe=noop}
package.loaded.wicker_resources={Remember=noop}
local attempts,books=0,0
local approval
local stalled=true
local rescueAction="WALKTO"
package.loaded.wicker_survival={
    Danger=function() return danger end,NightWindow=zero,LightSupply=zero,
    Emergency=function(h)
        attempts=attempts+1
        if approval then h.awaitCraft=approval end
        if bag.torch or #sources>0 or danger=="pursuit" then return native(rescueAction) end
        if not stalled then return false,"searching for light",1,"dark_light" end
        return false
    end,
}
package.loaded.wicker_books={Emergency=function() books=books+1; return false end}
package.loaded.wicker_rations={EatCarried=package.loaded.wicker_meals.EatCarriedInDanger}
local failedRoute
package.loaded.wicker_retreat={Result=function(_,action,ok) if action.wickerRetreat and not ok then failedRoute=action.wickerRetreat end end}
local Brain=require("wicker_brain")
brain=setmetatable({actor=actor,house={},fixture=pos,machine=m,approaches={Arrived=noop}},Brain)
local function tick(seconds) t=t+seconds; brain:Tick() end

tick(0)
for frame=1,240 do tick(1/30) end
assert(attempts==4 and books==4 and count("survive_dark","selected")==1 and count("survive_dark","unavailable")==1)
assert(m.paused.survive_dark and not m:Available("survive_dark",m.blocked.survive_dark.signature))
-- A teammate puts food in the pack. Try light once on the changed inputs,
-- then use the other feasible survival action in that same scheduler tick.
hunger=.05; bag.meatballs=1
tick(.01)
assert(brain.flight and m.current.id=="emergency_ration" and m.pending.name=="EAT")
local eatingToken=m.pending.token
tick(1.01)
assert(m.pending.token==eatingToken and attempts==5)
-- A newly lit source should interrupt the food action straight away.
local fire={GUID=31,prefab="firepit",components={burnable={IsBurning=yes}},GetPosition=function() return pos end,
    HasTag=function(_,tag) return tag=="campfire" end}
sources={fire}
tick(.01)
assert(m.current.id=="survive_dark" and m.pending.name=="WALKTO" and m.pending.token~=eatingToken)
assert(count("survive_dark","resumed")==1)
-- Later the light is gone. A named game event polls at its requested cadence,
-- books remain available, and quiet polls do not create duplicate task rows.
m:Result(m.pending.token,true,"arrived")
sources={}; hunger=1; bag={}; stalled=false
tick(.1)
local checks=attempts
approval={item="torch",waiters={}}
for i=1,5 do tick(1.01) end
assert(attempts==checks+5 and count("survive_dark","waiting")==1)
assert(approval.waiters.survive_dark and m.blocked.survive_dark.signal=="dark_light")
approval=nil
local charged=attempts
sources={fire}
rescueAction="ADDFUEL"
tick(.01)
assert(attempts==charged+1 and m.current.id=="survive_dark" and m.pending.name=="ADDFUEL")
-- The kindling grace suppresses new alarms for a buffered ADDFUEL.
-- It does not mean an existing rescue has reached light.
local kindle=m.pending.token
rescueAction="WALKTO"
actor.components.grue={level=0}
actor.IsInLight=no
danger=nil
tick(.3)
assert(m.current.id=="survive_dark" and m.pending.token==kindle and attempts==charged+1)
-- A falling forecast is not a heat gain. A new attacker still takes over.
danger="cold"
package.loaded.wicker_survival.COLD_DONE=20
package.loaded.wicker_survival.FieldWarmth=noop
bag.torch=1
tick(.01)
local warming=m.pending.token
brain.flight.action.wickerStep="SEEK_FIELD_HEAT"
danger=nil
actor.components.temperature.GetCurrent=function() return 12 end
tick(.1)
assert(m.current.id=="survive_cold" and m.pending.token==warming)
-- A retired action must not borrow the previous interruption's reason.
local receipt=Machine.new(function() return t end,noop)
local rescue={id="survive_dark",tier=5,reason="dark"}
receipt:Begin(rescue,{})
receipt:BeginStep("ADDFUEL","firepit",2)
receipt:Finish("interrupted","pursuit",{})
assert(receipt.interruptedBy=="pursuit")
receipt:Begin(rescue,{})
receipt:BeginStep("ADDFUEL","firepit",2)
assert(receipt.interruptedBy==nil)
receipt:Finish("retired","danger cleared",{})
assert(receipt.interruptedBy=="danger cleared")
-- An attacking spider interrupts the current retreat animation: only that
-- route failed. The regular four-second action cooldown must not freeze her.
danger="pursuit"
tick(.01)
local leg={}; local first=m.pending.token
brain.flight.action.wickerRetreat=leg
m:Result(first,false,"native action failed")
tick(.01)
assert(failedRoute==leg and m.current.id=="survive_pursuit" and m.pending.token~=first)
assert(not m.blocked.survive_pursuit)
-- Household blockers can wait longer and still wake for a replacement tool
-- or the next world session. Native progress resets the failure streak.
local household=Machine.new(function() return t end,record)
local fetch={id="resources",reason="collect logs",tier=1,subject="chop/37",
    binding={guid=37,prefab="evergreen",group="chop"}}
for _,seconds in ipairs({5,10,20,40,40}) do
    household:Begin(fetch,{})
    household:Park("no axe",5,nil,"tree37/empty",{})
    assert(household.blocked.resources.untilTime==t+seconds)
    t=t+seconds
end
assert(household:Available("resources","tree37/axe"))
local loaded=household:Save()
Machine.RestoreSubjects(loaded,{[37]={entity={GUID=37,prefab="evergreen",IsValid=yes,persists=true,entity={GetParent=noop}}}})
local restored=Machine.new(function() return t end,record,loaded,true)
assert(restored:Available("resources","tree37/empty") and restored:WaitingFor().resources=="no axe")
household:Begin(fetch,{})
household:BeginStep("EQUIP","axe",0)
household:Confirm(true,"axe equipped",{})
household:Park("tool unavailable",5,nil,"tree37/empty",{})
assert(household.blocked.resources.delay==5)
-- The new depot was already visible when a RUMMAGE on the old chest failed.
-- Only an unchanged destination should inherit an approach failure/backoff.
local delivery=Machine.new(function() return t end,record)
local function chest()
    return {prefab="treasurechest",IsValid=yes,components={container={IsOpenedByOthers=no}}}
end
local old,new=chest(),chest()
local snapshot={homeX=0,homeZ=0}
local function store(v) return {id="store",tier=1,reason="pack contains surplus",target={entity=v}} end
local moving=setmetatable({actor=actor,house={},machine=delivery,observation={},approaches={}},Brain)
local function pending(target)
    delivery:Begin(store(target),snapshot)
    local token=delivery:BeginStep("STORE_log","treasurechest",12)
    moving.flight={token=token,originalTarget=target,observe=no,
        action={action=ACTIONS.RUMMAGE,GetActionPoint=noop,IsValid=no}}
end
pending(old)
moving:UpdateStep({store=store(new)},snapshot)
assert(not moving.flight and not delivery.pending and delivery:Available("store","new chest"))
pending(new)
moving:UpdateStep({store=store(old)},{homeX=80,homeZ=10})
assert(not delivery.pending and not delivery.blocked.store and log[#log].reason=="home anchor changed")
print("PASS unavailable task backoff, signal wake, safe fallback, fresh light and immediate alternate escape")
