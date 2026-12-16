-- Creature profiles for the duel director. Every number here was measured on
-- a private server with playtest/combat_probe_world.py (docs/COMBAT_DESIGN.md
-- section 4.3): a spear-armed Wickerbottom against one creature, 12 attacks
-- per mode. The stategraph damage frames agree with the vanilla timelines.
--
-- class
--   lock    a hit sends it into an uninterruptible hit-stun state, so steady
--           swings keep it from ever attacking (SGspider hit_stunlock, SGbee)
--   rhythm  it attacks through her hits; step out the moment its windup
--           starts, strike between attacks ("hit N, step M" emerges)
--   kite    pig and merm brains run away while their attack recharges
--           (pigbrain/mermbrain "Dodge" node); punish the attack recovery
-- hit     damage frame of its melee attack, in frames from entering the state
-- reach   extra radius past its combat hit range (lunges, area hits)
-- multi   one danger state can deal more than one hit: never counter inside it
-- states  danger states that do not carry the stock "attack" tag
-- hpw     her hits per opening, measured; leak = share of openings in which
--         the reactive dodge still took a hit (0 to 2 frames reaction)
local Profiles={}

local list={
    -- Stun-locked: 66 hits killed 33 spiders, which never attacked.
    spider={class="lock",hit=25},
    spider_hider={class="lock",hit=25},
    spider_healer={class="lock",hit=25},
    bee={class="lock",hit=15},
    killerbee={class="lock",hit=15},
    bat={class="lock",hit=10},
    penguin={class="lock",hit=13,states={runningattack=true}},
    mutated_penguin={class="lock",hit=13,states={runningattack=true}},

    spider_warrior={class="rhythm",hit=25,hpw=5,leak=0},
    spider_dropper={class="rhythm",hit=25,hpw=5,leak=0},
    -- Its spikes erupt past the bite range: 3 of 12 duels took a spike at reach 1.
    spider_moon={class="rhythm",hit=17,hpw=2,leak=.1,states={spike_attack=true},reach=2},
    -- Beefalo: SGBeefalo attack DoAttack at frame 15, same rhythm as the
    -- koalefant. recruits: a hit calls up to 5 beefalo within 30 (beefalo
    -- OnAttacked -> ShareTarget). It runs 7 and keeps after her: walking
    -- away took 3 hits in 120 s and never got clear (round b2), while the
    -- duel dodged every attack (3 wins, no damage), so she stands and fights.
    beefalo={class="rhythm",hit=15,hpw=6,leak=0,recruits=30,kin="beefalo"},
    koalefant_summer={class="rhythm",hit=15,hpw=6,leak=0},
    koalefant_winter={class="rhythm",hit=15,hpw=6,leak=0},
    grassgator={class="rhythm",hit=15,hpw=6,leak=0},
    mutatedhound={class="rhythm",hit=16,hpw=2,leak=0},
    -- Pack creatures: a single one stays with wicker_combat_timing; two or
    -- more go to the group director (wicker_combat_group), which reads these.
    -- Hound: SGhound attack DoAttack at frame 16, period 2, runs 10.
    hound={class="rhythm",hit=16,hpw=2,leak=.05},
    -- Frog: SGfrog attack DoAttack at frame 25, period 1, hit range 3. A
    -- landed tongue steals one item from her inventory (frog OnHitOther).
    -- chase: it runs 8 only in frames 5-20 of each aggressivehop, about 4 m a
    -- second over a whole hop; she outruns it. recruits: every hit on a frog
    -- calls up to 5 frogs without a target within 30 (SpringCombatMod: 40 in
    -- spring) to her (frog OnAttacked -> ShareTarget).
    frog={class="rhythm",hit=25,hpw=2,leak=.05,chase=4,recruits=30,kin="frog"},
    lunarfrog={class="rhythm",hit=25,hpw=2,leak=.05,chase=4,recruits=30,kin="frog"},
    -- Seasonal hounds bite like hounds (30 damage). Their deaths act on her:
    -- an ice hound adds 2 coldness to everything within 4 at once (hound.lua
    -- DoIceExplosion; her resistance is 4, so two kills close together freeze
    -- her); a fire hound drops 3 houndfire (DoFireExplosion).
    -- groupOnly: a lone one keeps the flight it had; only the group
    -- director, which handles the deaths, reads these.
    firehound={class="rhythm",hit=16,hpw=2,leak=.05,deathFire=true,groupOnly=true},
    icehound={class="rhythm",hit=16,hpw=2,leak=.05,deathCold=2,groupOnly=true},
    moonhound={class="rhythm",hit=20,hpw=1,leak=0},
    clayhound={class="rhythm",hit=16,hpw=2,leak=.1},
    -- Aimed beam (SGbishop "attack" + "attack_shoot", prefabs/bishop_charge):
    -- the aim point chases her (lerp 0.5, falling 0.02 a frame, frozen near
    -- frame 24), 3 to 12 from the bishop; the shot lands at frame 1 of
    -- attack_shoot, frame 31 in all, and burns 2.5 around that point for 18
    -- frames. Simulated: walking until frame 31 always clears it, stopping
    -- earlier never does (duel round c2: she stood still at 9 m, 6 of 7 hit).
    bishop={class="rhythm",hit=31,hpw=3,leak=.15,aimed=true,
        moves={attack={hit=31,radius=14.5},attack_shoot={hit=19,radius=14.5}}},
    bishop_nightmare={class="rhythm",hit=31,hpw=3,leak=.15,aimed=true,
        moves={attack={hit=31,radius=14.5},attack_shoot={hit=19,radius=14.5}}},
    knight={class="rhythm",hit=14,hpw=1,leak=0},
    knight_nightmare={class="rhythm",hit=14,hpw=1,leak=0},
    crawlinghorror={class="rhythm",hit=15,hpw=1,leak=0},
    terrorbeak={class="rhythm",hit=16,hpw=1,leak=0},
    krampus={class="rhythm",hit=18,hpw=1,leak=0},
    worm={class="rhythm",hit=23,hpw=1,leak=0,states={attack_pre=true}},
    -- A plain step back failed against these in the first probe; fighting from
    -- the edge of her reach with a short step and a counter in the recovery
    -- took no hits in 12 attacks each (probe "space" mode).
    -- It runs 7 against her 6 and presses in during its cooldown: 4 of 33
    -- windups still landed in brain-driven duels; with a walking cane (7.5)
    -- 46 of 46 were dodged.
    tallbird={class="rhythm",hit=12,hpw=2,leak=.12,caneLeak=0},
    teenbird={class="rhythm",hit=12,hpw=2,leak=.12,caneLeak=0},
    lightninggoat={class="rhythm",hit=12,hpw=3,leak=0},
    bunnyman={class="rhythm",hit=13,hpw=3,leak=0},
    catcoon={class="rhythm",hit=16,hpw=2,leak=0,states={pounceattack=true},reach=1},

    -- Merms run 8 against her 6: she cannot leave them behind.
    merm={class="kite",hit=13,recoveryFrames=0,hpw=1,leak=0},
    mermguard={class="kite",hit=13,recoveryFrames=0,hpw=1,leak=.1,moves={tri_attack={firstHit=12,hit=31}}},
}

-- Bosses. Each move has its own damage frame and radius (centre to her
-- centre, her 0.5 radius included), read from the stategraphs:
--   bearger  swipe (SGbearger "attack"): DoArcAttack 1 ahead with radius 6 at
--            frame 32-33. Pound: groundpounder rings 1, 3, 5 + width 1.5 at
--            frames 20, 26, 32. A charge ("running") always ends in a pound
--            (ChooseAttack). Yawn (hibernating only): 25 around, frame 50,
--            puts players to sleep, insomniacs too: leave instead.
--   dragonfly attack at frame 15, hit range 5 (6 enraged), and it keeps
--            sliding through the swing (no Physics:Stop): the step is walked
--            with the cane (user report, probe below). Pound (pound_pre, then
--            ground slams at frames 2, 9, 20): rings 1.5, 3.5 + width 2.
-- One leaked hit is 150-175: the estimate only lets her in with armour.
list.bearger={class="rhythm",boss=true,cane=true,hit=33,hpw=4,leak=0,radius=7.5,
    moves={attack={hit=33,radius=7.5},pound={hit=32,radius=7},
        run_start={hit=999,radius=7},run={hit=999,radius=7}},
    refuse=function(v)
        local timer=v.components.timer
        if v:HasTag("hibernation") and not (timer and timer:TimerExists("Yawn")) then return "yawn" end
    end}
-- Enraged (lavae all dead) it hits for 300 at 7 speed for 60 s; asleep it
-- turns back at frame 16 of its sleep state (SGdragonfly "sleep"), so the
-- duel puts it to sleep (calm) instead of fighting or running.
list.dragonfly={class="rhythm",boss=true,cane=true,slide=true,hit=15,hpw=4,leak=0,
    calm=function(v) return v.enraged==true end,
    -- Seconds to its first damage on her at distance d, from the enrage and
    -- pound states (measured, rounds c6-c8): transform_fire 1.40 s, then it
    -- walks up (7) and pounds (can_ground_pound): pound_pre 0.60 s standing,
    -- rings out to 6 from 3 frames into the pound (0.90 s), pound_post
    -- 0.47 s. Only once it stands in pound_pre does distance clear the rings.
    -- The flute (1.0 s) fits the enrage; the book (1.93 s) waits for the
    -- gap after a swing (attack period 3 s).
    calmRadius=6,
    calmWindow=function(v,d)
        local sg=v.sg
        local name=sg and sg.currentstate.name
        local t=sg and sg:GetTimeInState() or 0
        local walk=math.max(0,d-6)/7
        local swing=walk+15*FRAMES
        local clear=d>6.5
        if name=="transform_fire" then
            return 1.4-t+walk+(v.can_ground_pound and .6+3*FRAMES or 15*FRAMES)
        elseif name=="pound_pre" then
            return .6-t+(clear and .9+.47+swing or 3*FRAMES)
        elseif name=="pound" then
            return clear and .9-t+.47+swing or 0
        elseif name=="pound_post" then
            return .47-t+swing
        end
    end,
    -- Its swing hits only its target (SGdragonfly "attack": DoAttack(target));
    -- the pound rings hit everyone.
    moves={attack={hit=15,aimed=true},pound_pre={hit=999,radius=6},pound={hit=26,radius=6}}}

--   deerclops swipe (SGdeerclops "attack"): ice spikes from frame 31 over
--            0.25 s, up to 8 ahead in a 35-degree cone and 3 behind, spike
--            radius 1: damage ends near frame 40, 9.5 around.
--   moose    peck at frame 20, range 5.5. Its disarm (SGmoose "disarm",
--            honk at frame 15) drops whatever is in her hands at any
--            distance and deals no damage: empty the hands before frame 15,
--            take the weapon back after it and strike during the honk.
--   mossling zap at frame 20; its spin walks straight ahead at 8 and hits
--            within reach every 35 frames: step to the side, not back. After
--            the spin it is dizzy for 4.5 to 5.5 s (spin_pst_loop, busy, no
--            attack): the opening of the fight.
list.deerclops={class="rhythm",boss=true,cane=true,hit=40,hpw=4,leak=0,radius=9.5,
    moves={attack={firstHit=34,hit=40,radius=9.5}}}
list.moose={class="rhythm",boss=true,cane=true,hit=20,hpw=3,leak=0,
    moves={disarm={hit=15,disarm=true}}}
list.mossling={class="rhythm",hit=20,hpw=2,leak=0,
    moves={attack={hit=20},spin_pre={hit=999,radius=3.5,side=true},spin_loop={hit=999,radius=3.5,side=true},
        spin_pst={open=true},spin_pst_loop={open=true},spin_pst_loop_pst={open=true}}}

-- Moon-mutated bosses (all planar entities with 30 planar damage a hit; read
-- from SGbearger, SGdeerclops, SGwarg and timed with the probe, stand mode).
-- move.arc is the half-angle in front that a move covers: outside it, and
-- farther than move.back, she is safe. Before move.turn frames the creature
-- still turns to its target, so the arc is reckoned toward the target.
--   mutatedbearger 175 + 30. Its swing always runs as a combo
--            (attack_combo1 f32-33, combo2 and combo1a f28-29, probe 0.87-1.07 s):
--            an arc 90 degrees each side, radius 6 + body from 0.5 ahead, and
--            a lunge of about 3 at the damage frames, so 10 in front. It chains
--            while its target stays in front. Pound: rings to 6.5 at f20 plus
--            0.4 s (10 s cooldown). Butt (only once 800 health is gone; at a
--            target behind it): rings and radius 4 at f8 of butt, 1 toward the
--            target, after a 25-frame butt_pre; it slides 3-6 toward the
--            target meanwhile and repeats the hit entering butt_pst (trial:
--            6 hits on her there with radius 6), so 11.5 around.
--   mutateddeerclops 150 (players take half) + 30. Swing as the deerclops:
--            spikes to 8 in a 35-degree cone in front and 3 all round, f31-40
--            (a 9.5 ring all round left no opening: 0 hits in 150 s). Ice lance (target 6
--            or more away, two per ice regrow): radius 5.5 (ICE_LANCE_RADIUS,
--            entity centres; 7.5 here: at 6 the trials took more lances) at a
--            point 6-14 ahead, f60-62, 100 + 30
--            and it freezes (trial: one lance at her unarmored post, 130).
--            It turns toward its target (1 degree a frame) and follows its
--            distance until f30, when the spot is fixed and marked (fix). Its ice aura chills within
--            5.5 but cannot freeze alone; a spike adds 3 cold. The ring and
--            the ground where a lance landed (2 s, same 5.5) make her groggy:
--            0.6 speed for about 10 s (grog .1, decay .01). Kept 7.5 off
--            (fire-staff range 8) while the ring is up.
--   mutatedwarg 50 + 30. Bite at f11 (probe 0.37 s) hits only its target.
--            Flamethrower (8-10 s cooldown): sweeps 45 degrees each side of a
--            facing snapped to 45, flames 4-9 ahead (radius to 2.2: hits on her
--            at 10.5-11), from f20 of the 30-frame
--            pre through the 29-frame loop, 20 + 30 every 10 frames. Its
--            facing is set at flamethrower_pre's start, toward its target
--            snapped to 45, and holds (the turn in onupdate is clamped to 1
--            degree and snapped back). The sweep starts on the -45 side at
--            f20 and reaches +45 at loop f12; flames left on the ground still burn about 20 frames
--            into the pst (trials: 9 of 14 hits on her came then). Howl
--            calls ordinary hounds (seasonal kinds), at most every 15 s.
local combo={hit=33,radius=10,arc=100,turn=10,back=1}
list.mutatedbearger={class="rhythm",boss=true,cane=true,turnStep=.32,hit=33,hpw=3,leak=0,radius=10,
    moves={attack=combo,attack_combo1=combo,attack_combo2={hit=29,radius=10,arc=100,back=1},
        attack_combo1a={hit=29,radius=10,arc=100,back=1},
        pound={hit=32,radius=7.5},butt_pre={hit=34,radius=11.5},butt={hit=9,radius=11.5},
        running_butt_pre={hit=34,radius=11.5},butt_pst={hit=5,radius=11},
        run_start={hit=999,radius=8},run={hit=999,radius=8}}}
-- Its weak spot (prefabs/deerclops Mutated_OnIgnite, SGdeerclops TryStagger;
-- wiki; the Guide owner's own playbook): with both back crystals thrown
-- (sg.mem.noice turns 1 at frame 34 of the second icelance, which also puts
-- any fire out) and the eye ice still on, setting it alight staggers it for
-- 6 s (stagger_*, busy, no attack, aura off). Its crystals grow back at
-- frame 10 of icegrow once it stands unburnt, so the light is due at once.
-- After the stagger comes a frenzy: no eye ice and no aura (icegrow spawns
-- the circle only when not frenzied), swings in combos of two or three
-- (attack period 1 s then 4 s), until it has lost 1200 and 12 s have gone.
list.mutateddeerclops={class="rhythm",boss=true,cane=true,hit=40,hpw=3,leak=0,radius=9.5,orbit=true,
    -- Fought while its freezing ring is down (staggered, the frenzy, before
    -- the first ring); otherwise kept 7.5 off, within a fire staff's 8:
    -- inside the ring the trials lost 105-125 health for 3-11 hits.
    only=function(v) return v.sg~=nil and (v.sg:HasStateTag("staggered") or v.sg.mem.circle==nil) end,keep=7.5,
    ignite=function(v)
        local sg,b=v.sg,v.components.burnable
        return sg~=nil and sg.mem.noice==1 and not sg.mem.noeyeice and b~=nil and not b:IsBurning()
            and not sg:HasStateTag("staggered") and not sg:HasStateTag("struggle")
            -- Regrowing: frame 9 puts any fire out (trial: ten lights in a
            -- row came in icegrow, none staggered it).
            and not sg:HasStateTag("icegrow")
    end,
    moves={attack={firstHit=34,hit=40,radius=9.5,arc=35,turn=16,back=4.5},icelance={firstHit=60,hit=62,radius=21,lance={min=6,max=14,r=7.5},turn=30,fix=30},
        stagger_pre={open=true},stagger_idle={open=true},stagger_hit={open=true},stagger_pst={open=true}}}
-- Its flame starts the moment flamethrower_cd has run out; from her reach
-- the walk out of 12.5 takes longer than the 20 frames before the first
-- flame (trials: 16-17 flame hits in the runs it turned on her). So she
-- leaves its front a second before the timer ends.
-- She circles it (orbit) rather than running out of its 12.5: from in
-- front of it the way round to its side is about half as long, and she
-- stays in reach. Before the flame, with the player as its target, she
-- waits behind it (flank).
list.mutatedwarg={class="rhythm",boss=true,cane=true,hit=11,hpw=2,leak=0,orbit=true,flankMove="flamethrower_pre",
    flank=function(v)
        local timer=v.components.timer
        local left=timer and timer:GetTimeLeft("flamethrower_cd")
        if left and left>1.5 then return end
        if v.sg and v.sg:HasStateTag("attack") then return end
        return true
    end,
    -- Ready: its next attack is the flame (SGwarg ChooseAttack), started
    -- once she is in its attack range.
    flankReady=function(v)
        local timer=v.components.timer
        return timer~=nil and not timer:TimerExists("flamethrower_cd")
    end,
    -- Its weak spot (SGwarg flamethrower_loop "attacked"): planar damage
    -- (the brightshade sword) landing during the loop sets dostagger, and
    -- the pst staggers it at frame 4 for 6 s (busy, no attack), its flame
    -- timer reset to 6 + 4-8 s. So beside the flame, out of its arc, she
    -- strikes (strike) instead of waiting it out.
    moves={attack={hit=11,aimed=true},flamethrower_pre={firstHit=20,hit=30,radius=12.5,arc=95,back=2,first=-1,strike=true},
        flamethrower_loop={hit=29,radius=12.5,arc=95,back=2,first=-1,strike=true},flamethrower_pst={hit=25,radius=12.5,arc=95,back=2},
        stagger_pre={open=true},stagger_idle={open=true},stagger_hit={open=true},stagger_pst={open=true}}}

-- Measured failures of the reactive dodge, bosses (a later phase with sleep
-- and support roles) and creatures with no melee opening. Flight handles them.
--   rook       charge: half of its runs hit
--   warg       1 to 4 of 12 landed, and it calls hounds
-- Village pigs run 5: she outruns an angry pig and keeps the village's manure.
local excluded={pigman=true,pigguard=true,warg=true,rook=true,rook_nightmare=true,leif=true,leif_sparse=true,
    spiderqueen=true,tentacle=true,
    walrus=true,little_walrus=true,slurtle=true,snurtle=true,rocky=true}

-- Leave village pigs alone. A Guide-directed pig that fights back has
-- the same 13-frame attack and retreat as a merm. Werepigs keep their
-- own timed encounter, and a neutral pig still needs a first approach.
local pigDuel={class="kite",hit=13,hpw=3,leak=0,recoveryFrames=0}
function Profiles.Get(v)
    local name=v and v.prefab
    if name=="pigman" and v.components and v.components.combat and v.components.combat.target
        and not v:HasTag("werepig") and not v.franken then
        local Targets=require("wicker_combat_targets")
        if Targets.Hunted(v) or Targets.Assisted(v) then return pigDuel end
        -- A village pig called by the marked pig is another moving threat,
        -- not an unknown creature that forces the whole group to retreat.
        local mark=Targets.HuntTarget()
        if mark and mark.prefab=="pigman" and not mark:HasTag("werepig")
            and v.components.combat.target==TheWorld.components.wicker_survivor.actor then return pigDuel end
    end
    if not name or excluded[name] then return end
    return list[name]
end

-- The current state's move entry, for profiles with per-move data. An open
-- move is a helpless state (a mossling dizzy after its spin): no danger, and
-- the duel keeps chasing it even when it ends far away.
function Profiles.Move(v,p)
    local state=p.moves and v.sg and v.sg.currentstate
    return state and p.moves[state.name] or nil
end

function Profiles.Open(v,p)
    local move=Profiles.Move(v,p)
    return move~=nil and move.open==true
end

function Profiles.Danger(v,p)
    local sg=v.sg
    local state=sg and sg.currentstate
    if not state then return false end
    local move=Profiles.Move(v,p)
    if move and move.open then return false end
    return sg:HasStateTag("attack") or (p.states and p.states[state.name]) or move~=nil
end

-- Frames from entering the current attack state to its last damage frame.
function Profiles.HitFrames(v,p)
    local move=Profiles.Move(v,p)
    return move and move.hit or p.hit
end

-- Leave before the first impact, return after the last one.
function Profiles.Impact(v,p)
    local move=Profiles.Move(v,p)
    return (move and move.firstHit or Profiles.HitFrames(v,p))*FRAMES
end

-- Stock GoToState pushes "newstate" before it stamps statestarttime
-- (stategraph.lua:594-598), so inside a newstate callback GetTimeInState()
-- still measures the previous state. The duel's own listener marks each entry.
local entered=setmetatable({},{__mode="k"})

function Profiles.Mark(v)
    entered[v]={state=v.sg.currentstate,at=GetTime()}
end

function Profiles.TimeInState(v)
    local e=entered[v]
    if e and e.state==v.sg.currentstate then return GetTime()-e.at end
    return v.sg:GetTimeInState()
end

-- Inside an attack state, but past its only damage frame: the creature is
-- stuck in its recovery and cannot hurt her until it leaves the state.
-- A move that hits only its target (move.aimed), now aimed at someone else
-- (the player she fights beside): nothing for her to dodge.
-- A move that covers only an arc in front (move.arc), with her outside it
-- and beyond move.back, or a lance that lands at one spot (move.lance: a
-- circle of radius r at its target's distance, clamped to min..max, along
-- its facing) with her outside that circle: nothing for her to dodge either.
local function facingOf(actor,v,move,target)
    local turning=Profiles.TimeInState(v)<(move.turn or 0)*FRAMES
    if not turning then return v.Transform:GetRotation() end
    if target==actor or not (target and target.IsValid and target:IsValid()) then return end
    return v:GetAngleToPoint(target.Transform:GetWorldPosition())
end

local function stateTarget(v)
    return v.sg and v.sg.statemem and v.sg.statemem.target or v.components.combat.target
end

-- Still turning toward her: going round it is wasted until it stops.
function Profiles.TracksHer(actor,v,move)
    return stateTarget(v)==actor and Profiles.TimeInState(v)<(move.turn or 0)*FRAMES
end

-- The facing an arc move will strike along: its own once it stops turning;
-- while it still turns to its target, toward that target (to her bearing
-- when that is her or nobody).
function Profiles.Facing(actor,v,move)
    local facing=facingOf(actor,v,move,stateTarget(v))
    if facing then return facing end
    local ax,_,az=actor.Transform:GetWorldPosition()
    return v:GetAngleToPoint(ax,0,az)
end

-- Outside the arc an arc move covers (her bearing from its facing beyond
-- move.arc plus 20 degrees).
function Profiles.OutsideArc(actor,v,move)
    if not (move and move.arc) then return false end
    local facing=facingOf(actor,v,move,stateTarget(v))
    if not facing then return false end
    local ax,_,az=actor.Transform:GetWorldPosition()
    local off=math.abs(((v:GetAngleToPoint(ax,0,az)-facing)+180)%360-180)
    return off>move.arc+20
end

-- Where a lance move lands: its target's distance (clamped to min..max)
-- along its facing. nil while it still turns toward her.
function Profiles.LancePoint(actor,v,move)
    -- From frame 30 the spot is fixed and marked (SGdeerclops icelance:
    -- deerclops_icelance_ping_fx at statemem.targetpos, gone at frame 60).
    local ping=v.sg and v.sg.statemem and v.sg.statemem.ping
    if ping and ping:IsValid() then
        local x,_,z=ping.Transform:GetWorldPosition()
        return x,z
    end
    -- The ping vanishes at the first hit, but the point stays fixed
    -- through both subsequent area checks.
    local fixed=v.sg and v.sg.statemem and v.sg.statemem.targetpos
    if fixed and move.firstHit and Profiles.TimeInState(v)>=move.firstHit*FRAMES then return fixed.x,fixed.z end
    local target=stateTarget(v)
    local facing=facingOf(actor,v,move,target)
    if not facing then return end
    local l=move.lance
    local vx,_,vz=v.Transform:GetWorldPosition()
    local reach=l.max
    if target and target.IsValid and target:IsValid() then
        local tx,_,tz=target.Transform:GetWorldPosition()
        reach=math.max(l.min,math.min(l.max,math.sqrt((tx-vx)^2+(tz-vz)^2)))
    end
    local r=math.rad(facing)
    return vx+math.cos(r)*reach,vz-math.sin(r)*reach
end

function Profiles.AimedAway(actor,v,p)
    local move=Profiles.Move(v,p)
    if not move then return false end
    local target=stateTarget(v)
    if move.aimed then return target~=nil and target~=actor end
    if move.lance then
        local px,pz=Profiles.LancePoint(actor,v,move)
        if not px then return false end
        local ax,_,az=actor.Transform:GetWorldPosition()
        return (ax-px)^2+(az-pz)^2>move.lance.r*move.lance.r
    end
    return Profiles.OutsideArc(actor,v,move) and not actor:IsNear(v,move.back or 0)
end

-- Is its next plain attack on her? Always, unless that attack hits only its
-- target and the target is someone else.
function Profiles.OnHer(actor,v,p)
    local attack=p.moves and p.moves.attack
    return not (attack and attack.aimed) or v.components.combat.target==actor
end

function Profiles.Recovering(v,p)
    if p.multi or not Profiles.Danger(v,p) then return false end
    return Profiles.TimeInState(v)>(Profiles.HitFrames(v,p)+(p.recoveryFrames or 2))*FRAMES
end

function Profiles.ThreatRadius(actor,v,p)
    local move=Profiles.Move(v,p)
    -- Beside an arc move, only its short reach all round counts.
    if move and move.back and Profiles.OutsideArc(actor,v,move) then return move.back+(p.reach or 0) end
    if move and move.radius then return move.radius+(p.reach or 0) end
    if p.radius and not Profiles.Danger(v,p) then return p.radius+(p.reach or 0) end
    return math.sqrt(v.components.combat:CalcHitRangeSq(actor))+(p.reach or 0)
end

-- Idle kin a hit on v would call to her (frog and beefalo ShareTarget: up
-- to 5 within the profile's range; frogs 40 in spring). Also returns their
-- centre, so she can lead v away from them.
local recruitOmit={"INLIMBO","FX","NOCLICK","playerghost"}
function Profiles.Recruits(v,p)
    p=p or Profiles.Get(v)
    if not p or not p.recruits then return 0 end
    local pos=v:GetPosition()
    local range=p.kin=="frog" and SpringCombatMod and SpringCombatMod(p.recruits) or p.recruits
    local n,x,z=0,0,0
    for _,o in ipairs(TheSim:FindEntities(pos.x,0,pos.z,range,{p.kin or v.prefab},recruitOmit)) do
        local c=o.components
        if o~=v and o:IsValid() and c.health and not c.health:IsDead() and c.combat and not c.combat.target
            and not (c.sleeper and c.sleeper:IsAsleep()) then
            local q=o:GetPosition()
            n,x,z=n+1,x+q.x,z+q.z
        end
    end
    return n,n>0 and Vector3(x/n,0,z/n) or nil
end

-- Part of the boss's own fight: its followers (a crystal warg's howl
-- hounds), and the horror hounds their corpses rise as 4-5 s after death
-- (hound.lua: a mutated warg's hound is forcemutate; corpses.lua revive
-- timer, PRERIFT_MUTATION_SPAWN_DELAY 4 + 1). Risen, they follow no one:
-- trials counted 80 "not isolated" refusals on them, her standing bitten.
local OWN_RISEN={mutatedwarg="mutatedhound"}
function Profiles.Own(boss,e)
    if not (boss and e) or e==boss then return false end
    local f=e.components.follower
    if f and f.leader==boss then return true end
    return OWN_RISEN[boss.prefab]==e.prefab and not (f and f.leader) and boss:IsNear(e,25)
end

-- Every creature of the boss's own fight near it.
function Profiles.Minions(boss)
    local out={}
    local leader=boss.components.leader
    if leader then for f in pairs(leader.followers) do out[#out+1]=f end end
    local risen=OWN_RISEN[boss.prefab]
    if risen then
        local x,_,z=boss.Transform:GetWorldPosition()
        for _,e in ipairs(TheSim:FindEntities(x,0,z,25,{"_combat"},{"INLIMBO"})) do
            if e.prefab==risen and Profiles.Own(boss,e) then out[#out+1]=e end
        end
    end
    return out
end

Profiles.list=list
return Profiles
