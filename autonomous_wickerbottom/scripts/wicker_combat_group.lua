-- Group director: two or more profiled creatures fighting her at once
-- (hound packs, spider swarms, frog rain, killer bees). A group in this game
-- is several fixed rhythms laid over each other, so the fight is split back
-- into single exchanges:
--
--   * every engaged creature is watched; any windup that can reach her wakes
--     the brain in the same frame (house.reflex), as in the duel;
--   * a dodge leaves the radius of every creature winding up before its own
--     damage frame, and stays away from the ones that could start next;
--   * a swing goes to the creature that dies soonest among those she can hit
--     without another one landing first; the stock walk cancels her swing as
--     soon as a windup asks for a dodge (attack cancel);
--   * between swings she stands at the edge of her reach, on the side away
--     from the rest of the group, so a single step leaves every radius.
--
-- The stock attack stategraph, combat component and armor settle every hit.
local Movement=require("wicker_combat_movement")
local Profiles=require("wicker_combat_profiles")
local Duel=require("wicker_combat_duel")
local Tinder=require("wicker_combat_tinder")
local Pursuit=require("wicker_pursuit")
local Group={}

local omit={"INLIMBO","FX","NOCLICK","playerghost"}
-- Wide enough to see a pack running in while there is still time to read
-- the sleep book before the first of them arrives (a hound covers 24 m in
-- 2 s; the book needs 50 frames).
local SCAN=24
Group.SCAN=SCAN
local MARGIN=.6
-- Her swing lands 8 frames into the stock attack state.
local function swing() return 8*FRAMES end
local Targets=require("wicker_combat_targets")

local function alive(v)
    return v and v:IsValid() and v.components.health and not v.components.health:IsDead()
end

local function engaged(actor,v)
    local c=v.components
    if v==actor or not alive(v) or not c.combat or c.sleeper and c.sleeper:IsAsleep()
        or c.freezable and c.freezable:IsFrozen() then return false end
    if c.combat.target==actor or Pursuit.Taunting(actor,v) then return true end
    return v==actor._wickerLastAttacker and GetTime()-(actor._wickerHitTime or -math.huge)<2
end

-- Everyone fighting her now. Mixing bosses outside a known encounter makes
-- the picture unreadable: the caller leaves the group to the retreat.
function Group.Engaged(actor)
    local p=actor:GetPosition()
    local list,unknown,formation={},nil,nil
    for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,SCAN,{"_combat"},omit)) do
        if engaged(actor,v) and actor:GetDistanceSqToInst(v)<=SCAN*SCAN then
            local prof=Profiles.Get(v)
            local family=prof and (not prof.boss and "ordinary" or Profiles.Formation(v))
            if family and (not formation or formation==family) then
                formation=family
                list[#list+1]={v=v,p=prof}
            else
                unknown=unknown or v
            end
        end
    end
    return list,unknown
end

-- A bite this small through her armor costs less than the swings a dodge
-- gives up, so its windups are taken while she keeps hitting ("brawl"):
--   up to 2.5% of her health (a frog or killer bee through a log suit: 2)
--   while she is above 1.5 times the floor;
--   up to 5% (a hound through a log suit: 4) while she is above 70%.
-- Below that every windup is dodged again. Group round g2: dodging every
-- hound windup cost 4 to 11 bites in 90 s and killed one hound of three.
local function cheapHit(actor,kit,v)
    local health=actor.components.health
    local hit=kit.hits and kit.hits[v]
    if not hit then return false end
    local max,now=health.maxhealth,health.currenthealth
    return hit<=math.max(2.5,max*.025) and now>max*Targets.FLOOR*1.5 or hit<=max*.05 and now>max*.7
end

-- One creature as the planner sees it this frame.
local function read(actor,e,kit)
    local v,p=e.v,e.p
    local loco=v.components.locomotor
    e.pos=v:GetPosition()
    e.d=actor:GetPosition():Dist(e.pos)
    e.R=Profiles.ThreatRadius(actor,v,p)
    e.danger=Profiles.Danger(v,p) and not Profiles.Recovering(v,p)
    e.left=e.danger and math.max(0,Profiles.Impact(v,p)-Profiles.TimeInState(v)) or nil
    local combat=v.components.combat
    e.ready=combat.GetCooldown and combat:GetCooldown() or 0
    e.speed=loco and math.max(loco:GetRunSpeed(),loco.walkspeed or 0) or 0
    local move=Profiles.Move(v,p)
    e.spin=v.prefab=="mossling" and move and move.side
    e.cheap=not e.spin and p.class~="kite" and kit and cheapHit(actor,kit,v) or false
    if e.spin then
        -- A running spin can hit immediately. Its long state duration
        -- isn't a safe windup, even with both armor pieces equipped.
        e.left=0
        local rot=v.Transform and math.rad(v.Transform:GetRotation())
        local away=actor:GetPosition()
        e.axis=rot and Vector3(math.cos(rot),0,-math.sin(rot)) or (away-e.pos):GetNormalized()
    end
    e.stunned=v.sg and (v.sg:HasStateTag("hit") or v.sg.currentstate and v.sg.currentstate.name:find("hit")~=nil) or false
    return e
end

-- Seconds to spare in a windup on her: what is left before its damage frame,
-- less the walk out of its radius. A frog's tongue (25 frames) leaves time
-- for her swing (8) and the step after it; a hound's bite (16) does not
-- once it is close.
local function slack(e,speed)
    if not e.danger then return math.huge end
    return e.left-(math.max(0,e.R+MARGIN-e.d)/speed+2*FRAMES)
end

-- Time she still needs for the swing in hand to land.
local function swingLeft(actor)
    local sg=actor.sg
    if sg and sg:HasStateTag("abouttoattack") and sg.GetTimeInState then
        return math.max(0,swing()-sg:GetTimeInState())
    end
    return swing()
end

-- Time to step out of a circle of radius r around c, walking from a along the
-- unit direction u: 0 when already outside, nil when the walk never leaves it.
local function exitDistance(a,u,c,r)
    local ox,oz=a.x-c.x,a.z-c.z
    local d2=ox*ox+oz*oz
    if d2>=r*r then return 0 end
    local b=ox*u.x+oz*u.z
    local disc=b*b-(d2-r*r)
    return -b+math.sqrt(math.max(0,disc))
end

-- Burning ground near her (a fire hound's houndfire, wildfire): steps and
-- standing spots keep clear of it.
local function hazards(actor)
    local p=actor:GetPosition()
    local list={}
    for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,SCAN,nil,omit,{"fire"})) do
        list[#list+1]={p=v:GetPosition(),r=2.2}
    end
    return list
end

-- Stay near a real rod during an orphaned brood fight. A spin
-- may call a strike up to three units from the bird. Leave a margin
-- for the next dodge, but never cross a blocked lane to reach a rod.
local function broodRod(actor,list)
    for _,e in ipairs(list) do
        if e.v.prefab~="mossling" or not e.v.mother_dead then return end
    end
    return Duel.NearRod(actor)
end

-- Penalty for standing at q: inside the ground a creature can cover before
-- it is ready to bite again.
local function exposure(list,q,except)
    local sum=0
    for _,e in ipairs(list) do
        if e~=except and not e.danger then
            local guard=e.R+MARGIN+math.max(0,1-e.ready)*e.speed*.25
            local d=q:Dist(e.pos)
            if d<guard then sum=sum+(guard-d)*(e.p.class=="lock" and .5 or 1) end
        end
    end
    return sum
end

-- Where to step when one or more windups can reach her. Every creature
-- winding up must be left before its damage frame; the rest only add cost.
function Group.DodgePoint(actor,list,speed)
    local here=actor:GetPosition()
    local threats={}
    local cx,cz,n=0,0,0
    for _,e in ipairs(list) do
        cx,cz,n=cx+e.pos.x,cz+e.pos.z,n+1
        if e.danger and not e.cheap and e.d<e.R+.4 then threats[#threats+1]=e end
    end
    if #threats==0 then return end
    -- Once a pig or merm misses, it can start running almost at once.
    -- Stop at the edge of the actual windups, even with idle packmates.
    local counter=true
    for _,e in ipairs(threats) do if e.p.class~="kite" then counter=false end end
    cx,cz=cx/n,cz/n
    local away=math.atan2(here.z-cz,here.x-cx)
    local burning=hazards(actor)
    local rod=broodRod(actor,list)
    local best,bestScore,fallback,fallbackShort
    for i=0,15 do
        local angle=away+i*math.pi/8
        local u=Vector3(math.cos(angle),0,math.sin(angle))
        local lengths={1.5,2.5,3.5,5}
        if counter then
            local exit=.8
            for _,e in ipairs(threats) do exit=math.max(exit,exitDistance(here,u,e.pos,e.R+MARGIN)) end
            lengths={exit}
        end
        for _,len in ipairs(lengths) do
            local goal=here+u*len
            local short,ok=0,true
            for _,e in ipairs(threats) do
                local r=e.R+MARGIN
                local t=exitDistance(here,u,e.pos,r)
                if e.spin then
                    local delta=goal-e.pos
                    local lateral=math.abs(delta.x*e.axis.z-delta.z*e.axis.x)
                    short=short+math.max(0,r-lateral)*3
                end
                if t>len then
                    ok=false
                    short=short+(r-goal:Dist(e.pos))
                else
                    local late=t/speed+2*FRAMES-e.left
                    if late>0 then ok=false short=short+late*speed end
                end
            end
            -- Keep away from the group as a whole, and keep steps short.
            local score=exposure(list,goal)+len*(counter and 1 or .08)+(math.abs(((i+8)%16)-8)/8)*.3
            if rod then
                local offset=math.max(0,goal:Dist(rod)-15)
                score=score+offset*.25
                short=short+offset*.25
            end
            if ok then
                if (not bestScore or score<bestScore) and Duel.ClearLeg(actor,here,goal,burning) then best,bestScore=goal,score end
            elseif (not fallbackShort or short<fallbackShort) and Duel.ClearLeg(actor,here,goal,burning) then
                fallback,fallbackShort=goal,short
            end
        end
    end
    return best,fallback
end

-- If e starts a windup while her swing is in the air, can she still leave
-- its radius after the swing lands and before its damage frame? A creature
-- running in starts its windup at the edge of its radius.
local function canLeave(e,speed)
    local d=math.min(e.d,e.R)
    local exit=math.max(0,e.R+MARGIN-d)/speed+2*FRAMES
    return (e.p.hit or 0)*FRAMES-swing()>=exit
end

-- The kit was sized against the nearest foe. Another target can have a
-- smaller collision radius. A melee opening cannot pay for a path around
-- the shore, even if the straight-line gap is only a fraction of a tile.
local function strikeRange(actor,v,kit)
    local combat=actor.components.combat
    if combat.CalcAttackRangeSq and combat:GetWeapon()==kit.weapon then
        return math.sqrt(combat:CalcAttackRangeSq(v))
    end
    return kit.reach
end
local function opening(actor,e,kit)
    local reach=strikeRange(actor,e.v,kit)
    if e.d<=reach then return true end
    if e.p.class~="kite" and e.d>reach+.2 then return false end
    local here=actor:GetPosition()
    local step=here+(e.pos-here):GetNormalized()*(e.d-reach+.2)
    return Duel.ClearLeg(actor,here,step,hazards(actor))
end

-- Can she swing at c now without another creature landing first?
local function strikeable(actor,list,c,kit,speed)
    if c.spin or c.p.deathFire and Tinder.InHome(c.pos) then return false end
    if c.p.class=="kite" then
        if c.danger or c.ready<math.max(0,c.d-kit.reach)/speed+.55 or c.v.sg:HasStateTag("moving") or c.d>math.max(c.R+.95,kit.reach+1.5) then return false end
    end
    if not opening(actor,c,kit) then return false end
    -- The killing blow on an ice hound chills everything within 4, her
    -- included: never while the last one's cold would add up to a freeze.
    if c.p.deathCold and c.v.components.health.currenthealth<=(kit.damage or 34) then
        local f=actor.components.freezable
        if f and f.coldness+c.p.deathCold>=(f.ResolveResistance and f:ResolveResistance() or f.resistance or 4) then return false end
    end
    local room=swing()+2*FRAMES
    if c.p.class~="lock" and not c.cheap then
        if c.danger and c.d<c.R+.4 and slack(c,speed)<room then return false end
        if not c.danger and not Profiles.Open(c.v,c.p) and c.ready<swing() and not canLeave(c,speed) then return false end
    end
    for _,e in ipairs(list) do
        if e~=c and not e.cheap then
            if e.danger and e.d<e.R+.4 and slack(e,speed)<room then return false end
            -- Another one can reach her and start before her swing lands.
            local soon=swing()+2*FRAMES
            if not Profiles.Open(e.v,e.p) and e.ready<soon and e.d<e.R+e.speed*soon and not canLeave(e,speed) then return false end
        end
    end
    return true
end

-- Hits she needs to kill it with the kit weapon.
local function hitsToKill(actor,e,kit)
    local dmg=kit.damage or 34
    return math.ceil(e.v.components.health.currenthealth/math.max(1,dmg))
end

-- The one to kill next: a stun-locked creature first (it cannot answer),
-- then the fewest hits, then the closest.
local function pickTarget(actor,list,kit,filter)
    local best,score
    for _,e in ipairs(list) do
        if not e.spin and not Pursuit.Taunting(actor,e.v) and (not filter or filter(e)) then
            local s=hitsToKill(actor,e,kit)*10+e.d+(e.stunned and -15 or 0)+(e.danger and 5 or 0)
            if e.v.prefab=="mossling" and Profiles.Open(e.v,e.p) then
                -- The stun lasts a few seconds. Favor an opening close
                -- enough to use over a distant, almost dead runner.
                s=s-80+e.d*3
            end
            if not score or s<score then best,score=e,s end
        end
    end
    return best
end

-- Expected health spent on the rest of this fight, and whether she can leave
-- every one of them behind.
function Group.Estimate(actor,list,kit)
    local loss,outruns=0,true
    local mine=actor.components.locomotor:GetRunSpeed()
    for _,e in ipairs(list) do
        local hit=kit.hits and kit.hits[e.v] or kit.hit or 20
        local openings=math.ceil(hitsToKill(actor,e,kit)/math.max(1,e.p.hpw or 1))
        -- Four spider warriors priced at half a bite each took 148 (E05): in
        -- company one opening in four is answered by somebody else.
        local leak=math.max(e.p.leak or 0,#list>1 and .25 or .05)*(1+.25*(#list-1))
        loss=loss+hit*(.5+openings*leak)
        local seeker=e.v.components.homeseeker
        -- Its pace over a whole chase (a frog hops): the profile's chase
        -- speed where the gait is not a steady run.
        local pace=e.p.chase or e.speed
        if not (seeker and seeker.home and seeker.home:IsValid()) and pace*1.1>=mine then outruns=false end
    end
    -- Armor stops only what it has left. A log suit with 11 priced nine
    -- spiders at a fifth of their bites, and they took all 125 health (E05).
    local absorbed=kit.absorbed or 0
    if absorbed>0 and absorbed<1 and kit.armorLeft then
        local stopped=loss*absorbed/(1-absorbed)
        loss=loss+math.max(0,stopped-kit.armorLeft)
    end
    return loss,outruns
end

-- No creature that matters can bite within t seconds (a sleep book read
-- takes about 1.5 s of standing still: SGwilson "book").
-- Cheap bites count too: any bite sends her to the hit state and the read
-- is lost (round g11: armored hound bites at 1.2 s cancelled every read).
local function quiet(list,t)
    for _,e in ipairs(list) do
        if e.danger then return false end
        local start=math.max(e.ready,math.max(0,e.d-e.R)/math.max(.1,e.speed))
        if start+(e.p.hit or 0)*FRAMES<t then return false end
    end
    return true
end

-- Count the whole pursuit before a stationary action. Unknown attackers
-- have no reliable hit frame.
function Group.CanPause(actor,seconds)
    local list,unknown=Group.Engaged(actor)
    if unknown then return false end
    for _,e in ipairs(list) do read(actor,e) end
    return quiet(list,seconds)
end

-- Idle kin a hit on e would call to her (frog ShareTarget: up to 5 within
-- 30, 40 in spring). In a frog rain there always are: each swing grows the
-- fight (group round g4: 5 frogs killed, 54 bites taken in 150 s).
function Group.Recruits(v,p) return Profiles.Recruits(v,p) end

-- Is there a way out? The widest opening between the creatures around her
-- (within 10 m) must leave room to run: 120 degrees. Surrounded, the retreat
-- finds no corridor and she would stand still (group round g2: six spiders).
function Group.Surrounded(actor,list)
    local here=actor:GetPosition()
    local angles={}
    for _,e in ipairs(list) do
        local p=e.pos or e.v:GetPosition()
        if here:DistSq(p)<=100 then angles[#angles+1]=math.atan2(p.z-here.z,p.x-here.x) end
    end
    if #angles<2 then return false end
    table.sort(angles)
    local gap=angles[1]+2*math.pi-angles[#angles]
    for i=2,#angles do gap=math.max(gap,angles[i]-angles[i-1]) end
    return gap<2*math.pi/3
end

local function segmentDistance(a,b,c)
    local dx,dz=b.x-a.x,b.z-a.z
    local len2=dx*dx+dz*dz
    local t=len2>0 and math.max(0,math.min(1,((c.x-a.x)*dx+(c.z-a.z)*dz)/len2)) or 0
    local px,pz=a.x+dx*t-c.x,a.z+dz*t-c.z
    return math.sqrt(px*px+pz*pz)
end

-- She had just stepped out of a crawling horror's bite and walked straight
-- back into it to face a hound, five times over (E05).
local function intoWindup(list,here,goal)
    for _,e in ipairs(list) do
        local r=e.R+MARGIN
        if e.danger and not e.cheap and segmentDistance(here,goal,e.pos)<math.min(r,here:Dist(e.pos)-.05) then return true end
    end
end

local function stand(actor,list,c,kit,keepBare)
    -- The edge of her reach around the target, on the side with the least
    -- exposure to the rest of the group.
    local here=actor:GetPosition()
    local best,score
    local burning=hazards(actor)
    local safe=keepBare and Tinder.SafeStance(c.pos,kit.reach)
    local base=math.atan2(here.z-c.pos.z,here.x-c.pos.x)
    for i=0,11 do
        local angle=base+(i%2==0 and 1 or -1)*math.floor((i+1)/2)*math.pi/6
        local goal=c.pos+Vector3(math.cos(angle),0,math.sin(angle))*(kit.reach-.25)
        local s=exposure(list,goal,c)*3+goal:Dist(here)*.15
        -- A mixed pack must not pull her off the safe ground just won.
        -- This applies only to approach, never to the emergency dodge.
        if (not score or s<score) and not intoWindup(list,here,goal)
            and (not safe or safe(goal)) and Duel.ClearLeg(actor,here,goal,burning) then best,score=goal,s end
    end
    return best
end

function Group.Assess(h,list,kit)
    local actor=h.actor
    local health=actor.components.health
    for _,e in ipairs(list) do read(actor,e,kit) end
    local floor=health.maxhealth*Targets.FloorIn(list)
    local loss,outruns=Group.Estimate(actor,list,kit)
    local fighting=h.group~=nil
    local open=not Group.Surrounded(actor,list)
    if health.currenthealth<=floor then return nil,"health floor" end
    -- Once in, she leaves only a fight that would cost all she has: the
    -- armor gives out, or more of them come than she set out to meet.
    if outruns and open and not Targets.HuntedIn(list) and health.currenthealth-loss<(fighting and 0 or floor) then
        return nil,"estimate"
    end
    -- A fight that recruits more of them is left while she can outpace them
    -- (a frog rain is not a fight to hold; a hunted frog is still fought).
    if outruns and open and not Targets.HuntedIn(list) and not (h.groupStayUntil and GetTime()<h.groupStayUntil) then
        for _,e in ipairs(list) do
            if e.p.recruits and Group.Recruits(e.v,e.p)>0 then return nil,"recruits" end
        end
    end
    -- One more spacing step during the bark loses contact and sends
    -- the recovery worker home. Other attackers still get a full dodge.
    if #list==1 and Pursuit.Taunting(actor,list[1].v) then
        return {stage="wait",why="watch the hound through its bark",delay=FRAMES}
    end
    local speed=Movement.Speed(actor)
    local held=actor.components.inventory:GetEquippedItem(EQUIPSLOTS.HANDS)
    local combat=actor.components.combat
    -- Hit first, step after: while every windup on her leaves room for the
    -- swing and the walk out, the swing goes in (her weapon in hand, her own
    -- cooldown over); the reflex and the landed swing re-plan the step.
    -- Bare ground first: a fire hound sets alight what it dies beside.
    local bare,usingLight,keepBare=Tinder.Lead(h,list)
    local room=math.huge
    for _,e in ipairs(list) do
        if e.danger and not e.cheap and e.d<e.R+.4 then room=math.min(room,slack(e,speed)) end
    end
    if room<math.huge then
        if actor.sg and actor.sg:HasStateTag("abouttoattack") and room>=swingLeft(actor)+2*FRAMES then
            return {stage="wait",why="her swing lands before the step is due",delay=FRAMES}
        end
        if not bare and room>=swing()+2*FRAMES and Movement.Ready(actor,list[1].v,kit) and not combat:InCooldown() then
            local first=pickTarget(actor,list,kit,function(e) return strikeable(actor,list,e,kit,speed) end)
            if first then return {stage="attack",target=first.v} end
        end
    end
    local goal,fallback=Group.DodgePoint(actor,list,speed)
    if goal or fallback then
        return {stage="dodge",point=goal or fallback,cane=held~=kit.cane and kit.cane or nil}
    end
    -- Losing to a group she cannot outrun: the sleep book (20 s, sleepiness
    -- 10 over every resistance) clears each sleeper's target, so the chase
    -- ends. Only in a quiet moment: the spell goes off at frame 50 of the
    -- book state (SGwilson "book", PerformBufferedAction at 44-50) and a bite
    -- before then cancels it. Six hounds in melee never leave 1.7 s free
    -- (round g8: no read in 3 runs, one death), so in practice this is read
    -- as the pack runs in.
    -- A pack of four or more is put to sleep as it arrives, at any health:
    -- the estimate prices armored hound bites low, but six hounds took 65-96
    -- health in 120 s and killed none (round g9). Asleep they drop her as a
    -- target, and she walks off.
    -- Sleep drops aggro, and the scattered chicks may eat harmful
    -- loot. For a pure brood use the normal health and loss checks
    -- below instead of sleeping them solely because four are left.
    local brood=true
    for _,e in ipairs(list) do
        if e.v.prefab~="mossling" or not e.v.mother_dead then brood=false break end
    end
    local pack=#list>=4 and not brood
    if not outruns and kit.sleep and (pack or health.currenthealth<=floor*1.2 or health.currenthealth-loss<floor) then
        local sleepers=0
        for _,e in ipairs(list) do if e.v.components.sleeper then sleepers=sleepers+1 end end
        if sleepers>=math.max(1,#list-1) and quiet(list,52*FRAMES) then return {stage="read",item=kit.sleep} end
    end
    local threatened=false
    for _,e in ipairs(list) do if e.danger and not e.cheap and e.d<e.R+.4 then threatened=true end end
    if threatened then return nil,"cornered" end
    local swinging=actor.sg~=nil and actor.sg:HasStateTag("abouttoattack")
    if bare and not swinging then
        -- A long lead can cross a bite even if its endpoint is clear.
        if intoWindup(list,actor:GetPosition(),bare) then
            return {stage="wait",why="let the attack finish before crossing",delay=FRAMES}
        end
        return {stage="space",point=bare,cane=not usingLight and held~=kit.cane and kit.cane or nil,why="lead the fire hound to bare ground"}
    end
    local target=pickTarget(actor,list,kit,function(e) return strikeable(actor,list,e,kit,speed) end)
    if target then
        if not Movement.Ready(actor,target.v,kit) then return {stage="equip",item=kit.weapon} end
        if actor.components.combat:InCooldown() then
            return {stage="wait",why="native attack cooldown",target=target.v,
                delay=math.min(.1,math.max(FRAMES,actor.components.combat:GetCooldown()))}
        end
        return {stage="attack",target=target.v}
    end
    if swinging then return {stage="wait",why="her swing is landing",delay=FRAMES} end
    -- Nobody to hit safely: take position at the edge of the next target.
    local next=pickTarget(actor,list,kit)
    if brood and (not next or next.d>kit.reach+2) then
        local here=actor:GetPosition()
        local rod=broodRod(actor,list)
        if rod and here:Dist(rod)>17 and (not next or next.pos:Dist(rod)>32) then
            local goal=here+(rod-here):GetNormalized()*5
            if Duel.ClearLeg(actor,here,goal,hazards(actor)) then
                return {stage="space",point=goal,cane=kit.cane,why="return toward lightning rod"}
            end
        end
    end
    if brood and not next then
        -- All are spinning. Follow the closest receding one only if
        -- the whole leg clears its neighbours and stays near the rod.
        local nearest,point
        local rod=broodRod(actor,list)
        for _,e in ipairs(list) do
            local goal=Duel.AfterSpin(actor,e.v)
            if goal and (not rod or goal:Dist(rod)<32) and (not nearest or nearest.d>e.d) then
                local safe=true
                for _,other in ipairs(list) do
                    if other~=e and (other.d<6 or goal:Dist(other.pos)<6) then safe=false break end
                end
                if safe then nearest,point=e,goal end
            end
        end
        if nearest then return {stage="space",point=point,cane=kit.cane,target=nearest.v,afterSpin=true} end
    end
    if not next then return {stage="wait",why="no target",delay=.12} end
    if next.p.class=="kite" then
        return {stage="wait",why="waiting for its approach",delay=.15}
    end
    -- Keep useful travel gear until a swing is possible. Swapping the
    -- umbrella for a weapon here took away the only summer insulation
    -- while the pack was still out of reach.
    if not brood and next.d>next.R+1 and not Movement.Ready(actor,next.v,kit)
        and not (held and held.components and require("wicker_combat_gear").Seasonal(held)) then
        return {stage="equip",item=kit.weapon}
    end
    local spot=stand(actor,list,next,kit,keepBare)
    if spot and spot:Dist(actor:GetPosition())>.4 then
        local cane=kit.cane and held~=kit.cane and spot:Dist(actor:GetPosition())>kit.reach+2 and kit.cane or nil
        return {stage="space",point=spot,cane=cane,target=next.v}
    end
    -- In place, with every hound ready and none striking, she waited on them
    -- and they on the giant nearby: two minutes at the end of her reach, from
    -- 8 degrees to -13 (E05). After two seconds of that she strikes first.
    local now,hold=GetTime(),h.groupHold
    if not hold or now-hold.seen>1 then hold={since=now};h.groupHold=hold end
    hold.seen=now
    local chill=next.p.deathCold and next.v.components.health.currenthealth<=(kit.damage or 34)
    if not brood and not chill and not (next.p.deathFire and Tinder.InHome(next.pos))
        and now-hold.since>=2 and opening(actor,next,kit) then
        if not Movement.Ready(actor,next.v,kit) then return {stage="equip",item=kit.weapon} end
        if not actor.components.combat:InCooldown() then return {stage="attack",target=next.v} end
    end
    return {stage="wait",why="holding at the edge of her reach",delay=math.max(FRAMES,math.min(.1,next.ready))}
end

-- Watch every engaged creature's stategraph; a windup that can reach her
-- decides in the same frame, and a wake just after its damage frame starts
-- the counter.
local function watch(h,list)
    local actor=h.actor
    local run=h.group
    if not run then
        run={watched={},touched=GetTime(),started=GetTime()}
        h.group=run
        local function release(v)
            local w=run.watched[v]
            if not w then return end
            run.watched[v]=nil
            if v:IsValid() then
                v:RemoveEventCallback("newstate",w.changed)
                v:RemoveEventCallback("onremove",w.gone)
                v:RemoveEventCallback("death",w.gone)
            end
        end
        run.release=release
        -- A group may cross the normal pursuit boundary together.
        -- Retain a recent spin only for its own dizzy window, while
        -- the bird still targets her. Never acquire a neutral chick.
        function run.opening()
            if h.group~=run or GetTime()-run.touched>6 then return end
            local best,dist
            for v in pairs(run.watched) do
                if v.prefab=="mossling" and v.mother_dead and engaged(actor,v)
                    and v.components.combat.target==actor and Profiles.Open(v,Profiles.Get(v)) then
                    local d=actor:GetDistanceSqToInst(v)
                    if d<=30*30 and (not dist or d<dist) then best,dist=v,d end
                end
            end
            return best
        end
        function run.close()
            if h.group~=run then return end
            for v in pairs(run.watched) do release(v) end
            if run.wake then run.wake:Cancel() run.wake=nil end
            if run.glow then run.glow:Cancel() run.glow=nil end
            h.group=nil
        end
        -- By night the torch comes back to her hand between blows, as in a duel.
        if actor.DoPeriodicTask then
            run.glow=actor:DoPeriodicTask(FRAMES,function()
                if h.group~=run or GetTime()-run.touched>6 or actor.components.health:IsDead() then return end
                local foe
                for v in pairs(run.watched) do
                    if v:IsValid() and Movement.NightFoe(actor,v) then foe=v break end
                end
                if foe then Movement.Glow(h,foe,Profiles.Get(foe),run,Profiles,false) end
            end)
        end
    end
    run.touched=GetTime()
    for _,e in ipairs(list) do
        local v,p=e.v,e.p
        if not run.watched[v] then
            local function changed()
                if h.group~=run or not actor:IsValid() or GetTime()-run.touched>6 then run.close() return end
                Profiles.Mark(v)
                if v.prefab=="mossling" and Profiles.Open(v,p) then
                    if h.wakeForDecision then h.wakeForDecision() end
                    return
                end
                if not Profiles.Danger(v,p) then return end
                if actor:IsNear(v,Profiles.ThreatRadius(actor,v,p)+1.5) then
                    run.windups=(run.windups or 0)+1
                    -- A dodged windup keeps the chase alive (wicker_pursuit).
                    actor._wickerWindupBy,actor._wickerWindupTime=v,GetTime()
                    if h.reflex then h.reflex() elseif h.wakeForDecision then h.wakeForDecision() end
                end
                local wake=h.reflex or h.wakeForDecision
                if not p.multi and wake then
                    local state=v.sg.currentstate
                    v:DoTaskInTime((Profiles.HitFrames(v,p)+(p.recoveryFrames or 2)+1)*FRAMES,function()
                        if h.group==run and run.watched[v] and v:IsValid() and
                            (Profiles.Recovering(v,p) or p.class=="kite" and v.sg.currentstate==state) then wake() end
                    end)
                end
            end
            local function gone() run.release(v) end
            run.watched[v]={changed=changed,gone=gone}
            v:ListenForEvent("newstate",changed)
            v:ListenForEvent("onremove",gone)
            v:ListenForEvent("death",gone)
        end
    end
    return run
end

local function equipAction(h,item)
    local picker=h.actor.components.playeractionpicker
    return h.findAction(picker:GetInventoryActions(item,false),ACTIONS.EQUIP)
        or h.findAction(picker:GetInventoryActions(item,true),ACTIONS.EQUIP)
end

-- Is any engaged creature winding up with her inside its radius? With
-- urgent set, only a windup that leaves no room for the swing in hand.
local function underThreat(actor,list,except,urgent,goal)
    local speed=Movement.Speed(actor)
    for _,e in ipairs(list) do
        local v,p=e.v,e.p
        if v~=except and not e.cheap and v:IsValid() and Profiles.Danger(v,p) and not Profiles.Recovering(v,p) then
            local R=Profiles.ThreatRadius(actor,v,p)
            local d=math.sqrt(actor:GetDistanceSqToInst(v))
            if goal and segmentDistance(actor:GetPosition(),goal,v:GetPosition())<math.min(R+MARGIN,d-.05) then return true end
            if d<R+.4 then
                if not urgent or e.spin then return true end
                local left=math.max(0,Profiles.Impact(v,p)-Profiles.TimeInState(v))
                local spare=left-(math.max(0,R+MARGIN-d)/speed+2*FRAMES)
                if spare<swingLeft(actor)+2*FRAMES then return true end
            end
        end
    end
    return false
end

function Group.Work(h,list,kitFor)
    local actor=h.actor
    local kit,refusal=kitFor(h,list)
    if not kit then
        if TheWorld._wickerDuelTrace then print("[Wickerbot] GROUP nokit "..tostring(refusal)) end
        if h.group then h.group.close() end
        return false,refusal or "no kit"
    end
    Duel.Release(h)
    local plan,why=Group.Assess(h,list,kit)
    if TheWorld._wickerDuelTrace then
        print(string.format("[Wickerbot] GROUP plan n=%d t=%.3f stage=%s why=%s",#list,GetTime(),plan and plan.stage or "-",tostring(plan and plan.why or why)))
    end
    if not plan then
        if h.group then
            local fastest=0
            for _,e in ipairs(list) do fastest=math.max(fastest,e.speed or 0) end
            print(string.format("[Wickerbot] GROUP leave n=%d reason=%s hp=%.0f her=%.1f fastest=%.1f",#list,tostring(why),
                actor.components.health.currenthealth,actor.components.locomotor:GetRunSpeed(),fastest))
            h.group.close()
        end
        return false,why or "group declined"
    end
    -- By night the torch in her hand was all she saw by. The fight asked for the
    -- weapon, the dark for the torch, ten times a second, and a treeguard stood
    -- over her: 70 health (SV1). She takes the light and goes.
    if plan.stage=="equip" and plan.item==kit.weapon and TheWorld.state and TheWorld.state.isnight then
        local dark=require("wicker_dark")
        local hand=actor.components.inventory:GetEquippedItem(EQUIPSLOTS.HANDS)
        if hand and hand~=plan.item and dark.WornLightSeconds(actor)>0 and dark.WornLightSeconds(actor,EQUIPSLOTS.HANDS)<=0
            and not dark.Moonlit(actor) and not dark.FixedLightAt(actor,actor:GetPosition())
            and not (Movement.Torch(actor) and Movement.NightFoe(actor,plan.target or list[1].v)) then
            if h.group then h.group.close() end
            return false,"her light is in that hand"
        end
    end
    if plan.stage=="attack" then
        local current=actor.GetBufferedAction and actor:GetBufferedAction()
        if current and current.action==ACTIONS.ATTACK and current.target==plan.target then
            plan={stage="wait",why="swing in progress",delay=FRAMES}
        end
    end
    plan,why=Movement.LitPlan(actor,plan,nil,nil,list,h.coolingPost)
    if not plan then Group.Release(h) return false,why end
    local run=watch(h,list)
    if plan.stage=="attack" and Movement.SameSwing(actor,plan.target) then
        plan={stage="wait",why="finishing the previous swing",delay=FRAMES}
    elseif plan.stage=="attack" then
        local how,point=Movement.Draw(h,run,plan.target,kit)
        if how=="walk" then plan={stage="space",point=point,target=plan.target}
        elseif how then plan={stage="wait",why="her torch is not alight yet",delay=FRAMES} end
    end
    if plan.stage=="wait" then
        Movement.Wait(h,run,"group",plan.delay)
        return false,plan.why,plan.delay,"combat_cooldown"
    end
    local a
    if plan.stage=="dodge" or plan.stage=="space" then
        if Movement.Equip(h,plan.cane) and plan.stage=="dodge" then
            -- Only recompute the route at cane speed if EQUIP succeeded.
            local goal,fallback=Group.DodgePoint(actor,list,Movement.Speed(actor))
            plan.point=goal or fallback or plan.point
        end
        if plan.stage=="dodge" then
            local travel=plan.point:Dist(actor:GetPosition())
            local first
            for _,e in ipairs(list) do
                if e.danger and not e.cheap and e.d<e.R+.4 and (not first or e.left<first.left) then first=e end
            end
            if first then
                Movement.Trace(actor,"group",first.v,Profiles.TimeInState(first.v),Profiles.Impact(first.v,first.p),travel)
            end
        end
        a=BufferedAction(actor,nil,ACTIONS.WALKTO,nil,plan.point)
        local issued=GetTime()
        if plan.stage=="dodge" then
            a.wickerStep="GROUP_DODGE"
            run.dodges=(run.dodges or 0)+1
            a.validfn=function() return underThreat(actor,list) end
        else
            a.wickerStep="GROUP_SPACE"
            a.validfn=function()
                if plan.afterSpin and (not alive(plan.target) or not Duel.AfterSpin(actor,plan.target)) then return false end
                return not underThreat(actor,list,nil,nil,plan.point) and GetTime()-issued<.35
            end
        end
    elseif plan.stage=="read" then
        local picker=actor.components.playeractionpicker
        local book=plan.item
        a=h.findAction(picker:GetInventoryActions(book,false),ACTIONS.READ)
            or h.findAction(picker:GetInventoryActions(book,true),ACTIONS.READ)
        if not a then return false end
        a.wickerStep="GROUP_SLEEP_BOOK"
        print(string.format("[Wickerbot] GROUP sleep book n=%d hp=%.0f",#list,actor.components.health.currenthealth))
    elseif plan.stage=="equip" then
        if require("wicker_amulet").Is(plan.item) then return false end
        a=equipAction(h,plan.item)
        if not a then return false end
        a.wickerStep="GROUP_EQUIP"
        if plan.item==kit.weapon then actor._wickerArming=GetTime() end
    else
        local v=plan.target
        a=BufferedAction(actor,v,ACTIONS.ATTACK)
        a.wickerStep="GROUP_STRIKE"
        a.wickerEffect=false
        a.wickerCombat={target=v,weapon=kit.weapon}
        local approach=math.max(strikeRange(actor,v,kit),actor:GetPosition():Dist(v:GetPosition()))+.2
        local native=a.validfn
        a.validfn=function(act)
            if native and not native(act) then return false end
            if not alive(v) then return false end
            -- Stop the native approach when it starts leading away from
            -- the target. Once the swing has begun, let the game resolve it.
            if not actor.sg:HasStateTag("abouttoattack") and actor:GetDistanceSqToInst(v)>approach^2 then return false end
            -- A windup that can reach her cancels the swing; the reflex tick
            -- replaces it with the dodge. A stun-locked target cannot answer.
            local p=Profiles.Get(v)
            if p and p.deathFire and Tinder.InHome(v:GetPosition()) then return false end
            if p and p.class=="kite" and v.sg:HasStateTag("moving") and not actor.sg:HasStateTag("abouttoattack") then return false end
            if underThreat(actor,list,p and p.class=="lock" and v or nil,true) then return false end
            return actor.components.combat:GetWeapon()==kit.weapon
        end
        run.strikes=(run.strikes or 0)+1
    end
    a.wickerDuelTarget=plan.target or list[1].v
    h.submit(a)
    return true
end

-- Distance from c to the segment a-b.

-- Walk out of a crowd of kin (a frog rain) when no lane is clear of all of
-- them: the leg that passes fewest of them closely. An idle frog takes any
-- target within 4 (FROG_TARGET_DIST), so a leg within 4.5 of one wakes it;
-- one already on her only follows. Returns the goal and its cost, or nil.
function Group.Evade(actor,kin)
    local here=actor:GetPosition()
    local crowd={}
    for _,v in ipairs(TheSim:FindEntities(here.x,0,here.z,30,{kin or "frog"},omit)) do
        if alive(v) and not (v.components.sleeper and v.components.sleeper:IsAsleep()) then
            local c=v.components.combat
            crowd[#crowd+1]={pos=v:GetPosition(),mine=c and c.target==actor}
        end
    end
    if #crowd==0 then return end
    local burning=hazards(actor)
    local best,bestCost
    for i=0,15 do
        local angle=i*math.pi/8
        local u=Vector3(math.cos(angle),0,math.sin(angle))
        for _,len in ipairs({6,10}) do
            local goal=here+u*len
            local cost=0
            for _,f in ipairs(crowd) do
                local pass=segmentDistance(here,goal,f.pos)
                cost=cost+math.max(0,4.5-pass)*(f.mine and 1 or 1.5)+math.max(0,8-goal:Dist(f.pos))*.15
            end
            cost=cost-len*.05
            if (not bestCost or cost<bestCost) and Duel.ClearLeg(actor,here,goal,burning) then best,bestCost=goal,cost end
        end
    end
    return best,bestCost
end

-- Take the Evade leg, cane in hand when she carries one.
function Group.EvadeWork(h,kin,cane)
    local actor=h.actor
    local goal=Group.Evade(actor,kin)
    if not goal then return false end
    Movement.Equip(h,cane)
    local a=BufferedAction(actor,nil,ACTIONS.WALKTO,nil,goal)
    local issued=GetTime()
    a.wickerStep="GROUP_EVADE"
    local limit=goal:Dist(actor:GetPosition())/Movement.Speed(actor)+2*FRAMES
    a.validfn=function() return GetTime()-issued<math.min(limit,1.5) end
    h.submit(a)
    return true
end

function Group.Release(h)
    if h.group then h.group.close() end
end

return Group
