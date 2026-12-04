-- Shared by the native reading wheel and the server's book evaluation.
local T = TUNING
local rules, ordered = {}, {}
local function rule(id, family, range, effect, condition, delay, limit)
    local name = "book_"..id
    ordered[#ordered+1] = name
    rules[name] = {family=family, range=range, effect=effect, condition=condition, delay=delay or 1, limit=limit}
end
rule("tentacles", "tentacles", 8, "Summon up to three hostile tentacles 3–8 units from the reader",
    "Each summon needs empty, passable land with one unit of clearance.", 2, 3)
rule("birds", "birds", 12, "Call 10–20 birds, with 10 extra when at most 10 magical birds are nearby",
    "Needs a bird spawner and landing sites; more than 20 magical birds within 10 or an active arena barrier blocks it. Lunar hail summons corpses and still costs sanity.")
rule("brimstone", "lightning", 15, "Send 17 lightning strikes in a spiral 3–15 units from the reader",
    "Requires the world's weather component. Lightning rods and targets can redirect the strikes.", 10,17)
rule("sleep", "sleep", 30, "Give sleepiness 10 for 20 seconds to eligible creatures and mounts",
    "Skip the reader, frozen, pinned and fossilized targets. Players can be affected when PvP is enabled.")
rule("gardening", "garden", 30, "Try magic growth on all eligible plants; put treeguards to sleep",
    "Fully pickable, withered, barren plants and stumps are excluded.", 12)
rule("horticulture", "crops", 30, "Accelerate farm plants, pickables, fungi and other eligible non-tree plants",
    "Excludes trees, stumps, fully pickable, magic-growing, barren and withered plants.", 13,T.BOOK_GARDENING_MAX_TARGETS)
rule("horticulture_upgraded", "crops", 30, "Accelerate plants and tend and replenish nutrients for affected farm plants",
    "Same target filter as Horticulture. Native spell applies care before delayed growth.", 15,T.BOOK_GARDENING_UPGRADED_MAX_TARGETS)
rule("silviculture", "trees", 30, "Grow eligible trees and silviculture plants; put nearby treeguards to sleep",
    "Excludes ancient trees, stumps, barren, withered, already pickable and magic-growing targets.", 10)
rule("fish", "fish", 10, "Summon ocean schools in a ring 10 units from the reader",
    "A school spawner must find at least one compatible water spawn; each school attempts up to 36 directions.", 3,T.BOOK_FISH_AMOUNT)
rule("fire", "fire", T.BOOK_FIRE_RADIUS, "Extinguish fires and smoldering objects and supply or refill a fire pen",
    "Needs a fire or smoldering entity other than a lighter. A fire supplies one charge; smoldering supplies half.")
rule("web", "web", T.BOOK_WEB_GROUND_RADIUS, "Create a slowing web under the reader for a quarter-day",
    "Affects ground locomotors other than players, fliers and player followers.")
rule("temperature", "temperature", T.BOOK_TEMPERATURE_RADIUS, "Set living players and their inventory to the configured temperature, dry them and remove chill from eligible freezables",
    "Targets players in range. Stock thaw scan excludes entities already tagged frozen.")
rule("light", "light", 3, "Create a reading light at the caster for half a day and request a cave quake",
    "Ground effect originates at the reader.")
rule("light_upgraded", "light", 3, "Create the same reading light for two days and request a cave quake",
    "Ground effect originates at the reader.")
rule("rain", "rain", TILE_SCALE, "Toggle precipitation across the world and water farming soil in a square one tile to each side",
    "Reads the current precipitation state; the local watering also occurs when stopping rain.", 3)
rule("moon", "moon", 0, "Set the surface world's moon phase to full",
    "Requires a surface world and a moon phase other than full.")
rule("bees", "bees", T.BEEGUARD_GUARD_RANGE*.5, "Summon a guard party around the reader",
    "Requires room under the soldier cap. A Bee Queen within 16 takes ownership of the new guards.", 2,T.BOOK_BEES_AMOUNT)
rule("research_station", "science", T.BOOK_RESEARCH_STATION_RADIUS, "Give nearby living players a temporary science, magic and seafaring level-2 prototyping bonus",
    "Useful when a needed recipe can be prototyped with this bonus.")

-- New copies use these native defaults. On existing items the installed
-- book and finiteuses components take precedence over the prefab defaults.
local small={birds=true,horticulture_upgraded=true,fire=true,light=true,moon=true,bees=true,research_station=true}
local huge={tentacles=true,birds=true,moon=true}
for name,r in pairs(rules) do
    local id=name:sub(6)
    r.maxUses=id=="fish" and 3 or small[id] and T.BOOK_USES_SMALL or T.BOOK_USES_LARGE
    r.sanity=-(huge[id] and T.SANITY_HUGE or T.SANITY_LARGE)
end
rules.book_temperature.temperature=T.BOOK_TEMPERATURE_AMOUNT
rules.book_bees.soldierCap=T.BOOK_MAX_GRUMBLE_BEES
rules.book_web.duration=T.BOOK_WEB_GROUND_DURATION
rules.book_web.speedMultiplier=T.BOOK_WEB_GROUND_SPEED_PENALTY
rules.book_light.duration=T.TOTAL_DAY_TIME/2
rules.book_light_upgraded.duration=2*T.TOTAL_DAY_TIME
rules.book_moon.worldwide=true
rules.book_rain.worldwide=true
return {Rules=rules, Ordered=ordered}
