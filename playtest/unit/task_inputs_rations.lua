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
