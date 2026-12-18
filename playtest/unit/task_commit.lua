-- A worker that acted without a native step must not leave the task
-- switch pending: the next Consider asserted (summer trial 2026-12-17).
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local Machine=require("wicker_task_state")
local clock=0
local events={}
local m=Machine.new(function() return clock end,function(e,r) events[#events+1]=e..":"..(r and r.id or "-") end)
local now={homeX=0,homeZ=0}
local function job(id,tier) return {id=id,tier=tier,reason=id,priority=1} end
m:Consider(job("store",2),now)
m:BeginStep("STORE",nil,2)
m:Confirm(true,"stored",now)
m:Consider(job("prepare_survival",3),now) -- switch pending until a step starts
m:Commit()                                 -- internal transition: take over
local ok,err=pcall(function() m:Consider(job("self_meal",4),now) end)
assert(ok,"a committed switch leaves Consider clean: "..tostring(err))
assert(m.current.id=="self_meal")
local saw=false
for _,e in ipairs(events) do if e=="interrupted:store" then saw=true end end
assert(saw,"the incumbent is reported as interrupted")
print("PASS an internal worker transition commits the pending task switch")
