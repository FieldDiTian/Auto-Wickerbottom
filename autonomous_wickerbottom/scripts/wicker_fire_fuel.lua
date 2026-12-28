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

local function allowedFuel(target,item)
    local fuel=item.components.fuel or item.components.fueler
    if not fuel then return false end
    if target then
        if require("wicker_light_gear").Refillable(target) then return Fuel.IsSupply(target,item) end
        local f=target.components.fueled
        if not f or not f:CanAcceptFuelItem(item) then return false end
        if f.fueltype~=FUELTYPE.BURNABLE or f.secondaryfueltype and f.secondaryfueltype==fuel.fueltype then return true end
    elseif fuel.fueltype~=FUELTYPE.BURNABLE then return false end
    return Stock.HEARTH[item.prefab]==true or target~=nil and WARMTH[target.prefab]~=nil and Stock.LAST[item.prefab]~=nil
end

local function torchAmount(actor,prefab)
    local r=GetValidRecipe("torch")
    for _,ing in ipairs(r and r.ingredients or {}) do
        if ing.type==prefab then return math.max(1,RoundBiasedUp(ing.amount*actor.components.builder.ingredientmod)) end
    end
    return 0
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
local function loadFor(h,fire,missing,cost)
    local actor=h.actor
    local counts,lots,stock=h:counts(),{},{}
    h:eachStock(function(v,held)
        local ii=v.components.inventoryitem
        if not ii or ii.islockedinslot or not allowedFuel(fire,v)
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
        row.total=math.min(row.total,(counts[row.name] or 0)-Spend.Hold(h,row.name))
        if Stock.LAST[row.name] then row.total=math.max(0,row.total-Stock.LastFloor(counts,row.name)) end
        if row.value>0 then take(row,math.min(row.held,row.total)-row.reserve) end
    end
    local first,carried=nil,missing<=0
    for _,row in ipairs(lots) do
        if missing<=0 then break end
        if row.value>0 then
            take(row,row.total-math.max(row.held,row.reserve))
            if (keep[row.name] or 0)>row.held then first=first or row.name end
        end
    end
    -- In rain a wet tuft burns seven seconds and the walk for the next took
    -- six. One a trip, she went to and fro the whole dusk and met the night
    -- with none; a chest in the dark does not open, and she froze with 400
    -- tufts nine paces off (E05). Small fuel comes by the armful.
    local row=first and stock[first]
    if row and fire and WARMTH[fire.prefab] and row.value<=2*TUNING.SMALL_FUEL then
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
    return false,h:fetch(item,keep[item],valid,function(v) return allowedFuel(fire,v) end)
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

function Fuel.PackNight(h,fire,demand,seconds)
    local function plan()
        local remaining=demand()
        if not remaining then return {},nil,true end
        return loadFor(h,fire,remaining)
    end
    local _,acted=packLoad(h,fire,plan,seconds,function() return fire:IsValid() end)
    return acted or false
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

local function useFuel(house,target,fromStores,saveTorch,required,inspect,onAdded)
    local actor=house.actor
    -- A numeric demand is the fuel actually needed for the remaining night.
    -- Re-read it at the chest and at the fire: daylight or another player
    -- can remove the need during either native action.
    local function demand() return target:IsValid() and (not required or required()) end
    local budget=demand()
    if not budget then return false end
    local function spare(v,fromStock)
        if not target:IsValid() or not v:IsValid() or not allowedFuel(target,v) then return false end
        if v.components.edible and actor.components.eater:PrefersToEat(v) and v.components.edible:GetHunger(actor)>0
            and actor.components.hunger:GetPercent()<Hunger.URGENT then return false end
        if Stock.LAST[v.prefab] then
            local counts=house.counts and house:counts() or {}
            if (counts[v.prefab] or 0)<=Stock.LastFloor(counts,v.prefab) then return false end
        end
        local temp=actor.components.temperature
        local freezingAtHearth=WARMTH[target.prefab] and temp and temp.IsFreezing
            and (temp:IsFreezing() or house.rewarming and temp:GetCurrent()<12)
        if saveTorch and not fromStock and not freezingAtHearth then
            local need=torchAmount(actor,v.prefab)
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
        return reserved==0 or (house:counts()[v.prefab] or 0)>reserved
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
    for _,v in ipairs(actor.components.inventory:FindItems(function(v) return spare(v,false) end)) do consider(v) end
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
        local total=0
        for _,v in ipairs(actor.components.inventory:FindItems(function(v) return spare(v,false) end)) do
            total=total+math.max(0,valueFor(actor,target,v,true))*(v.components.stackable and v.components.stackable:StackSize() or 1)
        end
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
        end)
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
                elseif (candidate=="twigs" or candidate=="cutgrass") and WARMTH[target.prefab] then
                    -- Out of logs she fed the pit seven twigs and kept two. It
                    -- died in a raid at midnight, 196 more in the chest (E05).
                    qty=math.max(qty,math.min(20,(counts[candidate] or 0)-math.max(house:reserved(candidate),Fuel.Kindling(counts,candidate))))
                elseif candidate=="nitre" and COOLING[target.prefab] then
                    -- Keep enough nitre for two more visits before crossing the settlement again.
                    qty=math.max(qty,math.min(Fuel.COOL_STOCK+2,(house:counts().nitre or 0)-house:reserved("nitre")))
                end
            end
            local function stillShort()
                local missing=demand()
                return missing and (type(missing)=="number" or target.components.fueled:GetPercent()<.4
                    or require("wicker_light_gear").Refillable(target))
            end
            local keep=saveTorch and torchAmount(actor,candidate) or 0
            -- Not for a hearth alone: with 222 logs at home and no free slot a
            -- Flingomatic went unfed on the morning of a wildfire (SV1).
            if (WARMTH[target.prefab] or COOLING[target.prefab] or target.prefab=="firesuppressor") and makeRoom(house,item,stillShort) then return true end
            if house:fetch(candidate,qty+keep,stillShort,function(v) return (not rows or item==v) and spare(v,true) end) then return true end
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
    local before=target.components.fueled.currentfuel
    local function valid()
        if not demand() then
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
    local function valid() return option(best)==kind end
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
