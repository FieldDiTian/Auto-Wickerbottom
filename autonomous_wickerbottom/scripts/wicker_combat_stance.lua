-- The Guide holder's combat stance, and the creature a hunt order names.
-- One setting, saved with the survivor, read by every fight director:
--   hold     stand and fight; leave only below 20% health
--   normal   fight what she can beat, leave below 35% (the measured default)
--   survive  leave any fight she can outrun, dodge every bite, leave below 60%
-- A hunted creature is fought to 30% whatever the stance
-- (docs/COMBAT_DESIGN.md 3.1, "持书人下令讨伐时 30%").
local Stance={}

Stance.Order={"hold","normal","survive"}
Stance.Names={
    hold={"坚守阵地","Hold ground"},
    normal={"标准","Balanced"},
    survive={"优先存活","Survival first"},
}
local FLOOR={hold=.2,normal=.35,survive=.6}
local HUNT_FLOOR=.3
-- Hunt order id -> its live creature (wicker_command_hunt binds it).
local bound=setmetatable({},{__mode="v"})

function Stance.BindHunt(id,v) bound[id]=v end
-- Creatures she is fighting beside the Guide holder (wicker_combat_assist),
-- each until a time: an enemy whether or not it is after her.
local assisted=setmetatable({},{__mode="k"})
function Stance.Assist(v,seconds) assisted[v]=GetTime()+seconds end
function Stance.Assisted(v) local t=v and assisted[v] return t~=nil and t>GetTime() end
function Stance.HuntBound(id) return bound[id] end

local function survivor()
    return TheWorld and TheWorld.components and TheWorld.components.wicker_survivor
end

function Stance.Valid(mode)
    return type(mode)=="string" and FLOOR[mode]~=nil
end

function Stance.Get()
    local s=survivor()
    local mode=s and s.combatStance
    return Stance.Valid(mode) and mode or "normal"
end

function Stance.Set(mode)
    local s=survivor()
    if not s or not Stance.Valid(mode) then return false end
    s.combatStance=mode~="normal" and mode or nil
    return true
end

function Stance.Label(mode)
    local name=Stance.Names[mode or Stance.Get()]
    return name[1].." / "..name[2]
end

-- The live creature of the current hunt order, if v is it.
function Stance.Hunted(v)
    if not v then return false end
    local s=survivor()
    local o=s and s.playerOrder
    if not o or o.kind~="hunt" or o.cancel then return false end
    return bound[o.id]==v
end

-- Any of a list of {v=...} entries hunted?
function Stance.HuntedIn(list)
    for _,e in ipairs(list or {}) do if Stance.Hunted(e.v) then return true end end
    return false
end

-- Share of her health below which she leaves a fight with v (or with a
-- group that holds the hunted creature).
function Stance.Floor(v,list)
    if Stance.Hunted(v) or Stance.HuntedIn(list) then return math.min(HUNT_FLOOR,FLOOR[Stance.Get()]) end
    return FLOOR[Stance.Get()]
end

-- Does she stay in a fight the estimate calls lost before it starts? Hold
-- and a hunt both say yes; only the health floor ends them.
function Stance.Stands(v,list)
    return Stance.Get()=="hold" or Stance.Hunted(v) or Stance.HuntedIn(list)
end

-- Survival first: leave every fight she can outrun, winning or not.
function Stance.Flees(v,list)
    return Stance.Get()=="survive" and not (Stance.Hunted(v) or Stance.HuntedIn(list))
end

-- Brawl tiers (taking cheap bites to keep swinging) are off in survival first.
function Stance.Brawls()
    return Stance.Get()~="survive"
end

return Stance
