-- The selected turf never follows a creature. A sweep remembers everyone
-- on it, including a second creature that runs away during the first duel.
-- A defensive post only remembers attackers acquired while she is on it.
local Area=require("wicker_command_area")
local Targets=require("wicker_combat_targets")
local Access=require("wicker_brightshade_access")
local Hunt={}
local omit={"INLIMBO","FX","NOCLICK","playerghost","player"}
local committed=setmetatable({},{__mode="k"})
local rosters=setmetatable({},{__mode="k"})

-- A passive Antlion is a trader until the tribute animation ends.
-- Only a marked hunt can open that fight, never a defensive post.
local function waiting(v)
    return v and v.prefab=="antlion" and v:IsValid() and v.persists and v.components.trader
        and not v.components.health and not v.components.combat
end

local function living(v)
    return waiting(v) or v and v:IsValid() and v.components.health and not v.components.health:IsDead()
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
    if waiting(v) then
        -- Both events fire inside Trader:AcceptGift. The state graph
        -- can still be in idle when the buffered action succeeds.
        v:ListenForEvent("onacceptfighttribute",function(_,d)
            v._wickerOffer=d.tributer and d.tributer.GUID
        end)
        v:ListenForEvent("trade",function(_,d)
            if d.giver and d.giver.GUID==v._wickerOffer and d.item then
                v._wickerStone=d.item.GUID
            end
            v._wickerOffer=nil
        end)
    end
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
    if not guard then
        for _,v in ipairs(TheSim:FindEntities(x,0,z,TILE_SCALE,{"antlion"},omit)) do
            if waiting(v) and Area.InTile(o,v:GetPosition()) then remember(o,v) end
        end
    end
    for _,v in ipairs(TheSim:FindEntities(x,0,z,guard and 24 or TILE_SCALE,{"_combat","_health"},omit)) do
        -- A moving vine crossing a marked tile is not a new plant on it.
        -- The Brightshade worker still watches and disables nearby heads.
        local onTile=not guard and (not Access.IsShade(v) or v.prefab=="lunarthrall_plant") and Area.InTile(o,v:GetPosition())
        if v.components.combat and (guard and v.components.combat.target==actor or onTile) and living(v) then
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

local function challenge(h,o,v)
    local actor=h.actor
    local function active()
        return Targets.Active()==o and Targets.Current(o)==v and waiting(v)
            and Area.InTile(o,v:GetPosition()) and not Targets.AtFloor(actor.components.health)
    end
    if not active() then return false,"等待恢复 / Waiting to recover" end
    local sg=v.sg
    if sg.mem.wantstofightdata or sg:HasStateTag("busy") then
        return false,"等蚁狮吞下贡品 / Waiting for Antlion"
    end
    local Gear=require("wicker_combat_gear")
    local inv=actor.components.inventory
    local armor,blade,cold,hot
    local cooling=0
    for _,i in ipairs(inv:FindItems(function() return true end)) do
        if i.prefab=="heatrock" and i.currentTempRange and i.currentTempRange>0 then
            if i.currentTempRange<=2 then cooling=cooling+1 end
            if Gear.CanSpend(h,i) then
                if i.currentTempRange==1 then cold=i elseif i.currentTempRange>=4 then hot=i end
            end
        elseif i.components.armor and i.components.equippable and i.components.equippable.equipslot==EQUIPSLOTS.BODY
            and Gear.HuntArmor(h,i) then armor=i
        elseif i.components.weapon and Gear.BossWeapon(actor,i,v,true) and Gear.CanSpend(h,i) then blade=i end
    end
    local stone=cooling>=2 and cold or hot
    if not stone or cooling==0 then
        return "failed","留一块降温暖石，另备极冷或极热暖石 / Bring a spare cold stone and a separate tribute"
    end
    if not armor or not blade then return "failed","缺少身甲或近战武器 / Need armor and a melee weapon" end
    if not Gear.HuntArmor(h,inv:GetEquippedItem(EQUIPSLOTS.BODY)) then
        return h:inventoryAction(armor,ACTIONS.EQUIP,active,"ANTLION_ARMOR")
    end
    if require("wicker_combat_duel").AntlionLight(h,v,active) then return true end
    local stoneID=stone.GUID
    local function valid()
        if not active() or not stone:IsValid() or stone.components.inventoryitem:GetGrandOwner()~=actor
            or not Gear.CanSpend(h,stone) or not Gear.HuntArmor(h,inv:GetEquippedItem(EQUIPSLOTS.BODY))
            or not blade:IsValid() or blade.components.inventoryitem:GetGrandOwner()~=actor
            or not Gear.BossWeapon(actor,blade,v,true) or not Gear.CanSpend(h,blade) then return false end
        local t=v.components.trader
        local r=stone.currentTempRange
        return (r==1 or r>=4) and t:AbleToAccept(stone,actor) and t:WantsToAccept(stone,actor)
            and #inv:FindItems(function(i)
                return i~=stone and i.prefab=="heatrock" and i.currentTempRange>0 and i.currentTempRange<=2
            end)>0
    end
    local function accepted()
        return v:IsValid() and v._wickerStone==stoneID
    end
    return h:action(v,ACTIONS.GIVE,stone,valid,accepted,"ANTLION_TRIBUTE")
end

function Hunt.Work(h,s,o)
    local v,blocked,skipped=Hunt.Scan(h.actor,o)
    if not v then
        if o.lost or blocked then return "failed","仍有目标未确认击败 / Could not confirm all kills" end
        if skipped then return "done","已跳过亮茄 / Skipped Brightshades" end
        return "done","地皮已清空 / Tile cleared"
    end
    if waiting(v) then return challenge(h,o,v) end
    if v.prefab=="antlion" and v.components.freezable and v.components.freezable:IsFrozen()
        and not h.actor.components.combat:CanTarget(v) then
        return false,"等待蚁狮解冻 / Waiting for Antlion to thaw"
    end
    -- Scan also runs before dispatch, so a provisional nearest target
    -- does not by itself commit this order to an encounter.
    if s.world and not o.defend and committed[o]~=v and h.actor.components.combat.target~=v then
        local rows={}
        for target in pairs(roster(o)) do
            if living(target) and not Access.Blocked(h.actor,target) and require("wicker_combat").Huntable(h.actor,target) then
                rows[#rows+1]={id="approach/"..target.GUID,action="WALKTO",entity=target.prefab,
                    seconds=math.sqrt(h.actor:GetDistanceSqToInst(target))/math.max(1,s.speed),target={entity=target}}
            end
        end
        if #rows>0 then
            local step,report=require("robot/proposal").Select(h,s,"hunt_tile",h.origin,rows)
            if report.status=="budget" then return "continue" end
            if not step then return false,"等待可接近目标 / Waiting for an accessible target",.5 end
            v,h.proposal=step.entity,report
            Targets.Bind(o,v)
        end
    end
    committed[o]=v
    local acted,why,delay,signal=engage(h,v)
    if signal then return false,why,{delay=delay,signal=signal} end
    return acted,why
end

return Hunt
