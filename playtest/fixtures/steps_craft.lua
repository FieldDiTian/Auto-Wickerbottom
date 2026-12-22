-- Craft-step fixture (E11). Run on a smoke-mode server after SMOKE PASS:
-- the household brain is live and nothing here drives her.
--
-- The shipped craft nodes (Star Caller's and Deconstruction Staff) need
-- the ancient station in the cave, which a surface household cannot reach
-- yet. This fixture checks the craft primitive itself on the surface with
-- a TEST step put in memory in place of the first lunar task's step (not
-- shipped data, gone when the server stops): make a Luxury Axe beside a
-- Science Machine that stands outside the home scene.
--   1. no gold: the step acts on nothing and its recipe's raw materials
--      become mission targets;
--   2. materials given, no station known: an exploration request stands;
--   3. a Science Machine is placed sixty units from home and she is set
--      down within sight of it: she walks up to it, the vanilla builder
--      takes it as its prototyper, the vanilla craft makes the axe, and
--      the step's own rule (the axe in her pack) ends the step.
-- The Guide holder's standing answer to her craft question is given for
-- this one product, as the other craft fixtures do.
--
-- STEPS_CONFIG = {limit=240, timescale=2, distance=60, sight=24}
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
local builder=a.components.builder
local function count(name) local _,n=inv:Has(name,1,true) return n or 0 end

local NODE="celestial_C003"
local Data=require("robot/mission_steps")
local test={op="craft",product="goldenaxe",target={prefab={"researchlab"}},done={"inventory",{"goldenaxe"},1}}
assert(require("robot/steps").Validate({test}))
Data[NODE][1]=test
require("wicker_mission_facts").Watched().researchlab=true
owner.craftPermissions=owner.craftPermissions or {}
owner.craftPermissions.goldenaxe=1
out("SETUP home",string.format("%.0f,%.0f",home.x,home.z),"TEST step on "..NODE..": craft goldenaxe beside researchlab",
    "known="..tostring(builder:KnowsRecipe("goldenaxe")),"gold="..count("goldnugget"),"twigs="..count("twigs"))
TheSim:SetTimeScale(cfg.timescale or 2)

local results,failed={},false
local function verdict(name,ok,detail)
    results[#results+1]=name
    if not ok then failed=true end
    out(ok and "PASS" or "FAIL",name,detail and "| "..tostring(detail) or "")
end
local t0=GetTime()
local phase,since="need",t0
local lab,twigs0,placed
local built,twigsBefore,twigsLast=nil,nil,nil
-- The vanilla builder's own report of what it made.
a:ListenForEvent("builditem",function(_,data)
    local name=data and data.recipe and data.recipe.name
    if name=="goldenaxe" then built,twigsBefore=name,twigsLast end
end)
local worked,walked,beside,prototyper=false,false,false,false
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
    local want=owner.exploreWant and owner.exploreWant.reason
    local d=lab and lab:IsValid() and math.sqrt(a:GetDistanceSqToInst(lab)) or nil
    if not built then twigsLast=count("twigs") end
    if lab then
        if current=="mission_step" then worked=true end
        if label=="STEP_WALK" then walked=true end
        if d and d<=TUNING.RESEARCH_MACHINE_DIST then beside=true end
        if builder.current_prototyper==lab then prototyper=true end
    end
    out(string.format("t=%.0f phase=%s stage=%s focus=%s step=%s:%s task=%s/%s want=%s lab_d=%s gold=%d twigs=%d axe=%d | %s",
        now-t0,phase,tostring(st.node),tostring(st.focus),tostring(step.index),tostring(step.status),tostring(current),
        tostring(label),tostring(want),d and string.format("%.0f",d) or "-",count("goldnugget"),count("twigs"),
        count("goldenaxe"),tostring(step.reason)))
    if phase=="need" then
        local waiting=st.focus==NODE and step.status=="need" and step.product=="goldenaxe"
        if waiting or now-since>40 then
            verdict("without the materials the craft step acts on nothing and says what is short",
                waiting and count("goldenaxe")==0 and tostring(step.reason):find("goldnugget x2",1,true)~=nil,
                "step="..tostring(step.status).." reason="..tostring(step.reason))
            verdict("the recipe's raw materials are published as mission targets",
                (st.targets or {}).goldnugget==2 and ((st.targets or {}).twigs or 0)>=4,
                "goldnugget="..tostring((st.targets or {}).goldnugget).." twigs="..tostring((st.targets or {}).twigs))
            for _,name in ipairs({"goldnugget","goldnugget","twigs","twigs","twigs","twigs"}) do
                inv:GiveItem(SpawnPrefab(name))
            end
            twigs0=count("twigs")
            out("GIVEN gold="..count("goldnugget"),"twigs="..twigs0)
            enter("seek")
        end
    elseif phase=="seek" then
        local asked=step.status=="explore" and want~=nil
        if asked or now-since>40 then
            verdict("materials in hand and no station known: an exploration request stands",asked and count("goldenaxe")==0,
                "step="..tostring(step.status).." want="..tostring(want).." reason="..tostring(step.reason))
            out("NOTE own_request="..tostring(want~=nil and want:find("^mission%-step")~=nil))
            -- A Science Machine outside the home scene, and her within sight of it.
            local offset=FindWalkableOffset(home,math.random()*2*PI,cfg.distance or 60,32,true,false)
            assert(offset,"no open ground for the Science Machine")
            lab=SpawnPrefab("researchlab")
            lab.Transform:SetPosition(home.x+offset.x,0,home.z+offset.z)
            local at=lab:GetPosition()
            local back=FindWalkableOffset(at,math.random()*2*PI,cfg.sight or 24,32,true,false)
            assert(back,"no open ground within sight of the Science Machine")
            -- Her current walk belongs to the place she was taken from.
            a:ClearBufferedAction()
            a.components.locomotor:Stop()
            a.Physics:Teleport(at.x+back.x,0,at.z+back.z)
            placed=math.sqrt(a:GetDistanceSqToInst(lab))
            out("LAB placed",string.format("from_home=%.0f home_scene=%d her_d=%.0f sight=%d",
                math.sqrt(home:DistSq(at)),require("wicker_home_range").StorageRadius,placed,require("wicker_mission_facts").SIGHT))
            enter("make")
        end
    elseif phase=="make" then
        local made=count("goldenaxe")>=1
        if made and step.status=="complete" or now-since>(cfg.limit or 240) then
            verdict("the vanilla craft made the Luxury Axe",made,"axe="..count("goldenaxe"))
            -- She gathers twigs on the way, so the twig count is taken
            -- from the second before the builder reported the axe.
            verdict("the vanilla builder reported the axe and its ingredients were consumed",
                built=="goldenaxe" and count("goldnugget")==0 and twigsBefore~=nil and count("twigs")<=twigsBefore-4+1,
                string.format("builditem=%s, gold 2 -> %d, twigs %s -> %d (given %d)",tostring(built),count("goldnugget"),
                    tostring(twigsBefore),count("twigs"),twigs0))
            verdict("she walked up to the station from outside its range",walked and beside and placed>TUNING.RESEARCH_MACHINE_DIST,
                string.format("set down at d=%.0f, range=%d, walk=%s beside=%s",placed,TUNING.RESEARCH_MACHINE_DIST,
                    tostring(walked),tostring(beside)))
            verdict("the vanilla builder took the station as its prototyper",prototyper)
            verdict("the recipe was prototyped at the station, as vanilla does",builder:KnowsRecipe("goldenaxe"))
            verdict("the work ran as the mission_step task",worked)
            verdict("the step's own rule ended the step",step.status=="complete",
                "step="..tostring(step.status).." reason="..tostring(step.reason))
            finish()
        end
    end
end)
