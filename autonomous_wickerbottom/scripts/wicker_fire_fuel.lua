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
    local f=target.components.fueled
    local fuel=item.components.fuel or item.components.fueler
    if not fuel then return false end
    if require("wicker_light_gear").Refillable(target) then return Fuel.IsSupply(target,item) end
    return f and f:CanAcceptFuelItem(item) and (f.fueltype~=FUELTYPE.BURNABLE or
        f.secondaryfueltype and f.secondaryfueltype==fuel.fueltype or item.prefab=="log" or item.prefab=="driftwood_log" or item.prefab=="glommerfuel" or
        item.prefab=="cutgrass" or item.prefab=="twigs" or item.prefab=="pinecone" or item.prefab=="charcoal")
end

local function torchAmount(actor,prefab)
    local r=GetValidRecipe("torch")
    for _,ing in ipairs(r and r.ingredients or {}) do
        if ing.type==prefab then return math.max(1,RoundBiasedUp(ing.amount*actor.components.builder.ingredientmod)) end
    end
    return 0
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
        local temp=actor.components.temperature
        local freezingAtHearth=WARMTH[target.prefab] and temp and temp.IsFreezing
            and (temp:IsFreezing() or house.rewarming and temp:GetCurrent()<12)
        if saveTorch and not fromStock and not freezingAtHearth then
            local need=torchAmount(actor,v.prefab)
            if need>0 and not actor.components.inventory:Has(v.prefab,need+1) then return false end
        end
        -- Materials claimed for a craft goal or the next base structure
        -- burn only when the fire is nearly out at night or she freezes.
        local reserved=house:reserved(v.prefab)
        local o=TheWorld and TheWorld.components and TheWorld.components.wicker_survivor
        if o then
            local f=target.components.fueled
            local urgent=freezingAtHearth or not TheWorld.state.isday and f and f.GetPercent and f:GetPercent()<.25
            local plan=house.resourcePlanFacts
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
        local component=v.components.fuel or v.components.fueler
        local n=(component.fuelvalue or 0)*(v:GetIsWet() and TUNING.WET_FUEL_PENALTY or 1)
        if type(budget)=="number" then
            local f=target.components.fueled
            n=n*(f.bonusmult or 1)*(f.multfn and f.multfn(target,v) or 1)
            local mastery=actor.components.fuelmaster
            if mastery then n=n*mastery:GetBonusMult(v,target) end
        end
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
        item,value=picked and picked.item,picked and picked.value
        return status
    end
    if item and choose()=="budget" then return "continue" end
    if not item and fromStores then
        -- A trip to a chest should also bring fuel for the next top-up.
        -- Comparing loose items in the pack only needs the current shortfall.
        if type(budget)=="number" and (WARMTH[target.prefab] or COOLING[target.prefab]) then
            budget=math.max(budget,4*TUNING.SEG_TIME)
        end
        house:eachStock(function(v,held)
            local owner=v.components.inventoryitem and v.components.inventoryitem.owner
            if not held and (not owner or house:available(owner)) and spare(v,true) then consider(v,owner) end
        end)
        if item and choose()=="budget" then return "continue" end
        if item then
            if inspect then return true end
            local candidate=item.prefab
            local qty=1
            if type(budget)=="number" then
                qty=math.min(math.ceil(budget/value),math.max(1,(house:counts()[candidate] or 0)-house:reserved(candidate)))
                if candidate=="log" and (WARMTH[target.prefab] or COOLING[target.prefab]) then
                    qty=math.max(qty,math.min(Stock.WoodGoal(),(house:counts().log or 0)-house:reserved("log")))
                elseif candidate=="nitre" and COOLING[target.prefab] then
                    -- Keep enough nitre for two more visits before crossing the settlement again.
                    qty=math.max(qty,math.min(3,(house:counts().nitre or 0)-house:reserved("nitre")))
                end
            end
            local function stillShort()
                local missing=demand()
                return missing and (type(missing)=="number" or target.components.fueled:GetPercent()<.4
                    or require("wicker_light_gear").Refillable(target))
            end
            local keep=saveTorch and torchAmount(actor,candidate) or 0
            if house:fetch(candidate,qty+keep,stillShort,function(v) return (not rows or item==v) and spare(v,true) end) then return true end
            item=nil
        end
        local drop=closest(actor,16,function(v)
            local ii=v.components.inventoryitem
            return ii and not ii.owner and house:available(v) and spare(v) and Forage.SafePoint(actor,v:GetPosition())
        end,{"_inventoryitem"})
        if drop and (inspect or house:pickup(drop,function() return demand() and spare(drop) and target.components.fueled:GetPercent()<.4 end)) then return true end
    end
    if not item then
        if not inspect then Reasons.Block("no_spare_fuel",target) end
        return false
    end
    if inspect then return true end
    local before=target.components.fueled.currentfuel
    local function valid()
        if not demand() then return Reasons.Say("fire_needs_no_fuel",{fire=target,fuel=item}) end
        if not spare(item) then return Reasons.Say("fuel_kept_in_reserve",{fuel=item}) end
        return item.components.inventoryitem:GetGrandOwner()==actor or Reasons.Say("fuel_not_held",{fuel=item})
    end
    local function settled()
        if target:IsValid() and target.components.fueled.currentfuel>before then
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
