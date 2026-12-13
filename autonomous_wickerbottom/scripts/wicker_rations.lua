-- The caller supplies time until return, including the planned activity.
-- No stock or availability is retained across decisions or chest transfers.
local Rations = {}
local function meals() return require("wicker_meals") end

local function units(item)
    return item.components.stackable and item.components.stackable:StackSize() or 1
end

local function burn(actor)
    local h=actor.components.hunger
    return (h.hungerrate or 0)*(h.burnrate or 1)*(h.burnratemodifiers and h.burnratemodifiers:Get() or 1)
end

-- Use the holder and the weather the food will encounter after withdrawal.
-- A refrigerated chest never extends the life of rations already on the road.
function Rations.PerishRate(actor,item,owner)
    local p=item and item.components.perishable
    local holder=owner or actor
    local mult=1
    local preserver=holder.components.preserver
    if preserver and item then mult=preserver:GetPerishRateMultiplier(item) or 1
    elseif holder:HasTag("fridge") then
        mult=item and item:HasTag("frozen") and not holder:HasAnyTag("nocool","lowcool")
            and TUNING.PERISH_COLD_FROZEN_MULT or TUNING.PERISH_FRIDGE_MULT
    elseif holder:HasTag("foodpreserver") then mult=TUNING.PERISH_FOOD_PRESERVER_MULT
    elseif item and holder:HasTag("cage") and item:HasTag("small_livestock") then mult=TUNING.PERISH_CAGE_MULT end
    if holder:HasTag("spoiler") then mult=mult*TUNING.PERISH_GROUND_MULT end
    if p and not p.ignorewentness and item:GetIsWet() then mult=mult*TUNING.PERISH_WET_MULT end
    local pos=holder:GetPosition()
    local temp=not holder:HasTag("pocketdimension_container") and GetTemperatureAtXZ and GetTemperatureAtXZ(pos.x,pos.z)
        or TheWorld.state.temperature
    if temp and temp<0 then
        if item and item:HasTag("frozen") and not (p and p.frozenfiremult) then mult=TUNING.PERISH_COLD_FROZEN_MULT
        else mult=mult*TUNING.PERISH_WINTER_MULT end
    end
    if p and p.frozenfiremult then mult=mult*TUNING.PERISH_FROZEN_FIRE_MULT end
    if temp and temp>TUNING.OVERHEAT_TEMP then mult=mult*TUNING.PERISH_SUMMER_MULT end
    return mult*(p and p:GetLocalMultiplier() or 1)*TUNING.PERISH_GLOBAL_MULT
end

local function gain(actor,item,seconds,carried)
    local ii=item.components.inventoryitem
    if not ii or ii.islockedinslot or item.prefab=="beefalofeed" or not meals().SafeFood(actor,item) then return 0 end
    local c,e,p=actor.components,item.components.edible,item.components.perishable
    local hunger=e:GetHunger(actor)*c.eater.hungerabsorption
    if c.foodmemory then hunger=hunger*c.foodmemory:GetFoodMultiplier(item.prefab) end
    if hunger<=0 or not p then return hunger,1 end
    local fresh=p:GetPercent()
    if seconds<=0 then return hunger,fresh end
    if not p.perishtime or p.perishtime<=0 or not p.perishremainingtime then return 0 end
    local rate=Rations.PerishRate(actor,item,carried and ii.owner or actor)
    local future=math.min(1,(p.perishremainingtime-rate*seconds)/p.perishtime)
    if future<=0 then return 0 end
    if e.degrades_with_spoilage~=false and not c.eater.ignoresspoilage and not c.eater:CanProcessSpoiledItem(item) then
        if future<=TUNING.PERISH_STALE then return 0 end
        if future<=TUNING.PERISH_FRESH and fresh>TUNING.PERISH_FRESH then
            hunger=hunger*(c.eater.stale_hunger or e.stale_hunger or TUNING.STALE_FOOD_HUNGER)
        end
    end
    return hunger,fresh
end

Rations.UnitHunger=gain

local function payload(trip)
    if not trip then
        local owner=TheWorld.components.wicker_survivor
        local exchange=owner and owner.exchange
        if exchange and (exchange.spent or 0)==0 then trip=exchange end
    end
    if not trip or trip.id~="gold_trade" and trip.id~="bird_trade" then return end
    local target=trip.target or trip
    local phase=target.phase or trip.phase
    if phase and phase~="offering" and phase~="outbound" or (target.spent or trip.spent or 0)>0 then return end
    local name=target.item and target.item.prefab or target.input or trip.input or (trip.id=="gold_trade" and "bird_egg")
    if name then return name,target.item,trip.id end
end

local function cargoReserve(house,trip)
    local name,item,id=payload(trip)
    if not name then return end
    local keep=house:reserved(name)
    if id=="gold_trade" then keep=math.max(keep,house:target(name,2)) end
    return {prefab=name,keep=keep+1,item=item}
end

local function pantry(house,seconds,trip,usePigFeed)
    local rows,total,ready={},{},0
    local actor=house.actor
    local cargo=cargoReserve(house,trip)
    local pigItems,pigPack
    if not usePigFeed then pigItems,pigPack=require("wicker_pig_bait").HeldCargo(house) end
    local blockedSpace=false
    house:eachStock(function(v,carried)
        local ii=v.components.inventoryitem
        if not ii or ii.islockedinslot then return end
        local n=units(v)
        total[v.prefab]=(total[v.prefab] or 0)+n
        local prepared=meals().IsReady(actor,v)
        if prepared then ready=ready+n end
        local value,fresh=gain(actor,v,seconds,carried)
        if value<=0 or not house:available(v) then return end
        local source=ii.owner
        if not carried then
            if not source or not house:available(source) then return end
            n=actor.components.inventory:CanAcceptCount(v,n)
        end
        if not carried and n<=0 then blockedSpace=true end
        if cargo and v==cargo.item then n=math.min(n,units(v)-1) end
        if pigItems then n=n-(pigItems[v] or 0) end
        if n>0 then rows[#rows+1]={item=v,carried=carried,source=source,units=n,gain=value,fresh=fresh,prepared=prepared} end
    end)
    local spare={}
    for name,n in pairs(total) do
        local keep=cargo and name==cargo.prefab and cargo.keep or house:reserved(name)
        spare[name]=n-keep-(pigPack and pigPack[name] or 0)
    end
    table.sort(rows,function(a,b)
        if a.carried~=b.carried then return a.carried end
        if a.fresh~=b.fresh then return a.fresh<b.fresh end
        if a.gain~=b.gain then return a.gain>b.gain end
        return a.item.GUID<b.item.GUID
    end)
    return rows,spare,math.max(0,ready-house:reserved("preparedfood")),blockedSpace
end

function Rations.Plan(house, seconds, trip)
    local actor=house.actor
    local h=actor.components.hunger
    -- Finish above the existing critical-hunger threshold even after the walk home.
    -- An uncharted route can take a detour. Carry an edible spare even if
    -- current hunger alone covers the predicted walk to the hearth.
    local stage=trip and trip.target and trip.target.kind=="pig_village" and trip.target.stage
    local villageBound=stage=="prepare" or stage=="pack_gear" or stage=="pack_meat" or stage=="pack_bait" or stage=="depart"
    local carriedMinimum=trip and (trip.id=="scout_pig_king" or trip.id=="bulb_expedition" or villageBound) and 1 or 0
    if trip and trip.id=="home_rations" then carriedMinimum=seconds*burn(actor) end
    local need=math.max(carriedMinimum,seconds*burn(actor)+.15*h.max-h.current)
    local plan={kind="ready",seconds=seconds,trip=trip,missing=need}
    if need<=0 then return plan end
    local rows,spare,teamFoods,blockedSpace=pantry(house,seconds,trip)
    for _,r in ipairs(rows) do
        local name=r.item.prefab
        local count=math.min(r.units,spare[name],r.prepared and teamFoods or math.huge,math.ceil(need/r.gain))
        if count>0 then
            if not r.carried then
                plan.kind,plan.prefab,plan.quantity="fetch",name,count
                plan.item,plan.source,plan.missing=r.item,r.source,need
                return plan
            end
            plan.carried=plan.carried or {}
            plan.carried[name]=(plan.carried[name] or 0)+count
            spare[name]=spare[name]-count
            if r.prepared then teamFoods=teamFoods-count end
            need=need-r.gain*count
            if need<=0 then plan.missing=0; return plan end
        end
    end
    plan.missing=need
    if blockedSpace then plan.kind,plan.reason="wait","backpack full"; return plan end
    for _,pot in ipairs(house.nearby or {}) do
        if meals().IsCooker(actor,pot) then plan.kind="cook"; return plan end
    end
    plan.kind="wait"
    return plan
end

local function updated(house,plan) return Rations.Plan(house,plan.seconds,plan.trip) end

-- The half day of carried food she keeps on her. Storage and the ration
-- fetch read the same answer, computed from the pack every time (memoized
-- per frame and stock change), so it does not flicker with the time of day,
-- her hunger or her distance from home.
function Rations.HomeCarry(house)
    local actor=house.actor
    if not house.materialHome or not house.stores or #house.stores==0 or not actor.components.eater
        or not actor.components.hunger or burn(actor)<=0 then return nil end
    -- Nothing to keep when she carries no food at all.
    local inv=actor.components.inventory
    local function hasFood(c)
        if not c or not c.GetNumSlots then return false end
        for i=1,c:GetNumSlots() do
            local v=c:GetItemInSlot(i)
            if v and v.components.edible then return true end
        end
        return false
    end
    if not hasFood(inv) and not hasFood(inv.GetOverflowContainer and inv:GetOverflowContainer()) then return nil end
    -- The plan walks the whole pantry, so it is kept until the stock
    -- changes, and at most ten seconds (freshness and hunger drift slowly).
    local Perception=require("robot/perception")
    local now,version=GetTime(),Perception.Version()
    local memo=house._homeCarry
    if memo and memo.version==version and memo.home==house.materialHome and now>=memo.at and now-memo.at<10 then
        return memo.carried,memo.plan
    end
    local plan=Rations.Plan(house,TUNING.TOTAL_DAY_TIME/2,{id="home_rations",home=house.materialHome})
    house._homeCarry={version=version,home=house.materialHome,at=now,carried=plan.carried,plan=plan}
    return plan.carried,plan
end

function Rations.HomePack(house,home)
    local actor=house.actor
    if not home or not TheWorld.state.isday or not TheWorld.state.season or not house.stores or #house.stores==0
        or not actor.components.eater or burn(actor)<=0
        or actor.components.hunger:GetPercent()<.42 or actor:GetPosition():DistSq(home)>28^2 then return end
    local carried,plan=Rations.HomeCarry(house)
    house.homeRations=carried
    if plan and plan.kind=="fetch" and actor:IsNear(plan.source,18) then return plan end
end

function Rations.Work(house,plan)
    if not plan then return false end
    plan=updated(house,plan)
    if plan.kind=="ready" then return "completed","enough food for the trip and return" end
    if plan.kind=="cook" then
        local protected=cargoReserve(house,plan.trip)
        local function stillNeeded()
            local fresh=cargoReserve(house,plan.trip)
            if protected and (not fresh or fresh.prefab~=protected.prefab or fresh.keep~=protected.keep) then return false end
            return updated(house,plan).kind=="cook"
        end
        return meals().CookRation(house,plan.missing,plan.seconds,stillNeeded,protected)
    end
    if plan.kind=="wait" then return false,plan.reason or "waiting for usable travel food or a cooker",5,"rations" end
    local source,inv=plan.source,house.actor.components.inventory
    local function nextStack()
        if not source:IsValid() then return end
        local fresh=updated(house,plan)
        if fresh.kind~="fetch" or fresh.source~=source then return end
        local box=source.components.container
        return fresh,box:GetItemSlot(fresh.item)
    end
    return house:atContainer(source,function()
        local fresh,slot=nextStack()
        if not slot then return false end
        local _,before=inv:Has(fresh.prefab,1)
        source.components.container:MoveItemFromCountOfSlot(slot,house.actor,fresh.quantity,house.actor)
        local _,after=inv:Has(fresh.prefab,1)
        if after>before and plan.trip and plan.trip.id=="home_rations" then
            house.homeRations=plan.carried or {}
            house.homeRations[fresh.prefab]=(house.homeRations[fresh.prefab] or 0)+after-before
        end
        return after>before
    end,function() return nextStack()~=nil end,"PACK_RATIONS")
end

-- In the field, eat from the pack and keep both team and exchange reserves.
function Rations.EatCarried(house,trip)
    local actor=house.actor
    if meals().NeedsFood(actor)~="hunger" then return false end
    local function carried(usePigFeed)
        local rows,spare,teamFoods=pantry(house,0,trip,usePigFeed)
        local menu=meals().PersonalMenu()
        local fallback
        for _,r in ipairs(rows) do
            if r.carried and spare[r.item.prefab]>0 and (not r.prepared or teamFoods>0)
                and not meals().PromisedToFridge(actor,r.item.prefab) then
                if not menu then return r.item end
                for _,dish in ipairs(menu) do if dish==r.item.prefab then return r.item end end
                fallback=fallback or r.item
            end
        end
        return fallback
    end
    local function selectItem()
        local item=carried(false)
        if item then return item end
        local hunger=actor.components.hunger
        if hunger.current<=.15*hunger.max and require("wicker_pig_bait").Packed() then return carried(true) end
    end
    local item=selectItem()
    if not item then return false end
    local picker=actor.components.playeractionpicker
    local a=house.findAction(picker:GetInventoryActions(item,false),ACTIONS.EAT)
        or house.findAction(picker:GetInventoryActions(item,true),ACTIONS.EAT)
    if not a then return false end
    a.wickerStep="EAT_TRAVEL_FOOD"
    a.validfn=function() return item:IsValid() and meals().NeedsFood(actor)=="hunger" and selectItem()==item end
    require("wicker_kitchen").Eating(house,item)
    a:AddFailAction(function()
        if house.mealEating and house.mealEating.item==item then house.mealEating=nil end
    end)
    house.submit(a)
    return true
end

return Rations
