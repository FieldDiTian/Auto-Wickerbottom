-- Run in a fresh interpreter so the load assertions include top-level imports.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
dofile("autonomous_wickerbottom/modinfo.lua")
local option
for _,row in ipairs(configuration_options) do
    if row.name=="autonomous_missions" then assert(not option);option=row end
end
assert(option and option.default==false)
local A=require("wicker_autonomy")
local K=require("robot/knowledge")
local function closed()
    assert(not A.Target("log") and not A.TripWanted("cave") and not A.Observe({},{}))
    assert(not A.CaveOrder(nil) and not A.CaveOrder({kind="bulbs",cancel=true}))
    assert(A.CaveOrder({kind="bulbs"}))
    A.Facts(nil,nil,false)
    A.Update()
    assert(not K.Guide("side_daily_w_log"))
    for _,name in ipairs({"wicker_mission","wicker_mission_facts","wicker_mission_steps","robot/mission",
        "robot/mission_steps","robot/mission_criteria","robot/steps","robot/guide_index",
        "wicker_boss_candidates","wicker_boss_commitment"}) do
        assert(not package.loaded[name],name)
    end
end
closed()
A.Configure(option.default,version)
closed()
-- Real brain, stock and arbitration on an empty combat scene. Trigger a
-- non-combat fire check too, then check the first actual duel lookup.
local f=assert(loadfile("playtest/unit/brain_meal_recovery.lua"))("fixture")
f.tick()
assert(f.brain.machine.current.id=="self_meal" and package.loaded["robot/ledger"])
assert(not require("wicker_combat_response").Fire(f.brain.house))
closed()
local common={targets=true,gear=true,movement=true,response=true,assist=true}
for name in pairs(package.loaded) do
    local kind=name:match("^wicker_combat_(.*)")
    assert(not kind or common[kind],name)
end
local meats={"monstermeat","smallmeat","meat","drumstick","froglegs","cookedmonstermeat"}
local ranks={}
for _,name in ipairs(meats) do ranks[name]=K.InputRank("side_play_bird_egg",name) end
closed()
A.Configure(true,version)
assert(A.CaveOrder(nil) and K.Guide("side_daily_w_log"))
assert(require("wicker_mission").VERSION==version)
for name,rank in pairs(ranks) do assert(rank==K.InputRank("side_play_bird_egg",name),name) end
assert(not package.loaded.wicker_combat_profiles)
local duel=require("wicker_combat_duel")
assert(duel.Profile({prefab="deerclops"}).boss and package.loaded.wicker_combat_profiles)
assert(not package.loaded.wicker_combat_twins and not package.loaded.wicker_combat_varg
    and not package.loaded.wicker_combat_shadow and not package.loaded.wicker_combat_queen)
print("companion ok")
