local Storage=require("wicker_inventory")
local Chores={}

local function stowLamp(h,s)
    -- The Guide keeps priority during the surface return and between
    -- batches. Let the same idle-light check used by chores save the fuel.
    if not s.danger and TheWorld.state and TheWorld.state.isday and h.inventoryAction
        and not TheWorld:HasTag("cave") then
        local survival=require("wicker_survival")
        local lamp=survival.IdleLamp(h)
        if lamp and require("wicker_light_gear").Refillable(lamp) then
            return h:inventoryAction(lamp,ACTIONS.UNEQUIP,function()
                return survival.IdleLamp(h)==lamp
            end,"STOW_EXPEDITION_LAMP")
        end
    end
end

local function bulbs(h,s,o)
    local exp=require("wicker_bulb_expedition")
    local travel=TheWorld.components.wicker_shard_travel
    local p=s.bulbExpedition
    if p then h.bulbForecast=nil end
    if travel and travel.trip then
        if not p then return false,"等候安全的返程路线 / Waiting for a safe return route" end
        if p.stage=="home" and stowLamp(h,s) then return true end
        local acted,reason=exp.Work(h,s,p)
        -- Closing a single cave excursion is not a delivery receipt. Larger
        -- orders can take several trips and a shortage can force an early return.
        if acted=="completed" then
            if o.remaining<=0 then return "done","荧光果已入家中冰箱 / Delivered to the home ice box" end
            return false,reason
        end
        if not acted and not reason and p.stage=="open" then
            reason="打不开堵住的洞口，等待可用的镐子、制镐材料或可达站位 / Waiting for a pickaxe, materials or access to the plugged sinkhole"
        end
        return acted,reason or (not acted and p.reason or nil)
    end
    if o.remaining<=0 then return "done","荧光果已入家中冰箱 / Delivered to the home ice box" end
    if not s.home then return false,"等候家园火堆 / Waiting for a home hearth" end
    if not s.danger and not s.retreat and h.actor.components.hunger
        and h.actor.components.hunger:GetPercent()<require("robot/homeostasis").Hunger.LOW then
        local rations=require("wicker_rations")
        local trip={id="bulb_expedition",home=s.home}
        if rations.EatCarried(h,trip) then return true end
        local food=rations.Plan(h,TUNING.TOTAL_DAY_TIME/2,trip)
        if food.kind~="ready" then return rations.Work(h,food) end
    end
    local fuel=require("wicker_light_fuel")
    local step=s.orderedBulbs
    local free,rows=Storage.PackSurplus(h,"lightbulb")
    if free>0 and (free>=o.remaining or not step or step.method=="chill" or fuel.BulbPackRoom(h)<=0) then
        for _,row in ipairs(rows) do
            if row.id=="lightbulb" and row.n>row.keep then
                local n=math.min(o.remaining,row.n-row.keep)
                local dest=Storage.Destination(h,row.item,n,"icebox")
                if dest then
                    return h:atContainer(dest,function()
                        return Storage.Put(h,row.src,row.slot,row.item,dest,math.min(n,o.remaining))>0
                    end,function() return not o.cancel and o.remaining>0 and Storage.Usable(h,dest)~=nil end,"DELIVER_ORDERED_LIGHTBULBS")
                end
            end
        end
        return false,"等候冰箱空位 / Waiting for room in a home ice box"
    end
    if stowLamp(h,s) then return true end
    -- A Guide order owns the worker, including making space for its cargo.
    -- Count compatible stacks as well as empty slots. A partial stack can
    -- otherwise send her down for a single bulb, or strand a two-bulb pick.
    if h.deposit and h.storagePlan and fuel.BulbPackRoom then
        local room=fuel.BulbPackRoom(h)
        local wanted=math.min(80,o.remaining+2)
        if room<wanted then
            local unload=h:storagePlan("tidy")
            if unload and (unload.makesRoom or room==0) then
                if h:deposit("tidy") then return true end
            end
        end
    end
    if step and s.world then
        local status
        step,status=require("robot/expedition").Surface(h,s,step,s.orderedLightOptions)
        if status=="budget" then return "continue" end
        if not step then return false,"重新核对地表荧光果 / Checking surface light flowers" end
    end
    if step then return fuel.Work(h,s,step) end
    if p then
        local acted,reason=exp.Work(h,s,p)
        if not acted and not reason then
            if p.stage=="craft_lamp" then reason="灯具续航不足，缺少可用灯具或火把材料 / Need a working lamp or torch ingredients"
            elseif p.stage=="rations" then reason="等待够往返的口粮 / Waiting for round-trip rations"
            else reason=p.reason end
        end
        return acted,reason
    end
    local risk=s.bulbClimate
    if risk then
        local previous=h.bulbForecast
        if not previous or previous.order~=o.id or previous.direction~=risk.direction then
            h.bulbForecast={order=o.id,direction=risk.direction}
            print(string.format("[Wickerbot] BULB_CLIMATE order=%d risk=%s surface=%ds body=%.1f projected=%.1f",
                o.id,risk.direction,risk.seconds,h.actor.components.temperature:GetCurrent(),risk.projected))
        end
        if not risk.deferGear then
            local acted=require("wicker_survival").PrepareClimate(h,s.home,risk)
            if acted then return acted end
        end
        return false,s.bulbWait,"home_access"
    end
    return false,s.bulbWait or "等待可达的成熟荧光花 / Waiting for a reachable ripe light flower"
end

local function manure(h,s,o)
    if not s.home then return false,"等候家园火堆 / Waiting for a home hearth" end
    local book=TheWorld.components.wicker_survivor.pigVillage
    local last=book and book.last
    local trip=book and book.trip
    if last and last.orderId==o.id and (not trip or trip.parked) then
        if o.remaining==0 or o.cancel then
            if (last.brought or 0)>0 then return "done",string.format("带回 %d 份便便 / %d manure brought home",last.brought,last.brought) end
            return "failed","已用投料未换回便便 / Bait spent without a confirmed manure delivery"
        end
    end
    if s.orderedVillage then
        local acted,why=require("wicker_resources").WorkManureOrder(h,s,o)
        if acted=="completed" or acted=="failed" then return false,why end
        return acted,why
    end
    if o.remaining>0 and not trip and not h:held(o.material) then
        return "failed","交付的素食已消耗、变质或遗失 / The supplied bait was consumed, spoiled, or lost"
    end
    local field=require("wicker_pig_field")
    if not trip and field.NeedsHealth(h) then
        local hp=h.actor.components.health
        local goal=hp.maxhealth*field.MinHealth
        if hp:GetMaxWithPenalty()<goal then
            return false,"复活后的生命上限不足，换肥前需要强心针 / Need a booster shot to restore the health cap before visiting a pig"
        end
        local medicine=require("wicker_medicine")
        local plan=medicine.Plan(h,s,goal)
        if plan and medicine.Work(h,s,plan,goal) then return true end
        return false,string.format("换肥前需要恢复生命，当前 %.1f，至少 %.2f / Need healing before the pig trip (%.1f/%.2f HP)",hp.currenthealth,goal,hp.currenthealth,goal)
    end
    if not trip and s.sleepingPigs then
        return false,string.format("家附近的 %d 只猪人都在休眠，等有猪人活动再出发 / All %d nearby pigs are asleep or inactive",s.sleepingPigs,s.sleepingPigs)
    end
    return false,"等候活跃猪人、怪物肉或安全的出发时间 / Waiting for an active pig, monster meat or a safe time to leave"
end

local function beefalo(h,s)
    if not s.home then return false,"等候家园火堆 / Waiting for a home hearth" end
    local care=require("wicker_beefalo_care")
    local feed=require("wicker_beefalo_feed")
    if s.world then
        h.proposal=s.cow and s.feedPlan or s.carePlan
        if not s.cow and s.feedPlan and s.feedPlan.status=="budget"
            or not s.beefaloCare and s.carePlan and s.carePlan.status=="budget" then return "continue" end
    end
    if s.beefaloCare and s.beefaloCare.mounted then return care.Work(h,s,s.beefaloCare) end
    if s.cow then return feed.Work(h,s.cow.entity) end
    if s.beefaloCare then return care.Work(h,s,s.beefaloCare) end
    if s.pen then return feed.CloseGate(h) end
    local trainee,domesticated=false,false
    for _,cow in ipairs(h.nearby) do
        if cow.prefab=="beefalo" and cow:IsValid() then
            trainee=trainee or care.Resident(h,cow)
            domesticated=domesticated or cow.components.domesticatable:IsDomesticated()
        end
    end
    if trainee and (not TheWorld.state.isday or s.need or s.hounds) then
        return false,"等候可照料的时机 / Waiting for a safe care window"
    end
    if trainee then return "done","牛已检查，当前照料已结束 / The trainee currently needs no further care","skipped" end
    if domesticated then return "done","家里的牛已驯服 / Home beefalo already domesticated","skipped" end
    return false,"家里还未找到在训的牛 / Waiting for a home training beefalo"
end

function Chores.Work(h,s,o)
    -- A Guide order can outlive a pursuit. Resume staging at camp rather
    -- than waiting for supplies where the last chase happened to end.
    if (o.kind=="bulbs" or o.kind=="manure") and s.home and not s.danger and not s.orderedBulbs
        and h.actor:GetPosition():DistSq(s.home)>20^2 then
        local world=TheWorld.components
        local book=world.wicker_survivor and world.wicker_survivor.pigVillage
        local travel=world.wicker_shard_travel
        if not (travel and travel.trip or book and book.trip) then
            local retreat=require("wicker_retreat")
            local plan=retreat.Observe(h,s)
            if plan then return retreat.Work(h,plan) end
            return h:homeward(s.home)
        end
    end
    if o.kind=="bulbs" then return bulbs(h,s,o) end
    if o.kind=="manure" then return manure(h,s,o) end
    if o.kind=="beefalo" then
        if o.tendency then return require("wicker_beefalo_training").Assign(h,s,o.tendency) end
        return beefalo(h,s)
    end
    if o.kind=="battle" then return require("wicker_village_gear").ReadyForCommand(h,o) end
end

return Chores
