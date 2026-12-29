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
local function Shadow() return require("wicker_combat_shadow") end
local function Queen() return require("wicker_combat_queen") end
local function Varg() return require("wicker_combat_varg") end
local Duel={}

local omit={"INLIMBO","FX","NOCLICK","playerghost"}
Duel.DUE_SECONDS=.5 -- held after its cooldown is out, for the attack to begin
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
        local own=Profiles.Own(target,v) or Profiles.PackIntruder(actor,target,v)
            or v.prefab=="antlion" and Profiles.FrozenHunt(actor,v,target)
        if v~=actor and not own and c.combat and c.health and not c.health:IsDead() and (v==target or c.combat.target==actor) then
            if v==target or not Profiles.SanityHorror(actor,target,v) then n=n+1 end
            if v~=target then others[#others+1]=v end
        end
    end
    return n,others
end

local function passable(map,x,z)
    return map:IsAboveGroundAtPoint(x,0,z) and map:IsPassableAtPoint(x,0,z)
end

-- A storm she cannot see through leaves her two fifths of her speed. Backing
-- away from a Deerclops into a moon storm, she took 15 of its blows there and
-- died; three replays that stayed outside won the same fight almost unhurt (SV1).
local function slowStorm(actor)
    local storms=TheWorld.net and TheWorld.net.components and TheWorld.net.components.moonstorms
    if not storms or not storms.GetMoonstormNodes or not next(storms:GetMoonstormNodes()) then return end
    local c=actor.components
    if c.playervision and (c.playervision:HasGoggleVision() or c.playervision:HasGhostVision())
        or c.rider and c.rider:IsRiding() then return end
    return storms
end

-- How far it is from here to the storm's edge. It slows her only well inside,
-- so a fight at its rim still has full speed to lose.
local function stormDepth(storms,q)
    if not storms:IsPointInMoonstorm(q) then return 0 end
    for r=3,30,3 do
        for i=0,11 do
            local t=i*math.pi/6
            local x,z=q.x+math.cos(t)*r,q.z+math.sin(t)*r
            if passable(TheWorld.Map,x,z) and not storms:IsPointInMoonstorm(Vector3(x,0,z)) then return r end
        end
    end
    return 33
end

-- The slow ground, a little before the game's own line.
local function slowGround(storms,q)
    return stormDepth(storms,q)>(TUNING.SANDSTORM_FULLY_ENTERED_DEPTH or 20)*(TUNING.SANDSTORM_FULL_LEVEL or .7)-3
end

local function clearLeg(actor,a,b,avoid)
    if not Gear.BlastPath(actor,a,b) then return false end
    local storms=slowStorm(actor)
    if storms and slowGround(storms,b) and not slowGround(storms,a) then return false end
    local map=TheWorld.Map
    local fissures
    if map.IsPointInWagPunkArenaAndBarrierIsUp and map:IsPointInWagPunkArenaAndBarrierIsUp(a.x,0,a.z) then
        if not map:IsPointInWagPunkArena(b.x,0,b.z) then return false end
        local util=require("prefabs/wagboss_util")
        if util.HasFissure(util.TileCoordsToId(map:GetTileCoordsAtPoint(b.x,0,b.z))) then return false end
        if not util.HasFissure(util.TileCoordsToId(map:GetTileCoordsAtPoint(a.x,0,a.z))) then fissures=util end
    end
    -- A knockback from the last floor tile can leave the actor outside
    -- the walkable square. Keep a margin even on the generic fallback.
    if map.IsPointInCharlieBossArena and map:IsPointInCharlieBossArena(a.x,0,a.z) then
        local x,z=map:GetCharlieBossArenaCenterXZ()
        if x and math.max(math.abs(b.x-x),math.abs(b.z-z))>14 then return false end
    end
    if not require("wicker_land_navigation").Clear(a,b,{ignorewalls=false,ignorecreep=false,allowocean=false}) then return false end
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
        if fissures and fissures.HasFissure(fissures.TileCoordsToId(map:GetTileCoordsAtPoint(x,0,z))) then return false end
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
    -- SGshrouden clips the portal rectangle to a circle. At mid-range
    -- the round end is closer than either side. Once outside, run a
    -- tangent so the next chord never re-enters a live punch.
    if move.box and not predict then
        local theta=-facing*math.pi/180
        local forward=Vector3(math.cos(theta),0,math.sin(theta))
        local across=Vector3(-forward.z,0,forward.x)
        local rel=here-there
        local lateral=rel:Dot(across)
        if lateral<0 then across=-across end
        local d=rel:Length()
        if move.cap and d>5 and rel:Dot(forward)>0 then
            local outward=rel/d
            local tangent=Vector3(-outward.z,0,outward.x)
            if tangent:Dot(across)<0 then tangent=-tangent end
            local need=math.max(0,move.cap-d)
            if need==0 or need<move.box+.65-math.abs(lateral) then
                for _,sign in ipairs({1,-1}) do
                    local sidestep=need>0 and 1.5 or 6
                    local goal=here+outward*need+tangent*sidestep*sign
                    if clearLeg(actor,here,goal,{}) then return goal end
                end
                if need>0 then
                    local goal=there+outward*move.cap
                    if clearLeg(actor,here,goal,{}) then return goal end
                end
            end
        end
        if rel:Dot(forward)>0 and math.abs(lateral)<move.box+1 then
            for _,sign in ipairs({1,-1}) do
                local goal=there+forward*rel:Dot(forward)+across*(move.box+1.5)*sign
                if clearLeg(actor,here,goal,{}) then return goal end
            end
        end
    end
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

-- SGalterguardian_phase3 stores the point at f21. Keep the two
-- repeated blasts away from the approach corridor. The sweep follows a
-- fixed arc around the boss; once locked, its inside is safe. The beam
-- has rays at 0 and +/-36 degrees, so leave the entire fan on one side.
local function laserExit(actor,v,move,here,there)
    local fixed=v.sg.statemem and v.sg.statemem.target_pos
    local delta=(fixed or here)-there
    local range=delta:Length()
    if range<.1 then return end
    local outward=delta/range
    local side=Vector3(-outward.z,0,outward.x)
    if (here-there):Dot(side)<0 then side=-side end
    if move.laser=="arc" then
        -- Three concentric arcs at R, R+4.5 and (when R>4.75)
        -- R-4.5. Bait a short radius and cross the angular edge before
        -- it reaches her. Running inward from R=8 crosses the inner arc.
        if not fixed then
            local goal=there+outward*3
            if clearLeg(actor,here,goal,{}) then return goal end
        else
            for _,sign in ipairs({1,-1}) do
                local goal=there+outward*math.max(0,range-3)+side*sign*5
                if clearLeg(actor,here,goal,{}) then return goal end
            end
        end
    else
        for _,sign in ipairs({1,-1}) do
            local goal
            if not fixed then
                goal=there+outward*2.5+side*sign*2
            else
                local step=range>7 and 4 or 2
                goal=there+outward*math.max(0,range-step)+side*sign*5
            end
            if clearLeg(actor,here,goal,{}) then return goal end
        end
    end
end

-- A flying Eye may stop above water. Prefer an angle that restores
-- line of sight, then a shoreline leg that actually closes the gap.
-- Never repeat a radial retreat while the Eye is taunting.
function Duel.EyeRejoin(actor,v)
    local here,there=actor:GetPosition(),v:GetPosition()
    local dist=here:Dist(there)
    local heading=math.atan2(there.z-here.z,there.x-here.x)
    local caps=actor.components.locomotor.pathcaps or {}
    local best,score
    for _,length in ipairs({6,3,1.5}) do
        for _,turn in ipairs({0,.52,-.52,1,-1,1.57,-1.57}) do
            local angle=heading+turn
            local goal=here+Vector3(math.cos(angle),0,math.sin(angle))*length
            local gap=goal:Dist(there)
            if gap>=2 and gap<=dist+1 and clearLeg(actor,here,goal,{}) then
                local sight=TheWorld.Pathfinder:IsClear(goal.x,0,goal.z,there.x,0,there.z,caps)
                local value=gap+(sight and 0 or 20)
                if (sight or gap<dist-.5) and (not score or value<score) then
                    best,score=goal,value
                end
            end
        end
    end
    return best
end

function Duel.NearRod(actor)
    local p=actor:GetPosition()
    local best,distance
    for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,50,{"lightningrod"},omit)) do
        if v.prefab=="lightning_rod" and v:IsValid() then
            local d=p:Dist(v:GetPosition())
            if not distance or d<distance then best,distance=v:GetPosition(),d end
        end
    end
    return best
end

-- Spend only the spare length of the original step on turning.
-- Both ice-spike exits use the same registered site, never a world scan.
local function fireExit(actor,v,here,away,d,clear,extra,avoid,spacing)
    if v.prefab~="deerclops" or d<=.01 or d>=clear then return end
    local s=TheWorld.components and TheWorld.components.wicker_survivor
    local q=s and s._raidQuestions and s._raidQuestions.deerclops
    if not q or q.actor~=actor or q.choice~="solo" or q.foe~=v
        or s.moveOrder or s.playerOrder or s.follow or s.standby then return end
    local post=require("wicker_raid").LitSite(q.site) and q.site:GetPosition() or q.rally
    if not post then return end
    local offset=post-here
    local out=away:GetNormalized()
    if out.x*offset.x+out.z*offset.z>=.94*offset:Length() then return end
    local radial=clear-d
    local side=math.sqrt(extra*(2*radial+extra))
    if out.x*offset.z<out.z*offset.x then side=-side end
    -- A spacing step must end inside weapon reach, unlike a dodge.
    if spacing then
        local tangent=math.sqrt(clear*clear-d*d)
        side=math.max(-tangent,math.min(tangent,side))
        radial=math.sqrt(clear*clear-side*side)-d
    end
    local goal=here+out*radial+Vector3(-out.z,0,out.x)*side
    if clearLeg(actor,here,goal,avoid) then return goal end
end

-- With the straight way out blocked, the first open leg can run half round
-- the attacker and never leave its reach in time (Deerclops: 7.9 away at the
-- first spike, 9.5 needed). Then take the leg that is farthest off by then,
-- even one that stops short of the obstacle.
local function hastyExit(actor,v,p,here,there,goal,reach,avoid)
    if not Profiles.Danger(v,p) then return end
    local run=Movement.Speed(actor)*math.max(0,Profiles.Impact(v,p)-Profiles.TimeInState(v))
    local function gap(pt)
        local leg=pt-here
        local length=leg:Length()
        if length<.01 then return here:Dist(there) end
        return (here+leg*(math.min(run,length)/length)):Dist(there)
    end
    local far=gap(goal)
    if far>=reach then return end
    local best
    local away=here-there
    local heading=away:LengthSq()>.0001 and math.atan2(away.z,away.x) or 0
    for i=0,6 do
        for _,sign in ipairs(i==0 and {1} or {1,-1}) do
            local dir=heading+sign*i*.25
            for _,part in ipairs({1,.8,.6}) do
                local pt=here+Vector3(math.cos(dir),0,math.sin(dir))*(math.max(run,1.5)*part)
                local d=gap(pt)
                if d<=far+.2 then break end
                if clearLeg(actor,here,pt,avoid) then
                    if d>=reach then return pt end
                    best,far=pt,d
                    break
                end
            end
        end
    end
    return best
end

-- No leg clears the whole reach of Deerclops: she used to stand still for it.
-- Its spikes fill 35 degrees either side of its facing out to 8 and only 3 all
-- round; its laser is a line. Take the reachable spot farthest from those.
local function deerclopsGap(actor,v,p,here,there)
    if v.prefab~="deerclops" or not Profiles.Danger(v,p) or Profiles.Recovering(v,p) then return end
    local move=Profiles.Move(v,p)
    if not move or not move.radius then return end
    local left=Profiles.Impact(v,p)-Profiles.TimeInState(v)
    local run=Movement.Speed(actor)*math.max(0,left)
    if run<.5 then return end
    local theta=-Profiles.Facing(actor,v,move)*math.pi/180
    local fx,fz=math.cos(theta),math.sin(theta)
    local function gap(pt)
        local dx,dz=pt.x-there.x,pt.z-there.z
        local r=math.sqrt(dx*dx+dz*dz)
        local ahead,across=dx*fx+dz*fz,math.abs(dz*fx-dx*fz)
        if move.beam then return math.max(r-move.radius,ahead>0 and across-move.beam or r-move.beam) end
        local angle=math.atan2(across,ahead)-.61
        local beside=angle>=math.pi/2 and r or r*math.sin(angle)
        return math.max(r-move.radius,math.min(beside-1.2,r-4.2))
    end
    v._wickerCorneredAt=GetTime()
    local best,far=nil,gap(here)+.3
    for i=0,15 do
        local dir=i*math.pi/8
        for _,part in ipairs({1,.7,.4}) do
            local pt=Vector3(here.x+math.cos(dir)*run*part,0,here.z+math.sin(dir)*run*part)
            local d=math.min(gap(pt),1)
            if d>far and clearLeg(actor,here,pt,{}) then best,far=pt,d end
        end
    end
    return best
end

-- Where she must stand before the next swing begins, so that the rest of the
-- way out fits in its windup. A winter laser reaches farther than the swipe.
local function clearanceFor(actor,v,p,ready)
    local attack=p.moves and p.moves.attack
    if v.haslaserbeam and p.moves and p.moves.laserbeam then
        local timer=v.components.timer
        local remaining=timer and timer:GetTimeLeft("laserbeam_cd") or 0
        if remaining<=math.max(0,ready)+2*FRAMES then attack=p.moves.laserbeam end
    end
    if not attack or attack.lanes or not attack.firstHit or not attack.radius then return end
    return attack.radius+MARGIN-Movement.Speed(actor)*(attack.firstHit-3)*FRAMES,attack
end

-- The way to that distance: straight back, else the nearest open bearing,
-- else as far as the ground allows.
local function spaceLeg(actor,here,there,safe)
    local away=here-there
    local d=away:Length()
    local heading=d>.01 and math.atan2(away.z,away.x) or 0
    for _,r in ipairs({safe+.5,safe-1.5,safe-3}) do
        if r<d+.8 then break end
        for _,angle in ipairs({0,.4,-.4,.8,-.8,1.2,-1.2,1.6,-1.6}) do
            local ux,uz=math.cos(heading+angle),math.sin(heading+angle)
            local b=away.x*ux+away.z*uz
            local t=-b+math.sqrt(b*b-d*d+r*r)
            local goal=Vector3(here.x+ux*t,0,here.z+uz*t)
            if clearLeg(actor,here,goal,{}) then return goal end
        end
    end
end

function Duel.DodgePoint(actor,v,p,others)
    local here,there=actor:GetPosition(),v:GetPosition()
    local away=here-there
    local d=away:Length()
    local heading=d>.01 and math.atan2(away.z,away.x) or 0
    local chase=Profiles.Move(v,p)
    if p.queen and chase and chase.lanes then
        local exit=Shadow().QueenExit(actor,v,Duel.ClearLeg)
        if exit then return exit end
    end
    if v.prefab=="shrouden" and chase and chase.chase then
        local lane=Shadow().Lane(actor,v,Duel.ClearLeg)
        if lane then return lane end
    end
    if chase and chase.sand and d>.01 then
        -- The point is marked on frame 3. A chord keeps her inside the
        -- sand wall, close enough to punish the cast before it eats.
        local r=math.max(4.5,math.min(6,d))
        for _,angle in ipairs({1.5,-1.5,1.25,-1.25,1,-1}) do
            local goal=there+Vector3(math.cos(heading+angle),0,math.sin(heading+angle))*r
            if clearLeg(actor,here,goal,{}) then return goal end
        end
    end
    if chase and chase.laser then
        local goal=laserExit(actor,v,chase,here,there)
        if goal then return goal end
    end
    chase=chase and chase.chase and chase or nil
    if p.aimed or chase then
        -- An aim that chases her (bishop beam) is beaten by moving until the
        -- shot, not by distance: a sideways walk that lasts the windup.
        -- A chasing move (move.chase) gives its own walk: move.run seconds
        -- from the state's start, sideways, or straight away (move.away:
        -- the Umbral Abomination surfacing where she stood).
        -- move.hold: stand until then and break late. A dash that turns
        -- after her until it launches (Celestial Scion, f54-f62) follows
        -- an early walk: hit at 4 range 9 times while walking sideways.
        -- Close in (under move.far), the dash reaches her before she can
        -- turn it (fixture: held at 5-7 range, hit every dash): back off
        -- through the hold instead.
        if chase and chase.hold and Profiles.TimeInState(v)<chase.hold then
            actor._wickerChaseSide=nil
            local away=here-v:GetPosition()
            local d=away:Length()
            if chase.far and d<chase.far and d>.01 then
                away=away/d
                for _,a in ipairs({0,.5,-.5,1,-1}) do
                    local c,s=math.cos(a),math.sin(a)
                    local dir=Vector3(away.x*c-away.z*s,0,away.x*s+away.z*c)
                    local goal=here+dir*(chase.far-d+2)
                    if clearLeg(actor,here,goal,{}) then return goal end
                end
            end
            return Vector3(here.x,0,here.z)
        end
        local left=Profiles.HitFrames(v,p)*FRAMES
        if chase and chase.run then left=chase.run end
        if Profiles.Danger(v,p) then left=math.max(0,left-Profiles.TimeInState(v)) end
        -- At most 14 per leg (re-planned as she goes): a 6.5 s run-away
        -- asked for a 49-long clear leg, found none, and she stood
        -- "cornered" while the spin hit her seven times.
        local length=math.min(14,math.max(1.5,actor.components.locomotor:GetRunSpeed()*(left+3*FRAMES)))
        -- Keep turning the same way: a reversed walk crosses back through
        -- the line it is aimed along.
        local fan=chase and chase.away and {0,.4,-.4,.8,-.8,1.2,-1.2,1.57,-1.57,2,-2} or {1.57,-1.57,1.2,-1.2,2,-2,.8,-.8,0}
        if chase and not chase.away and actor._wickerChaseSide then fan={actor._wickerChaseSide*1.57,actor._wickerChaseSide*1.2,actor._wickerChaseSide*2,-actor._wickerChaseSide*1.57,0} end
        -- Choose the side nearer the landing area before the Eye
        -- acquires a new lane. Never reverse in the middle of a dash.
        if v.prefab=="eyeofterror" and v._wickerDuelOrigin and v.sg.currentstate.name=="charge_pre"
            and Profiles.TimeInState(v)<3*FRAMES then
            local offset=v._wickerDuelOrigin-here
            if offset:LengthSq()>12*12 then
                local side=(away.x*offset.z-away.z*offset.x)>=0 and 1 or -1
                fan={side*1.57,side*1.2,side*2,-side*1.57,0}
            end
        end
        -- Repeated straight retreats carried the fight 217 units from
        -- the altar and into a dead end. Turn gently toward open ground
        -- when there is clearance. Keep full radial speed at close range.
        if p.steer and chase and chase.away then
            local home=v._wickerDuelOrigin
            local offset=home and home-here
            if offset and offset:LengthSq()>18*18 and d>11 then
                local sign=(away.x*offset.z-away.z*offset.x)>=0 and 1 or -1
                local turn=d>14 and .8 or .4
                fan={sign*turn,0,-sign*turn,sign*1.2,-sign*1.2,1.57,-1.57,2,-2}
            end
        end
        local fallback
        for _,angle in ipairs(fan) do
            local dir=heading+angle
            local goal=Vector3(here.x+math.cos(dir)*length,0,here.z+math.sin(dir)*length)
            if clearLeg(actor,here,goal,{}) then
                if chase and not chase.away then actor._wickerChaseSide=angle>0 and 1 or angle<0 and -1 or nil end
                if v.prefab~="alterguardian_phase2" or not chase or not chase.away
                    or not require("wicker_combat_champion").SlickLeg(actor,here,goal) then
                    -- A reversal on dry ground runs straight into the spin.
                    if fallback and math.abs(angle)>1 then return fallback end
                    return goal
                end
                fallback=fallback or goal
            end
        end
        return fallback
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
    if move and move.beam and not Profiles.TracksHer(actor,v,move) and Profiles.TimeInState(v)<=move.hit*FRAMES then
        -- Its line is fixed and runs outward faster than she does: cross
        -- its edge by the nearer side. The walk outlasts the last pulse.
        local theta=-Profiles.Facing(actor,v,move)*math.pi/180
        local across=Vector3(-math.sin(theta),0,math.cos(theta))
        local lateral=away:Dot(across)
        local sign=lateral<0 and -1 or 1
        for _,side in ipairs({sign,-sign}) do
            for _,past in ipairs({2.4,MARGIN}) do
                local step=math.max(.8,move.beam+past-side*lateral)
                local goal=here+across*(side*step)
                if clearLeg(actor,here,goal,{}) then return goal end
            end
        end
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
    local turn=p.turnStep
    local exit=fireExit(actor,v,here,away,d,clear,.2,avoid)
    -- The bend toward her fire is longer than the straight way out. Late in a
    -- swing it kept her among the spikes, and killed her twice.
    if exit then return hastyExit(actor,v,p,here,there,exit,clear-MARGIN,avoid) or exit end
    if v.prefab=="moose" and d>.01 then
        local rod=Duel.NearRod(actor)
        if rod and rod:DistSq(here)>12^2 then
            local offset=rod-here
            if away.x*offset.x+away.z*offset.z<.94*d*offset:Length() then
                turn=away.x*offset.z-away.z*offset.x>=0 and .46 or -.46
            end
        end
    end
    if turn then table.insert(fan,1,turn) end
    -- On a storm's slow ground, a way that leads no deeper comes first.
    local storms=slowStorm(actor)
    local depth=storms and slowGround(storms,here) and stormDepth(storms,here) or nil
    for pass=depth and 1 or 2,2 do
        if pass==2 then depth=nil end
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
                if (angle~=turn or t<=clear-d+.2) and (not depth or stormDepth(storms,goal)<=depth) and clearLeg(actor,here,goal,avoid) then
                    return not turn and not p.slide and not (move and move.side)
                        and hastyExit(actor,v,p,here,there,goal,clear-MARGIN,avoid) or goal
                end
            end
        end
    end
    return deerclopsGap(actor,v,p,here,there)
end

-- Watch the creature's stategraph and decide in the same frame its windup
-- starts. A second wake just after the damage frame starts the counter.
local function watch(h,v,p)
    local run=h.duel
    if run and run.v==v then run.touched=GetTime();return run end
    if run then run.close() end
    run={v=v,p=p,touched=GetTime(),started=GetTime()}
    if p.steer and not v._wickerDuelOrigin then v._wickerDuelOrigin=v:GetPosition() end
    h.duel=run
    local actor=h.actor
    local function changed()
        if h.duel~=run or not actor:IsValid() or GetTime()-run.touched>6 then run.close();return end
        Profiles.Mark(v)
        if v.prefab=="mossling" and Profiles.Open(v,p) then
            if h.reflex then h.reflex() elseif h.wakeForDecision then h.wakeForDecision() end
            return
        end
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
            -- Damage from a flying bomb can enter a new boss state during
            -- ComplexProjectile:OnUpdate. Do not switch the equipment stack
            -- inside that update. Recheck the live fight on the next frame.
            if (v.prefab=="shrouden" or p.queen) and Gear.BombPending(actor) and h.reflex then
                actor:DoTaskInTime(FRAMES,function()
                    if h.duel==run and v:IsValid() and actor:IsValid() then h.reflex() end
                end)
            elseif h.reflex then h.reflex()
            elseif h.wakeForDecision then h.wakeForDecision() end
        end
        local wake=h.reflex or h.wakeForDecision
        -- The spot is fixed (an ice lance at f30): plan the rest of the way
        -- out from it at once, not when the first leg ends (trial: that leg
        -- ended at f40 inside the circle, too late to leave it).
        -- A radial retreat is still in flight when the Scion starts
        -- accelerating. Break the walk and aim across the dash at f57.
        if wake and v.prefab=="shrouden" and move==p.moves.attack_loop then
            -- The frame-zero portal decision may follow the newstate event.
            v:DoTaskInTime(2*FRAMES,function()
                if h.duel==run and v:IsValid() and actor:IsValid() and Shadow().MouthVolley(actor,v) then wake() end
            end)
        end
        if wake and v.prefab=="shrouden" and move==p.moves.teleport_loop and v.IsInArena and v:IsInArena() then
            local mem=v.sg.statemem
            local function checkBrakes()
                if h.duel~=run or not v:IsValid() or not actor:IsValid() or v.sg.statemem~=mem
                    or Profiles.Move(v,p)~=move or mem.targetpos then return end
                if Shadow().Braking(actor,v) then
                    h.brakeAt=GetTime()
                    wake()
                elseif (mem.t or 0)<2.86 then
                    v:DoTaskInTime(FRAMES,checkBrakes)
                end
            end
            if mem then v:DoTaskInTime(.9,checkBrakes) end
        end
        if move and move.hold and wake then
            v:DoTaskInTime(move.hold,function()
                if h.duel==run and v:IsValid() and Profiles.Move(v,p)==move then wake() end
            end)
        end
        if move and move.boostAfter and move.boostAfter>0 and wake then
            v:DoTaskInTime((move.boostAfter+1)*FRAMES,function()
                if h.duel==run and v:IsValid() and Profiles.Move(v,p)==move then wake() end
            end)
        end
        -- The swipe stops turning at f16. A cornered dodge picks its side then.
        if wake and v.prefab=="deerclops" and move==p.moves.attack then
            v:DoTaskInTime(17*FRAMES,function()
                if h.duel==run and v:IsValid() and Profiles.Move(v,p)==move and GetTime()-(v._wickerCorneredAt or -9)<1 then wake() end
            end)
        end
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
        if run.snap then
            run.snap:Cancel() run.snap=nil
            if run.snaps then print(string.format("[Wickerbot] SNAP_ARMOR boss=%s count=%d seconds=%.0f",v.prefab,run.snaps,GetTime()-run.started)) end
        end
        if run.glow then
            run.glow:Cancel() run.glow=nil
            if run.glows then print(string.format("[Wickerbot] NIGHT_TORCH boss=%s count=%d",v.prefab,run.glows)) end
        end
        v:RemoveEventCallback("newstate",changed)
        v:RemoveEventCallback("onremove",run.close)
        h.duel=nil
    end
    v:ListenForEvent("newstate",changed)
    v:ListenForEvent("onremove",run.close)
    if p.snap and actor.DoPeriodicTask then
        run.snap=actor:DoPeriodicTask(FRAMES,function()
            if h.duel~=run or not v:IsValid() or v.components.health:IsDead() or actor.components.health:IsDead()
                or GetTime()-run.touched>6 then run.snapping=false return end
            Movement.Snap(h,v,p,run,Profiles)
        end)
    end
    if actor.DoPeriodicTask then
        run.glow=actor:DoPeriodicTask(FRAMES,function()
            if h.duel~=run or not v:IsValid() or v.components.health:IsDead() or actor.components.health:IsDead()
                or GetTime()-run.touched>6 then return end
            Movement.Sight(h,v,p,Profiles)
            Movement.Glow(h,v,p,run,Profiles)
        end)
    end
    return run
end

-- Can it hurt her from this state? A disarm takes her weapon, not health.
-- How long she leads a creature away from its idle herd before fighting
-- where she stands.
local LURE_SECONDS=20
local YARD_SECONDS=30
local BUILT={"structure","HAMMER_workable","DIG_workable"}
-- Prefabs/deerclops_laser: eleven steps of .75 from 1.25 out, each 2 wide.
local BEAM=13
local NOT_BUILT={"INLIMBO","wall","burnt"}

-- A Bearger's swing and pound reach 7 and it breaks all it walks through.
-- Fought where it found her it took between 6 and 21 buildings (E05). The
-- next step out of the yard, or nil once nothing stands in its reach.
-- A crystal Deerclops fought ten paces off the bushes burned two of them with
-- its beam: what she planted counts, and so does the beam's length (SV1).
function Duel.YardExit(actor,here,there,v)
    local reach=v and v.haslaserbeam and BEAM or 8
    local built,x,z,close={},0,0,false
    for _,b in ipairs(TheSim:FindEntities(here.x,0,here.z,30,nil,NOT_BUILT,BUILT)) do
        local own=b.components.pickable==nil and not b:HasTag("DIG_workable") or b.components.pickable and b.components.pickable.transplanted
        local q=own and b:IsValid() and b.components.workable and b:GetPosition()
        if q then
            built[#built+1]=q
            x,z=x+q.x,z+q.z
            close=close or here:Dist(q)<10 or there:Dist(q)<reach
        end
    end
    if not close then return end
    local centre=Vector3(x/#built,0,z/#built)
    local best,score
    local glow=TheWorld.state and TheWorld.state.isnight and require("wicker_dark").WornLightSeconds(actor)>YARD_SECONDS
    for i=0,15 do
        local angle=i*math.pi/8
        local goal=Vector3(here.x+6*math.cos(angle),0,here.z+6*math.sin(angle))
        local gap=there:Dist(goal)
        local lit=glow or not (TheWorld.state and TheWorld.state.isnight) or TheSim:GetLightAtPoint(goal.x,0,goal.z)>.1
        if lit and gap>math.min(8,here:Dist(there)-.5) and clearLeg(actor,here,goal,{}) then
            local n=goal:Dist(centre)-here:Dist(centre)
            for _,q in ipairs(built) do
                local dx,dz=goal.x-there.x,goal.z-there.z
                local t=math.max(0,math.min(1,((q.x-there.x)*dx+(q.z-there.z)*dz)/math.max(.01,dx*dx+dz*dz)))
                local pass=math.sqrt((there.x+dx*t-q.x)^2+(there.z+dz*t-q.z)^2)
                if pass<3 then n=n-3 elseif goal:Dist(q)<8 then n=n-.5 end
            end
            if not score or n>score then best,score=goal,n end
        end
    end
    return best
end

-- The player's set teeth traps hurt what follows her over them, 60 each, and
-- never her. She fought Deerclops with a spear and a grass suit until the dark
-- killed her, with 33 of them set 50 paces away (E05). The next step toward
-- them, or nil once too few are left to be worth the walk.
local TRAP_RANGE,TRAP_SECONDS,TRAP_MIN,TRAP_HEALTH=70,90,4,400
-- The set traps around a point and the middle of them, or nil for too few.
function Duel.TrapField(v,from,range)
    if v.components.health.currenthealth<TRAP_HEALTH or v:HasTag("flying") or v:HasTag("notraptrigger") then return end
    local set,x,z={},0,0
    for _,b in ipairs(TheSim:FindEntities(from.x,0,from.z,range or TRAP_RANGE,{"mineactive"},{"INLIMBO"})) do
        local mine=b.prefab=="trap_teeth" and b.components.mine
        if mine and mine.alignment=="player" and not mine.inactive and not mine.issprung then
            local q=b:GetPosition()
            set[#set+1]=q
            x,z=x+q.x,z+q.z
        end
    end
    if #set<TRAP_MIN then return end
    return Vector3(x/#set,0,z/#set),set
end
function Duel.TrapLead(actor,v,here,there,unarmed)
    -- By day she strikes for ten times what the traps give: leading it to them
    -- in full daylight took 70 from it in 100 s, and night caught her there. By
    -- night too, while a torch lasts to change hands with the weapon: 68 steps
    -- toward the traps and not one blow in 50 s (E05). Without one she cannot
    -- strike, and those hours are for the traps.
    if not (TheWorld.state and TheWorld.state.isnight) or not unarmed and Movement.Torch(actor) then return end
    local to,set=Duel.TrapField(v,here)
    if not to then return end
    local carried=require("wicker_dark").WornLightSeconds(actor)>5
    if here:Dist(to)<4 then
        -- In among them: on to the set one farthest from it.
        local far
        for _,q in ipairs(set) do
            local d=there:Dist(q)
            if not far or d>far then to,far=q,d end
        end
    end
    local heading=math.atan2(to.z-here.z,to.x-here.x)
    local stride=math.min(6,here:Dist(to))
    if stride<1 then return end
    for _,turn in ipairs({0,.4,-.4,.8,-.8,1.2,-1.2}) do
        local goal=Vector3(here.x+stride*math.cos(heading+turn),0,here.z+stride*math.sin(heading+turn))
        local lit=carried or TheSim:GetLightAtPoint(goal.x,0,goal.z)>.1
        if lit and there:Dist(goal)>math.min(8,here:Dist(there)-.5) and clearLeg(actor,here,goal,{}) then return goal end
    end
end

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
-- An existing Spider Queen duel can briefly lose its target during a
-- dodge. Cover one native retarget interval, only after her own hit.
function Duel.QueenGap(h,v)
    if not (v and v.prefab=="spiderqueen" and v:IsValid() and h.actor:IsNear(v,14)) then return false end
    local actor=h.actor
    local combat=v.components.combat
    if not combat or combat.target and combat.target~=actor or combat.lastattacker~=actor then return false end
    local swing=actor._wickerWindupBy==v and actor._wickerWindupTime or -math.huge
    return (h.duel and h.duel.v==v or GetTime()-swing<3)
        and GetTime()-math.max(combat.lastwasattackedtime or -math.huge,swing)<4.5
end

function Duel.Opening(h)
    if h and h.group and h.group.opening then
        local target=h.group.opening()
        if target then return target end
    end
    local run=h and h.duel
    local v=run and run.v
    local recent=h and h.actor and h.actor._wickerWindupBy
    if recent and recent.prefab=="spiderqueen" and Duel.QueenGap(h,recent)
        and recent.components.health and not recent.components.health:IsDead() then return recent end
    if not v or not v:IsValid() or not v.components.health or v.components.health:IsDead() then return end
    if GetTime()-run.touched>6 then return end
    if Duel.QueenGap(h,v) then return v end
    if v.prefab=="mossling" then
        if v.components.combat.target~=h.actor or v.components.sleeper and v.components.sleeper:IsAsleep()
            or v.components.freezable and v.components.freezable:IsFrozen() then return end
        -- The spinning chick can cross the pursuit boundary before
        -- becoming dizzy. Wait outside the lane until it stops.
        local move=Profiles.Move(v,run.p)
        if v.mother_dead and move and move.side and h.actor:IsNear(v,40) then return v end
    end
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
    local move=Profiles.Move(v,p)
    if move and move.boostAfter and Profiles.TimeInState(v)<(move.boostAfter+1)*FRAMES then return end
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
    -- A spider queen only ever walks, at 1.75. Her prefab sets no run speed, so
    -- the locomotor answers with its default 6, and she counted as too fast to
    -- leave without a cane (SV1).
    if v.prefab=="spiderqueen" and loco and loco.walkspeed then theirs=loco.walkspeed end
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

-- A spin can carry a Mossling almost 30 units down the lane.
-- Follow only after it passes, without entering the live hit radius.
-- Re-read velocity and distance before every short step.
function Duel.AfterSpin(actor,v)
    if v.prefab~="mossling" or not v.mother_dead or not v.Physics or not v.sg
        or v.sg.currentstate.name~="spin_loop" or v.components.combat.target~=actor then return end
    local here=actor:GetPosition()
    local dx=v:GetPosition()-here
    local distance=dx:Length()
    if distance<7 or distance>32 then return end
    local vx,_,vz=v.Physics:GetVelocity()
    if (vx*dx.x+vz*dx.z)<distance*4 then return end
    local goal=here+dx:GetNormalized()*math.min(distance-5,4)
    if clearLeg(actor,here,goal,{}) then return goal end
end

-- Three or more of a spider queen's brood on her and a third of her health
-- gone, or twice as many at any health. The queen is slow and the brood gives
-- up the chase. Leaving is for good: judged afresh each tick, she turned back
-- to the queen whenever one spider dropped behind, from 77 health to 9 (SV1).
Duel.SWARM,Duel.SWARM_HEALTH,Duel.SWARM_AWAY=3,.67,40
function Duel.Swarmed(actor,v)
    if v.prefab~="spiderqueen" or not Duel.Outruns(actor,v) then return false end
    local hp=actor.components.health
    local left=actor._wickerSwarm
    if left and left.v==v and GetTime()<left.untilTime and hp.currenthealth<hp.maxhealth*.9 then return true end
    local hurt=hp.currenthealth<=hp.maxhealth*Duel.SWARM_HEALTH
    local n=0
    for _,f in ipairs(Profiles.Minions(v,actor)) do
        local c=f:IsValid() and f.components.combat
        if c and c.target==actor and not f.components.health:IsDead() and actor:IsNear(f,8) then n=n+1 end
    end
    if n<(hurt and Duel.SWARM or 2*Duel.SWARM) then return false end
    actor._wickerSwarm={v=v,untilTime=GetTime()+Duel.SWARM_AWAY}
    return true
end

function Duel.Assess(h,v,p,kit)
    local actor=h.actor
    local health=actor.components.health
    local count,others=contacts(actor,v)
    -- Groups are a later phase. A pair of stun-lockable creatures is fine:
    -- the one being hit cannot attack, the other bites at its own pace.
    if count>(p.class=="lock" and 2 or 1) then
        -- A sealed arena has no exit. Retain the other attackers for
        -- dodge scoring rather than trying to flee through the barrier.
        if v.prefab~="alterguardian_phase4_lunarrift" or not require("wicker_commitment_live").Bound(v)
            or not TheWorld.Map:IsPointInWagPunkArenaAndBarrierIsUp(actor.Transform:GetWorldPosition()) then
            return nil,"crowded"
        end
        if TheWorld._wickerDuelTrace and (not h.wagLog or h.wagLog<GetTime()) then
            h.wagLog=GetTime()+10
            for _,i in ipairs(others) do print("[Wickerbot] SCION contact",i.prefab,i.GUID) end
        end
    end
    local refused=p.refuse and p.refuse(v,actor)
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
    local floor=health.maxhealth*Targets.FloorFor(v)
    -- Idle herd mates within call: one hit brings five more (a beefalo herd,
    -- frogs). Walk away instead while she can, unless she was sent for it.
    if not fighting and not Targets.Hunted(v) and Profiles.Recruits(v,p)>0 and Duel.Outruns(actor,v) then
        return nil,"recruits"
    end
    -- Forecast risk only before an unsolicited fight. The same 20% floor
    -- applies to a Guide order, a defensive post and a fight in progress.
    if health.currenthealth<=floor then return nil,"health floor" end
    -- The floor alone was too late: a queen's warriors and healers took her
    -- from 87 to nothing in ten seconds, with the queen herself never
    -- landing a blow (E05). Leave while there is health to leave with.
    if Duel.Swarmed(actor,v) then return nil,"swarmed" end
    if not fighting and not Targets.Hunted(v) and health.currenthealth-loss<floor and Duel.Outruns(actor,v) then
        -- Hazard casters can require several healing windows. Only budget
        -- edible carried food, at most half its value, and never let meals
        -- justify risking a lethal first hit. Leave reserved stacks alone.
        local hit=kit.armored or kit.hit
        if not p.hazardDamage or not kit.cane or health.currenthealth-hit*2<=floor then return nil,"estimate" end
        local budget=0
        local inv,eater=actor.components.inventory,actor.components.eater
        for _,item in ipairs(inv and eater and inv:FindItems(function(i)
            return i.components.edible and eater:CanEat(i) and h:reserved(i.prefab)==0
        end) or {}) do
            local value=item.components.edible:GetHealth(actor) or 0
            if value>=15 then budget=budget+math.min(value,40)*(item.components.stackable and item.components.stackable:StackSize() or 1) end
        end
        if health.currenthealth+budget*.5-loss<floor then return nil,"estimate" end
    end
    local here,there=actor:GetPosition(),v:GetPosition()
    local distance=here:Dist(there)
    local radius=Profiles.ThreatRadius(actor,v,p)
    -- Its attack is due the moment the cooldown is out, and starts a few
    -- frames later, or right after the honk it is busy with. She slept until
    -- exactly then, took that for safety and walked in: 15 pecks of a moose
    -- landed on her last stride out (SV1).
    local ran=v.components.combat.GetCooldown and v.components.combat:GetCooldown()
    if ran and ran>0 then h.duelDue={v=v} end
    ran=h.duelDue and h.duelDue.v==v and h.duelDue
    local danger=Profiles.Danger(v,p) and not Profiles.Recovering(v,p) and not Profiles.AimedAway(actor,v,p)
    local onHer=Profiles.OnHer(actor,v,p)
    local move=Profiles.Move(v,p)
    if ran and (not ran.at or move and move.disarm) then ran.at=GetTime() end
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
        if v.prefab=="mossling" and #others==0 then
            local goal=Duel.AfterSpin(actor,v)
            if goal then return {stage="approach",point=goal,cane=kit.cane,afterSpin=true} end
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
        if not Movement.Ready(actor,v,kit) then return {stage="equip",item=kit.weapon} end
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
    local safe,attack
    if not danger then safe,attack=clearanceFor(actor,v,p,ready) end
    if attack and v.components.combat.target==actor
        and not Profiles.Open(v,p) and not v.sg:HasStateTag("staggered") then
        local speed=Movement.Speed(actor)
        local reach=kit.reach-.25
        local close=math.max(0,distance-reach)/speed
        if safe>reach and ready<close+9*FRAMES+(safe-reach)/speed then
            if distance<safe then
                local away=here-there
                if away:LengthSq()<.01 then away=Vector3(1,0,0) end
                local exit=fireExit(actor,v,here,away,distance,safe,.5,{})
                -- A blocked way straight back left her swinging into the laser.
                local goal=exit or spaceLeg(actor,here,there,safe)
                if goal then
                    return {stage="dodge",early=true,point=goal,cane=Duel.NeedsCane(actor,v,p,kit,goal)}
                end
            elseif distance<attack.radius+1 then
                return {stage="wait",why="keeping clearance for the first ice spikes",delay=.1}
            end
        end
    end
    local due=ready>0 or ran and GetTime()-ran.at<Duel.DUE_SECONDS
    if p.class~="lock" and not p.slide and onHer and not danger and due then
        local speed=Movement.Speed(actor)
        local out=math.max(0,radius+MARGIN-distance)/speed+2*FRAMES
        local next=p.orbit and p.moves and p.moves.attack
        if next and next.arc then
            local goal=Duel.OrbitPoint(actor,v,p,next,true)
            if goal then out=here:Dist(goal)/speed+2*FRAMES end
        end
        local lead=out>p.hit*FRAMES and out-p.hit*FRAMES+.15 or 0
        if distance<radius+.2 and lead>0 and ready<lead then
            local goal=Duel.DodgePoint(actor,v,p,others)
            if goal then return {stage="dodge",point=goal,early=true,cane=Duel.NeedsCane(actor,v,p,kit,goal)} end
        end
        if ready<9*FRAMES and distance<radius+.2 and not actor.sg:HasStateTag("abouttoattack") then
            return {stage="wait",why="its next attack is due before her swing lands",delay=math.max(FRAMES,ready-lead)}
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
    if v.components.combat.target==actor and not danger and v:HasTag("epic") then
        -- Only time spent leading counts. By the clock she turned back with
        -- it six paces short of the traps (E05). A new bout starts afresh.
        local lead,now=h.trapLead,GetTime()
        if not lead or lead.v~=v or now-lead.at>60 then lead={v=v,at=now,used=0}; h.trapLead=lead end
        local goal=lead.used<TRAP_SECONDS and Duel.TrapLead(actor,v,here,there,kit.unarmed)
        if goal then
            lead.used=lead.used+math.min(.6,now-lead.at)
            lead.at=now
            if not lead.said then lead.said=true;print("[Wickerbot] TRAP_LEAD "..v.prefab) end
            local held=actor.components.inventory:GetEquippedItem(EQUIPSLOTS.HANDS)
            return {stage="lure",point=goal,cane=kit.cane and held~=kit.cane and kit.cane or nil}
        end
    end
    -- A giant that breaks what it runs into: no swing among the buildings.
    if v.components.combat.target==actor and not danger and require("wicker_raid").Wrecks(v) then
        local lure=h.duelLure
        -- Only the time spent leading counts: thirty seconds into the fight by
        -- the clock, it was free to beam the garden (SV1).
        if not lure or lure.v~=v then lure={v=v,since=GetTime()}; h.duelLure=lure end
        local now=GetTime()
        local goal=(lure.yard or 0)<YARD_SECONDS and Duel.YardExit(actor,here,there,v)
        if goal then
            lure.yard=(lure.yard or 0)+math.min(.6,now-(lure.at or now))
            lure.at=now
            local held=actor.components.inventory:GetEquippedItem(EQUIPSLOTS.HANDS)
            return {stage="lure",point=goal,cane=kit.cane and held~=kit.cane and kit.cane or nil}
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
    if kit.armor and calm and not Movement.Snaps(h,v,kit.armor) then return {stage="equip",item=kit.armor} end
    if p.queen then
        local mode=Gear.QueenMode(v)
        if mode=="switch" or mode=="vine" and not (kit.pipe or kit.returning) then
            return {stage="wait",why="Queen changing stance or awaiting ranged repair",delay=.1}
        end
        if mode=="vine" then
            local leg=Queen().Spacing(actor,v,p,kit,clearLeg)
            if leg then return leg end
            if not Gear.CanAttack(kit.weapon,v) then return {stage="wait",why="boomerang returning",delay=.1} end
        end
    end
    -- Pigs and merms turn away during cooldown. Let them come to her.
    -- Walk in only after the last damage frame, while the return swing
    -- still fits. Starting an attack on the inbound leg locks her in place.
    if p.class=="kite" and v.components.combat.target==actor then
        if not Movement.Ready(actor,v,kit) then return {stage="equip",item=kit.weapon} end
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
    if kit.bomb and v.prefab=="shrouden" and Shadow().DiveDue(actor,v) then
        return {stage="wait",why="waiting for a stationary bomb target",delay=.1}
    end
    if not Movement.Ready(actor,v,kit) and calm then return {stage="equip",item=kit.weapon} end
    local combat=actor.components.combat
    -- (Against a slider the step stays inside its attack range: it does not
    -- set it moving. From 1.9 m, touching it, not even the cane clears 5.5.)
    if not (kit.pipe or kit.returning or kit.bomb) and p.class~="lock" and distance<kit.reach-EDGE and not actor.sg:HasStateTag("abouttoattack") then
        -- Fight from the edge of her reach, also while her own swing
        -- recharges: a creature that walks into her (tallbird trials: 1 m
        -- apart at the windup) leaves no time to step out of a 3.5 m radius.
        local away=here-there
        if away:LengthSq()<.01 then away=Vector3(1,0,0) end
        local edge=kit.reach-.25
        local goal=fireExit(actor,v,here,away,distance,edge,.5,{},true) or there+away:GetNormalized()*edge
        local raid=v.prefab=="deerclops" and h.context and h.context.raid
        if (not raid or raid.boss~=v or raid.choice~="solo" or not raid.home
            or require("wicker_raid").SegmentGap(here,goal,raid.home)>=math.min(here:Dist(raid.home),require("wicker_home_range").StorageRadius))
            and clearLeg(actor,here,goal,{}) then return {stage="space",point=goal} end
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
    if (v.prefab=="alterguardian_phase3" or v.prefab=="alterguardian_phase2")
        and require("wicker_combat_champion").Blink(h,v) then return true end
    if v.prefab=="mutatedwarg" and Varg().Dodge(h,v,clearLeg) then return true end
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
    if v.prefab=="shrouden" and Shadow().PunchBlink(h,v,Movement.Equip) then return true end
    if v.prefab=="shrouden" and Shadow().MouthVolley(actor,v)
        and Shadow().Blink(h,v,Movement.Equip,false,true,true) then return true end
    if not Profiles.Danger(v,p) or Profiles.Recovering(v,p) or Profiles.AimedAway(actor,v,p) then return false end
    if not actor:IsNear(v,Profiles.ThreatRadius(actor,v,p)+.4) then return false end
    local move=Profiles.Move(v,p)
    local burrow=move and v.prefab=="shrouden" and move==p.moves.teleport_loop
    local elapsed=burrow and Profiles.TimeInState(v)
    local fixed=burrow and Shadow().FixedLane(actor,v,Duel.ClearLeg)
    local runOut=burrow and not fixed and Shadow().BurrowLane(actor,v,Duel.ClearLeg)
    local beamRun=v.prefab=="shrouden" and move==p.moves.optic_blast_appear
        and Shadow().BeamRun(actor,v,Duel.ClearLeg)
    if v.prefab=="shrouden" and not beamRun and (move==p.moves.optic_blast_appear or move==p.moves.optic_blast_loop
        or burrow and not fixed and elapsed>=.59 and elapsed<2.85
            and (Shadow().Braking(actor,v) and Shadow().SpareBlink(actor,v)
                or not runOut and elapsed>1.4 and actor:IsNear(v,5)))
        and Shadow().Blink(h,v,Movement.Equip,burrow) then return true end
    local backing=move and move.hold and Profiles.TimeInState(v)<move.hold
    local tracking=move and move.fix and Profiles.TracksHer(actor,v,move)
    local cane=Gear.Cane(h)
    if tracking then Movement.Equip(h,cane) end
    local point=beamRun or fixed or runOut or Duel.DodgePoint(actor,v,p)
    if v.prefab=="shrouden" and move==p.moves.attack and v.IsInArena and v:IsInArena() then
        local left=math.max(0,18*FRAMES-Profiles.TimeInState(v))
        -- A long detour around a pillar cannot clear the hitbox in time.
        -- A possible retreat at low health is worth the last cast.
        local trapped=not point or point:Dist(actor:GetPosition())>Movement.Speed(actor)*left+2
            and (Shadow().AtEdge(actor,v) or actor.components.health:GetPercent()<.65)
        if trapped and Shadow().PunchBlink(h,v,Movement.Equip,true) then return true end
    end
    if not point then return false end
    if not tracking then Movement.Equip(h,runOut and cane or Duel.NeedsCane(actor,v,p,{cane=cane},point)) end
    Movement.Trace(actor,"guard",v,Profiles.TimeInState(v),Profiles.Impact(v,p),point:Dist(actor:GetPosition()))
    local a=BufferedAction(actor,nil,ACTIONS.WALKTO,nil,point)
    a.wickerStep=beamRun and "DUEL_BEAM_RUN" or fixed and "DUEL_FIXED_DODGE" or "DUEL_DODGE"
    a.wickerDuelTarget=v
    local issued=GetTime()
    local closing=v.prefab=="alterguardian_phase2" and require("wicker_combat_champion").WatchWalk(actor,v)
    a.validfn=function()
        return v:IsValid() and Profiles.Danger(v,p)
            and not (closing and closing())
            and (not (fixed or beamRun) or Profiles.Move(v,p)==move) and not Profiles.Recovering(v,p)
            and (not runOut or Profiles.Move(v,p)==move and GetTime()-issued<.55)
            and not (move and move.lanes and Profiles.AimedAway(actor,v,p))
            and not (v.prefab=="shrouden" and Shadow().RecheckWalk(h,v,p.moves,move,issued))
            and (not backing or Profiles.Move(v,p)==move and Profiles.TimeInState(v)<move.hold)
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
        if v.prefab=="mutatedwarg" and Varg().Steer(h,v,ready and 3.6 or ring+.3,clearLeg) then return true end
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
-- A fruit fly stuck where she could not walk was tried 17000 times in ten
-- minutes, while its lord went unhurt and she starved to 20 (SV1). Ordered
-- again and again from the same spot, it is left alone for a while.
Duel.MINION_TRIES,Duel.MINION_REST=12,30
local function futile(actor,f)
    local m,now=f._wickerTried,GetTime()
    return m and m.actor==actor and m.rest and now<m.rest and now>=m.at or false
end
local function tried(actor,f)
    local m,now,here=f._wickerTried,GetTime(),actor:GetPosition()
    if not m or m.actor~=actor or now-m.at>1 or now<m.at or here:DistSq(m.here)>.5^2 then
        m={actor=actor,here=here,count=0};f._wickerTried=m
    end
    m.at,m.count=now,m.count+1
    if m.count>=Duel.MINION_TRIES then m.rest,m.count=now+Duel.MINION_REST,0 end
end
function Duel.Minion(h,v,kit)
    if v.prefab=="klaus" then return false end
    local actor=h.actor
    local varg=v.prefab=="mutatedwarg"
    local best,bs
    for _,f in ipairs(Profiles.Minions(v,actor)) do
        local c=f:IsValid() and f.components.combat
        local egg=v.prefab=="eyeofterror" and f.prefab=="eyeofterror_mini_grounded"
        local recent=c and Profiles.HoundRecovery(actor,v,f)
        local pack=varg and c and Profiles.VargHound(actor,v,f)
        if c and f.components.health and not f.components.health:IsDead() and not futile(actor,f) and
            (pack or not varg and (c.target or egg or recent)) then
            local d=math.sqrt(actor:GetDistanceSqToInst(f))
            local s
            local reach=math.sqrt(actor.components.combat:CalcAttackRangeSq(f))
            local inReach=d<=reach+.3
            -- A hound bites from 3, outside her sword's 2.5: on her, it is
            -- struck from a step off (trials: 70 of 98 bites with her
            -- standing, the hound just out of her reach).
            if egg then
                -- Eggs carry any damage over to the hatchling. Only hit
                -- one already in reach instead of chasing it off course.
                if inReach and actor.components.combat:CanTarget(f) then s=d+20 end
            elseif pack and c.target==v and inReach then s=d-30
            elseif (c.target==actor or recent) and d<=reach+2 then s=d
            elseif v.prefab=="deerclops" and f.prefab=="hound" and c.target==actor
                and d<=reach+5 and v.components.combat:GetCooldown()>1
                and not threatening(v,Duel.Profile(v),actor) then
                -- Meet the incoming hound during the recovery instead
                -- of spending the opening on another hit on the giant.
                local here=actor:GetPosition()
                local step=here+(f:GetPosition()-here)*((d-reach+.25)/d)
                if clearLeg(actor,here,step,{}) then s=d end
            elseif inReach and c.target and c.target:HasTag("player") then s=d+10 end
            if s and (not bs or s<bs) then best,bs=f,s end
        end
    end
    if not best then return false end
    local c=actor.components.combat
    local champion=Profiles.Champion(v)
    local intruder=champion or Profiles.SurfaceHound(v) and (best.prefab=="hound" or best.prefab=="icehound") and not Profiles.Own(v,best)
    local weapon=kit.weapon
    if not Gear.CanAttack(weapon,best) then return false end
    if intruder or varg then
        if intruder and not Profiles.PackIntruder(actor,v,best) or not weapon or c:InCooldown() then return false end
        if c:GetWeapon()~=weapon then Movement.Equip(h,weapon) end
    end
    -- Confirm the hand slot again at the hit frame.
    if c:InCooldown() or c:GetWeapon()~=weapon then return false end
    local p=Duel.Profile(v)
    local a=BufferedAction(actor,best,ACTIONS.ATTACK)
    a.wickerStep="DUEL_MINION"
    a.wickerDuelTarget=v
    a.validfn=function()
        return best:IsValid() and not best.components.health:IsDead()
            and Gear.CanAttack(c:GetWeapon(),best)
            and (not varg or v:IsValid() and Profiles.VargHound(actor,v,best) and c:GetWeapon()==weapon)
            and (not intruder or v:IsValid() and Profiles.PackIntruder(actor,v,best) and c:GetWeapon()==weapon)
            and (v.prefab~="eyeofterror" or v:IsValid() and (Profiles.Own(v,best) or Profiles.PackIntruder(actor,v,best))
                and not c:IsAlly(best) and c:CanTarget(best))
            and (v.prefab~="warg" or v:IsValid() and Profiles.Get(v)==p
                and (Profiles.Own(v,best) or Profiles.PackIntruder(actor,v,best)))
            -- For an unrelated hound the recovery is often the only
            -- opening. Match the submit check after the last damage frame.
            and (not Profiles.Danger(v,p) or Profiles.AimedAway(actor,v,p)
                or (intruder or varg) and Profiles.SurfaceHound(v) and Profiles.Recovering(v,p))
    end
    tried(actor,best)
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
-- Reassess the entire crossing every few frames. A new windup changes
-- the three lanes before the previous leg ends.
local function queenStep(h,v,p,retreat)
    local actor=h.actor
    local approach=not retreat and Gear.QueenMode(v)~="vine" and not threatening(v,p,actor)
    local pt,source,trapped=Queen().Route(actor,v,p,Duel.ClearLeg,approach)
    -- A vine pin can last through the next volley. Keep two full
    -- staves for the successor and never blink onto a second volley.
    if trapped and Shadow().SpareBlink(actor,v,40)
        and Shadow().Blink(h,v,Movement.Equip,false,true,false,Queen().Landing(actor,v,p)) then return true end
    if not pt then return false,source end
    Movement.Equip(h,Gear.Cane(h))
    local issued,state=GetTime(),v.sg.currentstate
    local a=BufferedAction(actor,nil,ACTIONS.WALKTO,nil,pt)
    a.wickerStep="DUEL_AVOID"
    a.wickerDuelTarget=v
    a.validfn=function()
        return v:IsValid() and state==v.sg.currentstate and GetTime()-issued<.33
    end
    if TheWorld._wickerDuelTrace then print("[Wickerbot] DUEL avoid charlie_boss from="..source) end
    h.submit(a)
    return true
end

-- Summons that hurt by running into her (p.avoid: prefab -> hit radius):
-- the Umbral Abomination's hands sprint straight at 8, its mouths leap and
-- its horns faceplant. They are invincible, so not struck: she steps out of
-- the path each will take in the next 0.6 s (fixture: ten hand hits killed
-- her 8 s into a fight).
function Duel.Avoid(h,v,p)
    if not p.avoid then return false end
    if p.queen then return queenStep(h,v,p,false) end
    local actor=h.actor
    local here=actor:GetPosition()
    local threat,heading
    -- 1.2 s ahead: hands run at 8, and she needs about a second from the
    -- decision to clear 2.5 sideways (0.6 s ahead: hit at 1.3-2.9 range
    -- while already stepping aside).
    for _,o in ipairs(TheSim:FindEntities(here.x,0,here.z,16,nil,{"INLIMBO"})) do
        local r=p.avoid[o.prefab]
        if r and o.Physics then
            -- Summons are driven by a motor override straight ahead: take
            -- the heading from their facing, the speed from the physics.
            local vx,vy,vz=o.Physics:GetVelocity()
            local speed=math.sqrt(vx*vx+vy*vy+vz*vz)
            local theta=o.Transform:GetRotation()*DEGREES
            vx,vz=math.cos(theta)*speed,-math.sin(theta)*speed
            local op=o:GetPosition()
            local rx,rz=here.x-op.x,here.z-op.z
            local speed2=vx*vx+vz*vz
            local close
            local aim=o._target_pos
            if aim and speed2<=.25 then
                -- A gestalt lunges from where it rose to the spot she stood
                -- at the summon (gestalt_alterguardian_projectile): standing
                -- still, it is still a line to keep off (fixture: walked into
                -- 230 of them approaching the boss).
                -- The aim point is one unit ahead; the lunge runs on about
                -- 14 (26.7 a second, doubled physics ticks, 9 frames).
                local sx,sz=aim.x-op.x,aim.z-op.z
                local len2=sx*sx+sz*sz
                local t=len2>.01 and math.max(-.5,math.min(10,(rx*sx+rz*sz)/len2)) or 0
                local cx,cz=rx-sx*t,rz-sz*t
                close=cx*cx+cz*cz<(r+.6)^2
                vx,vz=sx,sz
            elseif speed2>.25 then
                local t=math.max(0,math.min(1.2,(rx*vx+rz*vz)/speed2))
                local cx,cz=rx-vx*t,rz-vz*t
                close=cx*cx+cz*cz<(r+.6)^2
            else
                close=rx*rx+rz*rz<(r+.4)^2
            end
            if close then threat,heading=o,Vector3(vx,0,vz) break end
        end
    end
    if not threat then return false end
    local op=threat:GetPosition()
    if threat._target_pos and heading:LengthSq()>.01 then
        -- Five rise in a row. Reversing into them exposes her to the next
        -- staggered projectile. Continue beyond the end of the lunge.
        local dir=heading:GetNormalized()
        local ahead=(here-op):Dot(dir)
        local goal=here+dir*math.max(3,10-ahead)
        if clearLeg(actor,here,goal,{}) then
            local a=BufferedAction(actor,nil,ACTIONS.WALKTO,nil,goal)
            a.wickerStep="DUEL_AVOID"
            a.wickerDuelTarget=v
            local issued=GetTime()
            Movement.Equip(h,Gear.Cane(h))
            local check=v.prefab=="alterguardian_phase2" and require("wicker_combat_champion").WatchWalk(actor,v)
            a.validfn=function() return v:IsValid() and GetTime()-issued<1.2 and not (check and check()) end
            if TheWorld._wickerDuelTrace then print(string.format("[Wickerbot] DUEL avoid %s from=%s past",v.prefab,threat.prefab)) end
            h.submit(a)
            return true
        end
    end
    local away=here-op
    if away:LengthSq()<.01 then away=Vector3(1,0,0) end
    away=away:GetNormalized()
    local dir=heading:LengthSq()>.25 and heading:GetNormalized() or away
    local side=Vector3(-dir.z,0,dir.x)
    if side:Dot(away)<0 then side=-side end
    -- Hands come in pairs: a step clear of one walked into the other
    -- (fixture: every hit at 3.0 range, mid-step). Each candidate is scored
    -- by its least clearance from every moving summon's path.
    local movers={}
    for _,o in ipairs(TheSim:FindEntities(here.x,0,here.z,18,nil,{"INLIMBO"})) do
        if p.avoid[o.prefab] and o.Physics then
            local vx,vy,vz=o.Physics:GetVelocity()
            local theta=o.Transform:GetRotation()*DEGREES
            local moving=vx*vx+vy*vy+vz*vz>.25
            movers[#movers+1]={o:GetPosition(),moving and Vector3(math.cos(theta),0,-math.sin(theta)) or nil}
        end
    end
    local function clearance(pt)
        local least=math.huge
        for _,m in ipairs(movers) do
            local r=pt-m[1]
            local d
            if m[2] and r:Dot(m[2])>-1 then
                local along=r:Dot(m[2])
                d=(r-m[2]*along):Length()
            else
                d=r:Length()
            end
            least=math.min(least,d)
        end
        return least
    end
    local options={}
    for _,s in ipairs({side,-side,away,(side+away):GetNormalized(),(away-side):GetNormalized()}) do
        local goal=here+s*6
        local score=clearance(goal)
        if v.prefab=="shrouden" then
            -- A sidestep away from the hands must not take her back
            -- through the portal punch or the boss's body.
            score=math.min(6,score)-math.max(0,9-goal:Dist(v:GetPosition()))*1.2
        end
        options[#options+1]={goal,score}
    end
    table.sort(options,function(x,y) return x[2]>y[2] end)
    for _,o in ipairs(options) do
        local goal=o[1]
        if clearLeg(actor,here,goal,{}) then
            local a=BufferedAction(actor,nil,ACTIONS.WALKTO,nil,goal)
            a.wickerStep="DUEL_AVOID"
            a.wickerDuelTarget=v
            local issued=GetTime()
            local check=v.prefab=="alterguardian_phase2" and require("wicker_combat_champion").WatchWalk(actor,v)
            a.validfn=function()
                return v:IsValid() and GetTime()-issued<.9
                    and not (check and check())
                    and (v.prefab~="shrouden" or not threatening(v,p,actor))
            end
            if TheWorld._wickerDuelTrace then print(string.format("[Wickerbot] DUEL avoid %s from=%s",v.prefab,threat.prefab)) end
            h.submit(a)
            return true
        end
    end
    return false
end

-- A crock-pot meal may have cooled in storage. Inspect the edible
-- component, then wait for the real belly effect to expire before eating
-- again. Only committed fights can postpone the normal climate worker.
local function climateDish(h)
    local c=h.actor.components
    local temp=c.temperature
    if not temp or not temp.current or not c.eater then return end
    local rate=temp.rate or 0
    local warming=temp.current<=0 or temp.current<7 and rate<0
    local limit=temp.overheattemp or 70
    local cooling=temp.current>=limit or temp.current>limit-7 and rate>0
    if not (warming or cooling) then return end
    local direction=warming and 1 or -1
    if direction*(temp.bellytemperaturedelta or 0)>0 then return end
    local best,score
    for _,item in ipairs(c.inventory:FindItems(function(item)
        local e=item.components.edible
        return e and direction*(e.temperaturedelta or 0)>0 and (e.chill or 0)<1
            and (e.temperatureduration or 0)>0 and e:GetHealth(h.actor)>=0
            and (not item.components.perishable or not item.components.perishable:IsSpoiled())
            and c.eater:CanEat(item) and Gear.CanSpend(h,item)
    end)) do
        local e=item.components.edible
        local power=direction*e.temperaturedelta*(1-(e.chill or 0))
        local value=power*e.temperatureduration
        if power>=5 and (not score or value>score) then best,score=item,value end
    end
    return best
end

Duel.ClimateDish=climateDish

function Duel.Heal(h,v,p)
    local actor=h.actor
    local health=actor.components.health
    if not (health and health.maxhealth and health.currenthealth) then return false end
    local inv=actor.components.inventory
    if not (inv and inv.FindItems) then return false end
    local missing=health.maxhealth-health.currenthealth
    -- Above the retreat line (a committed boss's script floor is 35%):
    -- she eats before she would have to leave.
    local low=health.currenthealth<health.maxhealth*math.max(p.healAt or .35,(Targets.FloorFor(v) or .2)+.2)
    local item,best
    -- Healing food counts too (a committed boss fight is stocked with
    -- dishes, not salves), but only once she is low: a meal outside that
    -- wastes the time of a swing.
    local eater=actor.components.eater
    local champion=p.commit and p.commit.key=="celestial_champion"
    for _,i in ipairs(inv:FindItems(function(i)
        if h.reserved and h:reserved(i.prefab)>0 then return false end
        if i.components.healer then return true end
        local e=i.components.edible
        return low and e~=nil and ((e.healthvalue or 0)>=15 or i.prefab=="jellybean" and p.boss and actor.HasDebuff
            and not actor:HasDebuff("healthregenbuff")) and eater~=nil and eater:CanEat(i)
    end)) do
        local n=i.components.healer and i.components.healer.health or i.prefab=="jellybean" and 60 or i.components.edible:GetHealth(actor) or 0
        -- The biggest that is not wasted, else the smallest.
        local s=n<=missing and n or -n
        -- Prefer a dish that also addresses the weather. If only the
        -- opposite dish remains, healing still beats waiting to withdraw.
        if champion and i.components.edible then
            local t=actor.components.temperature and actor.components.temperature.current
            local e=i.components.edible
            local delta=(e.temperaturedelta or 0)*(1-(e.chill or 0))
            if t and (t<15 and delta<0 or t>55 and delta>0) then s=s-100 end
        end
        if not best or s>best then item,best=i,s end
    end
    local warming=champion or p.twins or v.prefab=="eyeofterror" or v.prefab=="stalker_atrium" or v.prefab=="alterguardian_phase1_lunarrift"
    local thermal=(p.commit or v.prefab=="antlion") and not low
        and (warming and require("wicker_combat_champion").WarmingFood(h) or climateDish(h))
    -- Bearger can chain yawns through a long winter night. Protect
    -- against sleep first, then spend a safe window on warmth.
    local function yawnSafe()
        return v.prefab~="bearger" or not v:HasTag("hibernation") or actor:HasDebuff("shroomsleepimmunity")
    end
    local ice
    if (v.prefab=="deerclops" or v.prefab=="mutateddeerclops" or v.prefab=="mutatedwarg"
        or v.prefab=="bearger" and yawnSafe()) and not low then
        -- Local ice can push her below freezing in midsummer.
        ice=(v.prefab=="mutateddeerclops" or v.prefab=="mutatedwarg") and actor.components.temperature
            and actor.components.temperature.current<=2
        local food=require("wicker_combat_champion").WarmingFood(h,ice)
        if food and Gear.CanSpend(h,food) then thermal=food end
    end
    if thermal then item,best=thermal,0 end
    if not item or best<0 and not low or actor.sg:HasStateTag("busy") then return false end
    -- SGwilson quickeat commits at f12, a meat meal at f28. A dragon
    -- pie fits in the first part of the underground chase, before the
    -- earliest surface hit. Never start a second meal late in the chase.
    local vargMeal=v.prefab=="mutatedwarg" and low and item.components.edible
    -- Antlion casts from a distance. Its attack radius covers the
    -- enclosure even when the spike has already erupted. A short drink
    -- can fit in its recovery before the next cast.
    local drink=v.prefab=="antlion" and thermal and item.prefab=="frozenbananadaiquiri"
    local quick=drink or item.prefab=="dragonpie" and (vargMeal or (p.volley or p.queen) and v.IsInArena and v:IsInArena())
    local early=(p.twins or p.chess or p.guardian or p.klaus) and item.prefab=='dragonpie' or quick and (v.sg.currentstate.name=="teleport_pre" or
        v.sg.currentstate.name=="teleport_loop" and Profiles.TimeInState(v)<.25 or
        (v.sg.currentstate.name=="taunt" or v.sg.currentstate.name=="taunt2")
            and Profiles.TimeInState(v)<.55)
    if not early and threatening(v,p,actor) then return false end
    local combat=v.components.combat
    if p.flank and p.flank(v) and combat.target==actor then return false end
    local loco=v.components.locomotor
    local speed=loco and loco:GetRunSpeed() or 0
    if vargMeal then
        local moved,blocked=Varg().MealExit(h,v,clearLeg)
        if moved then return true end
        if blocked and health.currenthealth>health.maxhealth*.30 then return false end
    end
    local duration=quick and .58 or HEAL_TIME
    if p.volley and Shadow().HandDanger(actor,v,duration) then return false end
    local reach=math.sqrt(combat:CalcHitRangeSq(actor))+speed*duration
    local function drinkWindow()
        local state=v.sg.currentstate.name
        return not threatening(v,p,actor) and (state=="summonspikes_pst"
            or state=="eat" and Profiles.TimeInState(v)<.5
            or combat:InCooldown() and combat:GetCooldown()>duration)
    end
    local idle=early or drink and drinkWindow() or combat:InCooldown() and combat:GetCooldown()>duration
        or (v.prefab=="mutateddeerclops" or v.prefab=="mutatedwarg") and v.sg:HasStateTag("staggered")
            and v.components.timer and (v.components.timer:GetTimeLeft("stagger") or 0)>duration
    -- Under 30% she eats even in reach: waiting for a gap, she died with
    -- dishes in her pack (fixture, Celestial Scion: no meal in 78 s).
    -- Under the Champion's withdrawal floor there is no later meal.
    -- Take a brief gap before the next beam even in melee range.
    local urgent=v.prefab=="alterguardian_phase3" and .66 or (quick or p.twins or p.chess or p.guardian or p.klaus) and .62 or p.volley and v.IsInArena and v:IsInArena() and not actor:IsNear(v,9) and .55 or .3
    local critical=health.currenthealth<health.maxhealth*urgent
    if combat.target==actor and actor:IsNear(v,reach) and not idle and not critical then return false end
    local p0=actor:GetPosition()
    for _,o in ipairs(TheSim:FindEntities(p0.x,0,p0.z,12,{"_combat"},omit)) do
        local c=o.components
        -- Avoid starting a 28-frame meat meal in front of a ready
        -- hatchling. Repeated interruption can consume the whole opening.
        if (not low or v.prefab=="eyeofterror" and not critical) and o~=v and o~=actor
            and c.combat and c.combat.target==actor and c.health and not c.health:IsDead()
            and not (c.combat:InCooldown() and c.combat:GetCooldown()>HEAL_TIME)
            and actor:IsNear(o,math.sqrt(c.combat:CalcHitRangeSq(actor))+2) then return false end
    end
    if item.prefab=="spidergland" then
        if require("wicker_meals").TryHealingDish(h,health.maxhealth,true) then return true end
        -- Keep the gland if a meal can be made when the fight ends.
        if h.materialHome and require("wicker_meals").HomeHealing(h,missing) then return false end
    end
    local a
    if item.components.healer then
        a=BufferedAction(actor,actor,ACTIONS.HEAL,item)
    else
        local picker=actor.components.playeractionpicker
        a=h.findAction(picker:GetInventoryActions(item,false),ACTIONS.EAT)
            or h.findAction(picker:GetInventoryActions(item,true),ACTIONS.EAT)
        if not a then return false end
    end
    if drink then
        local native=a.validfn
        a.validfn=function(action)
            return v:IsValid() and not v.components.health:IsDead() and drinkWindow()
                and item:IsValid() and climateDish(h)==item and (not native or native(action))
        end
    elseif thermal and item.prefab=="firenettles_dried" then
        local native=a.validfn
        local fight=h.duel
        a.validfn=function(action)
            -- Ordinary surface duels have no commitment. Reject an old meal
            -- after leaving the duel or switching to a different target.
            if not v:IsValid() or v.components.health:IsDead() then return false end
            if p.commit then
                if not require("wicker_commitment_live").Bound(v) then return false end
            elseif not (fight and h.duel==fight and fight.v==v) then
                return false
            end
            return yawnSafe() and Gear.CanSpend(h,item) and not threatening(v,p,actor)
                and require("wicker_combat_champion").WarmingFood(h,ice)==item and (not native or native(action))
        end
    end
    a.wickerStep=thermal and "DUEL_TEMP" or "DUEL_HEAL"
    a.wickerDuelTarget=v
    print(string.format("[Wickerbot] DUEL heal %s item=%s hp=%.0f",v.prefab,item.prefab,health.currenthealth))
    h.submit(a)
    return true
end

-- Fuelweaver's waves are part of the duel. Do not consume a cast on
-- one straggler. Re-evaluate on the next decision after success/failure.
function Duel.WeaverTools(h,v,p)
    if v.prefab~="stalker_atrium" or not p.clear then return false end
    local actor=h.actor
    if threatening(v,p,actor) or actor.sg:HasStateTag("busy") then return false end
    local inv=actor.components.inventory
    local function available(name)
        if h:reserved(name)>0 then return end
        return inv:FindItems(function(item)
            local c=item.components
            return item.prefab==name and not (c.finiteuses and c.finiteuses:GetUses()<=0)
                and not (c.fueled and c.fueled:IsEmpty())
        end)[1]
    end
    local mass,shield=0,false
    for _,e in ipairs(p.clear(v)) do
        if e.prefab=="shadowchanneler" then shield=true
        elseif e:IsNear(v,12) then mass=mass+1 end
    end
    local sanity=actor.components.sanity
    if not sanity or not actor.components.eater or mass>0 then return false end
    -- The actual insanity threshold reveals the channelers. Leave body
    -- armour in place and stop spending caps on the first native state change.
    local live=require("wicker_commitment_live")
    local function up()
        return v.components.commander and v.components.commander:GetNumSoldiers()>0
    end
    if shield and up() and not sanity:IsCrazy() and not v.sg:HasStateTag("mindcontrol") then
        local cap=inv:FindItem(function(i)
            return i.prefab=="green_cap" and i.components.perishable:IsFresh() and Gear.CanSpend(h,i)
                and actor.components.eater:PrefersToEat(i) and i.components.edible:GetSanity(actor)<0
        end)
        if cap then
            return h:inventoryAction(cap,ACTIONS.EAT,function()
                return live.Bound(v) and v:IsValid() and up() and not sanity:IsCrazy()
                    and not threatening(v,p,actor) and not v.sg:HasStateTag("mindcontrol")
                    and cap:IsValid() and cap.components.perishable:IsFresh() and Gear.CanSpend(h,cap)
            end,"DUEL_CAP")
        end
    elseif not shield and not up() and sanity:GetRealPercent()<.19
        and (not actor:IsNear(v,3) or v.components.combat:InCooldown()) then
        for _,name in ipairs({"leafymeatsouffle","vegstinger","cactus_meat_cooked"}) do
            local dish=available(name)
            if dish and actor.components.eater:PrefersToEat(dish) and dish.components.edible:GetSanity(actor)>=15
                and h:inventoryAction(dish,ACTIONS.EAT,function()
                    return live.Bound(v) and v:IsValid() and not up() and sanity:GetRealPercent()<.19
                        and not threatening(v,p,actor) and dish:IsValid() and Gear.CanSpend(h,dish)
                end,"DUEL_SANITY") then return true end
        end
    end
    return false
end

local function clearable(actor,e)
    local hp=e:IsValid() and e.components.health
    return hp and not hp:IsDead() and not (hp.IsInvincible and hp:IsInvincible())
        and not e:HasTag("NOCLICK") and actor.components.combat:CanTarget(e)
        and not (e.replica.combat and not e.replica.combat:CanBeAttacked(actor))
end

-- Things of the boss's fight that must go before the boss can be hurt or
-- before they heal it (p.clear: a list builder). They neither target her
-- nor fight back (the Fuelweaver's channelers that shield it, its woven
-- shadows that walk in to be eaten for 400 each), so the minion logic
-- above, which answers attackers, never reaches them. Struck in the gaps
-- of the boss's moves; while the boss keeps her off (p.only), only those
-- beyond its keep ring.
function Duel.Clear(h,v,p,kit,targets)
    if not p.clear then return false end
    local actor=h.actor
    if threatening(v,p,actor) then return false end
    local away=p.only and not p.only(v)
    local best,bd
    targets=targets or p.clear(v) or {}
    for _,e in ipairs(targets) do
        if clearable(actor,e) then
            local woven=e:HasTag("stalkerminion")
            local d=actor:GetDistanceSqToInst(e)
            if not away or not v:IsNear(e,p.keep or 12) or woven and d<=2.3^2 then
                if woven and d<25 then d=d+.2*e:GetDistanceSqToInst(v)-150 end
                if not bd or d<bd then best,bd=e,d end
            end
        end
    end
    if not best then return false end
    local c=actor.components.combat
    local a
    local weapon=kit.weapon
    if best:HasTag("stalkerminion") then
        local held=c:GetWeapon()
        weapon=(held==kit.weapon and actor:IsNear(best,2.5) and held) or kit.cane or kit.weapon
    end
    if c:GetWeapon()~=weapon then
        if require("wicker_amulet").Is(weapon) then return false end
        local picker=actor.components.playeractionpicker
        a=h.findAction(picker:GetInventoryActions(weapon,false),ACTIONS.EQUIP)
            or h.findAction(picker:GetInventoryActions(weapon,true),ACTIONS.EQUIP)
        if not a then return false end
        a.wickerStep="DUEL_EQUIP"
    else
        a=BufferedAction(actor,best,ACTIONS.ATTACK)
        a.wickerStep="DUEL_CLEAR"
        a.validfn=function()
            return v:IsValid() and clearable(actor,best) and not threatening(v,p,actor)
                and c:GetWeapon()==weapon and Gear.CanAttack(weapon,best)
        end
    end
    a.wickerDuelTarget=v
    if TheWorld._wickerDuelTrace then print(string.format("[Wickerbot] DUEL clear %s target=%s",v.prefab,best.prefab)) end
    h.submit(a)
    return true
end

-- A point the boss's current move must not find her inside (p.escape):
-- the Fuelweaver's mind control takes whoever is insane within its arena.
-- A landed leg only shields the far side, within four units. Use the
-- exact vanilla arc test for both arrival and the stop condition.
local function scionCover(actor,v)
    local state=v.sg and v.sg.currentstate.name
    if state~="supernova" and state~="supernova_charging" and state~="supernova_burst_pre" and state~="supernova_burst_loop" then return end
    local util=require("prefabs/wagboss_util")
    local here,b=actor:GetPosition(),v:GetPosition()
    local protected=util.IsSupernovaBlockedAtXZ(b.x,b.z,here.x,here.z,util.FindSupernovaBlockersNearXZ(here.x,here.z))
    local leash=(TUNING.ALTERGUARDIAN_PHASE4_LUNARRIFT_DEAGGRO_DIST or 24)-1
    local charging=state=="supernova" or state=="supernova_charging" and (v.sg.statemem.loops or 1)>1
    if protected and (here:Dist(b)<leash or not charging) then return here end
    local best,cost
    for _,leg in ipairs(TheSim:FindEntities(here.x,0,here.z,32,{"lunarsupernovablocker"})) do
        local centre=leg:GetPosition()
        local dir=centre-b
        if dir:LengthSq()>1 then
            dir=dir:GetNormalized()
            local goal=centre+dir*2.2
            if util.IsSupernovaBlockedAtXZ(b.x,b.z,goal.x,goal.z,{leg}) then
                -- The landed leg has a physical collider. A straight line
                -- through it passes the terrain raycast but stalls on its
                -- near side. Check both segments around the obstacle.
                local side=Vector3(-dir.z,0,dir.x)*2.6
                local avoid={{p=centre,r=1.36}}
                if here:Dist(centre)<1.5 then
                    local outward=(here-centre):GetNormalized()
                    local sign=outward:Dot(side)>=0 and 1 or -1
                    local tangent=centre+outward*1.7+side*sign
                    if clearLeg(actor,here,tangent,{}) then return tangent end
                end
                for _,via in ipairs({goal,centre+side,centre-side}) do
                    local d=here:Dist(via)+via:Dist(goal)
                    -- A distant leg can cost the entire fight. Off the
                    -- W.A.R.B.O.T. arena 10 s beyond 24 resets its health.
                    if goal:Dist(b)>=leash then d=d+64 end
                    if (not cost or d<cost) and clearLeg(actor,here,via,avoid) and (via==goal or clearLeg(actor,via,goal,avoid)) then
                        best,cost=via,d
                    end
                end
            end
        end
    end
    if charging and not best then
        -- Stay just inside the leash until the last charge loop. Avoid
        -- entering a distant shelter ten seconds before the blast ends.
        local delta=(best or here)-b
        if delta:LengthSq()>.1 then
            local wait=b+delta:GetNormalized()*(leash-2)
            if clearLeg(actor,here,wait,{}) then return wait end
        end
    end
    return best
end

-- Backed into a corner of the coast, every dodge is blocked and the only
-- open ground lies past the attacker (love-lxx day 382: 46 s at full health
-- without a step or a strike). Between its swings run out past its body.
-- A declined fight closes its own watch on the attacker. Whoever then waits
-- near it must open one again, or the next swing wakes nobody.
function Duel.Watch(h,v)
    local p=Duel.Profile(v)
    if p and v:IsValid() and not v.components.health:IsDead() then watch(h,v,p) end
end
-- For whoever waits near an attacker without fighting it: get clear first.
function Duel.Space(h,v)
    local actor=h.actor
    local p=Duel.Profile(v)
    if not p or not v:IsValid() or v.components.health:IsDead() or Profiles.Danger(v,p) then return false end
    local here,there=actor:GetPosition(),v:GetPosition()
    local safe=clearanceFor(actor,v,p,v.components.combat.GetCooldown and v.components.combat:GetCooldown() or 0)
    if not safe or here:Dist(there)>=safe then return false end
    local goal=spaceLeg(actor,here,there,safe)
    if not goal then return false end
    local a=BufferedAction(actor,nil,ACTIONS.WALKTO,nil,goal)
    a.wickerStep="DUEL_SPACE"
    a.wickerDuelTarget=v
    local issued=GetTime()
    a.validfn=function() return v:IsValid() and not Profiles.Danger(v,p) and GetTime()-issued<2 end
    watch(h,v,p)
    h.submit(a)
    return true
end
function Duel.Cornered(actor,v)
    local p=Duel.Profile(v)
    return p and v:IsValid() and actor:IsNear(v,Profiles.ThreatRadius(actor,v,p)+.4)
        and not Duel.DodgePoint(actor,v,p)
end
-- The watched attacker began a swing within reach after the given time.
function Duel.SwingSince(h,since)
    local v=h.duel and h.duel.v
    local p=v and v:IsValid() and v.sg and Duel.Profile(v)
    return p and not v.components.health:IsDead() and v.components.combat.target==h.actor
        and Profiles.Danger(v,p) and not Profiles.Recovering(v,p)
        and Profiles.TimeInState(v)<GetTime()-since
        and h.actor:IsNear(v,Profiles.ThreatRadius(h.actor,v,p)+.4)
end
function Duel.BreakOut(h,v,safe)
    local actor=h.actor
    local p=Duel.Profile(v)
    if not p or Profiles.Danger(v,p) and not Profiles.Recovering(v,p) or not Duel.Cornered(actor,v) then return false end
    local here,there=actor:GetPosition(),v:GetPosition()
    local body=v:GetPhysicsRadius(0)+actor:GetPhysicsRadius(.5)+.1
    local best,far
    for i=0,15 do
        local dir=i*math.pi/8
        local ux,uz=math.cos(dir),math.sin(dir)
        for _,length in ipairs({14,10,6}) do
            local goal=Vector3(here.x+ux*length,0,here.z+uz*length)
            local t=math.max(0,math.min(length,(there.x-here.x)*ux+(there.z-here.z)*uz))
            local pass=math.sqrt((here.x+ux*t-there.x)^2+(here.z+uz*t-there.z)^2)
            local gap=goal:Dist(there)
            if (not far or gap>far) and (pass>=body or t==0) and clearLeg(actor,here,goal,{}) and (not safe or safe(goal)) then
                best,far=goal,gap
            end
        end
    end
    if not best or far<=here:Dist(there)+2 then return false end
    local a=BufferedAction(actor,nil,ACTIONS.WALKTO,nil,best)
    a.wickerStep="DUEL_BREAK_OUT"
    a.wickerDuelTarget=v
    local issued=GetTime()
    a.validfn=function() return v:IsValid() and GetTime()-issued<3 end
    h.submit(a)
    return true
end
function Duel.Escape(h,v,p)
    local goal=p.cover and scionCover(h.actor,v) or p.escape and p.escape(h.actor,v,Duel.ClearLeg)
    if not goal then return false end
    local actor=h.actor
    if v.prefab=="stalker_atrium" and actor:GetPosition():DistSq(goal)<.01 then
        return false,"waiting for the channel to end",.1,"combat_cooldown"
    end
    if v.prefab=="stalker_atrium" and not clearLeg(actor,actor:GetPosition(),goal,{}) then
        -- Use only a point offered by the native picker. A failed blink
        -- returns to observation, never teleport the player directly.
        local inv=actor.components.inventory
        if h:reserved("orangestaff")==0 and not require("wicker_keepout").Contains(goal)
            and actor:GetPosition():DistSq(goal)<=16*16 and GetTime()>=(h.blinkAfter or 0) then
            local staff=inv:GetEquippedItem(EQUIPSLOTS.HANDS)
            if not staff or staff.prefab~="orangestaff" then
                staff=inv:FindItem(function(i) return i.prefab=="orangestaff" end)
            end
            if staff and staff.components.blinkstaff and not actor.sg:HasStateTag("busy") then
                Movement.Equip(h,staff)
                if inv:GetEquippedItem(EQUIPSLOTS.HANDS)==staff then
                    local picker=actor.components.playeractionpicker
                    local act=h.findAction(picker:GetPointActions(goal,staff,true),ACTIONS.BLINK)
                    if act then
                        act.wickerStep="DUEL_BLINK"
                        act.wickerDuelTarget=v
                        h.blinkAfter=GetTime()+2
                        h.submit(act)
                        return true
                    end
                end
            end
        end
        return false
    end
    if v.prefab=="alterguardian_phase3" or v.prefab=="stalker_atrium" then Movement.Equip(h,Gear.Cane(h)) end
    if actor:GetPosition():DistSq(goal)<((p.cover or v.prefab=="stalker_atrium") and .01 or 1) then return false,"out of its reach",.25,"combat_cooldown" end
    local a=BufferedAction(actor,nil,ACTIONS.WALKTO,nil,goal)
    a.wickerStep="DUEL_ESCAPE"
    a.wickerDuelTarget=v
    local issued=GetTime()
    a.validfn=function() return v:IsValid() and GetTime()-issued<1.5 end
    h.submit(a)
    return true
end

-- A boss that drops whoever leaves its arena (p.bounds: centre and half
-- size of a square) is kept off inside it: kept off 22 from the Atrium
-- Gate, the Fuelweaver dropped her and decayed at the gate.
local function inBounds(v,p,goal)
    if not p.bounds then return goal end
    local c,half=p.bounds(v)
    if not c then return goal end
    half=half-1
    return Vector3(math.max(c.x-half,math.min(c.x+half,goal.x)),0,math.max(c.z-half,math.min(c.z+half,goal.z)))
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
            local goal=inBounds(v,p,there+Vector3(math.cos(dir),0,math.sin(dir))*(keep+1.5))
            if here:DistSq(goal)>.25 and clearLeg(actor,here,goal,{}) then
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
        local goal=inBounds(v,p,there+away:GetNormalized()*(keep+1))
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

-- Her player's own way with a torch (2026-12-26): it throws two lances and
-- then stops to grow them back; a torch blow just then sets the eye ice
-- alight and staggers it. LIGHT never could: it cannot be lit by hand, only a
-- blow carries the flame. A lance lands 6 or more ahead of it, so while the
-- second one falls the safe place is right beside it, and from there the blow
-- is in before the ice is back (frame 9 of icegrow puts fire out).
-- Its ring (5.5) slows her to .6, so she sets out as the second throw begins:
-- it turns only a degree a frame, and until frame 30.
Duel.TORCH_BESIDE,Duel.TORCH_COLD,Duel.TORCH_KEEP=2.4,3,6
function Duel.Torch(h)
    local inv=h.actor.components.inventory
    local function lit(i)
        local f=i and i.prefab=="torch" and i.components.lighter and i.components.fueled
        return f and f.currentfuel>6 or false
    end
    local held=inv:GetEquippedItem(EQUIPSLOTS.HANDS)
    return lit(held) and held or inv:FindItem(lit)
end
function Duel.TorchBlow(h,v,p)
    if v.prefab~="mutateddeerclops" or Targets.AssistMode(v) then return false end
    local sg,b,actor=v.sg,v.components.burnable,h.actor
    if not sg or not b or b:IsBurning() or sg.mem.noeyeice or sg:HasStateTag("staggered") or sg:HasStateTag("struggle")
        or actor.sg:HasStateTag("busy") then return false end
    local c=actor.components
    -- Its ring takes her warmth at once, a few health a visit: that is the
    -- price of the blow, weighed before she goes in and not beside it.
    if c.temperature and c.temperature:GetCurrent()<Duel.TORCH_COLD and not actor:IsNear(v,5.5) then
        if TheWorld._wickerDuelTrace then print(string.format("[Wickerbot] TORCH cold T=%.1f",c.temperature:GetCurrent())) end
        return false
    end
    local inv=c.inventory
    local function charged(i) return Gear.Igniter(i,v) end
    if charged(inv:GetEquippedItem(EQUIPSLOTS.HANDS)) or inv:FindItem(charged) then return false end
    local torch=Duel.Torch(h)
    if not torch then return false end
    local state,t=sg.currentstate.name,Profiles.TimeInState(v)
    local lance=state=="icelance"
    local here,there=actor:GetPosition(),v:GetPosition()
    local spot
    if lance then
        -- The first of the two leaves noice at 0 from about its frame 34 on,
        -- so which throw this is gets settled before that. Asked again at
        -- frame 35 the ice was not yet spent, and she walked off (trial).
        local began=GetTime()-t
        if sg.mem.noice==0 and t<30*FRAMES then v._wickerSecondLance=began end
        local second=v._wickerSecondLance and math.abs(v._wickerSecondLance-began)<3*FRAMES
        if TheWorld._wickerDuelTrace and t>=30*FRAMES then
            print(string.format("[Wickerbot] TORCH throw f=%.0f noice=%s second=%s T=%.1f",t/FRAMES,tostring(sg.mem.noice),tostring(second),c.temperature and c.temperature:GetCurrent() or 99))
        end
        if sg.mem.noice~=1 and not second then return false end
        if t>=30*FRAMES and t<62*FRAMES then
            local x,z=Profiles.LancePoint(actor,v,Profiles.Move(v,p))
            if not x then return false end
            spot=Vector3(x,0,z)
        end
    elseif sg.mem.noice~=1 or sg:HasStateTag("attack") or state=="icegrow" and t>4*FRAMES then return false end
    local speed=math.max(1,c.locomotor:GetRunSpeed())
    local reach=math.sqrt(c.combat:CalcAttackRangeSq(v))
    local clear=6.2
    local facing=lance and t<30*FRAMES and -math.rad(v.Transform:GetRotation())
    local near=here:Dist(there)<=reach-.1
    if near and sg.mem.noice==1 and not facing and (not spot or here:Dist(spot)>=clear) then
        if inv:GetEquippedItem(EQUIPSLOTS.HANDS)~=torch and not Movement.Equip(h,torch) then
            if TheWorld._wickerDuelTrace then print("[Wickerbot] TORCH no equip") end
            return false
        end
        local a=BufferedAction(actor,v,ACTIONS.ATTACK)
        a.wickerStep,a.wickerDuelTarget="TORCH_BLOW",v
        a.validfn=function() return v:IsValid() and not b:IsBurning() and v.sg.mem.noice==1 and not v.sg:HasStateTag("staggered") end
        print(string.format("[Wickerbot] DUEL ignite %s step=TORCH_BLOW state=%s f=%.0f d=%.1f",v.prefab,state,t/FRAMES,here:Dist(there)))
        h.submit(a)
        return true
    end
    -- Where to stand: the nearest place beside it outside the marked circle,
    -- reached before the lance is down, or before the ice starts to grow.
    local left=(spot or facing) and 59*FRAMES-t or lance and 82*FRAMES-t or 4*FRAMES
    local best,bd
    local mine=math.atan2(here.z-there.z,here.x-there.x)
    for i=0,11 do
        local angle=mine+i*math.pi/6
        local goal=there+Vector3(math.cos(angle),0,math.sin(angle))*Duel.TORCH_BESIDE
        local d=goal:Dist(here)
        local slow=math.max(0,math.min(d,5.5-Duel.TORCH_BESIDE))
        local apart=facing and math.abs((angle-facing+math.pi)%(2*math.pi)-math.pi)
        if (not spot or goal:Dist(spot)>=clear) and (not apart or apart>=math.rad(85)+math.max(0,30*FRAMES-t)*30*math.pi/180)
            and (d-slow)/speed+slow/(speed*(actor:HasTag("groggy") and 1 or .6))<=left
            and (not bd or d<bd) and clearLeg(actor,here,goal,{}) then best,bd=goal,d end
    end
    if TheWorld._wickerDuelTrace then
        print(string.format("[Wickerbot] TORCH f=%.0f state=%s noice=%s d=%.2f reach=%.2f spot=%s left=%.2f go=%s",t/FRAMES,state,tostring(sg.mem.noice),here:Dist(there),reach,
            spot and string.format("%.2f",here:Dist(spot)) or "-",left,bd and string.format("%.2f",bd) or "-"))
    end
    if not best then return false end
    if bd<.35 then
        local run=watch(h,v,p)
        askTick(h,run,FRAMES)
        return true,"beside it for the torch",FRAMES,"combat_cooldown"
    end
    local a=BufferedAction(actor,nil,ACTIONS.WALKTO,nil,best)
    a.wickerStep,a.wickerDuelTarget="TORCH_BESIDE",v
    local issued=GetTime()
    -- The walk ends the moment the blow can be struck: she stood beside it
    -- until the walk's own second was over, and the ice was back (trial).
    a.validfn=function()
        if not v:IsValid() or GetTime()-issued>=1.2 or b:IsBurning() then return false end
        local at=actor:GetPosition()
        return not (v.sg.mem.noice==1 and at:Dist(v:GetPosition())<=reach-.1 and (not spot or at:Dist(spot)>=clear))
    end
    local run=watch(h,v,p)
    if run.wake then run.wake:Cancel();run.wake=nil end
    askTick(h,run,math.max(FRAMES,math.max((bd-(reach-Duel.TORCH_BESIDE))/speed,sg.mem.noice==1 and 0 or 34*FRAMES-t)+FRAMES))
    h.submit(a)
    return true
end

-- A fire staff from its range.
function Duel.Ignite(h,v,p)
    if not (p.ignite and p.ignite(v)) or Targets.AssistMode(v) then return false end
    local actor=h.actor
    if threatening(v,p,actor) then return false end
    local inv=actor.components.inventory
    local a
    local function charged(i) return Gear.Igniter(i,v) and not i.components.equippable:IsRestricted(actor) end
    -- FindItem skips the hands: once equipped the staff is found there.
    local held=inv:GetEquippedItem(EQUIPSLOTS.HANDS)
    local staff=charged(held) and held or inv:FindItem(charged)
    if staff then
        if held~=staff then
            -- In this same frame: a separate step lost the staff to the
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
        -- With a torch it is a blow from beside it, timed by Duel.TorchBlow.
        return false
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

-- The same defense works while seeking cover in a sealed room and
-- after a withdrawal. Never open a second fight from here.
function Duel.ShadowRetreat(h,v)
    if not (v and (v.prefab=="shrouden" or v.prefab=="charlie_boss") and v:IsValid() and v.IsInArena and v:IsInArena()
        and v.sg and not v.components.health:IsDead()) then return false end
    local actor=h.actor
    if not TheWorld.Map:IsPointInCharlieBossArena(actor:GetPosition():Get()) then return false end
    local p=Duel.Profile(v)
    if not p then return false end
    if p.queen and Shadow().QueenReturn(h,v,Duel.ClearLeg,Movement.Equip,Gear.Cane(h)) then return true end
    if p.queen and queenStep(h,v,p,true) then return true end
    if Duel.Guard(h,v) then return true end
    if p.volley and Shadow().HandEscape(h,v,Duel.ClearLeg,Movement.Equip,Gear.Cane(h)) then return true end
    if actor.components.health:GetPercent()<.75 then
        if Shadow().Grab(actor,v) and Shadow().Blink(h,v,Movement.Equip,false,true) then return true end
        if Shadow().Spikes(h,v,Duel.ClearLeg) then return true end
        if Duel.Heal(h,v,p) then return true end
    end
    return Shadow().AtEdge(actor,v) and Shadow().Blink(h,v,Movement.Equip,false,true) or false
end

-- Protect before yawn frame 50. The 14-second cooldown starts at frame
-- 22, so an active yawn is still unsafe even with a fresh cooldown.
function Duel.YawnFood(h,v,p)
    local a=h.actor
    local function due()
        if not v:IsValid() or v.components.health:IsDead() or not v:HasTag("hibernation")
            or a:HasDebuff("shroomsleepimmunity") or not a:IsNear(v,25)
            or threatening(v,p,a) then return false end
        local t=v.components.timer
        return v.sg:HasStateTag("yawn") or not t or not t:TimerExists("Yawn") or t:GetTimeLeft("Yawn")<2
    end
    if not a.components.eater or a.sg:HasStateTag("busy") or not due() then return false end
    local cake=a.components.inventory:FindItem(function(i)
        return i.prefab=="shroomcake" and Gear.CanSpend(h,i) and a.components.eater:PrefersToEat(i)
    end)
    if not cake then return false end
    return h:inventoryAction(cake,ACTIONS.EAT,function()
        return due() and Gear.CanSpend(h,cake) and a.components.eater:PrefersToEat(cake)
    end,"DUEL_YAWN")
end

-- A miner hat in the sandstorm cuts cane speed from 7.5 to 3.
-- Keep the lamp until the portable spell is active on this actor.
function Duel.AntlionLight(h,v,valid)
    local a=h.actor
    local c=a.components
    if not require("wicker_season_gear").InStorm(a) or a.sg:HasStateTag("busy") then return false end
    local inv=c.inventory
    local head=inv:GetEquippedItem(EQUIPSLOTS.HEAD)
    local goggles=head and head:HasTag("goggles") and head or inv:FindItem(function(i)
        return i:HasTag("goggles") and i.components.equippable and not i.components.equippable:IsRestricted(a)
            and Gear.CanSpend(h,i)
    end)
    if not goggles then return false end
    local function visible()
        return not TheWorld.state.isnight or Shadow().Lit(a) or require("wicker_dark").Moonlit(a)
    end
    if not visible() then
        local berry=inv:FindItem(function(i)
            return i.prefab=="wormlight" and Gear.CanSpend(h,i) and c.eater:PrefersToEat(i)
        end)
        if not berry then return false end
        return h:inventoryAction(berry,ACTIONS.EAT,function()
            return valid() and not visible() and Gear.CanSpend(h,berry)
        end,"DUEL_LIGHT")
    end
    if head==goggles or head and head.components.equippable:ShouldPreventUnequipping() then return false end
    local picker=c.playeractionpicker
    local act=h.findAction(picker:GetInventoryActions(goggles,false),ACTIONS.EQUIP)
        or h.findAction(picker:GetInventoryActions(goggles,true),ACTIONS.EQUIP)
    if not act then return false end
    local native=act.validfn
    act.validfn=function(action)
        return (not native or native(action)) and valid() and visible() and goggles:IsValid()
            and goggles.components.inventoryitem:GetGrandOwner()==a and Gear.CanSpend(h,goggles)
    end
    act.wickerStep="ANTLION_GOGGLES"
    h.submit(act)
    return true
end

function Duel.Work(h,v,kitFor)
    local p=Duel.Profile(v)
    if not p then return false end
    local busy,left=Duel.Committed(h)
    if busy then return false,"calming it",math.max(FRAMES,left),"combat_cooldown" end
    if Duel.Calm(h,v) then return true end
    if v.prefab=="antlion" then
        local function safe()
            return v:IsValid() and not v.components.health:IsDead() and not threatening(v,p,h.actor)
        end
        if safe() and Duel.AntlionLight(h,v,safe) then return true end
    end
    -- A scripted boss (p.commit) is fought only inside its commitment
    -- window: after a withdrawal, a plain duel took her back in at 69% and
    -- the next spin killed her.
    -- The Eye and Twins fly in invulnerable until f122. A failed
    -- CanTarget here used to trigger a retreat before they landed.
    if p.arrival and v.sg and p.arrival[v.sg.currentstate.name]
        and (v.components.health:IsInvincible() or v.sg:HasStateTag("noattack")) then
        return false,"waiting for landing",.15,"combat_cooldown"
    end
    if p.commit and not require("wicker_commitment_live").Bound(v) then return false,"needs a commitment" end
    -- A spin aimed at another target can take the Guardian well beyond
    -- its 40-unit chase range. Do not keep dodging away from a distant cast.
    if v.prefab=="alterguardian_phase2" and not h.actor:IsNear(v,45)
        and require("wicker_combat_champion").Rejoin(h,v) then return true end
    if p.queen and Shadow().QueenReturn(h,v,Duel.ClearLeg,Movement.Equip,Gear.Cane(h)) then return true end
    if v.prefab=="shrouden" then
        local move=Profiles.Move(v,p)
        local actor=h.actor
        if not threatening(v,p,actor) and Shadow().HandEscape(h,v,Duel.ClearLeg,Movement.Equip,Gear.Cane(h)) then return true end
        if Shadow().AtEdge(actor,v) and Shadow().Blink(h,v,Movement.Equip,false,true) then return true end
        if not threatening(v,p,actor) and Shadow().Spikes(h,v,Duel.ClearLeg) then return true end
        if not threatening(v,p,actor) and actor.components.health:GetPercent()<.75
            and Shadow().Grab(actor,v) and Shadow().Blink(h,v,Movement.Equip,false,true) then return true end
        if not threatening(v,p,actor) then
            local point=Shadow().Bite(actor,v,Duel.ClearLeg)
            if point then
                Movement.Equip(h,Gear.Cane(h))
                local a=BufferedAction(actor,nil,ACTIONS.WALKTO,nil,point)
                a.wickerStep="DUEL_BITE_ESCAPE"
                a.wickerDuelTarget=v
                local issued=GetTime()
                a.validfn=function()
                    return v:IsValid() and GetTime()-issued<.55 and not threatening(v,p,actor)
                end
                h.submit(a)
                return true
            end
        end
        if actor.components.health:GetPercent()<.75 and Duel.Heal(h,v,p) then return true end
        if not threatening(v,p,actor) and v.IsInArena and v:IsInArena() and actor:IsNear(v,8)
            and Gear.Pipe(h,v)
            and Shadow().Space(h,v,Duel.ClearLeg,Movement.Equip,Gear.Cane(h)) then return true end
        if move and (move.chase or move.box) and Duel.Guard(h,v) then return true end
    end
    if (v.prefab=="alterguardian_phase3" or v.prefab=="alterguardian_phase2")
        and require("wicker_combat_champion").Blink(h,v) then return true end
    if v.prefab=="stalker_atrium" and p.bounds then
        local gate=p.bounds(v)
        local here=h.actor:GetPosition()
        if gate and math.max(math.abs(here.x-gate.x),math.abs(here.z-gate.z))>13.55 then
            local acted,why,delay,signal=Duel.Escape(h,v,p)
            if acted or signal then return acted,why,delay,signal end
        end
    end
    do
        local acted,why,delay,signal=Duel.TorchBlow(h,v,p)
        if signal then return false,why,delay,signal end
        if acted then return true end
    end
    local avoiding,blocked=Duel.Avoid(h,v,p)
    if avoiding then return true end
    if blocked and not threatening(v,p,h.actor) then
        return false,"waiting for a safe crossing",.1,"combat_cooldown"
    end
    do
        local acted,why,delay,signal=Duel.Escape(h,v,p)
        if acted or signal then return acted,why,delay,signal end
    end
    if Duel.Heal(h,v,p) then return true end
    if p.commit and p.commit.key=="celestial_champion" and not threatening(v,p,h.actor)
        and require("wicker_combat_champion").Recover(h,v) then return true end
    if p.queen and not threatening(v,p,h.actor) and Shadow().Ration(h,v,true) then return true end
    if (p.volley or p.queen) and not threatening(v,p,h.actor) and (Shadow().Ration(h,v) or Shadow().Repair(h,v,Gear.CanSpend)) then return true end
    if p.clear then
        if Duel.WeaverTools(h,v,p) then return true end
        local targets=p.clear(v) or {}
        if #targets>0 then
            local kit=kitFor(h,v,p,false)
            if kit then
                local acted,why,delay,signal=Duel.Clear(h,v,p,kit,targets)
                if acted or signal then return acted,why,delay,signal end
            end
        end
    end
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
        return Duel.KeepOff(h,v,p,v.prefab=="mutateddeerclops" and not Gear.Igniter(h.actor.components.inventory:FindItem(function(i) return Gear.Igniter(i,v) end),v)
            and Duel.Torch(h) and Duel.TORCH_KEEP or p.keep)
    end
    local kit,refusal=kitFor(h,v,p)
    if not kit then
        if TheWorld._wickerDuelTrace then print("[Wickerbot] DUEL nokit "..v.prefab.." "..tostring(refusal)) end
        -- A blocked swing is not a blocked dodge. Step clear of terrain
        -- before retrying the strike, even if the boss is right on top of her.
        if p.commit and p.commit.key=="celestial_champion" and refusal=="no clear line"
            and Profiles.Danger(v,p) and Duel.Guard(h,v) then return true end
        if v.prefab=="eyeofterror" and refusal=="no clear line" then
            if Duel.Guard(h,v) then return true end
            local goal=not Profiles.Danger(v,p) and Duel.EyeRejoin(h.actor,v)
            if not goal then return false,"waiting for the Eye to return to land",.2,"combat_cooldown" end
            Movement.Equip(h,Gear.Cane(h))
            local step=BufferedAction(h.actor,nil,ACTIONS.WALKTO,nil,goal)
            step.wickerStep="DUEL_REJOIN"
            step.wickerDuelTarget=v
            local issued=GetTime()
            step.validfn=function()
                return v:IsValid() and not Profiles.Danger(v,p) and GetTime()-issued<1
                    and require("wicker_commitment_live").Bound(v)
            end
            h.submit(step)
            return true
        end
        if p.commit and refusal=="no clear line" then
            local actor=h.actor
            local here,there=actor:GetPosition(),v:GetPosition()
            if Profiles.Champion(v) then
                local goal=require("wicker_combat_champion").UnblockGoal(actor,here,there)
                if not goal then return false,"waiting for a clear flank",.2,"combat_cooldown" end
                Movement.Equip(h,Gear.Cane(h))
                local step=BufferedAction(actor,nil,ACTIONS.WALKTO,nil,goal)
                step.wickerStep,step.wickerDuelTarget="DUEL_UNBLOCK",v
                local issued=GetTime()
                step.validfn=function()
                    return v:IsValid() and require("wicker_commitment_live").Bound(v) and GetTime()-issued<1
                        and not Profiles.Danger(v,p) and v:GetPosition():DistSq(there)<4
                end
                h.submit(step)
                return true
            end
            local heading=math.atan2(here.z-there.z,here.x-there.x)
            for _,distance in ipairs({6,3,1.5}) do
                for _,turn in ipairs({0,.7,-.7,1.4,-1.4,2.1,-2.1,math.pi}) do
                    local goal=here+Vector3(math.cos(heading+turn),0,math.sin(heading+turn))*distance
                    if clearLeg(actor,here,goal,{}) then
                        Movement.Equip(h,Gear.Cane(h))
                        local step=BufferedAction(actor,nil,ACTIONS.WALKTO,nil,goal)
                        step.wickerStep="DUEL_UNBLOCK"
                        step.wickerDuelTarget=v
                        local issued=GetTime()
                        step.validfn=function() return v:IsValid() and GetTime()-issued<1 end
                        h.submit(step)
                        return true
                    end
                end
            end
        end
        if h.duel and h.duel.v==v then h.duel.close() end
        return false,refusal or "no kit"
    end
    if v.prefab=="mutatedwarg" and Varg().Dodge(h,v,clearLeg) then return true end
    if v.prefab=="mutatedwarg" then
        local acted,why,delay,signal=Varg().Howl(h,v,clearLeg)
        if signal then askTick(h,watch(h,v,p),delay) end
        if acted or signal then return acted,why,delay,signal end
    end
    -- A hound in reach is struck whenever the boss's move cannot reach her
    -- (beside its flame, it is its own swing she waits out: trials took
    -- 11-25 bites standing there). With its flame at her due, only from
    -- off its bite: the first flame is 20 frames away, a swing about 12.
    local actor=h.actor
    if not threatening(v,p,actor) then
        local due=p.flank and p.flank(v) and v.components.combat.target==actor
        local bite=due and math.sqrt(v.components.combat:CalcHitRangeSq(actor))+MARGIN
        if not kit.bomb and not (due and actor:IsNear(v,bite)) then
            -- Against a spider queen the brood kept her swinging: for 14 s the two
            -- log suits stayed in the pack, and spiders took 48 of her 95 health (SV1).
            if kit.armor and not Movement.Snaps(h,v,kit.armor) then
                for _,f in ipairs(Profiles.Minions(v,actor)) do
                    local c=f:IsValid() and f.components.combat
                    if c and c.target==actor and actor:IsNear(f,5) then Movement.Equip(h,kit.armor); break end
                end
            end
            local acted,incoming=Duel.Minion(h,v,kit)
            if acted then return true end
            if incoming then
                askTick(h,watch(h,v,p),2*FRAMES)
                return false,"intercept hound turning on Varg",2*FRAMES,"combat_cooldown"
            end
        end
    end
    if not Profiles.Danger(v,p) then
        if v.prefab=="mutatedwarg" and Varg().LeadWindow(actor,v) and Varg().Steer(h,v,nil,clearLeg) then return true end
        local flanked,why,delay,signal=Duel.Flank(h,v,p,kit.reach)
        if flanked or signal then return flanked,why,delay,signal end
    end
    if v.prefab=="bearger" and Duel.YawnFood(h,v,p) then return true end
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
    local actor=h.actor
    plan,why=Movement.LitPlan(actor,plan,v,p,nil,h.coolingPost)
    if not plan then Duel.Release(h,v) return false,why end
    h.duelDeclined=nil
    local run=watch(h,v,p)
    if plan.stage=="attack" and Movement.SameSwing(actor,v) then
        plan={stage="wait",why="finishing the previous swing",delay=FRAMES}
    elseif plan.stage=="attack" and not (kit.bomb or kit.pipe or kit.returning or kit.unarmed) then
        local how,point=Movement.Draw(h,run,v,kit)
        if how=="walk" then plan={stage="approach",point=point}
        elseif how then plan={stage="wait",why="her torch is not alight yet",delay=FRAMES} end
    end
    if plan.stage=="wait" then
        -- A parked task only resumes on the next tick: ask for one when the
        -- wait ends, or the creature closes in during a whole brain period.
        Movement.Wait(h,run,"duel",plan.delay)
        return false,plan.why,plan.delay,"combat_cooldown"
    end
    local a
    if plan.stage=="dodge" then
        local move=Profiles.Move(v,p)
        -- Keep the body armour through the spin, including dark hours
        -- when the lamp occupies the other armour slot.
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
        -- The initial escape may be forced sideways by our own bomb.
        -- Recalculate as soon as the route behind the Queen opens.
        local recheckBomb=move and move.lanes and Gear.BombPending(actor)
        local closing=v.prefab=="alterguardian_phase2" and require("wicker_combat_champion").WatchWalk(actor,v)
        local issued=GetTime()
        a.validfn=function()
            if not v:IsValid() then return false end
            if closing and closing() then return false end
            if move and move.lanes and Profiles.AimedAway(actor,v,p) then return false end
            if recheckBomb and not Gear.BombPending(actor) then return false end
            -- An early step ends at the windup: the reflex tick re-aims the
            -- dodge from where both of them stand by then.
            if move and move.boostAfter and move.boostAfter>0 and elapsed<(move.boostAfter+1)*FRAMES
                and Profiles.TimeInState(v)>=(move.boostAfter+1)*FRAMES then return false end
            if move and move.hold and elapsed<move.hold and (Profiles.Move(v,p)~=move or Profiles.TimeInState(v)>=move.hold) then return false end
            if move and move.laser and elapsed<21*FRAMES and Profiles.TimeInState(v)>=21*FRAMES then return false end
            if early then return not threatening(v,p,actor) end
            if v.prefab=="shrouden" and Shadow().RecheckWalk(h,v,p.moves,move,issued) then return false end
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
            if plan.afterSpin then
                return v:IsValid() and GetTime()-issued<.35 and Duel.AfterSpin(actor,v)~=nil
            end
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
            if not v:IsValid() or GetTime()-issued>=.35 then return false end
            if plan.firing then
                return Gear.QueenMode(v)=="vine" and not threatening(v,p,actor)
            end
            return not Profiles.Danger(v,p)
        end
    elseif plan.stage=="equip" then
        if require("wicker_amulet").Is(plan.item) then return false end
        local picker=actor.components.playeractionpicker
        a=h.findAction(picker:GetInventoryActions(plan.item,false),ACTIONS.EQUIP)
            or h.findAction(picker:GetInventoryActions(plan.item,true),ACTIONS.EQUIP)
        if not a then return false end
        a.wickerStep="DUEL_EQUIP"
        if Movement.NightFoe(actor,v) then actor._wickerArming=GetTime() end
    else
        -- The navigator already refused this approach. Return control to
        -- escape instead of issuing the same unreachable strike every frame.
        -- Dodge plans above and an enemy that moves into range still win.
        local refused=h.noWayTo
        if refused and refused.guid==v.GUID and GetTime()-refused.at<2
            and actor:GetDistanceSqToInst(v)>actor.components.combat:CalcAttackRangeSq(v) then
            return false,"no land approach"
        end
        a=BufferedAction(actor,v,ACTIONS.ATTACK)
        a.wickerStep="DUEL_STRIKE"
        a.wickerEffect=false
        a.wickerCombat={target=v,weapon=kit.weapon,unarmed=kit.unarmed,pipe=kit.pipe,returning=kit.returning,boss=p.boss,bomb=kit.bomb}
        local assisting=Targets.AssistMode(v) and not Targets.Hunted(v)
        local native=a.validfn
        a.validfn=function(act)
            if assisting and not Targets.Assisted(v) then return false end
            if native and not native(act) then return false end
            if not v:IsValid() or v.components.health:IsDead() then return false end
            if v.prefab=="warg" and Profiles.Get(v)~=p then return false end
            if (kit.pipe or kit.bomb) and not Gear.CanSpend(h,kit.weapon,v) then return false end
            if kit.bomb then return false end
            if p.queen and (not Gear.QueenStrike(h,v,kit) or Queen().Unsafe(actor,v,p,not (kit.pipe or kit.returning))) then return false end
            if kit.pipe and (not Gear.CanAttack(kit.weapon,v) or h:reserved("houndstooth")>0) then return false end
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
