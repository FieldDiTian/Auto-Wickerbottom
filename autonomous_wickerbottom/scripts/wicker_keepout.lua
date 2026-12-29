-- Ground she keeps out of: spots the Guide holder marked to avoid (one turf
-- around the mark) and the freezing ring an Ice Crystaleyezer lays at its
-- foot (stock ground ice: it drops body temperature to -2 and makes her
-- groggy). Routes go around these circles and work inside them is skipped.
-- A circle she already stands in never traps her: legs that start inside it
-- may leave. A circle holding her current move or stand-by mark is open,
-- because the player sent her there.
local Keep = {}

Keep.RADIUS = TILE_SCALE or 4
local ICE_MARGIN = .5

local ice = setmetatable({}, {__mode="k"})
local towers = setmetatable({}, {__mode="k"})

function Keep.Register(post)
    post("deerclopseyeball_sentryward", function(v)
        if TheWorld.ismastersim then towers[v] = true end
    end)
    post("deerclopseyeball_sentryward_fx", function(v)
        if TheWorld.ismastersim then ice[v] = true end
    end)
end

local function marks()
    local hearth = TheWorld and TheWorld.components and TheWorld.components.wicker_hearth
    return hearth and hearth.avoid or {}
end

local function iceRadius()
    return (TUNING.DEERCLOPSEYEBALL_SENTRYWARD_GROUND_ICE_RADIUS or 3.5) + ICE_MARGIN
end

local function inside(z, x, zz) return (x - z.x)^2 + (zz - z.z)^2 <= z.r * z.r end

-- The player's own destination opens the circle it lies in.
local function opened()
    local s = TheWorld and TheWorld.components and TheWorld.components.wicker_survivor
    if not s then return end
    local list
    for _, p in ipairs({s.moveOrder or false, s.standby or false}) do
        if p and p.x then
            list = list or {}
            list[#list + 1] = p
        end
    end
    return list
end

local function each(visit,strict)
    local open = not strict and opened()
    local function offer(z)
        if open then
            for _, p in ipairs(open) do
                if inside(z, p.x, p.z) then return end
            end
        end
        return visit(z)
    end
    for _, m in ipairs(marks()) do
        local hit = offer({x=m.x, z=m.z, r=m.r or Keep.RADIUS, kind="avoid"})
        if hit then return hit end
    end
    local r = iceRadius()
    for v in pairs(ice) do
        if v:IsValid() and not v:IsInLimbo() then
            local x, _, z = v.Transform:GetWorldPosition()
            local hit = offer({x=x, z=z, r=r, kind="ice"})
            if hit then return hit end
        end
    end
end

function Keep.Any()
    return next(marks()) ~= nil or next(ice) ~= nil
end

-- The circle holding p, if any.
function Keep.At(p)
    if not p or not Keep.Any() then return end
    return each(function(z) if inside(z, p.x, p.z) then return z end end)
end

function Keep.Contains(p) return Keep.At(p) ~= nil end

-- The movement margin is not evidence of a cultivated Brightshade.
function Keep.ProtectsPlant(p)
    for _,m in ipairs(marks()) do
        if (p.x-m.x)^2+(p.z-m.z)^2<=(m.r or Keep.RADIUS)^2 then return true end
    end
    return false
end

function Keep.IceAt(p)
    for v in pairs(towers) do
        local fx=v:IsValid() and not v:IsInLimbo() and v.ice
        if fx and fx:IsValid() and (fx._radius or 0)>0 and v:GetPosition():DistSq(p)<=fx._radius^2 then return v end
    end
end

-- Does the straight leg a->b pass through a circle that a is not already in?
function Keep.Blocks(a, b)
    if not a or not b or not Keep.Any() then return false end
    local dx, dz = b.x - a.x, b.z - a.z
    local length = dx*dx + dz*dz
    return each(function(z)
        if inside(z, a.x, a.z) then return end
        local t = math.max(0, math.min(1, ((z.x - a.x)*dx + (z.z - a.z)*dz) / math.max(.001, length)))
        local cx, cz = a.x + t*dx, a.z + t*dz
        if (cx - z.x)^2 + (cz - z.z)^2 <= z.r * z.r then return z end
    end) ~= nil
end

-- Marking the same spot again clears it.
function Keep.Toggle(x, z)
    local hearth = TheWorld.components.wicker_hearth
    if not hearth then return nil end
    hearth.avoid = hearth.avoid or {}
    for i, m in ipairs(hearth.avoid) do
        if (x - m.x)^2 + (z - m.z)^2 <= (m.r or Keep.RADIUS)^2 then
            table.remove(hearth.avoid, i)
            return false
        end
    end
    hearth.avoid[#hearth.avoid + 1] = {x=x, z=z, r=Keep.RADIUS}
    return true
end

return Keep
