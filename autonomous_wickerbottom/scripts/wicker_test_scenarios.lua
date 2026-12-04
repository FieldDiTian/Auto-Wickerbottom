-- Manually invoked only in the isolated home fixture. All post-setup movement,
-- interactions, survival, and task changes belong to the normal server brain.
local Scenarios={}
local fixtures={dusk_torch="wicker_test_dusk",werepig="wicker_test_werepig",
    rain_gear="wicker_test_rain",rain_eyebrella="wicker_test_rain",home_forage="wicker_test_home_forage"}
local PREFIX="[WickerScenario]"
local chores={
    -- The feed task confirms a native pot harvest only after a fresh
    -- serving of steamed twigs actually enters the actor's inventory.
    feed_beefalo={GIVE=true,HARVEST=true},close_pen={ACTIVATE=true},tend={INTERACT_WITH=true},
    harvest={PICK=true},gather={PICKUP=true},team_meal={COOK=true,HARVEST=true},
    farm={TILL=true,PICK=true,PLANTSOIL=true,POUR_WATER_GROUNDTILE=true,FERTILIZE_TILE=true,INTERACT_WITH=true},
    resources={CHOP=true,DIG=true,MINE=true,PICK=true,PICKUP=true,FERTILIZE=true,ADVANCE_TREE_GROWTH=true},
}
local function householdEffect(e,previous)
    local action=e.action or ""
    if e.task=="feed_beefalo" and action=="HARVEST" then
        local before=previous and previous.at and previous.at.bag
        local after=e.at and e.at.bag
        return e.event=="step" and e.reason=="native action completed" and before and after
            and (after.beefalofeed or 0)>(before.beefalofeed or 0)
    end
    return e.event=="step" and (chores[e.task] and chores[e.task][action] or
        (e.task=="store" or e.task=="resources") and action:match("^STORE_") or
        e.task=="team_meal" and action:match("^COOK_"))
end
local function log(r,event,detail)
    local actor=r.actor
    local task=r.survivor:GetStatus()
    print(string.format("%s %s #%d %s t=%.1f home=%.1f wet=%.1f temp=%.1f hp=%.1f task=%s %s",
        PREFIX,r.name,r.id,event,GetTime()-r.start,actor:GetPosition():Dist(r.home),actor.components.moisture:GetMoisture(),
        actor.components.temperature:GetCurrent(),actor.components.health.currenthealth,task.task or "-",detail or ""))
end
local function finish(r,verdict,reason)
    if not r.active then return end
    r.active=false
    r.timer:Cancel()
    for event,fn in pairs(r.handlers) do r.actor:RemoveEventCallback(event,fn) end
    log(r,verdict,reason)
    if fixtures[r.name] then require(fixtures[r.name]).Restore(r,log) end
    -- Cleanup applies only to this run's two possible scenario actors.
    if r.enemy and r.enemy:IsValid() then r.enemy:Remove() end
    if r.chill and r.chill:IsValid() then r.chill:Remove() end
    if r.touchstone and r.touchstone:IsValid() then r.touchstone:Remove() end
    TheWorld._wickerScenario=nil
    local perf=TheWorld._wickerPerformance
    if perf and perf.scenario==r.metricMark then perf:Mark(r.previousMark or "home") end
end
local function land(world,p)
    return world.Map:IsPassableAtPoint(p:Get()) and not world.Map:IsPointNearHole(p)
end
local function homeAnchor(world)
    local site=world.components.wicker_test_site
    if site and site.resolveHome then return site.resolveHome() end
    local hearth=world.components.wicker_hearth
    if hearth and hearth:GetHome() then return hearth:GetHome(),hearth.firepit end
end
local function site(r,radius)
    local world=TheWorld
    for i=0,23 do
        local angle=math.pi*(i+r.id)/12
        local x,z=math.cos(angle),math.sin(angle)
        local function point(d) return Vector3(r.home.x+x*d,0,r.home.z+z*d) end
        local p,edge,outer=point(radius),point(8),point(radius+9)
        if land(world,p) and land(world,outer) and land(world,edge)
            and world.Pathfinder:IsClear(p.x,0,p.z,edge.x,0,edge.z,{ignorewalls=false,allowocean=false})
            and world.Pathfinder:IsClear(outer.x,0,outer.z,p.x,0,p.z,{ignorewalls=false,allowocean=false})
            and #TheSim:FindEntities(p.x,0,p.z,12,nil,{"INLIMBO","FX"},{"hostile","fire","tentacle","wall","structure"})==0 then
            return p
        end
    end
end
local function provision(actor,prefab)
    local inv=actor.components.inventory
    if #inv:FindItems(function(v) return v.prefab==prefab end)>0 then return end
    local item=SpawnPrefab(prefab)
    if inv:CanAcceptCount(item,1)>0 then inv:GiveItem(item) end
    if item:IsValid() and not item.components.inventoryitem.owner then item:Remove() end
end
local function stageWet(r,p)
    r.startedWet=GetTime()
    local health=r.actor.components.health
    if health:GetPercentWithPenalty()<.85 then health:SetPercent(.85,false,"wet_return_fixture") end
    for _,id in ipairs({"minerhat","winterhat","meatballs"}) do provision(r.actor,id) end
    r.actor.Physics:Teleport(p:Get())
    r.actor.components.moisture:SetPercent(.65)
    r.actor.components.temperature:SetTemperature(4)
    r.initialDistance=p:Dist(r.home)
    r.actor.components.temperature:OnUpdate(0)
    if not require("wicker_wetcold").Risk(r.actor) then
        -- Even a soaked character warms spontaneously on a mild autumn day.
        -- Use the stock localized cooling star outside the return route so
        -- the scenario starts with genuine cold exposure in any season.
        r.chill=SpawnPrefab("staffcoldlight")
        r.chill.Transform:SetPosition(p.x+(p.x-r.home.x)/r.initialDistance,0,p.z+(p.z-r.home.z)/r.initialDistance)
        r.actor.components.temperature:OnUpdate(0)
    end
    log(r,"EXPOSURE",string.format("native rate=%.3f delta=%.2f coldstar=%s",r.actor.components.temperature.rate,
        r.actor.components.temperature.delta,tostring(r.chill~=nil)))
    log(r,"STAGED","daylight, provisions and starting vitals set; subsequent care and movement are autonomous")
end
local function pursue(r,pos)
    local d=pos:Dist(r.home)
    local x,z=(pos.x-r.home.x)/d,(pos.z-r.home.z)/d
    local p=Vector3(pos.x+7*x,0,pos.z+7*z)
    if not land(TheWorld,p) then return finish(r,"INCOMPLETE","pursuer spawn point no longer passable") end
    local e=SpawnPrefab("spider_warrior")
    e.Physics:Teleport(p:Get())
    e.entity:SetCanSleep(false)
    r.enemy=e
    e.components.combat:SetTarget(r.actor)
    log(r,"PURSUIT","native spider_warrior target="..tostring(e.components.combat.target==r.actor))
end
local function listen(r,event,callback)
    r.handlers[event]=callback
    r.actor:ListenForEvent(event,callback)
end
local function stageGhost(r,kill)
    local x,y,z=r.actor.Transform:GetWorldPosition()
    local p=FindWalkableOffset(Vector3(x,y,z),0,2.5,12,true,false) or Vector3(0,0,0)
    r.touchstone=SpawnPrefab("resurrectionstone")
    r.touchstone.Transform:SetPosition(x+p.x,y,z+p.z)
    listen(r,"performaction",function(_,data)
        local act=data and data.action
        if act and act.action==ACTIONS.HAUNT then
            r.hauntTarget=act.target
            log(r,"HAUNT",act.target and act.target.prefab)
        end
    end)
    listen(r,"ms_becameghost",function() r.ghost=true; log(r,"GHOST") end)
    listen(r,"respawnfromghost",function(_,data)
        local source=data and data.source
        r.source=source and source.prefab
        r.haunted=source and source==r.hauntTarget
        log(r,"REZ_STARTED",r.source)
    end)
    listen(r,"ms_respawnedfromghost",function() r.revived=true; log(r,"REVIVED",r.source) end)
    if kill then
        log(r,"STAGED","one nearby Touch Stone, one native Kill")
        r.actor.components.health:Kill()
    else
        r.ghost=r.actor:HasTag("playerghost")
        log(r,"PREP_REVIVAL","one nearby Touch Stone for the existing death; waiting for autonomous HAUNT and control")
    end
end
local function entries(r)
    local history=r.survivor.history
    local start=1
    local previous=r.last
    if r.last then
        for i=#history,1,-1 do if history[i]==r.last then start=i+1; break end end
    end
    r.last=history[#history]
    for i=start,#history do
        local e=history[i]
        log(r,"TASK",table.concat({e.task,e.event,e.action or "-",e.reason or "-"}," "))
        if r.startedWet and not r.enemy and (e.task=="prepare_survival" or e.task=="survive_cold") then
            if e.event=="step" and e.action=="WET_COLD_ESCAPE" then
                r.leftCold=true
                log(r,"COLD_ESCAPE","native escape step confirmed")
            end
            if e.reason=="wet and cooling toward freezing" then r.coldTask=true end
            if (r.coldTask or e.task=="survive_cold") and e.event=="step" and e.action=="EQUIP" then
                for _,v in pairs(r.actor.components.inventory.equipslots) do
                    local ins=v.components.insulator
                    if v.prefab==e.target and ins and ins:IsType(SEASONS.WINTER) then
                        r.insulated=true; log(r,"INSULATED",v.prefab)
                    end
                end
            end
        end
        if e.task=="survive_pursuit" and (e.event=="selected" or e.event=="resumed" or e.event=="step") then r.defended=true end
        if r.enemy and e.task=="survive_pursuit" and e.event=="step" and e.action and e.action:find("RETREAT",1,true) then
            r.escapedStep=true
        end
        if e.task=="survive_ghost" and e.event=="step" and e.action and e.action:find("HAUNT",1,true) then r.haunted=true end
        if r.recovered and r.atHome and householdEffect(e,previous) and e.at and not e.at.threat and e.at.x and e.at.z and
            (not r.enemy or not r.enemy:IsValid() or r.enemy.components.combat.target~=r.actor) and
            (e.at.x-r.home.x)^2+(e.at.z-r.home.z)^2<=28^2 then
            r.chore=e.task.."/"..e.action
            if e.task=="feed_beefalo" and e.action=="HARVEST" then
                log(r,"FEED_HARVEST",string.format("beefalofeed %d -> %d",previous.at.bag.beefalofeed or 0,e.at.bag.beefalofeed))
            end
        end
        previous=e
    end
end
local function poll(r)
    local a=r.actor
    entries(r)
    if fixtures[r.name] then return require(fixtures[r.name]).Observe(r,log,finish) end
    if r.name=="wet_return" and not r.startedWet then
        if GetTime()-r.start>90 then return finish(r,"INCOMPLETE","setup did not reach living autonomous control in daylight") end
        if not TheWorld.state.isday or a:HasTag("playerghost") or a.components.health:IsDead()
            or a:HasTag("reviving") or not a.components.playercontroller:IsEnabled() then return end
        if r.touchstone then
            if not r.revived or not r.haunted then return end
            log(r,"PREP_CONTROL_RESTORED",r.source)
        end
        return stageWet(r,r.site)
    end
    if GetTime()-(r.startedWet or r.start)>150 then
        local why
        if r.name=="ghost" then
            why=not r.ghost and "ghost event not observed" or not r.haunted and "no confirmed HAUNT"
                or not r.recovered and "control has not recovered"
        else
            why=not r.enemy and "no observed cold-preparation return toward home" or not r.defended and "pursuit task not observed"
                or not r.escapedStep and "no confirmed retreat movement" or not r.recovered and "pursuer still active"
        end
        return finish(r,"INCOMPLETE",why or "no confirmed household action near home")
    end
    if r.name=="ghost" then
        if r.ghost and r.revived and not a:HasTag("playerghost") and not a.components.health:IsDead()
            and a.components.playercontroller:IsEnabled() and not r.recovered then
            r.recovered=true
            log(r,"CONTROL_RESTORED",r.source)
        end
    else
        if a:HasTag("playerghost") or a.components.health:IsDead() then
            return finish(r,"FAIL","died after handoff to Brain; cause="..tostring(r.deathCause or "unknown"))
        end
        local pos=a:GetPosition()
        if not r.enemy then
            local status=r.survivor:GetStatus()
            local dist=pos:Dist(r.home)
            local coldLeg=(status.task=="prepare_survival" or status.task=="survive_cold") and
                (status.action=="WET_COLD_RETURN" or status.action=="WET_COLD_SEEK_HEAT" or status.action=="WET_COLD_ESCAPE")
            local warmedReturn=(r.insulated or r.leftCold) and status.task=="return_home" and a.components.temperature.rate>0
            if coldLeg or warmedReturn then
                r.legFrom=r.legFrom or dist
                if dist<r.legFrom-1.25 then
                    log(r,"HOMEWARD_PREPARATION",(status.action or status.task).." rate="..a.components.temperature.rate)
                    return pursue(r,pos)
                end
            else r.legFrom=nil end
        end
        if r.recovered and r.enemy and r.enemy:IsValid() and not r.enemy.components.health:IsDead() and r.enemy.components.combat.target==a then
            log(r,"PURSUIT_RENEWED")
            r.recovered,r.atHome,r.chore,r.clearSince=false,nil,nil,nil
        end
        if r.enemy and not r.recovered then
            local dead=not r.enemy:IsValid() or r.enemy.components.health:IsDead()
            local lost=dead or r.enemy.components.combat.target~=a
            if r.defended and r.escapedStep and lost then
                r.clearSince=r.clearSince or GetTime()
                if GetTime()-r.clearSince>=3 then r.recovered=true; log(r,"PURSUIT_CLEARED") end
            else r.clearSince=nil end
        end
    end
    if r.recovered and not r.atHome and a:GetPosition():Dist(r.home)<=28 then
        r.atHome=true
        log(r,"BACK_AT_HOME","entered the home work area; waiting for a confirmed household effect")
    elseif r.atHome and r.chore and (r.name~="ghost" or r.haunted) and a:GetPosition():Dist(r.home)<=28
        and not require("wicker_survival").Danger(a) then
        finish(r,"PASS","confirmed household action "..r.chore)
    end
end
function Scenarios.RefreshObserver()
    local w=TheWorld
    local r=w and w._wickerScenario
    if not r or not r.active or not w.components.wicker_test_site or not TheNet:IsDedicatedOfflineCluster() then return false end
    r.timer:Cancel()
    if r.chore and not r.chore:find("/",1,true) then r.chore=nil end
    r.timer=w:DoPeriodicTask(.25,function() poll(r) end)
    log(r,"OBSERVER_REFRESHED","kept original fixture, timestamps, actor and evidence")
    return true
end
function Scenarios.Start(name)
    name=name or "wet_return"
    local w=TheWorld
    local function reject(why) print(PREFIX.." REFUSED "..tostring(name).." "..why); return false end
    if name~="wet_return" and name~="ghost" and not fixtures[name] then return reject("unknown scenario") end
    if not w or not w.ismastersim or not w.components.wicker_test_site or not TheNet:IsDedicatedOfflineCluster() then
        return reject("requires the offline dedicated home fixture")
    end
    if w._wickerScenario then return reject("another scenario is active") end
    local survivor=w.components.wicker_survivor
    local a=survivor and survivor.actor
    if not a or not a:IsValid() or a.prefab~="wickerbottom" or not survivor.machine then
        return reject("autonomous Wickerbottom not ready")
    end
    local needsRevival=a:HasTag("playerghost") or a.components.health:IsDead() or a:HasTag("reviving")
    if name~="wet_return" and needsRevival then return reject("actor is already dead or reviving") end
    local home,pit=homeAnchor(w)
    if not home then return reject("home stone firepit missing") end
    local r={actor=a,name=name,home=home,id=(w._wickerScenarioCount or 0)+1,active=true,handlers={},
        start=GetTime(),survivor=survivor,last=survivor.history[#survivor.history]}
    if name=="wet_return" then
        r.site=site(r,32) or site(r,40) or site(r,26)
        if not r.site then return reject("no open homeward approach") end
    end
    w._wickerScenarioCount,w._wickerScenario=r.id,r
    log(r,"HOME",string.format("center=%.1f,%.1f firepit=%d",home.x,home.z,pit.GUID))
    if w._wickerPerformance then
        r.previousMark=w._wickerPerformance.scenario
        r.metricMark=name.."_"..r.id
        w._wickerPerformance:Mark(r.metricMark)
    end
    r.timer=w:DoPeriodicTask(.25,function() poll(r) end)
    if fixtures[name] then
        local ok,reason=require(fixtures[name]).Stage(r,listen,log)
        if not ok then finish(r,"INCOMPLETE",reason); return false end
    elseif name=="ghost" then stageGhost(r,true) else
        listen(r,"healthdelta",function(_,data)
            if r.startedWet and data and (data.amount or 0)<0 and r.actor.components.health:GetPercentWithPenalty()<=.30 then
                local by=data.afflicter and data.afflicter.prefab
                log(r,"CRITICAL_HEALTH","native damage="..data.amount.." cause="..tostring(data.cause).." by="..tostring(by))
            end
        end)
        listen(r,"death",function(_,data) r.deathCause=data and data.cause end)
        log(r,"PREP_DAY","fixture sets the stock day phase once")
        w:PushEvent("ms_setphase","day")
        if needsRevival and not a.rezsource then stageGhost(r,false)
        elseif needsRevival then log(r,"PREP_REVIVAL","waiting for the native revival already in progress") end
    end
    return true
end
return Scenarios
