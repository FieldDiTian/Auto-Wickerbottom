-- Creature profiles for the duel director. Base profiles were measured on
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
    -- Warglet: leads later waves. The same SGhound bite at frame 16 and period
    -- 2, for 40; 600 health, runs 6.7. Its howl calls hounds and does not hit.
    -- Without an entry she only ran from it, and it is the faster (E05).
    warglet={class="rhythm",hit=16,hpw=2,leak=.05,moves={attack={hit=16},howl={open=true}}},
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
    -- groupOnly: never a duel. The group director handles the deaths, and
    -- takes a lone one too.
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
--            can knock out an insomniac. Check actual sleep immunity.
--   dragonfly attack at frame 15, hit range 5 (6 enraged), and it keeps
--            sliding through the swing (no Physics:Stop): the step is walked
--            with the cane (user report, probe below). Pound (pound_pre, then
--            ground slams at frames 2, 9, 20): rings 1.5, 3.5 + width 2.
-- One leaked hit is 150-175: the estimate only lets her in with armour.
list.bearger={class="rhythm",boss=true,snap=true,cane=true,hit=33,hpw=4,leak=0,radius=7.5,
    -- Shroomcake prevents sleep, not the yawn animation. Stand clear
    -- through its forced pause or the following swipe throws her weapon.
    moves={yawn={firstHit=50,hit=50,radius=9},attack={hit=33,radius=7.5},pound={hit=32,radius=7},
        run_start={hit=999,radius=7},run={hit=999,radius=7}},
    refuse=function(v,actor)
        local timer=v.components.timer
        if v:HasTag("hibernation") and not (timer and timer:TimerExists("Yawn"))
            and not (actor and actor.HasDebuff and actor:HasDebuff("shroomsleepimmunity")) then return "yawn" end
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
-- One blow takes 75 of her 125. The ordinary line of 40% let her fight on at
-- 69 health with the suit about to burst (E05): she eats at 65%.
list.deerclops={class="rhythm",boss=true,healAt=.65,snap=true,cane=true,hit=40,hpw=4,leak=0,radius=9.5,
    -- Winter's Feast laserbeam is tagged busy only. Tracking ends at
    -- f18, pulses run from 1.25 to 8.75 ahead starting on f19.
    moves={attack={firstHit=34,hit=40,radius=9.5},laserbeam={firstHit=19,hit=30,radius=10.15,turn=18,fix=17,beam=1.2}}}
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
list.mutatedbearger={class="rhythm",boss=true,snap=true,healAt=.72,cane=true,turnStep=.32,hit=33,hpw=3,leak=0,radius=10,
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
list.mutateddeerclops={class="rhythm",boss=true,snap=true,healAt=.76,cane=true,hit=40,hpw=3,leak=0,radius=9.5,orbit=true,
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
list.mutatedwarg={class="rhythm",boss=true,cane=true,healAt=.62,hit=11,hpw=2,leak=0,orbit=true,flankMove="flamethrower_pre",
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

-- Celestial Champion (E03), read from SGalterguardian_phase1-3 and the
-- prefabs; not yet measured with the probe, so leak is a cautious guess
-- until the fixture (playtest/champion_world.py) reports. Every hit on a
-- player is scaled by ALTERGUARDIAN_PLAYERDAMAGEPERCENT 0.75. Damage
-- radii are measured from its centre with the target's physics radius
-- added (her 0.5), plus the duel's margin.
--   phase1 10000 HP, walk 5, attack period 7.5. Roll (roll_start, about
--            40 frames, then roll at speed 10 for 3-5 legs, each retargeted
--            up to 20 degrees): radius 2.25 from 0.5 ahead, 166.67 (125 on
--            her); a leg that hits a player ends the roll. roll_stop slams
--            radius 4 at f18 (66.67, 50 on her). Tantrum (target within
--            1.4, or the roll on cooldown 8.5 s): a slam of radius 4 at f8
--            of each of 3-5 tantrum loops and of tantrum_pst. Shield after
--            2000 damage: 80% absorbed, and a ring of 6-10 gestalts (+12
--            by missing health) 5-7 out that fly at the nearest player
--            within 6 and knock out (grogginess 2, 6 s): kept 12 off while
--            it shields, as nothing she lands then counts.
--   phase2 starts at 13000, walk 4.5, attack period 6. Chop f23 at hit
--            range 4.5 (133.33, 100 on her). Spin (spin_cd 14.25 s, target
--            within 18): from f32 of spin_pre it rolls at 7.6 toward its
--            target for 3-5 loops, hitting radius 4.5 every 8 frames, and
--            once more at f8 of spin_pst. Run outward and accelerate
--            after f32. Spikes (spike_cd 18.25 s): from f32 a trail of 3-4
--            spikes toward each target within 10, 15 frames apart, 50 each:
--            a narrow lane ahead. Summon: five small gestalts in a line
--            toward the target from f28; the swing at f23 hits in range.
--   phase3 starts at 14000, walk 7.5, attack period 5, hit range 2. Stab
--            f29 and f45 (150, 112.5 on her). Past 3.5: beam (lasers along
--            its f21 aim from f35) or sweep (an arc from f37), each
--            repeated 22 frames later, 120 (90 on her). Traps (traps_cd 40 s) land 2-3.5
--            out and put her to sleep. Summon (summon_cd 45 s, target
--            within 19): exit its 20-unit circle to stop spawning.
-- Phase changes: at 0 HP phase1 and phase2 play their death state and
-- spawn the next phase where they stood (phasetransition). Only phase3's
-- death ends the fight (moonstormmanager counts the champion killed).
-- A roll leg turns at most 20 degrees toward her: stepped 5 aside while
-- it is still 12 off, the next leg cannot reach her line (fixture: read
-- at 4.5 it caught her ten times in one phase).
local roll={hit=999,radius=12,side=true}
local slam={hit=8,radius=5.5}
local function shielding(v)
    local sg=v.sg
    return sg~=nil and (sg:HasStateTag("shield") or sg.currentstate.name=="shield_pre")
end
local function armorLeft(actor)
    local inv=actor.components.inventory
    if not inv then return false end
    for _,slot in pairs(EQUIPSLOTS) do
        local v=inv:GetEquippedItem(slot)
        if v and v.components.armor then return true end
    end
    return #inv:FindItems(function(v) return v.components.armor~=nil end)>0
end
-- The commitment script (E01): the three phases are one fight. One roll
-- can exhaust her full 125 HP unarmored, so armor is required and the retreat
-- line is 35%, above the 20% of ordinary fights.
local champion={
    chain={"alterguardian_phase1","alterguardian_phase2","alterguardian_phase3"},
    key="celestial_champion",floor=.35,heal=150,armor=true,phases={day=true,dusk=true},
    withdraw=function(actor) if not armorLeft(actor) then return "armor gone" end end,
}
list.alterguardian_phase1={class="rhythm",boss=true,cane=true,hit=18,hpw=8,leak=.1,radius=5.5,
    only=function(v) return not shielding(v) end,keep=12,commit=champion,
    moves={roll_start={hit=999,radius=14,side=true},roll=roll,roll_stop={hit=18,radius=6.5},
        tantrum_pre={hit=999,radius=5.5},tantrum=slam,tantrum_pst=slam,hit={open=true}}}
list.alterguardian_phase2={class="rhythm",steer=true,boss=true,cane=true,hit=23,hpw=6,leak=.1,radius=6,commit=champion,healAt=.78,
    -- Stay ahead of the delayed smallguard row even after its caster stops.
    avoid={smallguard_alterguardian_projectile=1.6,gestalt_alterguardian_projectile=1.6},
    moves={atk_chop={hit=23,radius=6},
        -- The spin homes on her at her own speed less 0.25 (SGalterguardian_
        -- phase2 spin_pre): sidestepped, it caught her (200 in one fixture).
        -- Run straight away from the windup with the cane: she gains a
        -- little each second over its 3-5 loops.
        spin_pre={boostAfter=32,firstHit=32,hit=999,radius=40,chase=true,away=true,run=6.5},spin_loop={boostAfter=0,hit=999,radius=40,chase=true,away=true,run=5.5},
        spin_pst={hit=8,radius=5.5},
        atk_spike={firstHit=28,hit=75,radius=22,chase=true,run=2.6},
        -- Keep moving away across the entire salvo, including the last delayed row.
        atk_summon={firstHit=28,hit=60,radius=48,chase=true,away=true,run=2.6},
        hit={open=true}}}
list.alterguardian_phase3={class="rhythm",boss=true,cane=true,hit=45,hpw=4,leak=.1,radius=4,multi=true,healAt=.78,commit=champion,
    -- Wait INSIDE its 14-unit attack range. Keep the exit open
    -- through the gap between summon_cd expiring and the actual cast.
    escape=function(actor,v,clear)
        local t=v.components.timer
        local left=t and t:GetTimeLeft("summon_cd")
        if not clear or left and left>3 or v.sg:HasStateTag("attack") or not actor:IsNear(v,14)
            or not left and v.components.combat.target~=actor then return end
        local here,there=actor:GetPosition(),v:GetPosition()
        local angle=math.atan2(here.z-there.z,here.x-there.x)
        local fallback
        for _,turn in ipairs({0,.42,-.42,.85,-.85,1.3,-1.3,1.75,-1.75}) do
            local u=Vector3(math.cos(angle+turn),0,math.sin(angle+turn))
            local goal=there+u*12.5
            if clear(actor,here,goal) then
                if clear(actor,goal,there+u*23) then return goal end
                fallback=fallback or goal
            end
        end
        return fallback
    end,
    moves={atk_stab={firstHit=29,hit=45,radius=4},
        atk_beam={laser="rays",fix=21,firstHit=35,hit=70,radius=22,chase=true,run=2.4},
        atk_sweep={laser="arc",fix=21,firstHit=37,hit=70,radius=18,chase=true,away=true,run=2.3},
        atk_traps={firstHit=44,hit=60,radius=6},
        -- The circle ends only after all targets leave the 20-unit disk.
        atk_summon_pre={hit=999,radius=22,chase=true,away=true,run=3},
        atk_summon_loop={hit=999,radius=22,chase=true,away=true,run=3},
        hit={open=true}}}

-- Celestial Scion (alterguardian_phase4_lunarrift), from
-- SGalterguardian_phase4_lunarrift and its prefab. 16000 HP, a planar body
-- (a physical hit d lands as (sqrt(4d+64)-8)*4), walk 2.9, physics radius
-- 2. Each hit is 225 (168.75 on her) plus 35 planar that only planar
-- defense stops: one bare hit kills her, a Thulecite suit leaves about 52.
-- It attacks from any range whenever its cooldown (about 3 s) is ready.
--   Dash: dash_pre tracks her until f62 and sets off at f54; dash_loop
--         rolls at 14 for about 22.7, hitting radius 3.6 around its centre
--         every frame (once per target); dash_pst can still hit f0-3, then
--         stands about 2 s: the opening. Step off the line, not back.
--   Taunt then slam: taunt (80 frames, busy, no damage) is an opening;
--         slam hits twice (f43-44, f76-77) with two radius-5 circles 3
--         out at +-45 degrees: about 7.2 ahead and to the sides.
--   Supernova (at or below 65%, supernova_cd 40 s): charging, then a burst
--         of 50 planar and 40 per second of lunar burn on everyone within
--         24 for four loops. It cannot die from the dash or the supernova
--         (min health 1). Kept off at 25 until the burst ends.
-- Off an arena it drops a target past 24 and, 10 s without one, heals to
-- full and starts over (fixture: kept off at 25 from the charge on, it
-- reset at every supernova). The charge cannot hurt her: she waits it out
-- at 21, inside its keep range, and steps past the burst's 24 only at
-- burst_pre, back in its aggro range of 15 before the 10 s are up.
local SUPERNOVA={supernova_burst_pre=true,supernova_burst_loop=true}
-- Leaving at burst_pre was too late (fixture: 379 of lunar burn): she goes
-- during the last charge loop.
local function bursting(v)
    local sg=v.sg
    local name=sg and sg.currentstate.name
    return SUPERNOVA[name] or name=="supernova_charging" and (sg.statemem.loops or 1)<=1
end
-- Each hit leaves her about 52 of 125 in any armor, so she eats after the
-- first (healAt) and keeps the ordinary 20% line: at 35% two hits ended
-- every fight. The dash is beaten by walking sideways through its whole
-- aim (move.chase, about 3 s): it locks at f62 on where she is, and a
-- sideways walk puts her 4-6 off its line when it arrives.
list.alterguardian_phase4_lunarrift={class="rhythm",boss=true,cane=true,hit=4,hpw=4,leak=.1,radius=7,keep=25,healAt=.75,
    cover=true,only=function(v) return not bursting(v) end,
    commit={chain={"alterguardian_phase4_lunarrift"},key="celestial_scion",floor=.1,heal=150,armor=true,phases={day=true,dusk=true}},
    moves={dash_pre={firstHit=54,hit=999,radius=30,chase=true,hold=1.9,far=13,run=3.4},dash_loop={hit=999,radius=30,chase=true,run=1.2},dash_pst={hit=4,radius=6.5},
        slam={firstHit=43,hit=77,radius=9},supernova={hit=999,radius=21},supernova_charging={hit=999,radius=21},
        supernova_burst_pre={hit=999,radius=27},supernova_burst_loop={hit=999,radius=27},hit={open=true}}}

-- Umbral Abomination (shrouden), from SGshrouden, its prefab and its
-- summons. 16000 HP, a planar body, walk 3, physics radius 3, attack range
-- 11. Every body hit is 225 (168.75 on her) plus 35 planar.
--   Portal punch: attack turns until f4 (facing snapped to 45 degrees),
--         attack_loop (1 s) hits a box 7.56 ahead and 3.5 to each side,
--         every 0.35 s; beside or behind the body is clear. It also sends
--         invincible summons (hands, wings, mouths) handled below.
--   Teleport (teleportcd 19 s): underground, it surfaces on her (radius
--         2.4 growing to 3.9, f6-f28 of teleport_pst). Run, do not stop.
--   Optic blast (opticblastcd 29 s): it lands on her and chases with a
--         beam (radius 2, 5 from a third of its health), 40 planar every
--         0.25 s. Step to the side and keep going.
-- At 0 HP it becomes an eye puddle and the fight ends only after a living
-- player has walked through its centre 12 times (script.finale).
-- Its summons are aimed from 5.7 in front at targets in a 45 degree cone:
-- during the punch she goes round its side (orbit) instead of straight
-- out. Wings circle it at 5.5-7.5 for 8 s and lob shots up to 8 further:
-- while any is near, she keeps 16 off (fixture: 100-120 a fight from wing
-- shots and as much from hands, though the path check stepped her aside
-- 63 times).
local function wingsNear(v)
    local x,_,z=v.Transform:GetWorldPosition()
    for _,e in ipairs(TheSim:FindEntities(x,0,z,12,nil,{"INLIMBO"})) do
        if e.prefab=="shadowthrall_wings" then return true end
    end
end
list.shrouden={class="rhythm",boss=true,cane=true,hit=18,hpw=4,leak=.1,radius=9.5,healAt=.75,orbit=true,keep=12,volley=true,
    only=function(v) return v.IsInArena and v:IsInArena() or not wingsNear(v) end,
    avoid={shadowthrall_hands=3.2,shadowthrall_mouth=1.5,shadowthrall_horns=3.2},
    commit={chain={"shrouden"},key="umbral_abomination",floor=.2,heal=150,armor=true,finale="stomp",phases={day=true,dusk=true,night=true}},
    -- The punch hits a box about 7.5 ahead and 3.5 to each side (SGshrouden
    -- attack_loop hitbox); the hands fan to 35 degrees from portals 5.7
    -- out and run on for 24. Out past 9.5 is inside that fan (fixture:
    -- hands 300-400 a fight): go round behind it instead, 90 degrees off
    -- its facing, where neither reaches.
    -- The radius is the hands' run, not the punch: past 9.5 counted as safe
    -- and she stood in the fan at 11 (fixture).
    -- Round behind was too slow from in front (punched at 3.2 on its first
    -- frame): 60 degrees off its facing and 5.5 out clears both the box
    -- (4.8 to the side) and the outer hands (2.3 off their line).
    -- Re-aim after f4, when SGshrouden stops snapping to eight directions.
    -- sqrt(6.7^2+3.5^2) plus body radius and a stopping margin.
    moves={attack={hit=18,radius=28,box=3.5,cap=9.1,arc=40,back=5,fix=4,turn=4},attack_loop={firstHit=1,hit=30,radius=28,box=3.5,cap=9.1,arc=40,back=5},attack_pst={hit=0,radius=9.5},
        teleport_pre={hit=999,radius=40,chase=true,away=true,run=4.5},teleport_loop={hit=999,radius=40,chase=true,away=true,run=4},
        -- The chase has ended. Only the expanding emergence and the
        -- last four braking frames remain. Hold position when clear.
        teleport_pst={hit=28,radius=6,chase=true,away=true,run=1.2},
        optic_blast_pre={hit=999,radius=40,chase=true,run=5},optic_blast_appear={hit=999,radius=40,chase=true,away=true,run=4.5},
        optic_blast_loop={hit=999,radius=40,chase=true,away=true,run=4.2},optic_blast_pst={hit=18,radius=8,chase=true,away=true,run=.8},hit={open=true}}}

-- Ancient Fuelweaver (stalker_atrium), from SGstalker, prefabs/stalker
-- and its summons (E04). 16000 HP; below 10000 it adds channelers, woven
-- shadows and mind control and stops its fossil spiral. 200 damage at 0.5
-- on players (100, 10 in a Thulecite suit), physics radius 0.75, walk 4.2.
-- No sleep, no freeze. It lives only beside the Atrium Gate it tracks and
-- drops targets that leave the gate's arena square (14.55 each way).
--   Melee: attack, hit at f32 within 3.8 (+ her 0.5); busy to f63.
--   Snare (snare_cd 10 s, 5 after it engages): chosen with her within 12,
--         a pound of radius 3.5 at f25 and an unbreakable cage of six bone
--         spikes around her for 6 s, which its swing reaches. Read from its
--         own timer: she keeps 13.5 off while the snare is due.
--   Fossil spiral (phase 1, spikes_cd 8 s): around the gate out to 8.7,
--         and a pound of 3.5 at f51.
--   Channelers (phase 2): six 1-HP channelers on a ring of 8.7 round the
--         gate; while any lives it takes no damage. Only an insane player
--         can hit them (combat_replica CanBeAttacked); its sanity aura
--         (-6.7 a second beside it) sees to that.
--   Woven shadows (phase 2): 20 of 1 HP walk to it and are eaten for 400
--         each; cleared before they reach it.
--   Mind control (phase 2, mindcontrol_cd 15 s): an insane player below
--         40% sanity inside the arena square is stunned after about 3.7 s
--         of its channel. She steps out of the square while it channels.
local STALKER_ARENA=14.55
local function stargate(v)
    local t=v.components.entitytracker
    return t and t:GetEntity("stargate")
end
-- Not engaged yet: no snare timer, and none due (prefabs/stalker
-- AtriumSetEngaged starts it at 5 s). Read as due, she kept off, it never
-- took her as a target and decayed at the gate in 22 s.
local function snareDue(v)
    if not v.engaged then return false end
    local t=v.components.timer
    return not (t and t:TimerExists("snare_cd")) or t:GetTimeLeft("snare_cd")<2.5
end
list.stalker_atrium={class="rhythm",boss=true,cane=true,hit=32,hpw=3,leak=.1,radius=4.8,keep=13.5,healAt=.6,
    -- Kept off near the gate, not at the arena edge: following her, it
    -- stepped out itself and decayed (fixture, 24 s).
    bounds=function(v) local g=stargate(v) return g and g:GetPosition(),8 end,
    only=function(v) return not snareDue(v) end,
    clear=function(v)
        local out={}
        local x,_,z=v.Transform:GetWorldPosition()
        local shielded=v.components.commander and v.components.commander:GetNumSoldiers()>0
        for _,e in ipairs(TheSim:FindEntities(x,0,z,24,nil,{"INLIMBO"})) do
            -- Minions are tagged stalkerminion (stalker_minion1/2, 1 health):
            -- each it eats heals it 400 (fixture: 9792 back to 16000).
            if shielded and e.prefab=="shadowchanneler" or e:HasTag("stalkerminion") and not e:HasTag("NOCLICK") then out[#out+1]=e end
        end
        return out
    end,
    -- Only leave the square if there is also a clear route back inside.
    -- Do not require a blink staff to get back from the far side of a pillar.
    escape=function(actor,v,clear)
        local gate=stargate(v)
        if not gate then return end
        local g,p=gate:GetPosition(),actor:GetPosition()
        local dx,dz=p.x-g.x,p.z-g.z
        local state=v.sg and v.sg.currentstate.name
        local sanity=actor.components.sanity
        local channel=(state=="mindcontrol_pre" or state=="mindcontrol_loop") and sanity and sanity:GetPercent()<=.42
        local function inward(from)
            local angle=math.atan2(from.z-g.z,from.x-g.x)
            for _,radius in ipairs({9,11.5,13}) do
                for _,turn in ipairs({0,.25,-.25,.5,-.5,.8,-.8,1.2,-1.2}) do
                    local goal=g+Vector3(math.cos(angle+turn),0,math.sin(angle+turn))*radius
                    if not clear or clear(actor,from,goal) then return goal end
                end
            end
        end
        local outside=math.max(math.abs(dx),math.abs(dz))>=STALKER_ARENA
        if channel and not outside then
            local out=STALKER_ARENA+.65
            local x=Vector3(g.x+(dx>=0 and out or -out),0,p.z)
            local z=Vector3(p.x,0,g.z+(dz>=0 and out or -out))
            if math.abs(dx)<math.abs(dz) then x,z=z,x end
            for _,goal in ipairs({x,z}) do
                if (not clear or clear(actor,p,goal)) and inward(goal) then return goal end
            end
        elseif channel then
            return p
        elseif math.max(math.abs(dx),math.abs(dz))>STALKER_ARENA-1 then
            return inward(p) or g+(p-g):GetNormalized()*9
        end
    end,
    commit={chain={"stalker_atrium"},key="ancient_fuelweaver",floor=.3,heal=150,armor=true,phases={day=true,dusk=true,night=true}},
    moves={attack={firstHit=32,hit=32,radius=4.8},snare={firstHit=25,hit=26,radius=4.5},spikes={firstHit=51,hit=51,radius=4.5},hit={open=true}}}

-- Native telegraphs for other land encounters. Opening size and leakage
-- are conservative starting estimates, pending isolated trials. Do not
-- promote a contact to a mission goal here.
local function giant(hit, moves, radius)
    return {class="rhythm",boss=true,cane=true,hit=hit,hpw=2,leak=.25,
        healAt=.75,moves=moves or {},radius=radius}
end
local function sweep(r)
    return {hit=999,radius=r,chase=true,run=1.5}
end
local function leave(r)
    return {hit=999,radius=r}
end
-- SGleif, SGspiderqueen, SGfruitfly, SGbeequeen, SGstalker.
-- SGantlion_angry locks the spike centre at f3. The separate sand
-- spike lands 28 frames later and owns the damage, not the caster.
list.antlion=giant(31,{attack=sweep(20),attack_pst={hit=3},summonspikes={hit=31,radius=20,sand=true},summonspikes_pst={open=true}},4)
list.antlion.hazardDamage=function() return TUNING.SANDSPIKE.DAMAGE.TALL end
list.leif=giant(25)
list.leif_sparse=list.leif
-- birth is the Queen's own emergence. Offspring are produced on f10
-- of each poop_loop. Keep the ordinary minion checks during the opening.
list.spiderqueen=giant(28,{birth={open=true},poop_pre={open=true},poop_loop={open=true},poop_pst={open=true}})
list.lordfruitfly=giant(8)
list.beequeen=giant(14)
list.stalker=giant(32,{snare=leave(8),spikes=sweep(12)})
-- Only the cave variant has canfight. Forest uses Wander and delays
-- death during its skullache and fallapart animations.
list.stalker_forest={class="lock",hit=32,forest=true}
-- SGminotaur. Never stand in the extension of a charge. Its stun is
-- usable even when the collision took it outside melee range.
list.minotaur=giant(16,{run_start=sweep(18),run=sweep(18),runningattack=sweep(1),run_stop={hit=5},
    leap_attack_pre=sweep(14),leap_attack=sweep(14),stomp=leave(9),bite=leave(6),
    stun={open=true},stun_loop={open=true},stun_hit={open=true}})
list.minotaur.commit={key="minotaur",floor=.20,heal=200,armor=true}
list.minotaur.healAt=.65
list.minotaur.guardian=true
-- SGklaus: both hands deal damage. The deer are deliberately not adds
-- to be cleared by Duel.Minion.
list.klaus=giant(27,{attack={firstHit=16,hit=27},quickattack={firstHit=1,hit=12},
    attack_chomp={hit=35,radius=9,side=true},command_pre=sweep(16),command_loop=sweep(16)})
list.klaus.klaus=true
list.klaus.healAt=.71
list.klaus.commit={key="klaus",chain={"klaus"},floor=.23,heal=220,armor=true}
-- SGeyeofterror (the two twins share its charge graph).
local function eyeProfile()
    local p=giant(25,{charge_pre=sweep(15),charge_loop=sweep(18),mouthcharge_loop=sweep(20),
        charge_pst=sweep(20),chomp={hit=25,radius=7},transform={open=true}})
    p.arrival={arrive=true,arrive_delay=true,flyback=true,flyback_delay=true}
    return p
end
list.eyeofterror=eyeProfile()
-- At the end of a dash the Eye drops aggro to taunt. This is a
-- punish window, not a reason to evacuate an otherwise clear arena.
list.eyeofterror.commit={chain={"eyeofterror"},key="eyeofterror",floor=.25,heal=100,armor=true,
    phases={night=true},withdraw=function(actor,v)
        if not TheWorld.state.isnight or v:IsInLimbo() or v.sg:HasStateTag("leaving") then return "departure" end
        if not actor:IsNear(v,40) then return "out of range" end
    end}
list.twinofterror1=eyeProfile()
list.twinofterror2=list.twinofterror1
list.twinofterror1.twins=true
list.twinofterror1.healAt=.68
list.twinofterror1.commit={key="twins",floor=.2,heal=200,armor=true,phases={night=true},
    withdraw=function(actor,v)
        if not TheWorld.state.isnight or v:IsInLimbo() or v.sg:HasStateTag("leaving") then return "departure" end
        if not actor:IsNear(v,48) then return "out of range" end
    end}
-- SGbat / SGrocky. Shadow variants also split or throw boulders.
list.bat_boss=giant(10,{chomp_attack=sweep(12),chomp_fail={firstHit=0,hit=5,radius=2}})
list.bat_boss_shadow=list.bat_boss
list.rocky_boss=giant(25,{snip_attack=leave(6),dash_attack=sweep(16)})
list.rocky_boss_shadow=list.rocky_boss
list.vault_pillar_guard=giant(29,{attack1={hit=29,radius=8},attack2={hit=26,radius=8},
    attack3={firstHit=45,hit=47,radius=10},spin_pre=leave(10),spin_loop=leave(10),stun_idle={open=true}})
list.toadstool=giant(46,{pound_pre=leave(10),pound=leave(10),sporebomb=sweep(14),
    mushroombomb=sweep(16),channel={open=true}})
list.toadstool_dark=list.toadstool
list.daywalker=giant(999,{attack_pounce_pre=sweep(16),attack_pounce=sweep(16),
    attack_slam_pre=leave(10),attack_slam=leave(10),tired={open=true},attack_pounce_pst_tired={open=true}})
list.daywalker2=giant(999,{attack_pounce_pre=sweep(16),attack_pounce=sweep(16),
    attack_swing=leave(9),attack_swing_pst={open=true}})
list.sharkboi=giant(999,{attack1=leave(7),attack2=leave(7),attack3=sweep(10),attack2_delay=leave(7)})
list.shadow_knight=giant(5,{attack_short={hit=3},attack_long={hit=5}})
list.shadow_bishop=giant(999,{attack=leave(12),attack_loop=leave(12)})
list.shadow_rook=giant(999,{attack_teleport=sweep(17)})
for _,name in ipairs({"shadow_knight","shadow_bishop","shadow_rook"}) do
    list[name].chess=true
    list[name].healAt=.65
    list[name].commit={key="chess",floor=.2,heal=160,armor=true}
end
list.wagboss_robot=giant(999,{stomp=leave(10),leap_pre=sweep(18),leap=sweep(18),
    missiles_pre=sweep(18),missiles=sweep(18),tantrum_loop=leave(10)})
list.wagboss_robot.arrival={activate=true}
-- SGcharlie_boss fixes its aim on f22, then casts three parallel lanes
-- at f33/37/40. The close counter stays active through f38. Only the
-- vine stance allows ranged fire, checked at selection and on strike.
list.charlie_boss={class="rhythm",boss=true,cane=true,hit=33,hpw=3,leak=.12,
    radius=6,healAt=.75,keep=9,queen=true,
    avoid={charlie_boss_vines=1.6,charlie_boss_projectile=1.4,
        charlie_boss_minion1=2.9,charlie_boss_minion2=2.9},
    commit={chain={"charlie_boss","shrouden"},key="shadow_trial",floor=.2,heal=150,
        armor=true,phases={day=true,dusk=true,night=true}},
    moves={attack={hit=53,firstHit=33,radius=17,fix=22,turn=22,lanes=true,strike=true},
        hit={firstHit=27,hit=46,radius=7.2},
        vine_counterattack={firstHit=19,hit=38,radius=7.2},
        taunt={hit=53,radius=12,chase=true,run=1.8}}}
list.alterguardian_phase1_lunarrift=giant(18,list.alterguardian_phase1.moves,5.5)
list.alterguardian_phase1_lunarrift.only=list.alterguardian_phase1.only
list.alterguardian_phase1_lunarrift.keep=12
-- A Revenant never reaches zero health. The vanilla capture action
-- consumes an empty cage and puts the boss in "captured".
list.alterguardian_phase1_lunarrift.commit={
    chain={"alterguardian_phase1_lunarrift"},key="lunar_revenant",
    capture=true,armor=true,floor=.25,heal=120,phases={day=true,dusk=true},
}

-- Measured failures of the reactive dodge, bosses (a later phase with sleep
-- and support roles) and creatures with no melee opening. Flight handles them.
--   rook       charge: half of its runs hit
-- Village pigs run 5: she outruns an angry pig and keeps the village's manure.
local excluded={pigman=true,pigguard=true,rook=true,rook_nightmare=true,tentacle=true,
    walrus=true,little_walrus=true,slurtle=true,snurtle=true,rocky=true}

-- The plain Warg is optional. A hunt can mark it before its first bite.
-- SGwarg attacks at f11 and calls hounds at howl f10. The howl itself
-- does not hit. Minion() handles the leader's hounds inside the duel.
local huntedWarg={class="rhythm",boss=true,cane=true,hit=11,hpw=2,leak=.35,healAt=.78,
    moves={attack={hit=11},howl={open=true}}}
-- Leave village pigs alone. A Guide-directed pig that fights back has
-- the same 13-frame attack and retreat as a merm. Werepigs keep their
-- own timed encounter, and a neutral pig still needs a first approach.
local pigDuel={class="kite",hit=13,hpw=3,leak=0,recoveryFrames=0}
function Profiles.Get(v)
    local name=v and v.prefab
    if name=="warg" then
        local Targets=require("wicker_combat_targets")
        if Targets.Hunted(v) or Targets.Assisted(v) then return huntedWarg end
        return
    end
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
    -- Only the intermediate recovery turns into another charge at f17.
    if state and state.name=="charge_pst" and p.arrival and not (v.sg.statemem and v.sg.statemem.mouthcharge) then return end
    -- The Queen queues the close counter eight frames before entering
    -- its attack state. Waiting for the animation loses the first step.
    if state and p.queen and state.name=="hit" and not (v.canvinecounter and v.sg.statemem
        and v.sg.statemem.should_counter and not (v.sg.mem and v.sg.mem.forcetaunt)) then return end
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
    if p.queen and state.name=="taunt" and not v.ismodeswitching then return false end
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
    if move.lanes then
        if Profiles.TimeInState(v)<move.fix*FRAMES then return false end
        -- The animation stops turning at f8. The minions use the
        -- separately tracked angle that stops changing at f22.
        local rot=v.sg.statemem and v.sg.statemem.rot or v.Transform:GetRotation()
        local theta=-rot*math.pi/180
        local delta=actor:GetPosition()-v:GetPosition()
        return delta.x*math.cos(theta)+delta.z*math.sin(theta)<-1.2
    end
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
local OWN_RISEN={mutatedwarg="mutatedhound",charlie_boss="charlie_boss_runner"}
function Profiles.Own(boss,e)
    if not (boss and e) or e==boss then return false end
    if boss.prefab=="eyeofterror" and (e.prefab=="eyeofterror_mini" or e.prefab=="eyeofterror_mini_grounded") then
        local commander=boss.components.commander
        return commander and commander:IsSoldier(e) or false
    end
    if boss.prefab=="moose" and e.prefab=="mossling" then
        -- A live guardian's brood may track the player while it calls
        -- for help. Only ignore her own chicks while they cannot spin.
        local herd=e.components.herdmember and e.components.herdmember.herd
        local guardian=herd and herd.components.guardian
        return not e.mother_dead and guardian and guardian.guardian==boss
            and not boss.components.health:IsDead() and not Profiles.Danger(e,list.mossling) or false
    end
    if boss.prefab=="klaus" and (e.prefab=="deer_red" or e.prefab=="deer_blue") then
        -- The gems are commander soldiers, not followers. They belong
        -- to his encounter but must never become Minion attack targets.
        local commander=boss.components and boss.components.commander
        return commander and commander:IsSoldier(e) or false
    end
    local f=e.components.follower
    if f and f.leader==boss then return true end
    return OWN_RISEN[boss.prefab]==e.prefab and not (f and f.leader) and boss:IsNear(e,25)
end

-- The night sword drains her during a long duel. A horror then ended it: she
-- stood beside Deerclops, "not isolated", and took the laser. A giant that is
-- after her stays the fight; the horror is only avoided.
function Profiles.SanityHorror(actor,boss,e)
    return e:HasTag("shadowcreature") and boss.components.combat.target==actor
        and require("wicker_raid").Destructive(boss) or false
end

-- A wild hound may enter the arena. Commander also releases mini
-- eyes beyond 40 units even when they keep attacking their old target.
-- These are self-defence targets only, never proof of boss ownership.
function Profiles.Champion(boss)
    local profile=boss and list[boss.prefab]
    return profile~=nil and profile.commit==champion
end
local withHound={mutatedwarg=true,moose=true,bearger=true,deerclops=true,spiderqueen=true,leif=true,leif_sparse=true,lordfruitfly=true,antlion=true}
-- The cold tribute leaves a marked boss frozen with a combat target.
-- During that window the ordinary hound can still attack independently.
function Profiles.FrozenHunt(actor,boss,hound)
    if not (boss and boss.prefab=="antlion" and hound and hound.prefab=="hound"
        and boss.components.freezable and boss.components.freezable:IsFrozen()
        and require("wicker_combat_targets").HuntTarget()==boss and actor:IsNear(boss,15)) then return false end
    local c=hound.components
    return c.combat and c.combat.target==actor and not (c.follower and c.follower.leader)
end
function Profiles.SurfaceHound(boss)
    return boss and withHound[boss.prefab] or false
end
-- SGhound can drop its target after biting. While Antlion raises
-- walls a wounded dog can reacquire the boss before our third hit.
-- Keep only a close, recent attacker we actually hit in this exchange.
function Profiles.HoundRecovery(actor,boss,e)
    local c=e and e.components and e.components.combat
    if not (c and e.prefab=="hound" and Profiles.SurfaceHound(boss) and c.lastdoattacktime
        and GetTime()-c.lastdoattacktime<3 and c:IsRecentTarget(actor)) then return false end
    if c.target==nil and e.sg and e.sg.currentstate and e.sg.currentstate.name=="taunt" then return true end
    -- The target is cleared just before the taunt transition. Finish
    -- only a hound that attacked her and that she has just struck.
    local interrupted=boss.prefab=="deerclops" and c.target==nil and e.sg
        and e.sg.currentstate and e.sg.currentstate.name=="attack"
    return (interrupted or boss.prefab=="antlion" and (c.target==nil or c.target==boss))
        and c.lastattacker==actor and c.lastwasattackedtime and GetTime()-c.lastwasattackedtime<4
        and actor:IsNear(e,4.5)
end
-- An ice hound's death chills by half of what freezes her: beside the Lord of
-- the Fruit Flies, who hardly hurts, it is struck down like any other hound.
local function intruder(boss,e)
    return e.prefab=="hound" or e.prefab=="icehound" and boss.prefab=="lordfruitfly"
end
function Profiles.PackIntruder(actor,boss,e,screen)
    if not (boss and e and (intruder(boss,e) or e.prefab=="eyeofterror_mini")
        and e.components and e.components.combat and (e.components.combat.target==actor or Profiles.HoundRecovery(actor,boss,e))
        and e.components.health and not e.components.health:IsDead()) then return false end
    local f=e.components.follower
    if f and f.leader then return false end
    if boss.prefab=="warg" then
        if e.prefab~="hound" or require("wicker_combat_targets").HuntTarget()~=boss
            or not actor:IsNear(boss,15) then return false end
    elseif Profiles.SurfaceHound(boss) then
        if not intruder(boss,e) or not actor:IsNear(boss,15) or not boss.components.combat
            or boss.components.combat.target~=actor then return false end
    elseif Profiles.Champion(boss) then
        if e.prefab~="hound" or not require("wicker_commitment_live").Bound(boss)
            or not actor:IsNear(boss,40) then return false end
    elseif boss.prefab=="eyeofterror" then
        if not require("wicker_commitment_live").Bound(boss) or not actor:IsNear(boss,40)
            or Profiles.Own(boss,e) then return false end
    else return false end
    -- The isolation scan reaches 22. Closing from a laser dodge can
    -- put the same pursuer outside the 12-unit minion scan for a step.
    -- Keep the ordinary attack and submit checks at their short range.
    local range=screen and Profiles.SurfaceHound(boss) and 22 or 12
    return actor:IsNear(e,range) and not actor.components.combat:IsAlly(e) and actor.components.combat:CanTarget(e)
end

-- SGwarg's breath can turn a summoned hound against its own
-- leader. Intercept it before the cone, even during a short taunt.
-- Risen hounds have no leader. Only fire on one actually in this fight.
local dogs={hound=true,firehound=true,icehound=true,mutatedhound=true}
function Profiles.VargHound(actor,boss,e)
    if not (boss and boss.prefab=="mutatedwarg" and dogs[e.prefab] and e.components.combat) then return false end
    local combat=actor.components.combat
    if combat:IsAlly(e) or not combat:CanTarget(e) then return false end
    if e.components.sleeper and e.components.sleeper:IsAsleep() then return false end
    local target=e.components.combat.target
    if target and target~=actor and target~=boss and not target:HasTag("player") then return false end
    if not Profiles.Own(boss,e) then return Profiles.PackIntruder(actor,boss,e) end
    return target~=nil or e.components.follower and e.components.follower.leader==boss
end

-- Every creature of the boss's own fight near it.
function Profiles.Minions(boss,actor)
    local out={}
    local leader=boss.components.leader
    if leader then for f in pairs(leader.followers) do out[#out+1]=f end end
    if boss.prefab=="eyeofterror" and boss.components.commander then
        for _,e in ipairs(boss.components.commander:GetAllSoldiers()) do
            if e:IsValid() and Profiles.Own(boss,e) then out[#out+1]=e end
        end
    end
    if actor and (boss.prefab=="warg" or boss.prefab=="eyeofterror" or Profiles.Champion(boss) or Profiles.SurfaceHound(boss)) then
        local pt=actor:GetPosition()
        for _,e in ipairs(TheSim:FindEntities(pt.x,0,pt.z,12,{"_combat"},{"INLIMBO","playerghost"})) do
            if Profiles.PackIntruder(actor,boss,e) then out[#out+1]=e end
        end
    end
    local risen=OWN_RISEN[boss.prefab]
    if risen then
        local x,_,z=boss.Transform:GetWorldPosition()
        for _,e in ipairs(TheSim:FindEntities(x,0,z,25,{"_combat"},{"INLIMBO"})) do
            if e.prefab==risen and Profiles.Own(boss,e) then out[#out+1]=e end
        end
    end
    return out
end

-- The group controller accepts only explicitly related bosses together.
-- Eye of Terror shares the twins' windups but is a solo encounter.
local formations={
    twinofterror1="twins",twinofterror2="twins",
    shadow_knight="chess",shadow_bishop="chess",shadow_rook="chess",
    vault_pillar_guard="towers",
    -- Two treeguards woke in her camp. Each made the other "not isolated", so
    -- she fought neither and they kept her off the fire until she froze (SV1).
    leif="treeguards",leif_sparse="treeguards",
}
function Profiles.Formation(v) return v and formations[v.prefab] end

Profiles.list=list
return Profiles
