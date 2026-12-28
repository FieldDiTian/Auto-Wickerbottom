package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local P=require("wicker_performance")
local clock,heap,windows=0,100,{}
local p=P.new(function() return clock end,function(row) windows[#windows+1]=row end)
local read=collectgarbage
collectgarbage=function(mode) assert(mode=="count");return heap end
local brain={machine={mode="idle"}}
function brain:Tick() clock=clock+2;heap=heap+10 end
p:Tick(brain)
function brain:Tick() clock=clock+4;heap=heap-30 end
p:Tick(brain)
p:Flush()
local row=windows[1]
assert(row.lua_heap_kib.mean==95 and row.lua_heap_kib.max==110)
assert(row.brain_tick_heap_delta_kib.mean==-10 and row.brain_tick_heap_delta_kib.max==10)
assert(row.brain_tick_elapsed_ms.mean==3 and row.task_ticks.idle==2)
p:Tick(brain)
p:Flush()
assert(windows[2].lua_heap_kib.count==1 and windows[2].brain_tick_heap_delta_kib.mean==-30)
collectgarbage=read
print("companion perf ok")
