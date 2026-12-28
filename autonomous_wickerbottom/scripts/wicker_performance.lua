-- DST's own profiler.lua uses walltime(), elapsed real seconds on its clock.
-- GetTimeReal() is quantized to whole seconds on the macOS dedicated server.
local Performance={}
Performance.__index=Performance
local CLOCK="walltime"
local function stats(values)
    local n=#values
    if n==0 then return {count=0} end
    table.sort(values)
    local sum=0
    for _,v in ipairs(values) do sum=sum+v end
    return {count=n,mean=sum/n,p95=values[math.ceil(n*.95)],max=values[n]}
end

function Performance:Flush()
    if #self.intervals==0 and #self.ticks==0 then return end
    local at=self.clock()
    local row={kind="timing",scenario=self.scenario,clock_source=CLOCK,clock_basis="elapsed_wall",
        start_ms=self.start,finish_ms=at,
        sim_update_interval_ms=stats(self.intervals),brain_tick_elapsed_ms=stats(self.ticks),
        lua_heap_kib=stats(self.heap),brain_tick_heap_delta_kib=stats(self.delta),
        task_ticks=self.tasks}
    self.heap,self.delta={},{}
    self.start,self.intervals,self.ticks,self.tasks=at,{},{},{}
    self.emit(row)
end

function Performance:Mark(scenario)
    self:Flush()
    local at=self.clock()
    self.scenario=scenario
    self.start,self.previous=at,nil
    self.emit({kind="scenario",scenario=scenario,at_ms=at,clock_source=CLOCK})
end

function Performance:Update()
    local at=self.clock()
    if self.previous and at>=self.previous then self.intervals[#self.intervals+1]=at-self.previous end
    self.previous=at
    if at-self.start>=30000 then self:Flush() end
end

function Performance:Tick(brain)
    -- Heap is shared by the shard. A GC step can make the change
    -- negative. Keep both reads outside the elapsed-time interval.
    local before=collectgarbage("count")
    local entry=self.clock()
    brain:Tick()
    local elapsed=self.clock()-entry
    local after=collectgarbage("count")
    self.heap[#self.heap+1]=after
    self.delta[#self.delta+1]=after-before
    if elapsed>=0 then self.ticks[#self.ticks+1]=elapsed end
    local m=brain.machine
    local task=m.current and m.current.id or m.mode
    self.tasks[task]=(self.tasks[task] or 0)+1
end

function Performance.new(clock,emit)
    return setmetatable({clock=clock,emit=emit,start=clock(),scenario="default",
        intervals={},ticks={},heap={},delta={},tasks={}},Performance)
end

function Performance.Start(world)
    local function now() return walltime()*1000 end
    local p=world._wickerPerformance
    if p then
        -- Existing simulation/save callbacks and the actor's periodic Tick all
        -- capture this table. Upgrade it in place, without duplicate callbacks.
        setmetatable(p,Performance)
        p.heap,p.delta=p.heap or {},p.delta or {}
        if p.clockSource~=CLOCK then
            p.clock,p.clockSource=now,CLOCK
            p.intervals,p.ticks,p.tasks={},{},{}
            p:Mark(p.scenario)
        end
        return p
    end
    p=Performance.new(now,function(row) print("[WickerPerf] "..json.encode(row)) end)
    p.clockSource=CLOCK
    world._wickerPerformance=p
    if not world.components.updatelooper then world:AddComponent("updatelooper") end
    world.components.updatelooper:AddOnUpdateFn(function() p:Update() end)
    world:ListenForEvent("ms_save",function() p:Flush() end)
    world:ListenForEvent("onremove",function() p:Flush() end)
    return p
end

return Performance
