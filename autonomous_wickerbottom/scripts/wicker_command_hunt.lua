-- Guide order "hunt": the holder marks a creature and she kills it.
-- The order keeps only plain data (prefab, last seen spot, name); the live
-- creature is bound at run time and found again after a reload. She opens
-- with her best kit and the stock ATTACK; once it fights back the danger
-- task and the duel or group director carry the fight, with a 30% floor
-- for the hunted creature (wicker_combat_stance).
local Hunt={}
local PICK=5        -- how far from the mark a creature is taken
local FOLLOW=16     -- how far it may move between checks before she loses it
local READY=.6      -- her health share needed to open on a creature
local omit={"INLIMBO","FX","NOCLICK","playerghost","player"}

local Stance=require("wicker_combat_stance")

local function alive(v)
    return v and v:IsValid() and v.components.health and not v.components.health:IsDead()
end

local function name(v)
    return v and STRINGS.NAMES[string.upper(v.prefab or "")] or (v and v.prefab) or "?"
end

-- The huntable creature nearest the mark.
function Hunt.Find(actor,x,z)
    local Combat=require("wicker_combat")
    local best,bestD,why
    for _,v in ipairs(TheSim:FindEntities(x,0,z,PICK,{"_combat","_health"},omit)) do
        local ok,reason=Combat.Huntable(actor,v)
        if ok then
            local d=v:GetDistanceSqToPoint(x,0,z)
            if not bestD or d<bestD then best,bestD=v,d end
        else
            why=why or reason
        end
    end
    return best,why
end

function Hunt.Bind(o,v)
    Stance.BindHunt(o.id,v)
    o.prefab,o.name=v.prefab,name(v)
    local p=v:GetPosition()
    o.x,o.z=p.x,p.z
    if not v._wickerHuntDeath then
        v._wickerHuntDeath=true
        v:ListenForEvent("death",function()
            local s=TheWorld.components.wicker_survivor
            local cur=s and s.playerOrder
            if cur and cur.kind=="hunt" and Stance.HuntBound(cur.id)==v then cur.killed=true end
        end)
    end
end

-- The live creature of order o: the bound one, or after a reload the nearest
-- of its kind to where it was last seen.
function Hunt.Target(o)
    local v=Stance.HuntBound(o.id)
    if alive(v) then return v end
    if v or o.killed or not o.prefab or not o.x then return nil end
    local s=TheWorld.components.wicker_survivor
    local actor=s and s.actor
    if not actor then return nil end
    local best,bestD
    for _,e in ipairs(TheSim:FindEntities(o.x,0,o.z,FOLLOW,{"_combat"},omit)) do
        if e.prefab==o.prefab and alive(e) then
            local d=e:GetDistanceSqToPoint(o.x,0,o.z)
            if not bestD or d<bestD then best,bestD=e,d end
        end
    end
    if best then Hunt.Bind(o,best) end
    return best
end

function Hunt.Status(o)
    local v=Stance.HuntBound(o.id)
    local hp=alive(v) and string.format(" · %d%%",math.floor(v.components.health:GetPercent()*100+.5)) or ""
    return " · "..(o.name or o.prefab or "?")..hp
end

function Hunt.Work(h,s,o)
    if o.killed then return "done","已讨伐 "..(o.name or "").." / Hunted down "..(o.name or "") end
    local v=Hunt.Target(o)
    if not v then
        if o.killed then return "done","已讨伐 "..(o.name or "").." / Hunted down "..(o.name or "") end
        return "failed","目标已不见 / The target is gone"
    end
    local p=v:GetPosition()
    o.x,o.z=p.x,p.z
    local actor=h.actor
    local health=actor.components.health
    local Combat=require("wicker_combat")
    local engaged=v.components.combat.target==actor
    local floor=Stance.Floor(v)
    if not engaged and health:GetPercent()<math.max(READY,floor+.15) then
        return false,"等血量恢复再开打 / Waiting for her health to recover before the fight"
    end
    -- The hunted creature is an enemy whether or not it is after her
    -- (wicker_combat liveEnemy), so the duel or group director runs the
    -- whole fight, the approach and the gaps when it drops her as a target
    -- included (a tallbird does between bites). Its waits go back to the
    -- order loop unchanged.
    local acted,why,delay,signal=Combat.Work(h,v)
    if acted then return acted end
    if signal then return false,why,{delay=delay,signal=signal} end
    local ok=Combat.Huntable(actor,v)
    if not ok then return "failed","这个目标现在不能讨伐 / This target cannot be hunted now" end
    local acted,why=Combat.HuntOpen(h,v,function()
        return TheWorld.components.wicker_survivor.playerOrder==o and not o.cancel
    end)
    if acted then return true end
    if why=="no weapon" then return false,"没有能用的武器 / No usable weapon" end
    return false,"等待出手时机 / Waiting for an opening"
end

return Hunt
