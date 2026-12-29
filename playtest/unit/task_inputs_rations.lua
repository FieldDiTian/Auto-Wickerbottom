-- A parked task waiting for rations gets a signature whatever its target is.
-- A cave trip started by a mission travel step (E11) waits for rations with
-- a trip target that has no ration kind: table.concat raised on the nil and
-- stopped the server in three wild trials of 2026-12-19.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
TheWorld={components={wicker_survivor={}},state={phase="day"}}
package.loaded.wicker_emergency_observation={}
package.loaded.wicker_survival={}
package.loaded.wicker_meals={}
package.loaded["robot/tasks"]={Inputs=function() end}
local signature=require("robot/task_inputs")
local s={potAccess="open",stockVersion=3,storageVersion=7}
assert(signature({id="rations",target={kind="pack",prefab="berries",quantity=4}},s,"rations",{})=="pack/berries/4/open/3/7",
    "a ration plan keeps its signature")
local trip=signature({id="bulb_expedition",target={stage="rations"}},s,"rations",{})
assert(trip=="rations//0/open/3/7","a trip target without a ration kind still has a signature")
assert(signature({id="bulb_expedition",target={}},s,"rations",{})=="trip//0/open/3/7")
assert(signature({id="bulb_expedition"},s,"rations",{})=="trip//0/open/3/7","and so does an option with no target")
print("PASS a task waiting for rations has a signature for any target")

-- The same two failed legs in winter D254 must release the worker and
-- remain deferred when a third task consumes fruit.
do
    local time=0
    package.loaded["robot/tasks"]=nil
    local machine=require("wicker_task_state").new(function() return time end,function() end)
    EQUIPSLOTS={HANDS="hands",HEAD="head",BODY="body"}
    local gear={}
    local actor={components={inventory={equipslots=gear}},GetPosition=function() return {x=-282,z=110} end}
    local house={actor=actor}
    package.loaded.wicker_equipped_light={Active=function(_,v) return v.lit end,Glow=function() end}
    TheWorld.state.phase="night"
    local function key(o) return signature(o,s,"work_light",house) end
    local food={id="dragonpie",target={entity={GUID=103666}}}
    local sword={id="recover_stolen",target={entity={GUID=125931}}}
    for _,o in ipairs({food,sword}) do
        machine:Defer(o.id,key(o),30,"night",60,nil,"work_light")
        assert(not machine:AwaitingSignal(o.id))
    end
    time=23
    s.stockVersion,s.storageVersion,s.packSlots=6,9,2
    gear.hands={GUID=321,lit=false}
    for _,o in ipairs({food,sword}) do assert(not machine:Available(o.id,key(o))) end
    assert(machine:Available("self_meal") and machine:Available("survive_dark"))
    gear.hands.lit=true
    assert(machine:Available(food.id,key(food)))
    gear.hands=nil
    sword.target.entity.GUID=125932
    assert(machine:Available(sword.id,key(sword)))
    food.priority=4
    assert(machine:Available(food.id,key(food)))
    food.priority=nil
    TheWorld.state.phase="day"
    assert(machine:Available(food.id,key(food)))
    TheWorld.state.phase="night"
    time=30
    assert(machine:Available(food.id,key(food)))
end
