-- Mission-step fixture (E11). Run on a smoke-mode server after SMOKE PASS:
-- the household brain is live and nothing here drives her. The fixture
-- only sets the scene (a home, travel food, a damaged Moon Stone out of
-- reach, later one Moon Rock) and reads vanilla state:
--   1. fresh world: the lunar line's first task (C003, find a sinkhole)
--      has nothing to go on, so its find step leaves an exploration
--      request standing (its own, or the opening's search for a base
--      site, which it does not replace);
--   2. a Moon Stone appears within sight: seeing it meets C009, the
--      stage becomes C010 (repair), whose step has no Moon Rock yet and
--      publishes it as a mission target instead of acting;
--   3. she is set down out of sight of the stone (`away`, 0 to skip) and
--      given one Moon Rock: she walks to where she remembers the stone,
--      REPAIRs it, and the node's own criterion (the stone's animation)
--      then advances the line.
--
-- STEPS_CONFIG = {limit=240, timescale=2, distance=22, away=45}
local cfg=STEPS_CONFIG or {}
local a
for _,p in ipairs(AllPlayers) do
    if p.prefab=="wickerbottom" and (p.userid or "")=="" then a=p end
end
assert(a,"no server-controlled Wickerbottom")
local function out(...)
    local parts={}
    for i=1,select("#",...) do parts[#parts+1]=tostring((select(i,...))) end
    print("[Steps] "..table.concat(parts," "))
end
TheWorld:PushEvent("ms_setclocksegs",{day=16,dusk=0,night=0})
TheWorld:PushEvent("ms_setphase","day")
local home=a:GetPosition()
TheWorld.components.wicker_hearth:SetHome(home)
for _=1,6 do a.components.inventory:GiveItem(SpawnPrefab("meatballs")) end
local owner=TheWorld.components.wicker_survivor
local inv=a.components.inventory
local function rocks() local _,n=inv:Has("moonrocknugget",1,true) return n or 0 end
out("SETUP home",string.format("%.0f,%.0f",home.x,home.z),"rocks="..rocks())
TheSim:SetTimeScale(cfg.timescale or 2)

local results,failed={},false
local function verdict(name,ok,detail)
    results[#results+1]=name
    if not ok then failed=true end
    out(ok and "PASS" or "FAIL",name,detail and "| "..tostring(detail) or "")
end
local t0=GetTime()
local phase,since="explore",t0
local stone,startWork,stoneAt
local worked,walked,explored=false,false,false
local away,walkedFrom
local task
local function finish()
    out("RESULT",failed and "fail" or "pass","checks="..#results)
    task:Cancel()
    TheSim:SetTimeScale(1)
    out("DONE")
end
local function enter(name) phase,since=name,GetTime() end

task=TheWorld:DoPeriodicTask(1,function()
    local now=GetTime()
    local st=owner.missionStage or {}
    local step=owner.missionStep or {}
    local m=owner.machine
    local current=m and m.current and m.current.id
    local label=m and m.pending and m.pending.name
    if current=="mission_step" then worked=true end
    if label=="STEP_WALK" and not walked then
        walked=true
        walkedFrom=stone and stone:IsValid() and math.sqrt(a:GetDistanceSqToInst(stone)) or nil
    end
    local want=owner.exploreWant and owner.exploreWant.reason
    local work=stone and stone:IsValid() and stone.components.workable:GetWorkLeft()
    out(string.format("t=%.0f phase=%s stage=%s focus=%s status=%s skill=%s step=%s:%s task=%s/%s want=%s stone_d=%s work=%s rocks=%d",
        now-t0,phase,tostring(st.node),tostring(st.focus),tostring(st.status),tostring(st.skill),tostring(step.index),
        tostring(step.status),tostring(current),tostring(label),tostring(want),
        stone and string.format("%.0f",math.sqrt(a:GetDistanceSqToInst(stone))) or "-",tostring(work),rocks()))
    if phase=="explore" then
        -- Her own request, or one already standing (the opening's search
        -- for a base site): the skill leaves that one in place, since she
        -- is walking to new ground either way.
        local asked=st.focus=="celestial_C003" and st.skill=="mission_step"
            and step.status=="explore" and want~=nil
        if current=="explore_frontier" then explored=true end
        if asked and (explored or now-since>30) or now-since>60 then
            verdict("a find step with nothing known leaves an exploration request standing",asked,
                "stage="..tostring(st.node).." focus="..tostring(st.focus).." want="..tostring(want))
            out("NOTE explore_frontier_ran="..tostring(explored),"own_request="
                ..tostring(want~=nil and want:find("^mission%-step")~=nil))
            -- A damaged Moon Stone within sight but out of reach.
            local pos=a:GetPosition()
            local offset=FindWalkableOffset(pos,math.random()*2*PI,cfg.distance or 22,24,true,false)
            assert(offset,"no open ground for the Moon Stone")
            stone=SpawnPrefab("moonbase")
            stone.Transform:SetPosition(pos.x+offset.x,0,pos.z+offset.z)
            startWork=stone.components.workable:GetWorkLeft()
            stoneAt=math.sqrt(a:GetDistanceSqToInst(stone))
            out("STONE placed",string.format("d=%.0f work=%d of %d repairable=%s",stoneAt,startWork,
                TUNING.MOONBASE_COMPLETE_WORK,tostring(stone.components.repairable~=nil)))
            enter("stone")
        end
    elseif phase=="stone" then
        local active=st.node=="celestial_C010" and st.status=="active"
        local waiting=active and step.node=="celestial_C010" and step.status=="need"
        if waiting or now-since>60 then
            verdict("seeing the Moon Stone meets C009 and activates C010",active,"stage="..tostring(st.node))
            verdict("the step without its item acts on nothing and publishes a mission target",
                waiting and st.skill=="mission_step" and (st.targets or {}).moonrocknugget==1
                and stone.components.workable:GetWorkLeft()==startWork,
                "step="..tostring(step.status).." target="..tostring((st.targets or {}).moonrocknugget))
            -- Out of sight of the stone: only its remembered place is left.
            if (cfg.away or 45)>0 then
                local at=stone:GetPosition()
                local offset=FindWalkableOffset(at,math.random()*2*PI,cfg.away or 45,32,true,false)
                assert(offset,"no open ground away from the Moon Stone")
                a.Physics:Teleport(at.x+offset.x,0,at.z+offset.z)
                away=math.sqrt(a:GetDistanceSqToInst(stone))
                out("AWAY set down",string.format("d=%.0f sight=%d",away,require("wicker_mission_facts").SIGHT))
            end
            inv:GiveItem(SpawnPrefab("moonrocknugget"))
            out("ROCK given rocks="..rocks())
            enter("repair")
        end
    elseif phase=="repair" then
        local whole=stone:IsValid() and stone.components.workable:GetWorkLeft()>=TUNING.MOONBASE_COMPLETE_WORK
        local advanced=st.node~=nil and st.node~="celestial_C010" and st.node~="celestial_C001"
        if whole and advanced or now-since>(cfg.limit or 240) then
            verdict("the vanilla REPAIR mended the stone",whole and startWork<TUNING.MOONBASE_COMPLETE_WORK,
                string.format("work %s -> %s",tostring(startWork),tostring(work)))
            verdict("one Moon Rock was consumed",rocks()==0,"rocks="..rocks())
            verdict("the stone shows the repaired animation",stone.AnimState:IsCurrentAnimation("full")
                or stone.AnimState:IsCurrentAnimation("fix_full"))
            verdict("the repair component is gone, as vanilla removes it when whole",stone.components.repairable==nil)
            verdict("the node's criterion advanced the line past C010",advanced and st.node=="celestial_C011",
                "stage="..tostring(st.node).." step="..tostring(step.status).." reason="..tostring(step.reason))
            verdict("the work ran as the mission_step task",worked)
            if away then
                verdict("out of sight, she first walked to the remembered place",walked,
                    string.format("set down at d=%.0f, walk first seen at d=%s",away,
                        walkedFrom and string.format("%.0f",walkedFrom) or "-"))
            end
            out("NOTE walked_to_remembered_place="..tostring(walked),"start_distance="..string.format("%.0f",away or stoneAt))
            finish()
        end
    end
end)
