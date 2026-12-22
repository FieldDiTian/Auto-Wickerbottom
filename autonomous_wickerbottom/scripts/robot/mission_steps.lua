-- Step data for mission nodes (E11): node ID -> ordered steps in the
-- format of robot/steps. A node listed here is carried out by the
-- mission_step skill; every other node stays "unassigned". Each step's
-- `done` is a mission rule read from vanilla state only.
--
-- Checked against the vanilla prefabs:
--   moonbase.lua       repairable (MOONROCK) until its work is full, then
--                      the animation is fix_full -> full
--   archive_props.lua  archive_switch trades for an opalpreciousgem
--                      (trader is disabled once a gem sits in the socket)
--   archive_lockbox.lua the dispenser is activatable and drops an
--                      archive_lockbox when the Archive has power
--   recipes.lua        yellowstaff and greenstaff are TECH.ANCIENT_TWO,
--                      nounlock: made beside an Ancient Pseudoscience
--                      Station (altar_prototyper.lua: ancient_altar and
--                      ancient_altar_broken both reach that level)
--   moon_altar_pieces.lua  moon_altar_rock_glass/_seed/_idol are workable
--                      with MINE and drop moon_altar_glass/_seed/_idol
--   sculptures.lua, sculpture_pieces.lua  the three broken marble bodies
--                      and their missing pieces
--   atrium_gate.lua    the gate's trader accepts only an atrium_key
local entrance={"cave_entrance","cave_entrance_open"}
local repaired={"any",{{"state",{"moonbase"},{animation="full"}},
    {"state",{"moonbase"},{animation="recharging_full"}},{"state",{"moonbase"},{animation="fix_full"}}}}

local station={"ancient_altar","ancient_altar_broken"}
local function seen(prefab,where) return {"discover",{prefab},where} end
-- Independent sightings in one node: each step's rule includes the ones
-- before it, so "a later step met covers the earlier ones" stays true.
local function together(...) return {"all",{...}} end

local Data={
    -- 寻找地下洞穴入口 / find a sinkhole
    celestial_C003={
        {op="find",target={prefab=entrance,shard="surface"},done={"discover",entrance,"surface"}},
    },
    -- 探索地下寻找荧光果平原 / go underground and find the light flower
    -- plains. The cave round trip belongs to the expedition; the rule is
    -- read from what she saw down there once the atlas is home.
    celestial_C004={
        {op="travel",shard="cave",done={"biome","cave",{"LightPlantField"},{}}},
    },
    -- 制作唤星者魔杖 / Star Caller's Staff, beside the ancient station
    celestial_C007={
        {op="craft",product="yellowstaff",target={prefab=station,shard="cave"},done={"inventory",{"yellowstaff"},1}},
    },
    -- 制作拆解魔杖 / Deconstruction Staff, same station
    celestial_C008={
        {op="craft",product="greenstaff",target={prefab=station,shard="cave"},done={"inventory",{"greenstaff"},1}},
    },
    -- 寻找月亮石 / find the Moon Stone
    celestial_C009={
        {op="find",target={prefab={"moonbase"},shard="surface"},done={"discover",{"moonbase"},"surface"}},
    },
    -- 修复月亮石 / repair the Moon Stone, one Moon Rock per use
    celestial_C010={
        {op="use",action="REPAIR",item="moonrocknugget",count=1,
            target={prefab={"moonbase"},shard="surface"},done=repaired},
    },
    -- 激活远古档案馆 / socket the Iridescent Gem in the Archive
    celestial_C017={
        {op="use",action="GIVE",item="opalpreciousgem",count=1,target={prefab={"archive_switch"},shard="cave"},
            done={"state",{"archive_switch"},{animation="idle_full",count=3}}},
    },
    -- 激活知识饮水机 / run a Knowledge Fountain and take what it drops
    celestial_C018={
        {op="interact",action="ACTIVATE",target={prefab={"archive_lockbox_dispencer"},shard="cave"},
            done={"any",{{"inventory",{"archive_lockbox"},1},{"discover",{"archive_lockbox"},"cave"}}}},
        {op="interact",action="PICKUP",target={prefab={"archive_lockbox"},shard="cave"},
            done={"inventory",{"archive_lockbox"},1}},
    },
}
-- 找到并开采吸引人的结构 / mine the three Inviting Formations
Data.celestial_C025={
    {op="work",action="MINE",target={prefab={"moon_altar_rock_glass"},shard="surface"},
        done=seen("moon_altar_glass")},
    {op="work",action="MINE",target={prefab={"moon_altar_rock_seed"},shard="surface"},
        done=together(seen("moon_altar_glass"),seen("moon_altar_seed"))},
    {op="work",action="MINE",target={prefab={"moon_altar_rock_idol"},shard="surface"},
        done=together(seen("moon_altar_glass"),seen("moon_altar_seed"),seen("moon_altar_idol"))},
}
-- 找到三种破损大理石雕像 / the three broken marble statues
Data.shadow_S015={
    {op="find",target={prefab={"sculpture_knightbody"},shard="surface"},done=seen("sculpture_knightbody","surface")},
    {op="find",target={prefab={"sculpture_bishopbody"},shard="surface"},
        done=together(seen("sculpture_knightbody","surface"),seen("sculpture_bishopbody","surface"))},
    {op="find",target={prefab={"sculpture_rookbody"},shard="surface"},
        done=together(seen("sculpture_knightbody","surface"),seen("sculpture_bishopbody","surface"),
            seen("sculpture_rookbody","surface"))},
}
-- 找到可疑大理石 / the three missing marble pieces. A statue already
-- mended (or waking) needs no piece: the node's own rule, word for word.
local function piece(part,body)
    return {{op="find",target={prefab={"sculpture_"..part},shard="surface"},
        done={"any",{seen("sculpture_"..part,"surface"),{"state",{"sculpture_"..body},{animation="fixed"}},
            {"state",{"sculpture_"..body},{animation="jiggle"}}}}}}
end
Data.shadow_S095=piece("knighthead","knightbody")
Data.shadow_S096=piece("bishophead","bishopbody")
Data.shadow_S097=piece("rooknose","rookbody")
-- 找到远古大门 / find the Ancient Gateway
Data.shadow_S034={
    {op="find",target={prefab={"atrium_gate"},shard="cave"},done=seen("atrium_gate","cave")},
}
-- 将远古钥匙插入大门 / the Ancient Key into the Ancient Gateway
Data.shadow_S035={
    {op="use",action="GIVE",item="atrium_key",count=1,target={prefab={"atrium_gate"},shard="cave"},
        done={"any",{{"state",{"atrium_gate"},{animation="idle_active"}},{"state",{"atrium_gate"},{animation="idle_fight"}},
            {"state",{"atrium_gate"},{animation="overload_pre"}},{"state",{"atrium_gate"},{animation="overload_pulse"}}}}},
}
-- The shadow line repeats these nodes word for word.
Data.shadow_S003=Data.celestial_C003
Data.shadow_S004=Data.celestial_C004
Data.shadow_S050=Data.celestial_C007
Data.shadow_S051=Data.celestial_C008
Data.shadow_S052=Data.celestial_C009
Data.shadow_S053=Data.celestial_C010

return Data
