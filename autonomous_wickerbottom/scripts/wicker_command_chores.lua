local Storage=require("wicker_inventory")
local Chores={}

local function bulbs(h,s,o)
    local exp=require("wicker_bulb_expedition")
    local travel=TheWorld.components.wicker_shard_travel
    local p=s.bulbExpedition
    if p then h.bulbForecast=nil end
    if travel and travel.trip then
        if not p then return false,"等候安全的返程路线 / Waiting for a safe return route" end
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
    return false,"等候活跃猪人、怪物肉或安全的出发时间 / Waiting for an active pig, monster meat or a safe time to leave"
end

local function beefalo(h,s)
    if not s.home then return false,"等候家园火堆 / Waiting for a home hearth" end
    local care=require("wicker_beefalo_care")
    local feed=require("wicker_beefalo_feed")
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
    if o.kind=="bulbs" then return bulbs(h,s,o) end
    if o.kind=="manure" then return manure(h,s,o) end
    if o.kind=="beefalo" then
        if o.tendency then return require("wicker_beefalo_training").Assign(h,s,o.tendency) end
        return beefalo(h,s)
    end
    if o.kind=="battle" then return require("wicker_village_gear").ReadyForCommand(h,o) end
end

return Chores
