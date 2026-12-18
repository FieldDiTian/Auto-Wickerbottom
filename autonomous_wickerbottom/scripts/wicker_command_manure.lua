local Area=require("wicker_command_area")
local Field=require("wicker_command_field")
local Nutrients=require("wicker_farm_nutrients")
local Materials=require("wicker_materials")
local Forage=require("wicker_field_safety")
local Pasture=require("wicker_pasture")
local Storage=require("wicker_inventory")
local Command={}

local function fertilize(h,s,o)
    if not TheWorld.components.farming_manager then return false,"等待可施肥的农田 / Waiting for farm soil" end
    local center=Vector3(o.x,0,o.z)
    local radius=Area.Radius("fertilize")
    local map=TheWorld.Map
    local plots={}
    for _,v in ipairs(TheSim:FindEntities(o.x,0,o.z,radius,{"farm_plant"},{"INLIMBO","weed","farm_plant_killjoy","pickable","burnt","fire"})) do
        local pos=v:GetPosition()
        if v.plant_def and pos:DistSq(center)<=radius^2 and map:GetTileAtPoint(pos:Get())==WORLD_TILES.FARMING_SOIL then
            local tx,tz=map:GetTileCoordsAtPoint(pos:Get())
            local key=tx..","..tz
            plots[key]=plots[key] or {tile=Vector3(map:GetTileCenterPoint(tx,tz)),crops={}}
            table.insert(plots[key].crops,v)
        end
    end
    local best,score,awaiting,choices=nil,nil,nil,{}
    for _,plot in pairs(plots) do
        local tile=plot.tile
        local stock,deficient=Nutrients.Best(h,tile,plot.crops)
        if deficient then
            awaiting=true
            if Forage.SafeAt(h.actor,tile) then
                local supply=not stock and Materials.FarmFertilizer(h,Nutrients.Shortfall(tile,plot.crops),s.counts or h:counts())
                local distance=h.actor:GetPosition():DistSq(tile)
                if stock or supply then
                    choices[#choices+1]={tile=tile,action="fertilize",supply=supply,
                        material=stock and stock.item.prefab,distance=math.sqrt(distance)}
                end
                if (stock or supply) and (not best or distance<score or distance==score and
                    (tile.x<best.tile.x or tile.x==best.tile.x and tile.z<best.tile.z)) then
                    best,score=plot,distance
                    best.supply=supply
                end
            end
        end
    end
    if not best then
        if awaiting then return false,"土壤仍缺养分，等待合适的肥料或安全路线 / Waiting for a matching fertilizer or safe access" end
        local walk,why=Field.VisitForInspection(h,center,radius)
        if walk~=nil then return walk,why end
        return "done","圈内作物下一生长阶段的养分已够 / Marked crops have enough nutrients for the next stage","skipped"
    end
    if s.world then
        local selected,status=require("robot/field").Select(h,s,choices,o)
        if not selected then
            if status=="budget" then return "continue" end
            return false,"等待养分或肥料变化 / Waiting for nutrients or fertilizer"
        end
        best=selected
    end
    local tile=best.tile
    local function marked()
        local crops={}
        if h.playerOrder==o and not o.cancel and Forage.SafeAt(h.actor,tile) then
            for _,v in ipairs(map:GetEntitiesOnTileAtPoint(tile:Get())) do
                if v:IsValid() and v:HasTag("farm_plant") and v:GetPosition():DistSq(center)<=radius^2 then crops[#crops+1]=v end
            end
        end
        return crops
    end
    if best.supply then
        return Materials.Take(h,best.supply,function()
            local crops=marked()
            local stock,needed=Nutrients.Best(h,tile,crops)
            if stock or not needed then return false end
            local fresh=Materials.FarmFertilizer(h,Nutrients.Shortfall(tile,crops),h:counts())
            return fresh and fresh.entity==best.supply.entity
        end)
    end
    local lighting,why=Field.LightAt(h,tile)
    if lighting~=nil then return lighting,why end
    local beds={}
    for _,plot in pairs(plots) do beds[#beds+1]=plot end
    return Nutrients.Apply(h,tile,nil,marked,beds)
end

local function deliver(h,o)
    local due=o.pastureDue or 0
    if o.cancel then
        local stored=o.pastureStored or 0
        return "done",string.format("已返家，已入库 %d 份，尚有 %d 份未入库 / Returned, %d stored and %d undelivered",stored,due,stored,due),"skipped"
    end
    if due<=0 then return "done",string.format("已入库 %d 份草原便便 / %d pasture manure stored",o.pastureStored or 0,o.pastureStored or 0) end
    local _,rows=Storage.PackSurplus(h,"poop")
    local held=false
    for _,r in ipairs(rows) do
        if r.id=="poop" and r.n>0 then
            held=true
            local dest,room=Storage.Destination(h,r.item,math.min(due,r.n),"ordinary")
            if dest then
                return h:atContainer(dest,function()
                    return Storage.Put(h,r.src,r.slot,r.item,dest,math.min(room,o.pastureDue))>0
                end,function() return h.playerOrder==o and not o.cancel and o.pastureDue>0 and Storage.Usable(h,dest)~=nil end,"STORE_PASTURE_MANURE")
            end
        end
    end
    if not held then return "failed","返家后的便便已不在背包里 / Manure cargo is no longer in the pack" end
    return false,"已带回便便，等待家里的箱子有空位 / Home with manure, waiting for chest space"
end

local function pasture(h,s,o)
    if o.pastureDue~=nil then return deliver(h,o) end
    local store=TheWorld.components.wicker_survivor.pastures
    local trip=store and store.trip
    if o.cancel and (not trip or trip.orderId~=o.id) then return "done","已取消 / Cancelled" end
    if not s.home then return false,"等待家园火堆 / Waiting for a home hearth" end
    if TheWorld:HasTag("cave") then return false,"需要在地表草原工作 / A surface pasture is required" end
    if not trip then Pasture.ReadMap(h,o) end
    Pasture.Remember(h,s.home)
    if trip and (o.cancel or s.hounds) then
        trip.returning,trip.interrupted,trip.reason=true,true,o.cancel and "issuer recalled trip" or "hound warning"
    end
    local plan,status=Pasture.Select(h,s,Pasture.Observe(h,s,1,o))
    if status=="budget" then return "continue" end
    if not plan then
        if s.pen then return require("wicker_beefalo_feed").CloseGate(h) end
        if s.full and not h:canReceive("poop") then return h:deposit() end
        return false,"等待可安全到达的草原或野牛群 / Waiting for a safe approach to a pasture"
    end
    if plan.kind=="pen_exit" then return Pasture.LeavePen(h,plan) end
    if plan.stage~="return" then
        local night=math.max(0,plan.roundTrip-(s.untilDark or 0))
        local reason,food
        if s.hounds then reason="猎犬预警，暂缓出发 / Hounds are approaching"
        elseif s.tripClimate and s.tripClimate(plan.roundTrip,plan) then reason="等候安全的气温 / Unsafe travel temperature"
        elseif night>0 and s.lightSeconds and s.lightSeconds<night+6 then reason="照明不足以往返 / Insufficient travel light"
        elseif s.rationPlan then
            food=s.rationPlan(plan.roundTrip,{id="pasture_manure",home=s.home})
            if food.kind~="ready" then reason="等待往返所需口粮 / Waiting for travel rations" end
        end
        if reason then
            if trip then
                trip.returning,trip.interrupted,trip.reason=true,true,reason
                plan=Pasture.Observe(h,s,0,o)
            elseif food and food.kind~="ready" then return require("wicker_rations").Work(h,food)
            else return false,reason end
        end
    end
    local acted,why=Pasture.Work(h,s,plan,o)
    if acted=="completed" or acted=="failed" then
        local receipt=TheWorld.components.wicker_survivor.pastures.last
        if receipt and receipt.orderId==o.id and (receipt.orderBrought or receipt.brought)>0 then
            o.pastureDue,o.pastureStored=receipt.orderBrought or receipt.brought,0
            return deliver(h,o)
        end
        o.heading=((o.heading or 0)+1)%8
        if o.cancel then return "done","已从草原返回 / Returned from the pasture" end
        return false,why
    end
    return acted,why
end

function Command.Work(h,s,o)
    if s.danger or s.retreat or s.raid then return false,"等待威胁解除 / Waiting for danger to pass" end
    if o.kind=="fertilize" then
        -- Orders saved before the wild-plant mode existed were farm orders.
        if o.mode=="wild" then return require("wicker_command_fertilize").Work(h,s,o) end
        return fertilize(h,s,o)
    end
    return pasture(h,s,o)
end
return Command
