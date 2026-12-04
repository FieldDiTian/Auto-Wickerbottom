-- Exercise the decision/execution boundary used by Brain:Tick. A new native
-- action is submitted only when Brain:Submit calls Machine:BeginStep.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local Machine=require("wicker_task_state")
local farm={id="farm",goal="care for a planted field",tier=1,reason="continue field care"}
local meal={id="self_meal",goal="recover hunger",tier=4,reason="hungry"}
local at={homeX=1,homeZ=2,day=1,time=.4}

local function fixture()
    local events={}
    local function record(event,task,reason)
        events[#events+1]={id=task.id,event=event,reason=reason}
    end
    local function count(id,event)
        local n=0
        for _,row in ipairs(events) do if row.id==id and row.event==event then n=n+1 end end
        return n
    end
    return Machine.new(function() return 10 end,record),count
end
local function confirm(m,action,item)
    local token=m:BeginStep(action,item,0)
    m:Result(token,true,"native action complete")
    assert(m:Poll(true,0,true)=="confirm")
    m:Confirm(true,"world effect observed",at)
end
local function startFarm(m)
    m:Consider(farm,at)
    confirm(m,"PLANTSOIL","tomato_seeds")
    return m.current
end
local function copy(value)
    if type(value)~="table" then return value end
    local out={}
    for k,v in pairs(value) do out[k]=copy(v) end
    return out
end

local function handoff()
    local m,count=fixture()
    local job=startFarm(m)
    local last,mode,phase=job.last,m.mode,m.phase
    local supplies={id="prepare_survival",goal="equip rain gear",tier=3,reason="rain exposure"}
    m:Consider(supplies,at)
    m:Park("no available rain gear",5,nil,"no umbrella",at)
    assert(m.current==job and m.current.last==last and count("prepare_survival","unavailable")==1)
    for i=1,2 do
        m:Consider(meal,at)
        m:Park("the only pot is occupied",2,"meal_pot","busy",at)
        assert(m.current==job and not m.paused.farm and m.current.last==last and job.confirmed==1,
            "failed meal probe must preserve the original farm checkpoint")
        assert(m.mode==mode and m.phase==phase)
    end
    assert(count("self_meal","waiting")==1 and count("self_meal","resumed")==0)
    m:Consider(meal,at)
    m:Finish("completed","hunger already restored before the next action",at)
    assert(m.current==job and not m.paused.self_meal and job.confirmed==1)
    assert(count("farm","interrupted")==0 and count("farm","resumed")==0)

    m:Consider(meal,at)
    local token=m:BeginStep("EAT","meatballs",0)
    assert(count("farm","interrupted")==1 and count("farm","resumed")==0 and m.paused.farm==job)
    local save=copy(m:Save())
    assert(save.current.id=="self_meal" and save.current.inProgress.action=="EAT" and save.paused.farm.confirmed==1)
    m:Result(token,true,"native EAT complete")
    m:Confirm(true,"hunger increased",at)
    m:Finish("completed","ate meal",at)
    m:Consider(farm,at)
    assert(m.current==job and job.last==last and count("farm","interrupted")==1 and count("farm","resumed")==1)
    confirm(m,"INTERACT_WITH","farm_plant_tomato")
    assert(job.confirmed==2 and job.last.action=="INTERACT_WITH")
end

local function saveDuringProbe(previousWait)
    local m,count=fixture()
    if previousWait then
        m:Consider(meal,at)
        confirm(m,"COOK","cookpot")
        m:Park("pot still cooking",3,"meal_pot","cooking",at)
    end
    startFarm(m)
    m:Consider(meal,at)
    -- An engine save inside this synchronous observation precedes EAT. The
    -- captured value is serialized here, independent of subsequent callbacks.
    local saved=copy(m:Save())
    assert(saved.current and saved.current.id=="farm" and saved.current.last.action=="PLANTSOIL",
        "save during a probe mistook a prospective meal for the active task")
    assert(not saved.paused.farm and count("farm","interrupted")==0)
    if previousWait then
        local old=assert(saved.paused.self_meal,"persist the previously parked meal")
        assert(old.wait and old.wait.signal=="meal_pot" and old.wait.reason=="pot still cooking" and old.confirmed==1,
            "the probe erased the last confirmed waiting state from the save")
    else
        assert(not saved.paused.self_meal,"a fresh prospective meal never started")
    end
    local eventId,eventReason
    local reloaded=Machine.new(function() return 11 end,function(event,task,reason)
        if event=="interrupted" then assert(not eventId);eventId,eventReason=task.id,reason end
    end,saved)
    assert(eventId=="farm" and eventReason=="world_reload" and reloaded.paused.farm.confirmed==1)
    reloaded:Consider(farm,at)
    assert(reloaded.current.last.action=="PLANTSOIL")
end

handoff()
saveDuringProbe(false)
saveDuringProbe(true)
print("PASS meal probes preserve field work and save checkpoints; only a submitted EAT interrupts it")
