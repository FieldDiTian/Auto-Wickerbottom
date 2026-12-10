-- What changes each survival variable, and which skill implements the change.
--
-- This is the robot's model of its own plant: for every state variable it
-- lists the native effectors that raise or lower it. The homeostasis
-- controller reads it to choose a remedy skill for a drive, the Guide status
-- reads it to explain a choice, and the learning node keys outcome statistics
-- by (variable, remedy). Skill ids are the existing task ids, so a remedy is
-- always executed by the same verified native-action code.
local Effects={}

-- remedy = existing skill id; gear/env = affordances the skill may use.
Effects.Table={
    health={
        raise={
            {skill="treat_injury",via="healing items, spider glands, honey poultice"},
            {skill="self_meal",via="meals with health (e.g. pierogi, fishsticks)"},
            {skill="emergency_ration",via="carried food while sheltering"},
        },
        lower={"combat damage","freezing or overheating","starvation","darkness (Charlie)","fire"},
        protect={"armor absorb","leave pursuit","keep light at night"},
    },
    hunger={
        raise={
            {skill="emergency_ration",via="carried rations"},
            {skill="self_meal",via="home menu, crock pot, fridge"},
            {skill="forage_supplies",via="berries, carrots, nearby food"},
            {skill="pack_rations",via="food packed before a trip"},
        },
        lower={"time (base drain)","running a long errand"},
    },
    sanity={
        raise={
            {skill="recover_sanity",via="top hat/garland, cooked green caps, taffy, sleep"},
            {skill="self_meal",via="sanity dishes"},
        },
        lower={"reading books","darkness","monsters nearby","wetness","eating raw monster food"},
        protect={"dapper clothing","stay in light"},
    },
    temperature={
        raise={
            {skill="survive_cold",via="fire, heat source, warm thermal stone"},
            {skill="prepare_survival",via="winter hat, puffy vest, heated thermal stone"},
        },
        lower={
            {skill="survive_hot",via="shade, ice, endothermic fire, cold source"},
            {skill="prepare_survival",via="summer hat, umbrella, chilled thermal stone"},
        },
    },
    wetness={
        lower={
            {skill="prepare_survival",via="umbrella, eyebrella, rain hat"},
            {skill="survive_cold",via="stand near fire to dry"},
        },
        raise={"rain","swimming in a pond","waterballoon"},
    },
    light={
        raise={
            {skill="survive_dark",via="torch, lantern, miner hat, campfire"},
            {skill="prepare_survival",via="carry light for the trip"},
        },
    },
    naughtiness={
        lower={"time (1 per minute)"},
        raise={"killing rabbits, birds, butterflies, pigs, beefalo"},
        constraint="avoid optional kills near the Krampus threshold",
    },
    durability={
        raise={{skill="repair_gear",via="sewing kit, tape, armor repair"}},
        lower={"use and wear"},
    },
    speed={
        raise={{skill="prepare_walking_cane",via="walking cane, road, magiluminescence"}},
        lower={"wet (no), carrying heavy items, cobwebs, slow armor"},
    },
}

-- The first remedy skill that is not excluded for this variable and direction.
function Effects.Remedies(var,direction)
    local row=Effects.Table[var]
    local list=row and row[direction or "raise"]
    local skills={}
    for _,r in ipairs(list or {}) do
        if type(r)=="table" and r.skill then skills[#skills+1]=r.skill end
    end
    return skills
end

return Effects
