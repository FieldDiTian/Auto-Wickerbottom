-- E05: a welcome meal does not put off a real sanity deficit. In the fresh
-- trials of 2026-12-18 an underfed resident was always "a little hungry",
-- so sanity recovery was never offered: nine green caps carried past nine
-- camp fires down to sanity 0. Urgent hunger and Guide orders keep the old rule.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
package.loaded.cooking={}
GetTime=function() return 1 end
TUNING={TOTAL_DAY_TIME=480,SEG_TIME=30}
TheWorld={state={cycles=2,time=0,isday=true},components={wicker_survivor={}}}
local Decision=require("wicker_decision")
local Tasks=require("robot/tasks")
local home={x=0,z=0}
local cap={kind="roast_cap",reason="roast a green cap for sanity",distance=0,eta=3}
local function offered(s)
    for _,o in ipairs(Decision.Rank(s)) do if o.id=="recover_sanity" then return o end end
end
local function scene(extra)
    local s={home=home,speed=6,homeDistance=0,foodSeconds=900,sanityRecovery=cap}
    for k,v in pairs(extra or {}) do s[k]=v end
    return s
end
assert(offered(scene()),"offered with no other need")
assert(offered(scene({need="sanity"})),"offered when sanity is the need")
local o=offered(scene({need="hunger"}))
assert(o and o.target==cap,"offered beside a welcome meal")
assert(not offered(scene({need="hunger",foodUrgent=true})),"urgent hunger comes first")
assert(not offered(scene({need="hunger",playerOrder={id=1,kind="chop"}})),"a Guide order keeps the old rule")
assert(not offered(scene({need="health"})),"healing food comes first")
assert(offered(scene({need="health",healParked=true})),"no healing food to be had: tend the mind meanwhile")
assert(not offered(scene({need="hunger",sanityPassive=true})),"a hat already doing the work is enough")
-- The same rule sets its place among the survival tasks.
assert(Decision.Precedence(scene({need="hunger"}),{id="recover_sanity"})==Decision.Precedence(scene({need="sanity"}),{id="recover_sanity"}))
assert(Decision.Precedence(scene({need="hunger",foodUrgent=true}),{id="recover_sanity"})==0)
assert(Decision.Precedence(scene({need="hunger",sanityRecovery=false}),{id="recover_sanity"})==0)
print("PASS a welcome meal does not put off sanity recovery; urgent hunger and orders do")
