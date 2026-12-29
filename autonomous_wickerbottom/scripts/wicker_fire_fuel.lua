local Reasons=require("robot/reasons")
local Forage=require("wicker_field_safety")
local Stock=require("wicker_camp_stock")
local Hunger=require("robot/homeostasis").Hunger
local Fuel={}
local Spend=require("robot/resource_spend")
local WARMTH = {firepit=true, campfire=true, stafflight=true, dragonflyfurnace=true}
local COOLING = {coldfirepit=true, coldfire=true, staffcoldlight=true}
local EXCLUDE = {"INLIMBO","FX","NOCLICK","burnt"}

local function closest(actor, radius, predicate, tags)
    local x,y,z = actor.Transform:GetWorldPosition()
    local best, dist
    for _, ent in ipairs(TheSim:FindEntities(x,y,z,radius,tags,EXCLUDE)) do
        if ent ~= actor and predicate(ent) then
            local d = actor:GetDistanceSqToInst(ent)
            if not dist or d < dist then best, dist = ent, d end
        end
    end
    return best
end

function Fuel.IsSupply(hat,item)
    local f=hat and hat.components.fueled
    local fuel=item and (item.components.fuel or item.components.fueler)
    return f~=nil and fuel~=nil and not item.prefab:match("^winter_ornament") and
        not (item.components.inventoryitem and item.components.inventoryitem.islockedinslot) and f:CanAcceptFuelItem(item)
end

-- Machine fuel only. Household orders and the native fuel component
-- still veto a lot. No change to a fire pit's emergency supply.
local flingerFuel={"spoiled_food","poop","boards","log"}
-- A beefalo hat and one sheet of paper stay available. Only the
-- uncovered part of an actual night at a hearth may use the surplus.
local nightSpare={beefalowool=8,cutreeds=4}
local function allowedFuel(target,item,night)
    local fuel=item.components.fuel or item.components.fueler
    if not fuel then return false end
    if target then
        if require("wicker_light_gear").Refillable(target) then return Fuel.IsSupply(target,item) end
        local f=target.components.fueled
        if not f or not f:CanAcceptFuelItem(item) then return false end
        if target.prefab=="firesuppressor" then
            for _,name in ipairs(flingerFuel) do if name==item.prefab then return true end end
        end
        if f.fueltype~=FUELTYPE.BURNABLE or f.secondaryfueltype and f.secondaryfueltype==fuel.fueltype then return true end
    elseif fuel.fueltype~=FUELTYPE.BURNABLE then return false end
    return Stock.HEARTH[item.prefab]==true or target~=nil and WARMTH[target.prefab]~=nil and (Stock.LAST[item.prefab]~=nil or night and nightSpare[item.prefab]~=nil)
end

local function recipeAmount(actor,prefab,r)
    for _,ing in ipairs(r and r.ingredients or {}) do
        if ing.type==prefab then return math.max(1,RoundBiasedUp(ing.amount*actor.components.builder.ingredientmod)) end
    end
    return 0
end
local function torchAmount(actor,prefab)
    return recipeAmount(actor,prefab,GetValidRecipe("torch"))
end

-- Twigs and grass burn alike, but a torch takes both. She fed the pit all her
-- twigs with 344 grass in the chests, had no torch the night the Deerclops
-- came, and died in the dark (SV1). The scarcer of the two is kept for four
-- torches while there is plenty of the other to burn.
-- Eight kept back was no stock to live on: 603 of 850 twigs went into the pits
-- and the Flingomatic while the grass grew from 100 to 473, and on the last
-- day she met the hounds without armor (SV1). Under SCARCE, the one there is
-- less of is not burned at all.
Fuel.KINDLING,Fuel.PLENTY,Fuel.SCARCE=8,20,60
local other={twigs="cutgrass",cutgrass="twigs"}
function Fuel.Kindling(counts,name,held)
    local o=other[name]
    local mine,theirs=counts[name] or 0,o and counts[o] or 0
    if not o or theirs<Fuel.PLENTY then return 0 end
    return not held and mine<Fuel.SCARCE and theirs>mine and math.max(mine,Fuel.KINDLING) or Fuel.KINDLING
end

local function freeKindling(h,counts,id)
    return (counts[id] or 0)-math.max(h:reserved(id),Fuel.Kindling(counts,id))
end

function Fuel.KindlingLoad(h,counts,load)
    local best,most
    for id in pairs(other) do
        local n=freeKindling(h,counts,id)
        if n>=load and (not most or n>most or n==most and id<best) then best,most=id,n end
    end
    return best
end

-- Match Fueled:TakeFuelItem both at the chest and when selecting an item
-- for the fire. A wet stack may no longer cover the same time span.
local function valueFor(actor,target,item,adjust)
    local component=item.components.fuel or item.components.fueler
    local n=(component.fuelvalue or 0)*(item:GetIsWet() and TUNING.WET_FUEL_PENALTY or 1)
    if adjust then
        local f=target.components.fueled
        n=n*(f.bonusmult or 1)*(f.multfn and f.multfn(target,item) or 1)
        local mastery=actor.components.fuelmaster
        if mastery then n=n*mastery:GetBonusMult(item,target) end
    end
    return n
end

-- Retain just the load selected for this hearth until the following dawn.
function Fuel.KeepNight(h,hold)
    local load=h.overnightFuel
    if load and (not load.fire or load.fire:IsValid()) and GetTime()<load.expires then
        for name,n in pairs(load.keep) do hold(name,n) end
    end
end

-- Use carried lots before opening a chest. Rank the remaining lots by
-- usable energy, then by name so identical stacks do not oscillate.
Fuel.ARMFUL=30
-- What she carries through a summer, so that a dead cold pit costs one step
-- and no visit to a chest.
Fuel.COOL_STOCK=4
local function loadFor(h,fire,missing,cost,night)
    local actor=h.actor
    local counts,lots,stock=h:counts(),{},{}
    h:eachStock(function(v,held)
        local ii=v.components.inventoryitem
        if not ii or ii.islockedinslot or not allowedFuel(fire,v,night)
            or v.components.edible and actor.components.eater:PrefersToEat(v) then return end
        local name=v.prefab
        local row=stock[name]
        local value=valueFor(actor,fire,v,fire~=nil)
        if not row then
            row={name=name,value=value,held=0,total=0}
            stock[name]=row
            lots[#lots+1]=row
        end
        -- Mixed wet and dry units may merge when transferred.
        row.value=math.min(value,row.value)
        local stack=v.components.stackable
        local n=stack and stack:StackSize() or 1
        row.total=row.total+n
        if held then row.held=row.held+n end
    end,true)
    table.sort(lots,function(a,b)
        return a.value>b.value or a.value==b.value and a.name<b.name
    end)
    local keep={}
    local function take(row,limit)
        local n=math.min(limit,math.ceil(missing/row.value))
        if n>0 then
            keep[row.name]=(keep[row.name] or row.reserve)+n
            missing=missing-n*row.value
        end
    end
    for _,row in ipairs(lots) do
        row.reserve=torchAmount(actor,row.name)+(cost and cost[row.name] or 0)
        row.total=math.max(0,row.total-math.max(0,Fuel.Kindling(counts,row.name)-row.reserve))
        local floor=nightSpare[row.name] or 0
        row.total=math.min(row.total,(counts[row.name] or 0)-Spend.Hold(h,row.name)-floor)
        if Stock.LAST[row.name] then row.total=math.max(0,row.total-Stock.LastFloor(counts,row.name)) end
    end
    -- Ordinary stores also precede spare crafting materials in her pack.
    local first
    for _,spares in ipairs({false,true}) do
        for _,row in ipairs(lots) do
            if missing<=0 then break end
            if row.value>0 and (nightSpare[row.name]~=nil)==spares then
                take(row,math.min(row.held,row.total)-row.reserve)
            end
        end
        for _,row in ipairs(lots) do
            if missing<=0 then break end
            if row.value>0 and (nightSpare[row.name]~=nil)==spares then
                take(row,row.total-math.max(row.held,row.reserve))
                if (keep[row.name] or 0)>row.held then first=first or row.name end
            end
        end
        if missing<=0 then break end
    end
    local carried=not first and missing<=0
    -- In rain a wet tuft burns seven seconds and the walk for the next took
    -- six. One a trip, she went to and fro the whole dusk and met the night
    -- with none; a chest in the dark does not open, and she froze with 400
    -- tufts nine paces off (E05). Small fuel comes by the armful.
    local row=first and stock[first]
    if row and not nightSpare[first] and fire and WARMTH[fire.prefab] and row.value<=2*TUNING.SMALL_FUEL then
        keep[first]=math.max(keep[first],math.min(Fuel.ARMFUL,row.total))
    end
    return keep,first,carried
end

-- Keep the same ember margin for both a campfire and an existing hearth.
function Fuel.NightGoal(maxfuel,rate,night)
    return (night+3)*rate+math.max(maxfuel*.12,rate*8)
end

function Fuel.RainRate(name)
    local state=TheWorld.state
    return state.israining and 1+TUNING[string.upper(name).."_RAIN_RATE"]*state.precipitationrate or 1
end

-- Use the same withdrawal and revalidation for a planned fire and a pit.
-- A preview may inspect storage but only carried fuel can clear departure.
local function packLoad(h,fire,plan,seconds,canFetch)
    local keep,item,ready=plan()
    if not canFetch or not canFetch() then return ready,nil,item end
    if next(keep) then
        h.overnightFuel={fire=fire,keep=keep,expires=GetTime()+seconds}
    elseif h.overnightFuel and h.overnightFuel.fire==fire then
        h.overnightFuel=nil
    end
    if not item then return ready end
    local function valid()
        if not canFetch() then return false end
        local current=plan()
        return (current[item] or 0)>=keep[item]
    end
    -- An armful of grass cannot light the walk away from the hearth.
    -- Complete one torch recipe only if the other ingredient is in the
    -- same open chest. This never selects a second trip or crafts it.
    local partner=other[item]
    local need=partner and torchAmount(h.actor,partner) or 0
    local function unclaimed(name,total)
        return (h:counts()[name] or 0)-h:reserved(name)>=total
    end
    local also=need>0 and {{prefab=partner,total=need}} or nil
    return false,h:fetch(item,keep[item],valid,function(v) return allowedFuel(fire,v,fire~=nil) end,also,unclaimed)
end

-- A buffered fire has paid its recipe but has no burnable component yet.
-- Do not borrow the bonus of a home fire pit or count a future withdrawal.
function Fuel.FieldLoad(h,recipe,seconds,canFetch,untilDawn)
    local builder=h.actor.components.builder
    local name=recipe.name
    local key=string.upper(name)
    local function plan()
        local rate=Fuel.RainRate(name)
        local missing=Fuel.NightGoal(TUNING[key.."_FUEL_MAX"],rate,seconds)-TUNING[key.."_FUEL_START"]
        if missing<=0 then return {},nil,true end
        local cost={}
        if not builder:IsBuildBuffered(name) then
            for _,ing in ipairs(recipe.ingredients) do
                cost[ing.type]=math.max(1,RoundBiasedUp(ing.amount*builder.ingredientmod))
            end
        end
        return loadFor(h,nil,missing,cost)
    end
    return packLoad(h,nil,plan,untilDawn or seconds,canFetch)
end

function Fuel.CarriesNight(h,fire,missing)
    if missing<=0 then return true end
    return (select(3,loadFor(h,fire,missing)))
end

function Fuel.PackNight(h,fire,demand,seconds)
    local function plan()
        local remaining=demand()
        if not remaining then return {},nil,true end
        return loadFor(h,fire,remaining,nil,true)
    end
    local ready,acted=packLoad(h,fire,plan,seconds,function() return fire:IsValid() end)
    return acted or false,ready
end

-- Every slot held a weapon, a hat or a tool. Nineteen lumps of goop lay in the
-- chest and charcoal four steps off, she could take up neither, and the pit
-- died beside her (winter, day 314). A piece waits on the ground meanwhile.
local function makeRoom(house,item,needed)
    local inv=house.actor.components.inventory
    if not house.point or not item:IsValid() or not inv.CanAcceptCount or inv:CanAcceptCount(item,1)>0 then return false end
    return require("wicker_storage").ShedGear(house,function()
        return item:IsValid() and inv:CanAcceptCount(item,1)<1 and needed()
    end,"fuel")
end

-- A hearth can burn the logs that the travel kit still needs.
-- Spare them only when the *other* carried fuel covers this demand
-- after allowing for a torch and the grass in the same campfire recipes.
local function carriedFuel(actor,target,held,budget)
    local c=actor.components
    -- The travel temperature is for walking away. At the hearth she
    -- can feed it immediately. Keep emergency priority while freezing
    -- or still cooling in the same danger zone as Cold.Risk.
    local t=c.temperature
    local winter=TheWorld and TheWorld.state.iswinter and c.builder and t
        and (require("wicker_climate").AboveColdFloor(t) or (t.rate or 0)>0 and not t:IsFreezing())
        and c.inventory:Has("log",1) and not c.inventory:Has("log",Stock.WinterCampLogs(actor)+1)
    -- The second kit only ties up grass if its logs are also in the bag.
    local reserve
    if winter then
        local grass=c.inventory:Has("log",Stock.WinterCampLogs(actor)) and Stock.WinterCampGrass(actor)
            or recipeAmount(actor,"cutgrass",GetValidRecipe("campfire"))
        reserve={cutgrass=grass+torchAmount(actor,"cutgrass"),twigs=torchAmount(actor,"twigs")}
    end
    local available=winter and {}
    local total,spare=0,0
    for _,v in ipairs(held) do
        local name=v.prefab
        local n=v.components.stackable and v.components.stackable:StackSize() or 1
        local value=math.max(0,valueFor(actor,target,v,true))
        total=total+n*value
        if reserve and name~="log" and not nightSpare[name] then
            local keep=math.min(n,reserve[name] or 0)
            reserve[name]=(reserve[name] or 0)-keep
            available[v]=n>keep
            spare=spare+(n-keep)*value
        end
    end
    if spare>0 and (type(budget)~="number" or spare>=budget) then return total,available end
    return total
end

local function useFuel(house,target,fromStores,saveTorch,required,inspect,onAdded,preferred)
    local actor=house.actor
    -- A numeric demand is the fuel actually needed for the remaining night.
    -- Re-read it at the chest and at the fire: daylight or another player
    -- can remove the need during either native action.
    local detector=TUNING.FIRE_DETECTOR_RANGE and (WARMTH[target.prefab] or COOLING[target.prefab])
        and require("wicker_flingomatic")
    local function demand(fetching)
        return target:IsValid() and (not detector or detector.CanFuel(house,target))
            and (not required or required(fetching))
    end
    local budget=demand()
    if not budget then return false end
    -- The same grass and nitre feed machines and pay for a field fire.
    -- If a chest can supply the top-up, leave a build in the pack for
    -- the walk out. A dry machine or immediate heat takes precedence.
    local function keepForTrip(name)
        local keep=saveTorch and torchAmount(actor,name) or 0
        local state=TheWorld and TheWorld.state
        local builder,temp=actor.components.builder,actor.components.temperature
        if fromStores and state and state.issummer and state.isday and builder
            and (COOLING[target.prefab] or target.prefab=="firesuppressor" and target.components.fueled:GetPercent()>=.05)
            and not (temp and temp:IsOverheating())
            and not builder:IsBuildBuffered("coldfire") then
            local recipe=GetValidRecipe("coldfire")
            -- A temporary fire cannot be rebuilt from nitre alone. In that
            -- case the two carried units can keep this fire alive instead.
            if target.prefab=="coldfire" and name=="nitre" and
                (house:counts().cutgrass or 0)-house:reserved("cutgrass")<recipeAmount(actor,"cutgrass",recipe) then return keep end
            local n=recipeAmount(actor,name,recipe)
            if n>keep and builder:KnowsRecipe(recipe) and (house:counts()[name] or 0)>n+house:reserved(name) then return n end
        end
        return keep
    end
    local machine=target.prefab=="firesuppressor"
    local frost=machine and fromStores and house.materialHome and require("wicker_brightshade").Present()
        and require("wicker_frost_harvest")
    -- Visible stock includes boxes she cannot currently open. Direct
    -- refuelling and withdrawal use the actuator's accessible count.
    -- A guarded box is reconsidered after the access action succeeds.
    local function accessible(name)
        local live=require("robot/resource_account").Live(house,nil,name)
        return live[name] or 0
    end
    local function spare(v,fromStock,guarded)
        if preferred and preferred~=v.prefab then return false end
        if machine and v.components.inventoryitem and v.components.inventoryitem.islockedinslot then return false end
        if not target:IsValid() or not v:IsValid() then return false end
        local floor=nightSpare[v.prefab]
        if floor and WARMTH[target.prefab] then
            local load=house.overnightFuel
            if fromStock or not load or load.fire~=target or GetTime()>=load.expires or not load.keep[v.prefab]
                or (house:counts()[v.prefab] or 0)<=floor+Spend.Hold(house,v.prefab) then return false end
            -- Pack early, burn late. In heavy rain the dusk alone can
            -- consume a full pit. Replacing every tiny loss spent eleven
            -- wool before sunset without adding eleven charges of light.
            local f=target.components.fueled
            local temp=actor.components.temperature
            local cold=temp and temp:GetCurrent()<10 and f.currentfuel<15*f.rate*f.rate_modifiers:Get()
            if not TheWorld.state.isnight and not cold then
                if require("wicker_light_budget").NightWindow(actor)>TUNING.SEG_TIME
                    or f.currentfuel+valueFor(actor,target,v,true)>f.maxfuel then return false end
            end
        end
        if not allowedFuel(target,v,floor~=nil) then return false end
        if machine and fromStock and house.materialHome then
            local box=v.components.inventoryitem and v.components.inventoryitem.owner
            local source=box or v
            if source.GetPosition and not require("wicker_flingomatic").SupplySafe(house,house.materialHome,target,source:GetPosition()) then return false end
            if frost and not guarded and box and box.components.container and not frost.StockAccess(house,box) then return false end
        end
        if v.components.edible and actor.components.eater:PrefersToEat(v) and v.components.edible:GetHunger(actor)>0
            and actor.components.hunger:GetPercent()<Hunger.URGENT then return false end
        if not machine and Stock.LAST[v.prefab] then
            local counts=house.counts and house:counts() or {}
            if (counts[v.prefab] or 0)<=Stock.LastFloor(counts,v.prefab) then return false end
        end
        local temp=actor.components.temperature
        local freezingAtHearth=WARMTH[target.prefab] and temp and temp.IsFreezing
            and (temp:IsFreezing() or house.rewarming and temp:GetCurrent()<12)
        if not fromStock and not freezingAtHearth then
            local need=keepForTrip(v.prefab)
            if need>0 and not actor.components.inventory:Has(v.prefab,need+1)
                and (fromStores or not TheWorld.state.isnight or actor.components.builder:HasIngredients(GetValidRecipe("torch"))) then return false end
        end
        -- By the pit at night with the chests out of reach, light comes first.
        if not freezingAtHearth and (fromStores or TheWorld.state.isday) and other[v.prefab] and house.counts then
            local counts=house:counts()
            -- What is in her hand by the pit at night goes in: light first.
            if (counts[v.prefab] or 0)<=Fuel.Kindling(counts,v.prefab,not fromStock and TheWorld.state.isnight) then return false end
        end
        -- Materials claimed for a craft goal or the next base structure
        -- burn only when the fire is nearly out at night or she freezes.
        local reserved=house:reserved(v.prefab)
        local o=TheWorld and TheWorld.components and TheWorld.components.wicker_survivor
        if o then
            local f=target.components.fueled
            local urgent=freezingAtHearth or not TheWorld.state.isday and f and f.GetPercent and f:GetPercent()<.25
            local plan=house.resourcePlanFacts
            if v.prefab=="pinecone" and not urgent and require("wicker_woodlot").Saving(house) then return false end
            if plan then
                reserved=Spend.Hold(house,v.prefab,urgent)
            else
                reserved=reserved+require("robot/craft_goal").Claimed(o,v.prefab,urgent)
            end
        end
        if reserved==0 then return true end
        if machine and not guarded then return accessible(v.prefab)>reserved end
        return (house:counts()[v.prefab] or 0)>reserved
    end
    -- Prefer a safe source of the same material. Before downgrading, see
    -- whether a kept Brightshade alone is denying access to the better fuel.
    local function guardedFuel(name,onlySource)
        if not frost or not house.eachStockOf or not require("wicker_flingomatic").CanWait(target,onlySource) then return false end
        local acted,seen=nil,{}
        house:eachStockOf(name,function(v,held)
            if held or acted or not spare(v,true,true) or valueFor(actor,target,v,true)<=0 then return end
            local ii=v.components.inventoryitem
            local box=ii and ii.owner
            if not box or seen[box] or not box.components.container or not house:available(v) then return end
            seen[box]=true
            local _,root=frost.StockAccess(house,box)
            if not root then return end
            local function needed()
                return demand(true) and require("wicker_flingomatic").CanWait(target,onlySource)
                    and v:IsValid() and ii.owner==box and house:available(v) and spare(v,true,true)
            end
            acted=frost.OpenStock(house,root,box,needed,inspect)
        end)
        return acted
    end
    if machine and fromStores and not inspect then
        for _,name in ipairs(flingerFuel) do
            local function check(v,held)
                if preferred or v.prefab~=name or not spare(v,not held) then return end
                if not held and house.available and not house:available(v) then return end
                if valueFor(actor,target,v,true)>0 then preferred=name end
            end
            if house.eachStockOf then house:eachStockOf(name,check,true)
            else house:eachStock(check,true) end
            if preferred then break end
            local acted=guardedFuel(name)
            if acted then return acted end
        end
    end
    local item,value=nil,0
    local s=house.context
    local rows=not inspect and s and s.world and {}
    local function consider(v,store)
        local n=valueFor(actor,target,v,type(budget)=="number")
        if rows and n>0 then rows[#rows+1]={item=v,value=n,store=store} end
        if item and v.prefab=="glommerfuel" and item.prefab~="glommerfuel" then return end
        local enough=type(budget)=="number" and value>=budget
        if n>0 and (item and item.prefab=="glommerfuel" and v.prefab~="glommerfuel" or
            enough and n>=budget and n<value or not enough and n>value) then item,value=v,n end
    end
    local held=actor.components.inventory:FindItems(function(v) return spare(v,false) end)
    local total,available
    if WARMTH[target.prefab] then total,available=carriedFuel(actor,target,held,budget) end
    for _,v in ipairs(held) do
        if not nightSpare[v.prefab] and (not available or available[v]) then consider(v) end
    end
    if not item then
        for _,v in ipairs(held) do
            if nightSpare[v.prefab] then consider(v) end
        end
    end
    local function choose()
        if not rows or #rows==0 then return end
        local picked,status=require("robot/preparation").Fuel(house,s,target,rows,budget)
        item,value=picked and picked.item,picked and picked.value or 0
        return status
    end
    if item and choose()=="budget" then return "continue" end
    -- Eight wet tufts in the pack, 11 seconds each: she fed them singly to a
    -- pit with 21 charcoal beside it and twigs in the chest, fought hounds by
    -- a glimmer and died in the dark (E05). What she holds comes first only
    -- when it lasts; else the better fuel is fetched, and this is the rest.
    local weak,weakValue
    if item and fromStores and not inspect and type(budget)=="number" and WARMTH[target.prefab] and TheWorld.state.isnight then
        if total<budget then
            weak,weakValue,item,value=item,value,nil,0
            rows=rows and {}
        end
    end
    if not item and fromStores then
        -- A trip to a chest should also bring fuel for the next top-up.
        -- Comparing loose items in the pack only needs the current shortfall.
        if type(budget)=="number" and (WARMTH[target.prefab] or COOLING[target.prefab]) then
            budget=math.max(budget,4*TUNING.SEG_TIME)
        end
        house:eachStock(function(v,held)
            local owner=v.components.inventoryitem and v.components.inventoryitem.owner
            if not held and (not owner or house:available(owner)) and spare(v,true)
                and (not weak or valueFor(actor,target,v,true)>=2*weakValue) then consider(v,owner) end
        end,machine)
        if item and choose()=="budget" then return "continue" end
        if item then
            if inspect then return true end
            local candidate=item.prefab
            local qty=1
            if type(budget)=="number" then
                local counts=house:counts()
                qty=math.min(math.ceil(budget/value),math.max(1,(counts[candidate] or 0)-math.max(house:reserved(candidate),
                    WARMTH[target.prefab] and Fuel.Kindling(counts,candidate) or 0)))
                if candidate=="log" and (WARMTH[target.prefab] or COOLING[target.prefab]) then
                    qty=math.max(qty,math.min(Stock.WoodGoal(),(house:counts().log or 0)-house:reserved("log")))
                elseif other[candidate] and WARMTH[target.prefab] then
                    -- Out of logs she fed the pit seven twigs and kept two. It
                    -- died in a raid at midnight, 196 more in the chest (E05).
                    qty=math.max(qty,math.min(20,freeKindling(house,counts,candidate)))
                elseif candidate=="nitre" and COOLING[target.prefab] then
                    -- Keep enough nitre for two more visits before crossing the settlement again.
                    qty=math.max(qty,math.min(Fuel.COOL_STOCK+2,(house:counts().nitre or 0)-house:reserved("nitre")))
                end
            end
            local function stillShort()
                local missing=demand(true)
                return missing and (type(missing)=="number" or target.components.fueled:GetPercent()<.4
                    or require("wicker_light_gear").Refillable(target))
            end
            local keep=keepForTrip(candidate)
            -- Not for a hearth alone: with 222 logs at home and no free slot a
            -- Flingomatic went unfed on the morning of a wildfire (SV1).
            if machine then
                local urgent=not TheWorld.state.isday and target.components.fueled:GetPercent()<.25
                qty=math.min(qty,accessible(candidate)-Spend.Hold(house,candidate,urgent))
                if qty<1 then return false end
            end
            if (WARMTH[target.prefab] or COOLING[target.prefab] or machine) and makeRoom(house,item,stillShort) then return true end
            if house:fetch(candidate,qty+keep,stillShort,function(v) return (not rows or item==v) and spare(v,true) end) then
                if machine and preferred then
                    house.flingerLoad={name=candidate,count=qty,fire=target,expires=GetTime()+TUNING.SEG_TIME}
                end
                return true
            end
            item=nil
        end
        local drop=closest(actor,16,function(v)
            local ii=v.components.inventoryitem
            return ii and not ii.owner and house:available(v) and spare(v)
                and (not weak or valueFor(actor,target,v,true)>=2*weakValue) and Forage.SafePoint(actor,v:GetPosition())
        end,{"_inventoryitem"})
        if drop and not inspect and WARMTH[target.prefab] and makeRoom(house,drop,demand) then return true end
        if drop and (inspect or house:pickup(drop,function() return demand() and spare(drop) and target.components.fueled:GetPercent()<.4 end)) then return true end
    end
    if frost and not item and not preferred then
        for _,name in ipairs(flingerFuel) do
            local acted=guardedFuel(name,true)
            if acted then return acted end
        end
    end
    if not item then item,value=weak,weakValue or 0 end
    if not item then
        if not inspect then
            local held=house.counts and house:counts() or {}
            Reasons.Block("no_spare_fuel",target,{twigs=held.twigs,logs=held.log,rows=rows and #rows or -1,
                hold=held.twigs and Spend.Hold(house,"twigs",not TheWorld.state.isday) or nil,stores=fromStores and true or false})
        end
        return false
    end
    if inspect then return true end
    -- A planned standby is not a completed switch. Do not pay for a
    -- fire inside any live detector, even if another one just stopped.
    local function covered() return detector and detector.Covers(target:GetPosition()) end
    if covered() then return detector.PauseForPit(house,target,false,true) end
    local before=target.components.fueled.currentfuel
    local function valid()
        if not demand() or covered() then
            if house.calledOff then house:calledOff(target) end
            return Reasons.Say("fire_needs_no_fuel",{fire=target,fuel=item})
        end
        if not spare(item) then return Reasons.Say("fuel_kept_in_reserve",{fuel=item}) end
        return item.components.inventoryitem:GetGrandOwner()==actor or Reasons.Say("fuel_not_held",{fuel=item})
    end
    local function settled()
        if target:IsValid() and target.components.fueled.currentfuel>before then
            -- Forty pieces of nitre in four minutes and she still burned (SV1).
            local body=actor.components.temperature
            if COOLING[target.prefab] and body and body:GetCurrent()>62 then
                local near={}
                local q=target:GetPosition()
                for _,v in ipairs(TheSim:FindEntities(q.x,0,q.z,TUNING.FIRE_DETECTOR_RANGE or 15,{"hasemergencymode"},{"INLIMBO","burnt"})) do
                    local d,m=v.components.firedetector,v.components.machine
                    near[#near+1]=(m and m:IsOn() and "on" or "off")..(d and d:IsEmergency() and "/emergency" or "")
                end
                print(string.format("[Wickerbot] COLD_PIT T=%.0f fuel=%.0f->%.0f/%.0f machines=%s",body:GetCurrent(),before,
                    target.components.fueled.currentfuel,target.components.fueled.maxfuel,table.concat(near,",")))
            end
            if onAdded then onAdded() end
            return true
        end
        return false
    end
    return house:action(target,ACTIONS.ADDFUEL,item,valid,settled) or house:action(target,ACTIONS.ADDWETFUEL,item,valid,settled)
end

Fuel.UseFuel=useFuel

-- Unlike a permanent pit the temporary cold fire disappears at zero.
-- Maintain one outside the detector ring when there is no spare build
-- or chilled stone. Nitre can carry it through dawn without burning the
-- grass and twigs for a torch. Ordinary heat emergencies use all fuels.
function Fuel.KeepColdFire(h,fire,inspect)
    local function demand()
        if not TheWorld.state.issummer or not fire:IsValid() or fire.prefab~="coldfire"
            or not h:available(fire) or not fire.components.burnable:IsBurning() then return end
        local f=fire.components.fueled
        if f:GetPercent()>=.5 then return end
        local stock=h:counts()
        if (stock.heatrock or 0)>0 or (stock.nitre or 0)<=h:reserved("nitre") then return end
        local builder=h.actor.components.builder
        if builder:IsBuildBuffered("coldfire")
            or (stock.cutgrass or 0)-h:reserved("cutgrass")>=recipeAmount(h.actor,"cutgrass",GetValidRecipe("coldfire")) then return end
        local detector=require("wicker_flingomatic")
        if not detector.AllowsBuild("coldfire",fire:GetPosition()) then return end
        if h.summerPit and h.summerPit:IsValid() and h:available(h.summerPit)
            and detector.AllowsBuild("coldfirepit",h.summerPit:GetPosition()) then return end
        return f.maxfuel*.5-f.currentfuel
    end
    return useFuel(h,fire,true,true,demand,inspect,nil,"nitre")
end

-- An empty pit and no fuel in reachable stock: make one short round
-- trip for a real drop or a harvestable twig/grass tuft. The next census
-- must see the fuel before the ordinary ADDFUEL worker may spend it.
function Fuel.Nearby(h,pit,needed)
    local a=h.actor
    local c=a.components
    local temp=c.temperature
    if not temp or not temp.IsFreezing or not temp:IsFreezing() or not temp.hurtrate
        or pit.prefab~="firepit" or not pit.components.fueled:IsEmpty()
        or c.builder and c.builder:IsBuildBuffered("campfire") then return false end
    local detector=require("wicker_flingomatic")
    if not detector.CanFuel(h,pit) then return false end
    local p=pit:GetPosition()
    local inv=c.inventory
    local function option(v)
        if not v:IsValid() or not h:available(v) or not needed() or not temp:IsFreezing()
            or not pit.components.fueled:IsEmpty() then return end
        local pick,ii=v.components.pickable,v.components.inventoryitem
        local name,kind
        if ii and ii.canbepickedup and not ii.owner and allowedFuel(pit,v)
            and not v.components.wicker_harvest_drop and inv:CanAcceptCount(v,1)>0 then
            name,kind=v.prefab,"pickup"
        elseif pick and pick.caninteractwith and pick:CanBePicked()
            and (pick.product=="twigs" or pick.product=="cutgrass") and h:canReceive(pick.product) then
            name,kind=pick.product,"pick"
        end
        if not name or h:reserved(name)>0 or require("wicker_pig_claims").IsFieldStock(v) then return end
        local from,q=a:GetPosition(),v:GetPosition()
        local d=q:Dist(p)
        local edge=d>2 and p+(q-p)*(1.6/d) or q
        local eta=(from:Dist(q)+d)/math.max(1,c.locomotor:GetRunSpeed())+6
        local loss=temp.hurtrate+(c.hunger.current<=0 and c.hunger.hurtrate or 0)
        if eta*loss>=c.health.currenthealth or not Forage.SafeLeg(a,from,q,TheWorld.state.isnight)
            or not Forage.SafeLeg(a,q,edge,TheWorld.state.isnight) then return end
        return kind,name,eta
    end
    local best,kind,name,time
    for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,24,nil,EXCLUDE,{"_inventoryitem","pickable"})) do
        local k,id,t=option(v)
        if k and (not time or t<time) then best,kind,name,time=v,k,id,t end
    end
    if not best then return false end
    local function valid() return detector.CanFuel(h,pit) and option(best)==kind end
    if kind=="pickup" then return h:pickup(best,valid,nil,"COLLECT_HEARTH_FUEL") end
    local _,before=inv:Has(name,1)
    return h:action(best,ACTIONS.PICK,nil,valid,function()
        return select(2,inv:Has(name,1))>before
    end,"PICK_HEARTH_FUEL")
end

function Fuel.FuelForRoast(h,fire,seconds,needed,inspect)
    local function missing()
        local home=h.materialHome
        if not home or not fire:IsValid() or fire.prefab~="firepit" or fire:GetPosition():Dist(home)>20
            or not fire.components.cooker or not h:available(fire) or needed and not needed() then return end
        local f=fire.components.fueled
        if f then
            local short=(seconds+3)*f.rate*f.rate_modifiers:Get()-f.currentfuel
            if short>0 then return short end
        end
    end
    return useFuel(h,fire,true,true,missing,inspect)
end

Fuel.Closest,Fuel.TorchAmount=closest,torchAmount
Fuel.Warmth,Fuel.Cooling,Fuel.Exclude=WARMTH,COOLING,EXCLUDE
return Fuel
