-- Master-sim timing for the ordinary vanilla SGs. All hits and locomotion go
-- through BufferedAction; facing affects our escape route, not hit legality.
local Movement=require("wicker_combat_movement")
local Timing={}
local profiles={
    frog={hit=25,settled=26,ally="frog"},
    mosquito={hit=15,settled=16,ally="mosquito",clearance=.55,step=1.35},
    hound={hit=16,settled=17,ally="hound"},
    werepig={hit=16,settled=22,ally="werepig",lunge=2.6},
}
local exclusions={"INLIMBO","FX","NOCLICK","playerghost"}
local sight={"_combat","fire","trap","tentacle"}
local empty={}

function Timing.Kind(v)
    local name=v and v.prefab
    if name=="pigman" then return v:HasTag("werepig") and "werepig" or nil end
    if name=="frog" or name=="mosquito" or name=="hound" then return name end
end

local function permissions(h,v,intent)
    if not v or not v:IsValid() or not v.sg or not v.sg.currentstate or
        v:HasAnyTag("fire","burning","shadowthrall_parasite_hosted") or v:IsAsleep() then return false end
    if intent and (intent.kind~="clear_pond" or v.prefab~="frog" and v.prefab~="mosquito"
        or not intent.allowed or not intent.allowed()) then return false end
    if v.prefab=="mosquito" and (v.toofat or v.sg.currentstate.name=="splat" or not v.drinks
        or not v.maxdrinks or v.drinks>=v.maxdrinks) then return false end
    if v.prefab=="mosquito" and v.lastleader and v.lastleader:HasTag("player")
        or v.components.follower and v.components.follower.cached_player_leader_userid then return false end
    local actor=h.actor
    if not actor:IsInLight() and not (actor.components.playervision and actor.components.playervision:HasNightVision()) then return false end
    if intent then
        local pack=TheWorld.components.hounded
        if pack and (pack:GetWarning() or pack:GetAttacking()) then return false end
    end
    return true
end

local function nearCompany(h,v,profile)
    local actor=h.actor
    local p=v:GetPosition()
    -- Combat:ShareTarget applies a spring modifier itself. The mosquito prefab
    -- applies one more before invoking it. Hounds can call houndfriends too.
    local range=SpringCombatMod(v.prefab=="mosquito" and SpringCombatMod(30) or 30)
    local second,hazards
    for _,other in ipairs(TheSim:FindEntities(p.x,0,p.z,range+actor:GetPosition():Dist(p),nil,exclusions,sight)) do
        local prop,mine=other.components.propagator,other.components.mine
        local radius
        if prop and prop.damages and prop.spreading and prop.heatoutput>0 then
            radius=math.min(prop.damagerange,prop.propagaterange)*(TheWorld.state.isspring and TUNING.SPRING_FIRE_RANGE_MOD or 1)
        elseif mine and mine.alignment~="player" and not mine.inactive and not mine.issprung then radius=4
        elseif other:HasTag("tentacle") then radius=6 end
        if radius then
            hazards=hazards or {}
            hazards[#hazards+1]={p=other:GetPosition(),r=radius+actor:GetPhysicsRadius(.5)}
        end
        if other~=v and other~=actor and other.components.combat and other.components.health and not other.components.health:IsDead() then
            local c=other.components.combat
            if profile.ally=="hound" and other.prefab=="hound" then
                -- Sharing a target wakes the second dog. Give it its full run
                -- speed even if it is currently busy or facing away; the
                -- approach and exit must both beat its earliest intercept.
                if second then return true end
                local speed=other.components.locomotor:GetRunSpeed()
                local reach=math.sqrt(c:CalcHitRangeSq(actor))
                if actor:IsNear(other,reach+speed) then return true end
                second={position=other:GetPosition(),reach=reach,speed=speed}
            else
                if other:IsNear(v,range) and (other:HasTag(profile.ally) or profile.ally=="hound" and other:HasTag("houndfriend")) then return true end
                if c.target==actor or c.target and c.target:HasTag("player") or other:HasTag("player") and c.target==v then return true end
                if not other:IsAsleep() and not (other.components.sleeper and other.components.sleeper:IsAsleep()) and
                    (other:HasAnyTag("hostile","monster","epic","frog","mosquito") or other.prefab=="beefalo" and other:HasTag("scarytoprey"))
                    and not actor.components.combat:IsAlly(other) and (actor:IsNear(other,12) or v:IsNear(other,12)) then return true end
            end
        end
    end
    return false,second,hazards
end

local function safeLeg(actor,a,b,second,hazards,walking)
    -- A timed WALKTO cannot take a detour. Screen each landing and
    -- segment before ranking directions, and recheck it during the step.
    -- A melee swing can stop short of the creature's centre.
    local nav=require("wicker_land_navigation")
    if walking and (require("wicker_keepout").Contains(b) or nav.BlockedSegment(a,b)) then return end
    local map=TheWorld.Map
    if not TheWorld.Pathfinder:IsClear(a.x,0,a.z,b.x,0,b.z,{ignorewalls=false,ignorecreep=false,allowocean=false}) then return end
    local distance=a:Dist(b)
    local steps=math.max(1,math.ceil(distance))
    local r=math.min(.5,actor:GetPhysicsRadius(.5))
    local travel=distance/Movement.Speed(actor)
    for i=0,steps do
        local x,z=a.x+(b.x-a.x)*i/steps,a.z+(b.z-a.z)*i/steps
        if second then
            local away=(x-second.position.x)^2+(z-second.position.z)^2
            if away<(second.reach+second.speed*(.85+travel*i/steps))^2 then return end
        end
        for _,hazard in ipairs(hazards or empty) do
            if (x-hazard.p.x)^2+(z-hazard.p.z)^2<hazard.r^2 then return end
        end
        if not map:IsAboveGroundAtPoint(x,0,z) or not map:IsAboveGroundAtPoint(x+r,0,z)
            or not map:IsAboveGroundAtPoint(x-r,0,z) or not map:IsAboveGroundAtPoint(x,0,z+r)
            or not map:IsAboveGroundAtPoint(x,0,z-r) or not map:IsPassableAtPoint(x,0,z)
            or nav.NearHole(map,Vector3(x,0,z)) then return end
    end
    return require("wicker_dark").WorkAccess(actor,nil,b)
end

local function retreatPoint(actor,v,profile,second,hazards)
    local a,b=actor:GetPosition(),v:GetPosition()
    local dx,dz=a.x-b.x,a.z-b.z
    local heading=math.atan2(dz,dx)
    local rotation=v.Transform:GetRotation()*math.pi/180
    local flags=v.sg.currentstate.name=="attack"
    local distance=a:Dist(b)
    local bite=math.sqrt(v.components.combat:CalcHitRangeSq(actor))
    local radius=bite+(profile.clearance or (profile.ally=="frog" and .65 or 1.3))+(flags and profile.lunge or 0)
    local best,score
    -- For normal attacks the game tests actual distance, even from behind.
    -- The werepig also moves forward during its lunge; avoid its projected
    -- landing point while gaining clearance from its current position.
    local advance=flags and profile.lunge or 0
    local nose=Vector3(b.x+math.cos(rotation)*advance,0,b.z-math.sin(rotation)*advance)
    for _,angle in ipairs({0,.7,-.7,1.15,-1.15}) do
        local direction=heading+angle
        local length=math.max(profile.step or (profile.ally=="frog" and 1.8 or 2.6),math.min(6,radius+.45-distance))
        local pt=Vector3(a.x+length*math.cos(direction),0,a.z+length*math.sin(direction))
        local increase=math.min(pt:Dist(nose)-a:Dist(nose),pt:Dist(b)-distance)
        if increase>1.1 and (not score or increase>score+.05) and safeLeg(actor,a,pt,second,hazards,true) then best,score=pt,increase end
    end
    return best,radius
end

local function opening(h,v,profile,kit)
    local c=v.components.combat
    local sg=v.sg
    if sg:HasStateTag("transform") or sg:HasStateTag("jumping") or sg.currentstate.name=="splat" then return 0 end
    local actor=h.actor
    local distance=math.sqrt(actor:GetDistanceSqToInst(v))
    local speed=Movement.Speed(actor)
    local travel=math.max(0,distance-kit.reach+.1)/speed
    if sg.currentstate.name=="attack" and sg:GetTimeInState()<profile.settled*FRAMES then
        if profile.ally~="frog" then return 0 end
        -- A frog stands still through its rapid tongue attack. Begin the
        -- return before frame 25 only if uninterrupted running would still
        -- enter its actual hit radius after that damage frame.
        local enter=(distance-math.sqrt(c:CalcHitRangeSq(actor))-.2)/speed
        if enter<=math.max(0,profile.hit*FRAMES-sg:GetTimeInState())+2*FRAMES then return 0 end
    end
    local swing=8*FRAMES
    if kit.dart then swing=swing+distance/math.max(1,kit.weapon.components.projectile.speed) end
    -- The cooldown renews at enemy attack onset, not at damage time. Even a
    -- frog with a one-second period must wind up a new 25-frame tongue attack.
    local nextImpact=c:GetCooldown()+profile.hit*FRAMES
    return nextImpact-travel-swing
end

local function leaving(h,v,kit)
    -- The mosquito brain runs away during its seven-second cooldown. Give a
    -- departing insect room; chasing at spear range would miss a moving target.
    if v.prefab~="mosquito" or v.sg.currentstate.name~="moving" or not v.components.combat:InCooldown() then return false end
    local dx,dz=v:GetPosition().x-h.actor:GetPosition().x,v:GetPosition().z-h.actor:GetPosition().z
    local distance=math.sqrt(dx*dx+dz*dz)
    local rotation=v.Transform:GetRotation()*math.pi/180
    return distance>kit.reach+.4 and dx*math.cos(rotation)-dz*math.sin(rotation)>.5*distance
end

local function arm(h,v,profile)
    local run=h.timedDuel
    if run and run.v==v then run.touched=GetTime();return run end
    if run then run.close() end
    run={v=v,touched=GetTime()}
    h.timedDuel=run
    local function changed(_,event)
        if h.timedDuel~=run or not h.actor:IsValid() or GetTime()-run.touched>8 then run.close();return end
        if not h.wakeForDecision then return end
        if event.statename=="attack" then
            h.wakeForDecision()
            if profile.ally=="frog" then
                v:DoTaskInTime(21*FRAMES,function()
                    if h.timedDuel==run and v:IsValid() and v.sg.currentstate.name=="attack" then h.wakeForDecision() end
                end)
            end
            v:DoTaskInTime(profile.settled*FRAMES,function()
                if h.timedDuel==run and v:IsValid() and v.sg.currentstate.name=="attack" then h.wakeForDecision() end
            end)
        end
    end
    function run.close()
        if h.timedDuel~=run then return end
        v:RemoveEventCallback("newstate",changed)
        v:RemoveEventCallback("onremove",run.close)
        h.actor:RemoveEventCallback("onremove",run.close)
        if run.wake then run.wake:Cancel() end
        h.timedDuel=nil
    end
    v:ListenForEvent("newstate",changed)
    v:ListenForEvent("onremove",run.close)
    h.actor:ListenForEvent("onremove",run.close)
    return run
end

-- Attack tags can persist into recovery (e.g. hound). Planning and
-- action validation must agree on when the hands are free to swap back.
local function canEquip(actor,v,profile)
    return not v.sg:HasStateTag("attack")
        or v.sg.currentstate.name=="attack" and v.sg:GetTimeInState()>=profile.settled*FRAMES
        or profile.ally=="frog" and actor:GetDistanceSqToInst(v)>(math.sqrt(v.components.combat:CalcHitRangeSq(actor))+.35)^2
end

function Timing.Assess(h,v,intent,gear)
    if not v or not v:IsValid() then return end
    local kind=Timing.Kind(v)
    local profile=profiles[kind]
    if not profile or not permissions(h,v,intent) then return end
    local crowded,second,hazards=nearCompany(h,v,profile)
    if crowded then return end
    local kit=gear(h,v,false,intent)
    if not kit then return end
    local actor=h.actor
    local here=actor:GetPosition()
    local retained=h.timedDuel
    local hit=retained and retained.v==v and retained.lastHit
    local exit,radius=retreatPoint(actor,v,profile,second,hazards)
    if not exit then return end
    local distance=here:Dist(v:GetPosition())
    local attacking=v.sg.currentstate.name=="attack"
    local moving=attacking and v.sg:GetTimeInState()<profile.settled*FRAMES
    -- A short dodge with a cane can finish while the same windup is
    -- still active. Stay just outside the mosquito instead of taking a
    -- second full step and missing the counter as it turns away.
    local withdrawing=hit and (kind~="mosquito" or distance<radius)
        and (here:DistSq(hit.position)<1.6^2 or distance<math.min(radius,hit.distance+1.5))
    local p={target=v,profile=profile,kit=kit,exit=exit}
    if withdrawing then p.stage,p.point="dodge",exit
    elseif leaving(h,v,kit) then
        -- The bug is already giving ground. Holding this safe position lets
        -- the next charge come to us without dragging a duel across the map.
        p.stage="wait"
    elseif kit.equip and canEquip(actor,v,profile) and distance>radius-.25 then p.stage,p.item="equip",kit.equip
    elseif not kit.equip and opening(h,v,profile,kit)>.23 and not actor.components.combat:InCooldown()
        and (distance>kit.reach or actor.components.combat:CanAttack(v))
        and safeLeg(actor,here,v:GetPosition(),second,hazards) then p.stage="strike"
    elseif moving and distance<radius+(kind=="mosquito" and 0 or .4) then p.stage,p.point="dodge",exit
    elseif (not moving or kind=="frog") and distance>radius+.8 then
        local shadow=v:GetPosition()+(here-v:GetPosition()):GetNormalized()*radius
        if not safeLeg(actor,here,shadow,second,hazards,true) then return end
        p.stage,p.point="approach",shadow
    elseif kit.equip and not moving and v.components.combat.target~=actor and canEquip(actor,v,profile) then p.stage,p.item="equip",kit.equip
    elseif distance<radius-.5 and not moving then p.stage,p.point="dodge",exit
    else p.stage="wait" end
    return p
end

function Timing.Work(h,v,intent,gear)
    local plan=Timing.Assess(h,v,intent,gear)
    if not plan then return false end
    local actor,p,profile=h.actor,plan.kit,plan.profile
    local run=arm(h,v,profile)
    if v.components.combat.target==actor then run.focused=GetTime() end
    if plan.stage~="dodge" then run.lastHit=nil end
    if plan.stage=="wait" then return false,"waiting beyond the native attack range for a counter",.2,"combat_cooldown" end
    local a
    if plan.point then
        if plan.stage=="dodge" then
            Movement.Equip(h,p.cane)
            local elapsed=v.sg:GetTimeInState()
            local distance=plan.point:Dist(actor:GetPosition())
            if v.sg.currentstate.name=="attack" and not run.lastHit and not profile.lunge
                and not actor.sg:HasStateTag("moving") and not actor.sg:HasStateTag("abouttoattack") then
                local delay=Movement.Delay(actor,distance,profile.hit*FRAMES-elapsed)
                if delay>0 and (h.reflex or h.wakeForDecision) then
                    Movement.Wait(h,run,"timedDuel",delay,true)
                    return false,"timing the dodge",FRAMES,"combat_cooldown"
                end
            end
            Movement.Trace(actor,"timed",v,elapsed,profile.hit*FRAMES,distance)
        end
        a=BufferedAction(actor,nil,ACTIONS.WALKTO,nil,plan.point)
        a.wickerStep=plan.stage=="dodge" and "DODGE_"..string.upper(profile.ally) or "APPROACH_"..string.upper(profile.ally)
    elseif plan.item and require("wicker_amulet").Is(plan.item) then return false
    elseif plan.item then
        local picker=actor.components.playeractionpicker
        a=h.findAction(picker:GetInventoryActions(plan.item,false),ACTIONS.EQUIP) or
            h.findAction(picker:GetInventoryActions(plan.item,true),ACTIONS.EQUIP)
    else a=BufferedAction(actor,v,ACTIONS.ATTACK) end
    if not a then return false end
    a.wickerDuelTarget=v
    local native=a.validfn
    a.validfn=function(act)
        if native and not native(act) or not permissions(h,v,intent) then return false end
        local crowded,second,hazards=nearCompany(h,v,profile)
        if crowded then return false end
        if plan.point then
            return (plan.stage=="dodge" or v.sg.currentstate.name~="attack" or profile.ally=="frog"
                and plan.point:Dist(v:GetPosition())>math.sqrt(v.components.combat:CalcHitRangeSq(actor))+.3)
                and safeLeg(actor,actor:GetPosition(),plan.point,second,hazards,true)
        end
        local live=gear(h,v,false,intent)
        if not live then return false end
        if plan.item then return live.equip==plan.item and canEquip(actor,v,profile) end
        return not live.equip and live.weapon==p.weapon and not leaving(h,v,live) and opening(h,v,profile,p)>0
            and safeLeg(actor,actor:GetPosition(),v:GetPosition(),second,hazards)
    end
    if a.action==ACTIONS.ATTACK then
        a.wickerEffect=false
        a.wickerCombat={target=v,weapon=p.weapon,dart=p.dart,pond=intent and intent.kind=="clear_pond",onConfirmed=function()
            run.lastHit={position=actor:GetPosition(),distance=math.sqrt(actor:GetDistanceSqToInst(v))}
        end}
    end
    h.submit(a)
    return true
end

return Timing
