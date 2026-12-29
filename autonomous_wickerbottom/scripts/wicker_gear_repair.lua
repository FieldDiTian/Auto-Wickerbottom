local Spend=require("robot/resource_spend")
local Knowledge = require("wicker_knowledge")
local Spare = require("wicker_spare_gear")
local Repair = {}
local HOME_RANGE_SQ=28^2

local function subject(item)
    if not item:IsValid() then return false end
    local c=item.components
    local f=c.fueled
    if not f or f.maxfuel<=0 or f.no_sewing or
        f.fueltype~=FUELTYPE.USAGE and f.secondaryfueltype~=FUELTYPE.USAGE then return false end
    local slot=c.equippable and c.equippable.equipslot
    return item.prefab=="heatrock" or slot and (slot==EQUIPSLOTS.HEAD or slot==EQUIPSLOTS.BODY
        or c.insulator or c.waterproofer)
end

local function usableBy(actor,item)
    local c=item.components
    return c.inventoryitem and not c.inventoryitem.islockedinslot
        and (not c.linkeditem or not c.linkeditem:GetOwnerUserID() or c.linkeditem:GetOwnerUserID()==actor.userid)
        and (not c.equippable or not c.equippable:IsRestricted(actor))
end

local function currentSeason(c)
    local s=TheWorld.state
    if c.waterproofer and (s.israining or s.isspring) then return true end
    local insulation,season
    if c.insulator then insulation,season=c.insulator:GetInsulation() end
    return insulation and insulation>0 and
        (require("wicker_cold_season")() and season==SEASONS.WINTER or s.issummer and season==SEASONS.SUMMER)
end

local function charges(item)
    if not item:IsValid() then return 0 end
    local c=item.components
    return c.finiteuses and c.finiteuses:GetUses() or c.stackable and c.stackable:StackSize() or 0
end

function Repair.UsableKit(h,kit)
    return kit:IsValid() and kit.components.sewing and usableBy(h.actor,kit) and charges(kit)>0 and h:available(kit)
end

-- Keep the last stitch for carried rain cover, thermal stones or a
-- Tam o' Shanter. A spare hat used the final charge just before the
-- umbrella wore through, with no pig skin available to make another.
local function essential(item)
    return item.prefab=="heatrock" or item.prefab=="walrushat"
        or require("wicker_rain_kit").Covers[item.prefab]
end

local function gear(h,options)
    local actor=h.actor
    local inv=actor.components.inventory
    h.nextRepairCheck=nil
    if not inv or not inv.FindItems then return end
    local items=inv:FindItems(subject)
    local healthy,protect={},false
    for _,item in ipairs(items) do
        if essential(item) and usableBy(actor,item) and h:available(item) then protect=true end
        if item.components.fueled:GetPercent()>=.5 and usableBy(actor,item) then
            healthy[item.prefab]=(healthy[item.prefab] or 0)+1
        end
    end
    local reserve
    local function canSpend(item)
        if not protect or essential(item) then return true end
        if reserve==nil then
            local uses=0
            local function count(tool)
                if tool.components.sewing and usableBy(actor,tool) and h:available(tool)
                    and Spend.Hold(h,tool.prefab)<=0 then uses=uses+charges(tool) end
            end
            h:eachStockOf("sewing_kit",count,true)
            if uses<2 then h:eachStockOf("sewing_tape",count,true) end
            reserve=uses==1
        end
        return not reserve
    end
    local choice,priority,travelStone
    for _,item in ipairs(items) do
        local c=item.components
        if usableBy(actor,item) and c.inventoryitem:GetGrandOwner()==actor then
            local f=c.fueled
            local left=f:GetPercent()
            local stone=item.prefab=="heatrock"
            local worn=c.equippable and inv:GetEquippedItem(c.equippable.equipslot)==item
            local inSeason=stone and (require("wicker_cold_season")() or TheWorld.state.issummer) or currentSeason(c)
            if stone and TheWorld.state.issummer and left<1 and (healthy[item.prefab] or 0)<=(left>=.5 and 1 or 0) then
                travelStone=item
            end
            local threshold=stone and math.min(.25,2/TUNING.HEATROCK_NUMUSES) or (worn or inSeason) and .30 or .15
            if worn and f.consuming and left>threshold then
                local rate=f.rate*f.rate_modifiers:Get()
                if rate>0 then
                    local deadline=GetTime()+(f.currentfuel-f.maxfuel*threshold)/rate
                    h.nextRepairCheck=math.min(h.nextRepairCheck or deadline,deadline)
                end
            end
            if left<=threshold and item:HasTag("needssewing") and h:available(item)
                and (worn or not healthy[item.prefab]) and canSpend(item) then
                local urgent=worn or inSeason or left<=(stone and 1/TUNING.HEATROCK_NUMUSES or .10)
                local score=(urgent and 4 or 0)+(worn and 2 or 0)+(inSeason and 1 or 0)+(1-left)
                if stone and TheWorld.state.issummer and left<=1/TUNING.HEATROCK_NUMUSES then score=score+3 end
                if options then options[#options+1]={item=item,urgent=urgent==true,priority=score,
                    summerStone=stone and TheWorld.state.issummer,reason="repair "..item.prefab} end
                if not priority or score>priority or score==priority and item.GUID<choice.item.GUID then
                    choice={item=item,urgent=urgent==true,summerStone=stone and TheWorld.state.issummer,
                        reason="repair "..item.prefab.." at "..math.floor(100*left+.5).."% wear remaining"}
                    priority=score
                end
            end
        end
    end
    return choice,travelStone
end

local function unsafe(actor)
    local c=actor.components
    local hounds=TheWorld.components.hounded
    return actor:HasTag("playerghost") or c.health and c.health:IsDead()
        or c.combat and c.combat.target~=nil or actor.sg and actor.sg:HasStateTag("hit")
        or hounds and (hounds:GetWarning() or hounds:GetAttacking())
        or require("wicker_dark").Unsafe(actor)
end

local function forItem(h,home,plan,choices)
    local actor=h.actor
    local f=plan.item.components.fueled
    local counts
    local function availableUnits(name,extra)
        local reserved=Spend.Hold(h,name)
        if reserved<=0 then return true end
        counts=counts or h:counts()
        return (counts[name] or 0)+(extra or 0)>reserved
    end
    local function value(kit,ground)
        if not Repair.UsableKit(h,kit) then return end
        local c=kit.components
        if not availableUnits(kit.prefab,ground and (c.stackable and c.stackable:StackSize() or 1) or 0) then return end
        local perUse=c.sewing.repair_value
        if plan.packKit then return math.min(perUse,f.maxfuel) end
        local gain=math.min(perUse,f.maxfuel-f.currentfuel)
        if gain>0 and gain>=.7*math.min(perUse,f.maxfuel) then return gain end
    end
    local inv=actor.components.inventory
    local best,score
    local function consider(kit)
        local n=value(kit)
        if n and (not best or n>score or n==score and kit.GUID<best.GUID) then best,score=kit,n end
    end
    for _,kit in ipairs(inv:FindItems(function(v) return v.components.sewing~=nil end)) do consider(kit) end
    local function step(kind,kit,source)
        local row={}
        for k,v in pairs(plan) do row[k]=v end
        row.kind,row.kit=kind,kit
        row.distance=source and math.sqrt(actor:GetDistanceSqToInst(source)) or 0
        row.eta=(kind=="craft_kit" and 6 or 3)+row.distance/math.max(1,actor.components.locomotor:GetRunSpeed())
        row.value=plan.priority or 0
        if choices then choices[#choices+1]=row end
        return row
    end
    if best then
        if plan.packKit then return end
        return step("sew",best)
    end
    -- A spare is only wanted near home. Reject sources that would cancel
    -- their own pickup as soon as we cross the same boundary.
    local function reachable(source)
        return not plan.packKit or source and source:GetDistanceSqToPoint(home)<=HOME_RANGE_SQ
    end
    local loose=Spare.Find(h,function(kit) if reachable(kit) then return value(kit,true) end end)
    local pickup=loose and step("pickup_kit",loose,loose)
    if pickup and not choices then return pickup end
    -- A dead band between 28 and 40 keeps the plan (home stock or pocket
    -- only) from flipping as she walks across the edge of the home.
    local d2=home and actor:GetDistanceSqToPoint(home)
    local atHome=home and (d2<=HOME_RANGE_SQ or h.repairAtHome and d2<=40^2) or false
    h.repairAtHome=atHome
    if atHome then
        h:eachStock(function(kit,held)
            if not held and kit.components.sewing and inv:CanAcceptCount(kit,1)>0
                and reachable(kit.components.inventoryitem.owner)
                and require("wicker_dark").WorkAccess(actor,kit.components.inventoryitem.owner) then consider(kit) end
        end)
        if best then return step("fetch_kit",best,best.components.inventoryitem.owner) end
    end
    if pickup then return pickup end
    if plan.packKit then return end
    -- Both vanilla tools restore the same amount. Winona's recipe is only
    -- proposed when the current builder and the loaded recipe allow it.
    for _,name in ipairs({"sewing_kit","sewing_tape"}) do
        local first=availableUnits(name,1) and Knowledge.Plan(h,name,not atHome,true)
        if first then
            local source=first.station
            if first.kind=="fetch" then
                h:eachStock(function(ingredient,held)
                    if not source and not held and ingredient.prefab==first.prefab then source=ingredient.components.inventoryitem.owner end
                end)
            end
            plan.name,plan.onHand=name,not atHome
            return step("craft_kit",nil,source)
        end
    end
end

function Repair.Plan(h,home,rows)
    local options={}
    local plan,stone=gear(h,options)
    if not plan then
        if not stone or not home or not TheWorld.state.isday or h.actor:GetDistanceSqToPoint(home)>HOME_RANGE_SQ then return end
        plan={item=stone,packKit=true,summerStone=true,urgent=true,reason="pack a sewing kit for the next thermal-stone cycle"}
        options[1]=plan
    end
    if unsafe(h.actor) then return end
    if not rows then return forItem(h,home,plan) end
    for _,r in ipairs(options) do
        if not plan.urgent or r.urgent then forItem(h,home,r,rows) end
    end
    return rows[1]
end

function Repair.Work(h,home,requested)
    if not requested or not requested.item then return false end
    local s=h.context
    if s and s.world then
        local rows={}
        Repair.Plan(h,home,rows)
        local status
        requested,status=require("robot/equipment").Choose(h,s,"repair",rows)
        if not requested then
            if status=="budget" then return "continue" end
            return false
        end
    end
    local item,kit=requested.item,requested.kit
    local function stillNeeded()
        local rows={}
        local p=Repair.Plan(h,home,rows)
        for _,fresh in ipairs(rows) do
            if fresh.kind==requested.kind and fresh.item==item and fresh.kit==kit and fresh.name==requested.name
                and fresh.onHand==requested.onHand then return true end
        end
        return p and p.kind==requested.kind and p.item==item and p.kit==kit and p.name==requested.name and p.onHand==requested.onHand
    end
    if not stillNeeded() then return false end
    if requested.kind=="pickup_kit" then
        return Spare.Work(h,kit,stillNeeded,"PICK_UP_SEWING_KIT")
    elseif requested.kind=="fetch_kit" then
        local _,held=h.actor.components.inventory:Has(kit.prefab,1)
        return h:fetch(kit.prefab,held+1,stillNeeded,function(v) return v==kit end)
    elseif requested.kind=="craft_kit" then
        return Knowledge.Craft(h,requested.name,requested.onHand,stillNeeded,true)
    end
    local before,uses
    local function valid()
        if not stillNeeded() then return false end
        before,uses=item.components.fueled.currentfuel,charges(kit)
        return true
    end
    return h:action(item,ACTIONS.SEW,kit,valid,function(act)
        if not item:IsValid() or not item.components.fueled or not before or not uses then return false end
        local after,remaining=item.components.fueled.currentfuel,charges(kit)
        act.wickerRepair={prefab=item.prefab,tool=kit.prefab,before=before,after=after,gain=after-before,
            usesBefore=uses,usesAfter=remaining}
        return after>before and uses-remaining==1
    end,"REPAIR_GEAR")
end

return Repair
