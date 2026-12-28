-- What an ingredient costs her and what a finished dish is worth.
--
-- price = worth x freshness factor x scarcity factor
--   worth     what the item restores eaten raw (hunger + health + half the
--             sanity), never below the gathering effort it took
--   freshness food about to spoil costs less, so old stock goes first
--   scarcity  the last few units of a kind cost more than a full stack
--
-- Dish value uses the same scale, so a pot whose ingredients cost more than
-- WASTE times what it makes is a waste (butter in meatballs) and is refused.
local Price={}

Price.WASTE=2
Price.FLOOR=3
-- Gathering effort of ingredients that are worth little as food. Twigs and
-- ice are slow to stock up, so they are not treated as free filler.
Price.EFFORT={twigs=10,ice=10}
-- Past a half stack beyond the household reserve twigs are plentiful, and
-- cheaper than the potatoes they would save.
Price.PLENTY={twigs={20,5}}

local function stat(v) return type(v)=="number" and v or 0 end

function Price.Worth(item)
    local e=item.components.edible
    local raw=e and stat(e.hungervalue)+stat(e.healthvalue)+.5*stat(e.sanityvalue) or 0
    return math.max(raw,Price.EFFORT[item.prefab] or 0,Price.FLOOR)
end

function Price.Freshness(fresh)
    return .4+.6*math.max(0,math.min(1,fresh or 1))
end

function Price.Scarcity(available)
    return 1+1/math.max(1,available)
end

-- worth may be given directly for a unit that is not in the world yet.
function Price.Unit(item,fresh,available,worth)
    local plenty=item and Price.PLENTY[item.prefab]
    if plenty and not worth and available>=plenty[1] then worth=plenty[2] end
    return (worth or Price.Worth(item))*Price.Freshness(fresh)*Price.Scarcity(available)
end

-- Worth of one pot of a recipe; nil when a stat is computed by a function
-- (some modded dishes), which leaves the dish without a waste limit.
function Price.Dish(recipe)
    if not recipe then return end
    local h,hp,s=recipe.hunger or 0,recipe.health or 0,recipe.sanity or 0
    if type(h)~="number" or type(hp)~="number" or type(s)~="number" then return end
    return (h+hp+.5*s)*math.max(1,recipe.stacksize or 1)
end

-- The most a batch may cost: WASTE times the worst dish the pot could pick.
function Price.Limit(outcomes)
    local least
    for _,r in ipairs(outcomes) do
        local v=Price.Dish(r)
        if v==nil then return math.huge end
        least=math.min(least or v,v)
    end
    return least and Price.WASTE*math.max(0,least) or 0
end

return Price
