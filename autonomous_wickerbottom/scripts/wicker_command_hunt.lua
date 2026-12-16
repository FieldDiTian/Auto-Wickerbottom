-- The selected turf never follows a creature. A sweep remembers everyone
-- on it, including a second creature that runs away during the first duel.
-- A defensive post only remembers attackers acquired while she is on it.
local Area=require("wicker_command_area")
local Targets=require("wicker_combat_targets")
local Access=require("wicker_brightshade_access")
local Hunt={}
local omit={"INLIMBO","FX","NOCLICK","playerghost","player"}
local rosters=setmetatable({},{__mode="k"})

local function living(v)
    return v and v:IsValid() and v.components.health and not v.components.health:IsDead()
end

local function roster(o)
    if not rosters[o] then rosters[o]={} end
    return rosters[o]
end

local function remember(o,v)
    local list=roster(o)
    if list[v] then return end
    list[v]=true
    if v._wickerHuntDeath then return end
    v._wickerHuntDeath=true
    v:ListenForEvent("death",function()
        for job,targets in pairs(rosters) do
            if targets[v] then
                targets[v]=nil
                job.kills=(job.kills or 0)+1
                if Targets.Current(job)==v then Targets.Bind(job,nil) end
            end
        end
    end)
end

local function selectNext(actor,o)
    local current=Targets.Current(o)
    local best,score
    for v in pairs(roster(o)) do
        if not living(v) then
            roster(o)[v]=nil
            if not o.defend and not (v.components.health and v.components.health:IsDead()) then o.lost=true end
        elseif Access.Blocked(actor,v) then
            roster(o)[v]=nil
        elseif living(current) and current==v then
            best=v
            break
        else
            local d=v:GetDistanceSqToPoint(actor:GetPosition():Get())
            if not best or d<score or d==score and v.GUID<best.GUID then best,score=v,d end
        end
    end
    Targets.Bind(o,best)
    return best
end

function Hunt.Scan(actor,o)
    local Combat=require("wicker_combat")
    local guard=o.defend
    -- Older saved hunts held a creature's last position, off the grid.
    if not guard then o.x,o.z=Area.Tile(o.x,o.z) end
    local x,z=o.x,o.z
    if guard then
        local pos=actor:GetPosition()
        if not Area.InTile(o,pos) then return selectNext(actor,o) end
        x,z=pos.x,pos.z
    end
    local unsupported,skipped
    for _,v in ipairs(TheSim:FindEntities(x,0,z,guard and 24 or TILE_SCALE,{"_combat","_health"},omit)) do
        -- A moving vine crossing a marked tile is not a new plant on it.
        -- The Brightshade worker still watches and disables nearby heads.
        local onTile=not guard and (not Access.IsShade(v) or v.prefab=="lunarthrall_plant") and Area.InTile(o,v:GetPosition())
        if (guard and v.components.combat.target==actor or onTile) and living(v) then
            local ok,why=Combat.Huntable(actor,v)
            if ok then remember(o,v)
            elseif why=="protected" and Access.IsShade(v) then skipped=true
            elseif why=="no playbook" or why=="unsafe" or why=="untargetable" then unsupported=true end
        end
    end
    return selectNext(actor,o),unsupported,skipped
end

function Hunt.Status(o)
    return string.format(" · 已击败 %d / %d defeated",o.kills or 0,o.kills or 0)
end

-- A refusal never authorizes another attack from the order worker.
local function engage(h,v)
    if Targets.AtFloor(h.actor.components.health) then return false,"等待回血 / Waiting to recover",.5 end
    local Combat=require("wicker_combat")
    local ok=Combat.Huntable(h.actor,v)
    if not ok then return false,"目标暂不可攻击 / Target unavailable",.5 end
    local acted,why,delay,signal=Combat.Work(h,v)
    if acted or signal then return acted,why,delay,signal end
    if why=="no weapon" then return false,"没有能用的武器 / No usable weapon" end
    return false,"等待出手时机 / Waiting for an opening",.5
end

function Hunt.Defend(h,post)
    local v=Hunt.Scan(h.actor,post)
    if v then return engage(h,v) end
    if Area.InTile(post,h.actor:GetPosition()) then
        return false,"坚守阵地 / Hold ground",.25
    end
    -- No target and off the tile. Orders.Standby owns the return walk.
    return nil
end

function Hunt.Work(h,s,o)
    local v,blocked,skipped=Hunt.Scan(h.actor,o)
    if not v then
        if o.lost or blocked then return "failed","仍有目标未确认击败 / Could not confirm all kills" end
        if skipped then return "done","已跳过亮茄 / Skipped Brightshades" end
        return "done","地皮已清空 / Tile cleared"
    end
    local acted,why,delay,signal=engage(h,v)
    if signal then return false,why,{delay=delay,signal=signal} end
    return acted,why
end

return Hunt
