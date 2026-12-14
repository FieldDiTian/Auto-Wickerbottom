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
    koalefant_summer={class="rhythm",hit=15,hpw=6,leak=0},
    koalefant_winter={class="rhythm",hit=15,hpw=6,leak=0},
    grassgator={class="rhythm",hit=15,hpw=6,leak=0},
    mutatedhound={class="rhythm",hit=16,hpw=2,leak=0},
    moonhound={class="rhythm",hit=20,hpw=1,leak=0},
    clayhound={class="rhythm",hit=16,hpw=2,leak=.1},
    -- Its bolt travels after the damage frame: 2 of 16 windups still hit in duels.
    bishop={class="rhythm",hit=31,hpw=3,leak=.15},
    bishop_nightmare={class="rhythm",hit=31,hpw=3,leak=.15},
    knight={class="rhythm",hit=14,hpw=1,leak=0},
    knight_nightmare={class="rhythm",hit=14,hpw=1,leak=0},
    crawlinghorror={class="rhythm",hit=15,hpw=1,leak=0},
    terrorbeak={class="rhythm",hit=16,hpw=1,leak=0},
    krampus={class="rhythm",hit=18,hpw=1,leak=0},
    worm={class="rhythm",hit=23,hpw=1,leak=0,states={attack_pre=true}},
    -- A plain step back failed against these in the first probe; fighting from
    -- the edge of her reach with a short step and a counter in the recovery
    -- took no hits in 12 attacks each (probe "space" mode).
    tallbird={class="rhythm",hit=12,hpw=2,leak=0},
    teenbird={class="rhythm",hit=12,hpw=2,leak=0},
    lightninggoat={class="rhythm",hit=12,hpw=3,leak=0},
    bunnyman={class="rhythm",hit=13,hpw=3,leak=0},
    catcoon={class="rhythm",hit=16,hpw=2,leak=0,states={pounceattack=true},reach=1},

    -- Merms run 8 against her 6: she cannot leave them behind.
    merm={class="kite",hit=13,hpw=1,leak=0},
    mermguard={class="kite",hit=13,hpw=1,leak=.1},
}

-- Measured failures of the reactive dodge, bosses (a later phase with sleep
-- and support roles) and creatures with no melee opening. Flight handles them.
--   dragonfly  area slam: 3 of 12 attacks still landed from the reach edge
--   rook       charge: half of its runs hit
--   warg       1 to 4 of 12 landed, and it calls hounds
--   deerclops, bearger, moose: no hits taken in the probe, left to boss playbooks
-- Village pigs run 5: she outruns an angry pig and keeps the village's manure.
local excluded={pigman=true,pigguard=true,dragonfly=true,warg=true,rook=true,rook_nightmare=true,leif=true,leif_sparse=true,
    spiderqueen=true,deerclops=true,bearger=true,moose=true,mossling=true,tentacle=true,
    walrus=true,little_walrus=true,slurtle=true,snurtle=true,rocky=true,firehound=true,icehound=true}

function Profiles.Get(v)
    local name=v and v.prefab
    if not name or excluded[name] then return end
    return list[name]
end

function Profiles.Danger(v,p)
    local sg=v.sg
    local state=sg and sg.currentstate
    if not state then return false end
    return sg:HasStateTag("attack") or (p.states and p.states[state.name]) or false
end

-- Inside an attack state, but past its only damage frame: the creature is
-- stuck in its recovery and cannot hurt her until it leaves the state.
function Profiles.Recovering(v,p)
    if p.multi or not Profiles.Danger(v,p) then return false end
    return v.sg:GetTimeInState()>(p.hit+2)*FRAMES
end

function Profiles.ThreatRadius(actor,v,p)
    return math.sqrt(v.components.combat:CalcHitRangeSq(actor))+(p.reach or 0)
end

Profiles.list=list
return Profiles
