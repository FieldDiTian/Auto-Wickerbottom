-- Duel director for profiled creatures (wicker_combat_profiles). The stock
-- attack stategraph, combat component and armor settle every hit; this module
-- only decides when to swing, when to step out and when to leave.
--
-- Reaction: the probe showed a dodge must begin within two frames of the
-- creature entering its attack state (hound, beefalo, deerclops all land at
-- four). The duel therefore listens to the creature's own newstate event and
-- runs the decision immediately through house.reflex, instead of waiting for
-- the next brain tick.
local Movement=require("wicker_combat_movement")
local Profiles=require("wicker_combat_profiles")
local Gear=require("wicker_combat_gear")
local Duel={}

local omit={"INLIMBO","FX","NOCLICK","playerghost"}
local MARGIN=.6         -- clearance past the threat radius at the end of a dodge
local EDGE=.6           -- closer than her reach minus this, she backs off to the edge
local Targets=require("wicker_combat_targets")

function Duel.Profile(v)
    local p=Profiles.Get(v)
    if p and not p.groupOnly then return p end
end

-- Enemies that are fighting her now, within reach of joining this duel.
-- Its own followers (a crystal warg's howl hounds) are part of this duel
-- (Duel.Minion), not a crowd that ends it.
local function contacts(actor,target)
    local p=actor:GetPosition()
    local n,others=0,{}
    for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,12,{"_combat"},omit)) do
        local c=v.components
        local own=Profiles.Own(target,v)
        if v~=actor and not own and c.combat and c.health and not c.health:IsDead() and (v==target or c.combat.target==actor) then
            n=n+1
            if v~=target then others[#others+1]=v end
        end
    end
    return n,others
end

local function passable(map,x,z)
    return map:IsAboveGroundAtPoint(x,0,z) and map:IsPassableAtPoint(x,0,z)
end

local function clearLeg(actor,a,b,avoid)
    local map=TheWorld.Map
    if not TheWorld.Pathfinder:IsClear(a.x,0,a.z,b.x,0,b.z,{ignorewalls=false,ignorecreep=false,allowocean=false}) then return false end
    -- The actuator walks only legs its land navigation accepts (footing off
    -- the shore, marked ground): a refused dodge stood her still through
    -- four dragonfly swings (duel round c1), the refusal cached for 16 s.
    local Nav=require("wicker_land_navigation")
    if require("wicker_keepout").Contains(b) or not Nav.Leg(actor,a,b) then return false end
    local distance=a:Dist(b)
    local steps=math.max(1,math.ceil(distance/.75))
    for i=1,steps do
        local x,z=a.x+(b.x-a.x)*i/steps,a.z+(b.z-a.z)*i/steps
        if not passable(map,x,z) then return false end
        for _,o in ipairs(avoid) do
            if (x-o.p.x)^2+(z-o.p.z)^2<o.r^2 then return false end
        end
    end
    return true
end

function Duel.ClearLeg(actor,a,b,avoid)
    return clearLeg(actor,a,b,avoid or {})
end

-- Where to stand when the windup starts: the nearest point outside the
-- creature's threat radius, straight back first (the game tests the plain
-- distance at the damage frame), then fanning out, avoiding other attackers.
-- Leave an arc move by the shortest way out: round the creature to beyond
-- its arc (and out of its short reach all round) or out past its radius,
-- whichever is nearer. From in front of a crystal warg the way round is
-- about half the walk out of its 12.5, and she stays in reach.
function Duel.OrbitPoint(actor,v,p,move,predict)
    local here,there=actor:GetPosition(),v:GetPosition()
    local facing,tracked
    if predict then
        -- Before its swing: it will face its target.
        local target=v.components.combat.target or actor
        facing=v:GetAngleToPoint(target.Transform:GetWorldPosition())
        tracked=target==actor and (move.turn or 0)>0
    else
        facing=Profiles.Facing(actor,v,move)
        tracked=Profiles.TracksHer(actor,v,move)
    end
    local reach=p.reach or 0
    local far=(move.radius or 0)+reach+MARGIN
    local near=(move.back or 0)+reach+MARGIN
    local limit=move.arc+25
    local function side(pt)
        return ((v:GetAngleToPoint(pt.x,0,pt.z)-facing)+180)%360-180
    end
    -- A swing that turns to follow her (an armored deerclops's first 16
    -- frames) undoes the way round: then only out past its radius (trials:
    -- circled at 6, it turned with her and its spikes hit her at 9).
    local function safe(pt)
        local d=pt:Dist(there)
        return d>=far or not tracked and d>=near and math.abs(side(pt))>=limit
    end
    local best,score
    for i=0,23 do
        local dir=i*math.pi/12
        local u=Vector3(math.cos(dir),0,math.sin(dir))
        local t=.5
        while t<=far+1 do
            local pt=here+u*t
            if safe(pt) then
                local goal=here+u*(t+.5)
                local s=t
                -- The side its sweep reaches first is reached about half a
                -- second sooner (a crystal warg: -45 at f20, +45 at loop f12),
                -- and each flame hit stops her walk: go the other way unless
                -- this one is far shorter.
                if move.first and side(goal)*move.first>0 then s=s+4 end
                if (not score or s<score) and clearLeg(actor,here,goal,{}) then best,score=goal,s end
                break
            end
            t=t+.5
        end
    end
    return best
end

function Duel.DodgePoint(actor,v,p,others)
    local here,there=actor:GetPosition(),v:GetPosition()
    local away=here-there
    local d=away:Length()
    local heading=d>.01 and math.atan2(away.z,away.x) or 0
    if p.aimed then
        -- An aim that chases her (bishop beam) is beaten by moving until the
        -- shot, not by distance: a sideways walk that lasts the windup.
        local left=Profiles.HitFrames(v,p)*FRAMES
        if Profiles.Danger(v,p) then left=math.max(0,left-Profiles.TimeInState(v)) end
        local length=math.max(1.5,actor.components.locomotor:GetRunSpeed()*(left+3*FRAMES))
        for _,angle in ipairs({1.57,-1.57,1.2,-1.2,2,-2,.8,-.8,0}) do
            local dir=heading+angle
            local goal=Vector3(here.x+math.cos(dir)*length,0,here.z+math.sin(dir)*length)
            if clearLeg(actor,here,goal,{}) then return goal end
        end
        return
    end
    local move=Profiles.Move(v,p)
    if p.orbit and move and move.arc then
        local goal=Duel.OrbitPoint(actor,v,p,move)
        if goal then return goal end
    end
    if move and move.lance then
        -- A lance lands at one spot: step out of that circle, round the
        -- creature, never straight back (trials: backing away from an
        -- armored deerclops walked her into the spot by its target).
        local px,pz=Profiles.LancePoint(actor,v,move)
        if not px and p.keep and move.fix then
            -- The throw tracks for one second. A long chord cuts through
            -- the chill zone, especially on foot. Size this first leg to
            -- reach the outside of the ring when the marker appears.
            local t=math.max(0,move.fix*FRAMES-Profiles.TimeInState(v))
            local walk=math.min(8,Movement.Speed(actor)*(t+2*FRAMES))
            local r=math.sqrt(p.keep*p.keep+walk*walk*.25)+.25
            local turn=2*math.asin(walk/(2*r))
            for _,side in ipairs({1,-1}) do
                local angle=heading+side*turn
                local goal=there+Vector3(math.cos(angle),0,math.sin(angle))*r
                if clearLeg(actor,here,goal,{}) then return goal end
            end
        end
        if not px then
            -- Still turning to her: it lands where she stands now.
            px,pz=here.x,here.z
        end
        local spot=Vector3(px,0,pz)
        local off=here-spot
        local base=off:LengthSq()>.01 and math.atan2(off.z,off.x) or heading+1.57
        local need=move.lance.r+MARGIN
        if p.keep then
            -- Round it on a circle within fire-staff reach of it, so the
            -- light after the second lance is a shot, not a walk (trial: the
            -- dodges ended 12-14 out, and each walk back in met the regrow,
            -- which puts the fire out: ten lights, no stagger).
            local R=math.max(p.keep,math.min(8,d))
            local fromSpot=Vector3(px-there.x,0,pz-there.z)
            local ref=fromSpot:LengthSq()>.01 and math.atan2(fromSpot.z,fromSpot.x) or heading
            -- The marker and her orbit are at different radii. Solve
            -- the triangle exactly to avoid an unnecessarily long arc.
            local r=math.max(.01,fromSpot:Length())
            local step=math.acos(math.max(-1,math.min(1,(R*R+r*r-need*need)/(2*R*r))))
            local best,bd
            for _,k in ipairs({1,-1,1.3,-1.3,1.6,-1.6}) do
                local t=ref+k*step
                local goal=there+Vector3(math.cos(t),0,math.sin(t))*R
                if goal:Dist(spot)>=need-.05 and goal:Dist(here)>.3 and clearLeg(actor,here,goal,{}) then
                    local dd=goal:Dist(here)
                    if not bd or dd<bd then best,bd=goal,dd end
                end
            end
            if best then
                local left=Profiles.Impact(v,p)-Profiles.TimeInState(v)-2*FRAMES
                -- If she cannot reach the orbit in time, take the shortest
                -- exit from the marked circle. Return to staff range later.
                if bd>Movement.Speed(actor)*left and off:LengthSq()>.01 then
                    local exit=spot+off:GetNormalized()*need
                    if exit:Dist(there)>=p.keep and clearLeg(actor,here,exit,{}) then return exit end
                end
                return best
            end
        end
        for _,angle in ipairs({0,.6,-.6,1.2,-1.2,1.8,-1.8}) do
            local dir=base+angle
            local goal=spot+Vector3(math.cos(dir),0,math.sin(dir))*need
            if goal:Dist(here)>.3 and clearLeg(actor,here,goal,{}) then return goal end
        end
        return
    end
    local clear=Profiles.ThreatRadius(actor,v,p)+MARGIN
    if p.slide then
        -- It keeps sliding through its swing (dragonfly): aim past the radius
        -- by the ground it covers in what is left of the windup, so the walk
        -- lasts until the damage frame.
        local left=Profiles.HitFrames(v,p)*FRAMES
        if Profiles.Danger(v,p) then left=math.max(0,left-Profiles.TimeInState(v)) end
        clear=clear+Duel.SlideSpeed(v)*left
        if Duel.SlideSpeed(v)<1 then clear=clear+.4 end
    end
    local avoid={}
    for _,o in ipairs(others or {}) do
        avoid[#avoid+1]={p=o:GetPosition(),r=math.sqrt(o.components.combat:CalcHitRangeSq(actor))+.5}
    end
    -- A move that travels in a straight line (a mossling's spin) is left by
    -- a side step.
    local fan=move and move.side and {1.57,-1.57,1.2,-1.2,2,-2,0} or {0,.5,-.5,1,-1,1.5,-1.5,2.2,-2.2}
    -- A lunging boss advances after every swing. Repeating the straight
    -- dodge pushed her 50 units in one minute, until no safe leg remained.
    -- Bend successive steps in the same direction on clear ground.
    if p.turnStep then table.insert(fan,1,p.turnStep) end
    for _,angle in ipairs(fan) do
        local dir=heading+angle
        local ux,uz=math.cos(dir),math.sin(dir)
        -- Solve |here + t*u - there| = clear for the step length t.
        local bx,bz=away.x,away.z
        local b=bx*ux+bz*uz
        local disc=b*b-(d*d-clear*clear)
        if disc>=0 then
            local t=math.max(.8,-b+math.sqrt(disc))
            local goal=Vector3(here.x+ux*t,0,here.z+uz*t)
            if (angle~=p.turnStep or t<=clear-d+.2) and clearLeg(actor,here,goal,avoid) then return goal end
        end
    end
end

-- Watch the creature's stategraph and decide in the same frame its windup
-- starts. A second wake just after the damage frame starts the counter.
local function watch(h,v,p)
    local run=h.duel
    if run and run.v==v then run.touched=GetTime();return run end
    if run then run.close() end
    run={v=v,p=p,touched=GetTime(),started=GetTime()}
    h.duel=run
    local actor=h.actor
    local function changed()
        if h.duel~=run or not actor:IsValid() or GetTime()-run.touched>6 then run.close();return end
        Profiles.Mark(v)
        if not Profiles.Danger(v,p) then return end
        local move=Profiles.Move(v,p)
        local reach=Profiles.ThreatRadius(actor,v,p)+1.5
        if TheWorld._wickerDuelTrace then
            print(string.format("[Wickerbot] DUEL windup %s state=%s t=%.3f d=%.2f near=%s",v.prefab,v.sg.currentstate.name,GetTime(),math.sqrt(actor:GetDistanceSqToInst(v)),tostring(actor:IsNear(v,reach))))
        end
        -- A disarm reaches her hands at any distance.
        if actor:IsNear(v,reach) or move and move.disarm then
            run.windups=(run.windups or 0)+1
            -- Windups aimed at her keep the chase alive while every one of
            -- them is dodged (wicker_survival's stalemate rule).
            actor._wickerWindupBy,actor._wickerWindupTime=v,GetTime()
            if h.reflex then h.reflex() elseif h.wakeForDecision then h.wakeForDecision() end
        end
        local wake=h.reflex or h.wakeForDecision
        -- The spot is fixed (an ice lance at f30): plan the rest of the way
        -- out from it at once, not when the first leg ends (trial: that leg
        -- ended at f40 inside the circle, too late to leave it).
        if move and move.fix and wake then
            v:DoTaskInTime((move.fix+1)*FRAMES,function()
                if h.duel==run and v:IsValid() and Profiles.Danger(v,p) then wake() end
            end)
        end
        if not p.multi and wake then
            local hit=Profiles.HitFrames(v,p)
            local state=v.sg.currentstate
            v:DoTaskInTime((hit+(p.recoveryFrames or 2)+1)*FRAMES,function()
                if h.duel~=run or not v:IsValid() then return end
                -- SGpig removes the attack tag at the damage frame.
                if Profiles.Recovering(v,p) or p.class=="kite" and v.sg.currentstate==state then wake() end
            end)
        end
    end
    function run.close()
        if h.duel~=run then return end
        if run.wake then run.wake:Cancel() run.wake=nil end
        v:RemoveEventCallback("newstate",changed)
        v:RemoveEventCallback("onremove",run.close)
        h.duel=nil
    end
    v:ListenForEvent("newstate",changed)
    v:ListenForEvent("onremove",run.close)
    return run
end

-- Can it hurt her from this state? A disarm takes her weapon, not health.
-- How long she leads a creature away from its idle herd before fighting
-- where she stands.
local LURE_SECONDS=20

local function threatening(v,p,actor)
    if not Profiles.Danger(v,p) or Profiles.Recovering(v,p) or actor and Profiles.AimedAway(actor,v,p) then return false end
    local move=Profiles.Move(v,p)
    return not (move and move.disarm)
end

-- Needs calming (p.calm) and is not asleep or falling asleep already.
local function calmable(v,p)
    if not p.calm or not p.calm(v) then return false end
    local sleeper=v.components.sleeper
    return sleeper~=nil and not sleeper:IsAsleep() and not (v.sg and v.sg.mem.sleeping)
end

-- The creature she is dueling, while it lies open (dizzy) and within a run.
-- The danger picture keeps it as the pursuer so the duel can reach it.
function Duel.Opening(h)
    local run=h and h.duel
    local v=run and run.v
    if not v or not v:IsValid() or not v.components.health or v.components.health:IsDead() then return end
    if GetTime()-run.touched>6 then return end
    if Profiles.Open(v,run.p) and h.actor:IsNear(v,40) then return v end
end

-- Its speed now: a swing started on the move keeps it (no Physics:Stop).
function Duel.SlideSpeed(v)
    if not v.Physics then return 0 end
    local vx,_,vz=v.Physics:GetVelocity()
    return math.sqrt(vx*vx+vz*vz)
end

-- Should this step be walked with the cane in hand? Yes when the time left in
-- the windup (all of it before it starts) is short of the walk at run speed.
-- Profiles that move during the attack (cane=true) always take it.
function Duel.NeedsCane(actor,v,p,kit,goal)
    local cane=kit.cane
    if not cane or actor.components.inventory:GetEquippedItem(EQUIPSLOTS.HANDS)==cane then return nil end
    -- The aimed dodge is sized to her current speed to last the windup.
    if p.aimed then return nil end
    if p.cane or p.class=="kite" then return cane end
    local left=Profiles.Impact(v,p)
    if Profiles.Danger(v,p) then left=left-Profiles.TimeInState(v) end
    local walk=actor:GetPosition():Dist(goal)/Movement.Speed(actor)+2*FRAMES
    if walk>left*.8 then return cane end
end

-- Can she leave it behind? Stock locomotor speeds, current modifiers included.
function Duel.Outruns(actor,v)
    -- A creature leashed to its home (a tallbird to its nest) gives up the
    -- chase: leaving works even against a faster one.
    local seeker=v.components.homeseeker
    if seeker and seeker.home and seeker.home:IsValid() then return true end
    local mine=actor.components.locomotor:GetRunSpeed()
    local loco=v.components.locomotor
    local theirs=loco and math.max(loco:GetRunSpeed(),loco.walkspeed or 0) or 0
    return mine>theirs*1.1
end

-- Expected health spent on this fight. Lock-class creatures never get to
-- attack once the swings start; the others leak the measured share of their
-- attacks through the dodge. One extra hit covers the opening approach.
function Duel.Estimate(p,kit,count,holdingCane)
    local hit=kit.armored or kit.hit
    if p.class=="lock" then
        local seconds=kit.hits*.45
        return hit*(1+(count-1)*math.ceil(seconds/3)),kit.hits
    end
    local openings=math.ceil(kit.hits/math.max(1,p.hpw or 1))
    -- Measured separately with a walking cane where it changes the outcome.
    local leak=holdingCane and p.caneLeak or p.leak or 0
    return hit*(1+openings*leak),openings
end

function Duel.Assess(h,v,p,kit)
    local actor=h.actor
    local health=actor.components.health
    local count,others=contacts(actor,v)
    -- Groups are a later phase. A pair of stun-lockable creatures is fine:
    -- the one being hit cannot attack, the other bites at its own pace.
    if count>(p.class=="lock" and 2 or 1) then return nil,"crowded" end
    local refused=p.refuse and p.refuse(v)
    if refused then return nil,refused end
    local loss=Duel.Estimate(p,kit,count,Movement.HoldingCane(actor))
    local fighting=h.duel and h.duel.v==v
    -- Enraged and she carries the cure: dodge until a quiet moment for it
    -- (Duel.Calm runs first each tick). One leak at 300 ends her, and it
    -- outruns her, so neither the swing nor the walk away is better.
    if calmable(v,p) and Gear.Calmer(h,math.sqrt(actor:GetDistanceSqToInst(v))) then
        local radius=Profiles.ThreatRadius(actor,v,p)
        if Profiles.Danger(v,p) and not Profiles.Recovering(v,p) and not Profiles.AimedAway(actor,v,p) and actor:IsNear(v,radius+.4) then
            local goal=Duel.DodgePoint(actor,v,p,others)
            if goal then return {stage="dodge",point=goal,cane=Duel.NeedsCane(actor,v,p,kit,goal)} end
        end
        -- Too slow a cure for the window at hand (the book): leave the reach
        -- of its next big move (the pound rings) so that move is the window.
        local ring=p.calmRadius
        if ring and not Profiles.Danger(v,p) and actor:IsNear(v,ring+1) then
            local here,there=actor:GetPosition(),v:GetPosition()
            local away=here-there
            if away:LengthSq()<.01 then away=Vector3(1,0,0) end
            local goal=there+away:GetNormalized()*(ring+2)
            if clearLeg(actor,here,goal,{}) then
                local held=actor.components.inventory:GetEquippedItem(EQUIPSLOTS.HANDS)
                return {stage="space",point=goal,cane=kit.cane and held~=kit.cane and kit.cane or nil}
            end
        end
        return {stage="wait",why="waiting for a quiet moment to calm it",delay=.1}
    end
    local floor=health.maxhealth*Targets.FLOOR
    -- Idle herd mates within call: one hit brings five more (a beefalo herd,
    -- frogs). Walk away instead while she can, unless she was sent for it.
    if not fighting and not Targets.Hunted(v) and Profiles.Recruits(v,p)>0 and Duel.Outruns(actor,v) then
        return nil,"recruits"
    end
    -- Forecast risk only before an unsolicited fight. The same 20% floor
    -- applies to a Guide order, a defensive post and a fight in progress.
    if health.currenthealth<=floor then return nil,"health floor" end
    if not fighting and not Targets.Hunted(v) and health.currenthealth-loss<floor and Duel.Outruns(actor,v) then
        return nil,"estimate"
    end
    local here,there=actor:GetPosition(),v:GetPosition()
    local distance=here:Dist(there)
    local radius=Profiles.ThreatRadius(actor,v,p)
    local danger=Profiles.Danger(v,p) and not Profiles.Recovering(v,p) and not Profiles.AimedAway(actor,v,p)
    local onHer=Profiles.OnHer(actor,v,p)
    local move=Profiles.Move(v,p)
    if move and move.disarm and danger then
        -- The disarm (moose honk) drops whatever she holds at its frame and
        -- deals no damage: empty the hands, close in meanwhile, and take the
        -- weapon back once the frame has passed (the post-frame wake).
        local held=actor.components.inventory:GetEquippedItem(EQUIPSLOTS.HANDS)
        if held then return {stage="unequip",item=held} end
        if distance>kit.reach then
            local away=here-there
            if away:LengthSq()<.01 then away=Vector3(1,0,0) end
            local goal=there+away:GetNormalized()*(kit.reach-.25)
            if clearLeg(actor,here,goal,{}) then return {stage="approach",point=goal} end
        end
        return {stage="wait",why="hands empty through its disarm",
            delay=math.max(FRAMES,(move.hit+2)*FRAMES-Profiles.TimeInState(v))}
    end
    if danger and p.class~="lock" then
        if distance<radius+.4 then
            local goal=Duel.DodgePoint(actor,v,p,others)
            if goal then return {stage="dodge",point=goal,cane=Duel.NeedsCane(actor,v,p,kit,goal)} end
            -- No clear ground to step to: trade only if the stun-lock holds.
            return nil,"cornered"
        end
        return {stage="wait",why="outside the attack radius during its windup",delay=.1}
    end
    if danger and p.class=="lock" and distance<radius+.4 and Profiles.TimeInState(v)<p.hit*FRAMES then
        -- Already winding up when she arrives: her hit lands first if she is
        -- in reach and the swing can still finish before its damage frame.
        local left=p.hit*FRAMES-Profiles.TimeInState(v)
        if distance>kit.reach or left<9*FRAMES then
            local goal=Duel.DodgePoint(actor,v,p,others)
            if goal then return {stage="dodge",point=goal,cane=Duel.NeedsCane(actor,v,p,kit,goal)} end
        end
    end
    -- Anticipate: its own attack cooldown (combat.lua RestartCooldown at
    -- StartAttack) says when the next windup can start. Inside its radius,
    -- leave before that moment if the step out would not fit in its windup,
    -- and never start a swing that the windup would cut off.
    local ready=v.components.combat.GetCooldown and v.components.combat:GetCooldown() or 0
    if p.slide and onHer and not danger and ready<1 then
        -- A sliding swing (dragonfly) keeps the speed it had at the windup:
        -- 6.5 when it chased her there (duel trace: her 7.5 with the cane
        -- gained 0.5 m and every swing landed), none when it stood. Near its
        -- next attack she holds her ground at reach, so the windup starts
        -- standing and the cane walk clears its 5.5 hit range.
        if actor.components.combat:GetWeapon()~=kit.weapon then return {stage="equip",item=kit.weapon} end
        if distance<kit.reach-EDGE and not actor.sg:HasStateTag("abouttoattack") then
            local away=here-there
            if away:LengthSq()<.01 then away=Vector3(1,0,0) end
            local goal=there+away:GetNormalized()*(kit.reach-.25)
            if clearLeg(actor,here,goal,{}) then return {stage="space",point=goal} end
        end
        if distance<kit.reach+.3 and not actor.components.combat:InCooldown() then return {stage="attack"} end
        if distance<kit.reach+.3 then
            return {stage="wait",why="holding ground for its sliding attack",delay=math.max(FRAMES,math.min(.1,actor.components.combat:GetCooldown()))}
        end
    end
    -- Ice spikes start hitting before the last one has spawned. Budget
    -- the approach, swing and exit together. A stagger is a free opening.
    local attack=p.moves and p.moves.attack
    if attack and attack.firstHit and not danger and v.components.combat.target==actor
        and not Profiles.Open(v,p) and not v.sg:HasStateTag("staggered") then
        local speed=Movement.Speed(actor)
        local reach=kit.reach-.25
        local safe=attack.radius+MARGIN-speed*(attack.firstHit-3)*FRAMES
        local close=math.max(0,distance-reach)/speed
        if safe>reach and ready<close+9*FRAMES+(safe-reach)/speed then
            if distance<safe then
                local away=here-there
                if away:LengthSq()<.01 then away=Vector3(1,0,0) end
                local goal=there+away:GetNormalized()*(safe+.5)
                if clearLeg(actor,here,goal,{}) then
                    return {stage="dodge",early=true,point=goal,cane=Duel.NeedsCane(actor,v,p,kit,goal)}
                end
            elseif distance<attack.radius+1 then
                return {stage="wait",why="keeping clearance for the first ice spikes",delay=.1}
            end
        end
    end
    if p.class~="lock" and not p.slide and onHer and not danger and ready>0 then
        local speed=Movement.Speed(actor)
        local out=math.max(0,radius+MARGIN-distance)/speed+2*FRAMES
        local next=p.orbit and p.moves and p.moves.attack
        if next and next.arc then
            local goal=Duel.OrbitPoint(actor,v,p,next,true)
            if goal then out=here:Dist(goal)/speed+2*FRAMES end
        end
        if distance<radius+.2 and out>p.hit*FRAMES and ready<out-p.hit*FRAMES+.15 then
            local goal=Duel.DodgePoint(actor,v,p,others)
            if goal then return {stage="dodge",point=goal,early=true,cane=Duel.NeedsCane(actor,v,p,kit,goal)} end
        end
        if ready<9*FRAMES and distance<radius+.2 and not actor.sg:HasStateTag("abouttoattack") then
            return {stage="wait",why="its next attack is due before her swing lands",delay=math.max(FRAMES,ready)}
        end
    end
    -- Idle herd mates within call of it and no outrunning them (a beefalo
    -- herd runs 7): no swing yet. Lead it away from them, dodging as usual,
    -- until a hit would call nobody (herd round b3: three beefalo joined
    -- every fight started beside the herd, one left her at 9 health).
    if p.recruits and v.components.combat.target==actor and not danger then
        local n,centre=Profiles.Recruits(v,p)
        local lure=h.duelLure
        if n>0 then
            if not lure or lure.v~=v then lure={v=v,since=GetTime()}; h.duelLure=lure end
            if GetTime()-lure.since<LURE_SECONDS then
                local away=here-centre
                if away:LengthSq()<.01 then away=here-there end
                if away:LengthSq()<.01 then away=Vector3(1,0,0) end
                local goal=here+away:GetNormalized()*6
                if clearLeg(actor,here,goal,{}) then
                    local held=actor.components.inventory:GetEquippedItem(EQUIPSLOTS.HANDS)
                    return {stage="lure",point=goal,cane=kit.cane and held~=kit.cane and kit.cane or nil}
                end
            end
        end
    end
    -- Beside an arc move she is out of its arc, not out of its reach all
    -- round: no closer until it has struck (trials: circling an armored
    -- deerclops, she walked back in during the swing and its spikes all
    -- round hit her).
    local swing=Profiles.Move(v,p)
    if swing and swing.back and Profiles.Danger(v,p) and not Profiles.Recovering(v,p)
        and distance>=swing.back+(p.reach or 0) and not (swing.strike and Profiles.OutsideArc(actor,v,swing)) then
        return {stage="wait",why="beside its swing",delay=.1}
    end
    -- Gear changes are instant; inside its recovery they are safe too.
    local calm=not threatening(v,p,actor) or distance>radius+.5
    if kit.armor and calm then return {stage="equip",item=kit.armor} end
    -- Pigs and merms turn away during cooldown. Let them come to her.
    -- Walk in only after the last damage frame, while the return swing
    -- still fits. Starting an attack on the inbound leg locks her in place.
    if p.class=="kite" and v.components.combat.target==actor then
        if kit.weapon~=actor.components.combat:GetWeapon() then return {stage="equip",item=kit.weapon} end
        local travel=math.max(0,distance-kit.reach)/Movement.Speed(actor)
        local moving=v.sg:HasStateTag("moving")
        if ready<travel+.55 or distance>math.max(radius+.95,kit.reach+1.5)
            or moving then
            return {stage="wait",why="waiting for its approach",delay=.15}
        end
        local c=actor.components.combat
        if c:InCooldown() then
            return {stage="wait",why="native attack cooldown",delay=math.max(FRAMES,c:GetCooldown())}
        end
        return {stage="attack",counter=true}
    end
    -- Far from its reach (back from a dodge, or after a dizzy mossling) she
    -- covers the ground with the cane and swaps to the weapon at the edge.
    if kit.cane and distance>kit.reach+2 and not threatening(v,p,actor) and not actor.sg:HasStateTag("abouttoattack") then
        local away=here-there
        if away:LengthSq()<.01 then away=Vector3(1,0,0) end
        local goal=there+away:GetNormalized()*(kit.reach-.25)
        if clearLeg(actor,here,goal,{}) then
            local held=actor.components.inventory:GetEquippedItem(EQUIPSLOTS.HANDS)
            return {stage="approach",point=goal,cane=held~=kit.cane and kit.cane or nil}
        end
    end
    if kit.weapon~=actor.components.combat:GetWeapon() and calm then return {stage="equip",item=kit.weapon} end
    local combat=actor.components.combat
    -- (Against a slider the step stays inside its attack range: it does not
    -- set it moving. From 1.9 m, touching it, not even the cane clears 5.5.)
    if p.class~="lock" and distance<kit.reach-EDGE and not actor.sg:HasStateTag("abouttoattack") then
        -- Fight from the edge of her reach, also while her own swing
        -- recharges: a creature that walks into her (tallbird trials: 1 m
        -- apart at the windup) leaves no time to step out of a 3.5 m radius.
        local away=here-there
        if away:LengthSq()<.01 then away=Vector3(1,0,0) end
        local goal=there+away:GetNormalized()*(kit.reach-.25)
        if clearLeg(actor,here,goal,{}) then return {stage="space",point=goal} end
    end
    if combat:InCooldown() then
        -- Re-plan often: the creature keeps moving while she waits.
        return {stage="wait",why="native attack cooldown",delay=math.min(.1,math.max(FRAMES,combat:GetCooldown()))}
    end
    return {stage="attack"}
end

-- Put an enraged creature to sleep (p.calm) when it cannot land a hit
-- before the flute or the book takes effect: no windup, and its attack
-- recharging or it too far to reach her in that time. A plain action, so
-- the fire escape calls it too (wicker_combat_response.Fire).
-- A calm under way (she is reading or playing): nothing may replace it, not
-- a dodge, a fire walk, or a danger switch between survive tasks (the
-- observation's combatCommitted; robot/tasks dangerExempt). A switch from
-- the fire task to the pursuit task cancelled a read mid-way and the
-- dragonfly killed her (round c2).
-- A boss she is not fighting (beyond the leash, or the estimate said no)
-- can still reach her post: dodge its moves all the same. An armored
-- deerclops's ice lance lands 6-14 ahead from 13 away and hits for 130.
function Duel.Guard(h,v)
    local p=Duel.Profile(v)
    if not p or not v:IsValid() or v.components.health:IsDead() then return false end
    local actor=h.actor
    watch(h,v,p)
    -- A sweep at someone else due soon: round to beyond its arc beforehand.
    local due=p.flank and p.flank(v) and p.moves[p.flankMove]
    local target=v.components.combat.target
    if due and target and target~=actor and actor:IsNear(v,due.radius+1) then
        local goal=Duel.OrbitPoint(actor,v,p,due,true)
        if goal and goal:Dist(actor:GetPosition())>.6 then
            local a=BufferedAction(actor,nil,ACTIONS.WALKTO,nil,goal)
            a.wickerStep="DUEL_KEEP_OFF"
            a.wickerDuelTarget=v
            local issued=GetTime()
            -- Once it starts, its own facing decides the way out.
            a.validfn=function() return v:IsValid() and GetTime()-issued<1 and not v.sg:HasStateTag("attack") end
            h.submit(a)
            return true
        end
    end
    if not Profiles.Danger(v,p) or Profiles.Recovering(v,p) or Profiles.AimedAway(actor,v,p) then return false end
    if not actor:IsNear(v,Profiles.ThreatRadius(actor,v,p)+.4) then return false end
    local move=Profiles.Move(v,p)
    local tracking=move and move.fix and Profiles.TracksHer(actor,v,move)
    local cane=Gear.Cane(h)
    if tracking then Movement.Equip(h,cane) end
    local point=Duel.DodgePoint(actor,v,p)
    if not point then return false end
    if not tracking then Movement.Equip(h,Duel.NeedsCane(actor,v,p,{cane=cane},point)) end
    Movement.Trace(actor,"guard",v,Profiles.TimeInState(v),Profiles.Impact(v,p),point:Dist(actor:GetPosition()))
    local a=BufferedAction(actor,nil,ACTIONS.WALKTO,nil,point)
    a.wickerStep="DUEL_DODGE"
    a.wickerDuelTarget=v
    a.validfn=function()
        return v:IsValid() and Profiles.Danger(v,p) and not Profiles.Recovering(v,p)
            and (not tracking or Profiles.TimeInState(v)<(move.fix+1)*FRAMES)
    end
    print(string.format("[Wickerbot] DUEL guard %s state=%s d=%.1f",v.prefab,v.sg.currentstate.name,math.sqrt(actor:GetDistanceSqToInst(v))))
    h.submit(a)
    return true
end

-- A boss fought only in its openings (p.only: an armored deerclops's aura
-- slows her to 4.4 and freezes her, and its spikes then land): until then
-- she stays p.keep from it, out of the aura and the spike cone.
-- Before a sweep at the player (a crystal warg's flame), wait behind it,
-- across from its target and within her reach: the flame snaps its facing
-- to its target at the start and holds it.
-- A task parked on combat_cooldown resumes only on a tick: ask for one
-- (trial: parked beside an armored deerclops through a dozen lance rounds,
-- never lighting it). The reflex tick also lifts that park (wicker_brain).
local function askTick(h,run,delay)
    local wake=h.reflex or h.wakeForDecision
    if wake and run and not run.wake then
        run.wake=h.actor:DoTaskInTime(delay,function()
            run.wake=nil
            if h.duel==run then wake() end
        end)
    end
end

function Duel.Flank(h,v,p,reach)
    if not (p.flank and p.flank(v)) then return false end
    local actor=h.actor
    local target=v.components.combat.target
    if target==actor then
        -- At her it will face her: no swing that could still be under way
        -- when it starts (a swing cannot be cut short: hugging it at 1.5,
        -- the first flames caught her), and stand off its reach all round,
        -- ready to go round it the moment it does.
        -- Beyond its bite as well (the bite at f11 caught her waiting at 3.4).
        local due=p.moves[p.flankMove]
        local bite=math.sqrt(v.components.combat:CalcHitRangeSq(actor))
        local ring=math.max(due and due.back or 2,bite)+MARGIN+.4
        local here,there=actor:GetPosition(),v:GetPosition()
        local off=here-there
        -- Once its next attack can only be the flame, she holds and lets it
        -- come: stepping off each time it closed in, the warg chased her
        -- for seconds before every flame (trials: 115-180 such steps, 17-34
        -- swings on it in 300 s). Only hugging it does she step off.
        local ready=p.flankReady and p.flankReady(v)
        if off:Length()<(ready and ring-1.5 or ring) then
            if off:LengthSq()<.01 then off=Vector3(1,0,0) end
            local goal=there+off:GetNormalized()*(ring+.3)
            if clearLeg(actor,here,goal,{}) then
                if TheWorld._wickerDuelTrace then
                    local t=v.components.timer
                    print(string.format("[Wickerbot] DUEL flankoff t=%.2f left=%s state=%s d=%.1f ring=%.1f",GetTime(),tostring(t and t:GetTimeLeft("flamethrower_cd")),v.sg.currentstate.name,off:Length(),ring))
                end
                local a=BufferedAction(actor,nil,ACTIONS.WALKTO,nil,goal)
                a.wickerStep="DUEL_FLANK"
                a.wickerDuelTarget=v
                a.validfn=function() return v:IsValid() and not v.sg:HasStateTag("attack") end
                h.submit(a)
                return true
            end
        end
        askTick(h,watch(h,v,p),.1)
        if TheWorld._wickerDuelTrace then
            local t=v.components.timer
            print(string.format("[Wickerbot] DUEL flamedue t=%.2f left=%s state=%s d=%.1f",GetTime(),tostring(t and t:GetTimeLeft("flamethrower_cd")),v.sg.currentstate.name,math.sqrt(actor:GetDistanceSqToInst(v))))
        end
        return false,"its flame is due",.1,"combat_cooldown"
    end
    if not (target and target:IsValid()) then return false end
    local there=v:GetPosition()
    local back=there-target:GetPosition()
    if back:LengthSq()<.01 then return false end
    back=back:GetNormalized()
    local here=actor:GetPosition()
    local off=here-there
    if off:LengthSq()>.01 and off:GetNormalized():Dot(back)>math.cos(math.rad(50)) and off:Length()<reach+1 then return false end
    local r=math.max(reach-.25,v:GetPhysicsRadius(0)+1)
    local goal=there+back*r
    if not clearLeg(actor,here,goal,{}) then return false end
    local a=BufferedAction(actor,nil,ACTIONS.WALKTO,nil,goal)
    a.wickerStep="DUEL_FLANK"
    a.wickerDuelTarget=v
    local issued=GetTime()
    a.validfn=function() return v:IsValid() and GetTime()-issued<1 and not v.sg:HasStateTag("attack") end
    h.submit(a)
    return true
end

-- Its followers on her or on a player (a crystal warg's howl hounds: a
-- few every 15 s, 150 health, bites stun a walk): struck down between its
-- own moves, one at a time, while it is not swinging at her. Those on her
-- first (assist trials: hounds bit the player 55-75 times while she kept
-- to the warg). Only one already within her reach: they run in to bite,
-- and a walk to one is often across its cold fire, which the route
-- planner refuses (trial: 46 tries, one kill, "no walkable land route").
function Duel.Minion(h,v,kit)
    local actor=h.actor
    local best,bs
    for _,f in ipairs(Profiles.Minions(v)) do
        local c=f:IsValid() and f.components.combat
        if c and f.components.health and not f.components.health:IsDead() and c.target then
            local d=math.sqrt(actor:GetDistanceSqToInst(f))
            local s
            local reach=math.sqrt(actor.components.combat:CalcAttackRangeSq(f))
            local inReach=d<=reach+.3
            -- A hound bites from 3, outside her sword's 2.5: on her, it is
            -- struck from a step off (trials: 70 of 98 bites with her
            -- standing, the hound just out of her reach).
            if c.target==actor and d<=reach+2 then s=d
            elseif inReach and c.target:HasTag("player") then s=d+10 end
            if s and (not bs or s<bs) then best,bs=f,s end
        end
    end
    if not best then return false end
    local c=actor.components.combat
    -- With the duel weapon only (not the fire staff left in hand after a light).
    if c:InCooldown() or c:GetWeapon()~=kit.weapon then return false end
    local p=Duel.Profile(v)
    local a=BufferedAction(actor,best,ACTIONS.ATTACK)
    a.wickerStep="DUEL_MINION"
    a.wickerDuelTarget=v
    a.validfn=function()
        return best:IsValid() and not best.components.health:IsDead()
            and not (Profiles.Danger(v,p) and not Profiles.AimedAway(actor,v,p))
    end
    h.submit(a)
    return true
end

-- A healing salve or honey poultice (healer: 20 / 30) in a gap of the
-- fight (docs/COMBAT_DESIGN.md 6.7: it takes about a second): as soon as
-- one heals in full, or at any size below 35%. The gap: its move cannot
-- reach her, it cannot start one on her within that second (in cooldown,
-- or out of its reach and run), no flame at her is due, and, above 35%,
-- no other bite on her is ready within reach. Alone against a crystal
-- warg and its hounds she lost about a health a second and died at 15-25
-- swings of the 47 it takes; waiting for a gap free of hounds as well,
-- she died with four bandages (trials hd10).
local HEAL_TIME=1.2
function Duel.Heal(h,v,p)
    local actor=h.actor
    local health=actor.components.health
    if not (health and health.maxhealth and health.currenthealth) then return false end
    local inv=actor.components.inventory
    if not (inv and inv.FindItems) then return false end
    local missing=health.maxhealth-health.currenthealth
    local low=health.currenthealth<health.maxhealth*.35
    local item,best
    for _,i in ipairs(inv:FindItems(function(i) return i.components.healer~=nil end)) do
        local n=i.components.healer.health or 0
        -- The biggest that is not wasted, else the smallest.
        local s=n<=missing and n or -n
        if not best or s>best then item,best=i,s end
    end
    if not item or best<0 and not low or actor.sg:HasStateTag("busy") then return false end
    if threatening(v,p,actor) then return false end
    local combat=v.components.combat
    if p.flank and p.flank(v) and combat.target==actor then return false end
    local loco=v.components.locomotor
    local speed=loco and loco:GetRunSpeed() or 0
    local reach=math.sqrt(combat:CalcHitRangeSq(actor))+speed*HEAL_TIME
    local idle=combat:InCooldown() and combat:GetCooldown()>HEAL_TIME
    if combat.target==actor and actor:IsNear(v,reach) and not idle then return false end
    local p0=actor:GetPosition()
    for _,o in ipairs(TheSim:FindEntities(p0.x,0,p0.z,12,{"_combat"},omit)) do
        local c=o.components
        if not low and o~=v and o~=actor and c.combat and c.combat.target==actor and c.health and not c.health:IsDead()
            and not (c.combat:InCooldown() and c.combat:GetCooldown()>HEAL_TIME)
            and actor:IsNear(o,math.sqrt(c.combat:CalcHitRangeSq(actor))+2) then return false end
    end
    if item.prefab=="spidergland" then
        if require("wicker_meals").TryHealingDish(h,health.maxhealth,true) then return true end
        -- Keep the gland if a meal can be made when the fight ends.
        if h.materialHome and require("wicker_meals").HomeHealing(h,missing) then return false end
    end
    local a=BufferedAction(actor,actor,ACTIONS.HEAL,item)
    a.wickerStep="DUEL_HEAL"
    a.wickerDuelTarget=v
    print(string.format("[Wickerbot] DUEL heal %s item=%s hp=%.0f",v.prefab,item.prefab,health.currenthealth))
    h.submit(a)
    return true
end

function Duel.KeepOff(h,v,p,keep)
    local actor=h.actor
    local run=watch(h,v,p)
    if actor:IsNear(v,keep) then
        local here,there=actor:GetPosition(),v:GetPosition()
        local away=here-there
        if away:LengthSq()<.01 then away=Vector3(1,0,0) end
        for _,turn in ipairs({0,.6,-.6,1.2,-1.2}) do
            local dir=math.atan2(away.z,away.x)+turn
            local goal=there+Vector3(math.cos(dir),0,math.sin(dir))*(keep+1.5)
            if clearLeg(actor,here,goal,{}) then
                local a=BufferedAction(actor,nil,ACTIONS.WALKTO,nil,goal)
                a.wickerStep="DUEL_KEEP_OFF"
                a.wickerDuelTarget=v
                a.validfn=function() return v:IsValid() and not threatening(v,p,actor) end
                h.submit(a)
                return true
            end
        end
    end
    -- Wait on the ring just outside, not back at her post: the light is due
    -- within about a second of the second lance (a trial shot from 20 away
    -- never arrived in time).
    if not actor:IsNear(v,keep+3) then
        local here,there=actor:GetPosition(),v:GetPosition()
        local away=here-there
        -- Beside it, off the line to its target: its lances land there.
        local target=v.components.combat.target
        if target and target~=actor and target:IsValid() then
            local t=target:GetPosition()-there
            if t:LengthSq()>.01 then
                local side=Vector3(-t.z,0,t.x)
                if side:Dot(away)<0 then side=-side end
                away=side
            end
        end
        local goal=there+away:GetNormalized()*(keep+1)
        if clearLeg(actor,here,goal,{}) then
            local a=BufferedAction(actor,nil,ACTIONS.WALKTO,nil,goal)
            a.wickerStep="DUEL_HOVER"
            a.wickerDuelTarget=v
            local issued=GetTime()
            a.validfn=function() return v:IsValid() and GetTime()-issued<1 end
            h.submit(a)
            return true
        end
    end
    askTick(h,run,.25)
    return false,"waiting for its opening",.25,"combat_cooldown"
end

-- Set it alight while its weak spot is open (p.ignite): a fire staff from
-- its range, else a torch (ACTIONS.LIGHT) from beside it, outside its moves.
function Duel.Ignite(h,v,p)
    if not (p.ignite and p.ignite(v)) then return false end
    local actor=h.actor
    if threatening(v,p,actor) then return false end
    local inv=actor.components.inventory
    local function charged(i)
        return i~=nil and i.prefab=="firestaff" and i.components.finiteuses~=nil and i.components.finiteuses:GetUses()>0
    end
    -- FindItem skips the hands: once equipped the staff is found there.
    local held=inv:GetEquippedItem(EQUIPSLOTS.HANDS)
    local staff=charged(held) and held or inv:FindItem(charged)
    local a
    if staff then
        if inv:GetEquippedItem(EQUIPSLOTS.HANDS)~=staff then
            -- Instant, in this frame: a separate step lost the staff to the
            -- walking cane before the shot (trial: 19 equips, no shot).
            local picker=actor.components.playeractionpicker
            local equip=h.findAction(picker:GetInventoryActions(staff,false),ACTIONS.EQUIP)
                or h.findAction(picker:GetInventoryActions(staff,true),ACTIONS.EQUIP)
            if not equip then return false end
            actor:PushBufferedAction(equip)
        end
        a=BufferedAction(actor,v,ACTIONS.ATTACK)
        a.wickerStep="IGNITE_SHOT"
    else
        local torch=inv:FindItem(function(i) return i.components.lighter~=nil end)
            or inv:GetEquippedItem(EQUIPSLOTS.HANDS)
        if not (torch and torch.components.lighter) then return false end
        -- A torch lights from beside it: not through a freezing ring (a
        -- trial walked in, slowed, and froze to death there).
        if p.keep and not actor:IsNear(v,3) and v.sg.mem.circle~=nil then return false end
        a=BufferedAction(actor,v,ACTIONS.LIGHT,torch)
        a.wickerStep="IGNITE_LIGHT"
    end
    a.wickerDuelTarget=v
    a.validfn=function() return v:IsValid() and p.ignite(v) and not threatening(v,p,actor) end
    print(string.format("[Wickerbot] DUEL ignite %s step=%s d=%.1f",v.prefab,a.wickerStep,math.sqrt(actor:GetDistanceSqToInst(v))))
    h.submit(a)
    return true
end

function Duel.Committed(h)
    local c=h and h.duelCalm
    if not c or GetTime()>c.untilTime then return false end
    local sg=h.actor.sg
    return sg~=nil and sg:HasStateTag("busy"),c.untilTime-GetTime()
end

-- An enraged creature she can calm, close enough to matter: the fight, not
-- the fire walk, holds her until the calm (round c6: hit twice on the fire
-- escape while the dragonfly was enraged).
function Duel.NeedsCalm(h,v)
    local p=v and v:IsValid() and Duel.Profile(v)
    if not p or not calmable(v,p) or not h.actor:IsNear(v,12) then return false end
    return Gear.Calmer(h,math.sqrt(h.actor:GetDistanceSqToInst(v)))~=nil
end

function Duel.Calm(h,v)
    local p=v and v:IsValid() and Duel.Profile(v)
    if not p or not calmable(v,p) then return false end
    local actor=h.actor
    if actor.sg and actor.sg:HasStateTag("busy") then return false end
    local d=math.sqrt(actor:GetDistanceSqToInst(v))
    local item,busy,verb=Gear.Calmer(h,d)
    if not item then return false end
    if Profiles.Danger(v,p) and not Profiles.Recovering(v,p) then return false end
    local combat=v.components.combat
    local ready=combat.GetCooldown and combat:GetCooldown() or 0
    local loco=v.components.locomotor
    local speed=loco and math.max(loco:GetRunSpeed(),loco.walkspeed or 0) or 0
    local reach=Profiles.ThreatRadius(actor,v,p)
    -- Its first damage: the attack may start once its cooldown has run and it
    -- is in reach, and lands p.hit frames later; a measured no-attack state
    -- (the enrage animation) may hold it longer. A hit before the effect
    -- frame cancels the read (SGwilson "attacked" -> hit state).
    local quiet=math.max(ready,math.max(0,d-reach)/math.max(1,speed))+p.hit*FRAMES
    local window=p.calmWindow and p.calmWindow(v,d)
    if window then quiet=math.max(quiet,window) end
    local need=busy+.15
    if quiet<need then
        if TheWorld._wickerDuelTrace then
            print(string.format("[Wickerbot] DUEL calm-wait %s with=%s d=%.1f quiet=%.2f need=%.2f state=%s",v.prefab,item.prefab,d,quiet,need,v.sg.currentstate.name))
        end
        return false
    end
    local picker=actor.components.playeractionpicker
    local a=h.findAction(picker:GetInventoryActions(item,false),verb)
        or h.findAction(picker:GetInventoryActions(item,true),verb)
    if not a then return false end
    a.wickerStep="DUEL_CALM"
    a.wickerDuelTarget=v
    h.duelCalm={v=v,untilTime=GetTime()+busy+.3}
    print(string.format("[Wickerbot] DUEL calm %s with=%s t=%.3f d=%.1f quiet=%.2f state=%s hp=%.0f",v.prefab,item.prefab,GetTime(),d,quiet,v.sg.currentstate.name,actor.components.health.currenthealth))
    h.submit(a)
    return true
end

function Duel.Work(h,v,kitFor)
    local p=Duel.Profile(v)
    if not p then return false end
    local busy,left=Duel.Committed(h)
    if busy then return false,"calming it",math.max(FRAMES,left),"combat_cooldown" end
    if Duel.Calm(h,v) then return true end
    if Duel.Heal(h,v,p) then return true end
    if Duel.Ignite(h,v,p) then return true end
    -- Groggy from its ice (0.6 speed for about 10 s), she cannot outwalk
    -- its spikes: off its reach until it wears off, unless it is staggered
    -- (trials: four of six runs began losing with a spike from 2.3 that
    -- caught her at 7-8, walking 4.4 with the cane in hand).
    local slowed=p.keep and h.actor:HasTag("groggy") and not (v.sg and v.sg:HasStateTag("staggered"))
    if p.only and not p.only(v) or slowed then
        -- Kept off, its moves still reach her: alone with it, every lance
        -- is aimed at her (trials: waiting on the ring she took six lances
        -- in a row, each freezing her for the next, dead in 30 s).
        if Duel.Guard(h,v) then return true end
        return Duel.KeepOff(h,v,p,p.keep)
    end
    local kit,refusal=kitFor(h,v,p)
    if not kit then
        if TheWorld._wickerDuelTrace then print("[Wickerbot] DUEL nokit "..v.prefab.." "..tostring(refusal)) end
        if h.duel and h.duel.v==v then h.duel.close() end
        return false,refusal or "no kit"
    end
    -- A hound in reach is struck whenever the boss's move cannot reach her
    -- (beside its flame, it is its own swing she waits out: trials took
    -- 11-25 bites standing there). With its flame at her due, only from
    -- off its bite: the first flame is 20 frames away, a swing about 12.
    local actor=h.actor
    if not threatening(v,p,actor) then
        local due=p.flank and p.flank(v) and v.components.combat.target==actor
        local bite=due and math.sqrt(v.components.combat:CalcHitRangeSq(actor))+MARGIN
        if not (due and actor:IsNear(v,bite)) and Duel.Minion(h,v,kit) then return true end
    end
    if not Profiles.Danger(v,p) then
        local flanked,why,delay,signal=Duel.Flank(h,v,p,kit.reach)
        if flanked or signal then return flanked,why,delay,signal end
    end
    local plan,why=Duel.Assess(h,v,p,kit)
    if TheWorld._wickerDuelTrace then
        print(string.format("[Wickerbot] DUEL plan %s t=%.3f stage=%s why=%s danger=%s",v.prefab,GetTime(),plan and plan.stage or "-",tostring(plan and plan.why or why),tostring(Profiles.Danger(v,p))))
    end
    if not plan then
        if h.duel and h.duel.v==v then
            print(string.format("[Wickerbot] DUEL leave %s reason=%s hp=%.0f",v.prefab,tostring(why),h.actor.components.health.currenthealth))
            h.duel.close()
        elseif h.duelDeclined~=v then
            print(string.format("[Wickerbot] DUEL decline %s reason=%s hp=%.0f",v.prefab,tostring(why),h.actor.components.health.currenthealth))
        end
        h.duelDeclined=v
        return false,why or "duel declined"
    end
    h.duelDeclined=nil
    local run=watch(h,v,p)
    local actor=h.actor
    if plan.stage=="wait" then
        -- A parked task only resumes on the next tick: ask for one when the
        -- wait ends, or the creature closes in during a whole brain period.
        Movement.Wait(h,run,"duel",plan.delay)
        return false,plan.why,plan.delay,"combat_cooldown"
    end
    local a
    if plan.stage=="dodge" then
        local move=Profiles.Move(v,p)
        if Movement.Equip(h,plan.cane) then
            run.canes=(run.canes or 0)+1
            if move and move.fix then plan.point=Duel.DodgePoint(actor,v,p) or plan.point end
        end
        local distance=plan.point:Dist(actor:GetPosition())
        local elapsed,impact=Profiles.TimeInState(v),Profiles.Impact(v,p)
        -- A stationary melee windup leaves room for a timed step. Begin
        -- immediately for a pre-emptive exit, moving hitbox or aimed shot.
        if not plan.early and not (p.slide or p.aimed or p.multi or Profiles.Move(v,p) or p.states or p.boss)
            and not actor.sg:HasStateTag("moving") and not actor.sg:HasStateTag("abouttoattack") then
            local delay=Movement.Delay(actor,distance,impact-elapsed)
            if delay>0 and (h.reflex or h.wakeForDecision) then
                Movement.Wait(h,run,"duel",delay,true)
                return false,"timing the dodge",FRAMES,"combat_cooldown"
            end
        end
        Movement.Trace(actor,plan.early and "early" or "duel",v,elapsed,impact,distance)
        a=BufferedAction(actor,nil,ACTIONS.WALKTO,nil,plan.point)
        a.wickerStep="DUEL_DODGE"
        run.dodges=(run.dodges or 0)+1
        print(string.format("[Wickerbot] DUEL dodge %s windup=%.3fs damage=%.3fs cane=%s",v.prefab,Profiles.TimeInState(v),Profiles.HitFrames(v,p)*FRAMES,tostring(Movement.HoldingCane(actor))))
        local early=plan.early
        local tracked=move and move.fix and Profiles.TracksHer(actor,v,move)
        a.validfn=function()
            if not v:IsValid() then return false end
            -- An early step ends at the windup: the reflex tick re-aims the
            -- dodge from where both of them stand by then.
            if early then return not threatening(v,p,actor) end
            if tracked and Profiles.TimeInState(v)>=(move.fix+1)*FRAMES then return false end
            return Profiles.Danger(v,p) and not Profiles.Recovering(v,p)
        end
    elseif plan.stage=="unequip" then
        local picker=actor.components.playeractionpicker
        a=h.findAction(picker:GetInventoryActions(plan.item,false),ACTIONS.UNEQUIP)
            or h.findAction(picker:GetInventoryActions(plan.item,true),ACTIONS.UNEQUIP)
            or BufferedAction(actor,nil,ACTIONS.UNEQUIP,plan.item)
        a.wickerStep="DUEL_UNEQUIP"
        run.unequips=(run.unequips or 0)+1
    elseif plan.stage=="approach" then
        Movement.Equip(h,plan.cane)
        a=BufferedAction(actor,nil,ACTIONS.WALKTO,nil,plan.point)
        a.wickerStep="DUEL_APPROACH"
        -- Re-aimed often: the creature moves while she closes in.
        local issued=GetTime()
        a.validfn=function()
            return v:IsValid() and not threatening(v,p,actor) and GetTime()-issued<.35
        end
    elseif plan.stage=="lure" then
        Movement.Equip(h,plan.cane)
        a=BufferedAction(actor,nil,ACTIONS.WALKTO,nil,plan.point)
        a.wickerStep="DUEL_LURE"
        -- Short legs: a windup replaces the walk with the dodge at once.
        local issued=GetTime()
        a.validfn=function()
            return v:IsValid() and not Profiles.Danger(v,p) and GetTime()-issued<.5
        end
    elseif plan.stage=="space" then
        Movement.Equip(h,plan.cane)
        a=BufferedAction(actor,nil,ACTIONS.WALKTO,nil,plan.point)
        a.wickerStep="DUEL_SPACE"
        -- The edge moves with the creature (probe "space" mode re-aimed every
        -- frame); a reflex tick at its windup replaces this walk at once.
        local issued=GetTime()
        a.validfn=function()
            return v:IsValid() and not Profiles.Danger(v,p) and GetTime()-issued<.35
        end
    elseif plan.stage=="equip" then
        if require("wicker_amulet").Is(plan.item) then return false end
        local picker=actor.components.playeractionpicker
        a=h.findAction(picker:GetInventoryActions(plan.item,false),ACTIONS.EQUIP)
            or h.findAction(picker:GetInventoryActions(plan.item,true),ACTIONS.EQUIP)
        if not a then return false end
        a.wickerStep="DUEL_EQUIP"
    else
        a=BufferedAction(actor,v,ACTIONS.ATTACK)
        a.wickerStep="DUEL_STRIKE"
        a.wickerEffect=false
        a.wickerCombat={target=v,weapon=kit.weapon}
        local native=a.validfn
        a.validfn=function(act)
            if native and not native(act) then return false end
            if not v:IsValid() or v.components.health:IsDead() then return false end
            -- A windup that starts while she walks in or swings cancels the
            -- strike; the reflex tick then replaces it with the dodge.
            -- Beside the warg's flame, out of its arc, the swing is the point
            -- (move.strike: planar damage in the loop staggers it).
            local move=Profiles.Move(v,p)
            local beside=move and move.strike and Profiles.AimedAway(actor,v,p)
            if p.class~="lock" and Profiles.Danger(v,p) and not Profiles.Recovering(v,p) and not beside then return false end
            if plan.counter and (v.components.combat:GetCooldown()<.15
                or v.sg:HasStateTag("moving") and not actor.sg:HasStateTag("abouttoattack")
                or not actor:IsNear(v,math.max(kit.reach+1.5,Profiles.ThreatRadius(actor,v,p)+.95))) then return false end
            return actor.components.combat:GetWeapon()==kit.weapon
        end
    end
    a.wickerDuelTarget=v
    h.submit(a)
    return true
end

function Duel.Release(h,v)
    if h.duel and (not v or h.duel.v==v) then h.duel.close() end
end

return Duel
