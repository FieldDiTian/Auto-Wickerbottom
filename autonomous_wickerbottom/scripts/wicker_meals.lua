local cooking = require("cooking")
local Kitchen = require("wicker_kitchen")
local SanityNeed = require("wicker_sanity_need")
local Oracle = require("wicker_recipe_oracle")
-- Eating, and the household's view of meals. What to cook and with which
-- ingredients lives in wicker_cooking.
local Meals = {}
local function Cooking() return require("wicker_cooking") end

local function needs(actor,house)
    local c = actor.components
    if c.hunger:GetPercent()<.36 then return "hunger",.75*c.hunger.max-c.hunger.current end
    if c.health:GetPercentWithPenalty()<.65 then return "health",.75*c.health:GetMaxWithPenalty()-c.health.currenthealth end
    if c.hunger:GetPercent()<.70 then return "hunger",.75*c.hunger.max-c.hunger.current end
    local deficit=SanityNeed.Deficit(actor,house)
    if deficit>0 then return "sanity",deficit end
    return nil,0
end

local function size(item)
    return item.components.stackable and item.components.stackable:StackSize() or 1
end

-- Crop seed is the next harvest: a stressed crop drops none, so a bed that
-- loses its seed to snacks stops replanting. While her home has farmland,
-- eat it only when starving. A home without beds treats seed as food.
local function plantingSeed(actor,item,packing)
    local p=item.prefab
    return p~=nil and (p=="seeds" or p:sub(-6)=="_seeds") and actor._wickerHasFarmland~=false
        and (packing or actor.components.hunger:GetPercent()>=.05)
end
Meals.KeepsSeed=plantingSeed

local function safeFood(actor,item)
    local e = item.components.edible
    if e and plantingSeed(actor,item) then return false end
    return e and actor.components.eater:PrefersToEat(item) and e:GetHealth(actor)>=0
        and e:GetHunger(actor)>=0 and e:GetSanity(actor)>=0
end
Meals.SafeFood=safeFood

function Meals.SanityFood(actor,item)
    local e=item.components.edible
    return e and actor.components.eater:PrefersToEat(item) and e:GetSanity(actor)>0
        and e:GetHunger(actor)>=0 and SanityNeed.HealthBudget(actor,e:GetHealth(actor))
end

local function unlocked(item)
    return item.components.inventoryitem and not item.components.inventoryitem.islockedinslot
end

local function duration(actor,destination)
    local speed=actor.components.locomotor.runspeed or 6
    return math.sqrt(actor:GetDistanceSqToInst(destination))/math.max(1,speed)
end

local function hungerSeconds(actor)
    local h=actor.components.hunger
    return h.current/math.max(.001,h.hungerrate*(h.burnrate or 1)*h.burnratemodifiers:Get())
end
Meals.HungerSeconds=hungerSeconds

local function personalMenu() return Cooking().Menu() end

local function canWaitForPreference(actor)
    local c=actor.components
    return c.hunger:GetPercent()>=.15 and c.health:GetPercentWithPenalty()>=.30
        and not (c.combat and c.combat.target) and hungerSeconds(actor)>30
end

local function menuSet(dishes)
    local set={}
    for _,id in ipairs(dishes) do set[id]=true end
    return set
end
Meals.PersonalMenu=personalMenu

local function fridgeOrder(actor)
    local state=TheWorld and TheWorld.components and TheWorld.components.wicker_survivor
    local order=state and state.playerOrder
    if order and order.kind=="cook" and order.cook and not order.cancel and canWaitForPreference(actor) then
        return order,state.meals and state.meals.pending
    end
end

local function promisedToFridge(actor,name)
    local order=fridgeOrder(actor)
    local row=order and order.cook[name]
    if row and row.phase=="carried" then
        local _,held=actor.components.inventory:Has(name,1)
        return held<=(row.due or 0)
    end
end
Meals.PromisedToFridge=promisedToFridge

local function availableUnits(house,name)
    local count=0
    house:eachStock(function(item)
        if item.prefab==name and unlocked(item) then count=count+size(item) end
    end)
    return count-house:reserved(name)
end

-- Resolve the actual chest slot again after walking. Auto Stack may have merged
-- two stacks and another player may have taken some or all of the original.
local function withdraw(house,item,quantity,valid,after)
    local actor,id=house.actor,item.prefab
    local store=item.components.inventoryitem.owner
    if not store or not store.components.container or not house:available(store) then return false end
    local container,inv=store.components.container,actor.components.inventory
    local function amount()
        if not store:IsValid() or not item:IsValid() or not unlocked(item) or item.prefab~=id
            or not container:GetItemSlot(item) then return 0 end
        local n=math.min(size(item),quantity(),availableUnits(house,id))
        return n>0 and inv:CanAcceptCount(item,n) or 0
    end
    local report=Kitchen.Withdrawal(house,store)
    return house:atContainer(store,function()
        local n=amount()
        if n<=0 then return false end
        local _,before=inv:Has(id,1)
        local actualFresh=Kitchen.fresh(item)
        container:MoveItemFromCountOfSlot(container:GetItemSlot(item),actor,n,actor)
        local _,now=inv:Has(id,1)
        if now<=before then return false end
        if report then report(id,now-before,actualFresh) end
        if after then after(now-before) end
        return true
    end,function() return valid() and amount()>0 end,"WITHDRAW_"..id)
end

Meals.AvailableUnits=availableUnits
Meals.WithdrawIngredient=withdraw
Meals.AvailableUnits=availableUnits

-- A starving player can afford a sanity cost when a safe meal is unavailable.
-- Do not spend the last of her health or feed her an item she cannot digest.
local function emergencyFood(actor,item,packing)
    local c=actor.components
    local e=item.components.edible
    if not e or not c.eater:PrefersToEat(item) or not packing and c.hunger:GetPercent()>=.26 then return false end
    if plantingSeed(actor,item,packing) then return false end
    local hunger,health,sanity=e:GetHunger(actor),e:GetHealth(actor),e:GetSanity(actor)
    if hunger<=0 then return false end
    if health<0 then
        -- Use a costly mouthful only when starvation is imminent and she can
        -- survive the native food damage with room for another hit.
        local loss=c.hunger.hungerrate*(c.hunger.burnrate or 1)*c.hunger.burnratemodifiers:Get()
        local damageAvoided=hunger/math.max(.001,loss)*(c.hunger.hurtrate or 1)
        return not packing and c.hunger:GetPercent()<.12 and c.health.currenthealth+health>20 and damageAvoided>-health
    end
    -- A poor trade (Glommer's Goop: 9 hunger for 50 sanity) is for real
    -- starvation only. Three in a row cost 150 sanity for a quarter meal.
    if sanity<0 and hunger< -sanity*.5 and c.hunger:GetPercent()>=.05 then return false end
    return sanity>=0 or c.sanity.current<=c.sanity.max*.03 or c.sanity.current+sanity>c.sanity.max*.32 or packing or c.hunger.current<hunger*.75 or c.health.currenthealth<c.health:GetMaxWithPenalty()*.35 and c.hunger:GetPercent()<.12
end

Meals.EmergencyFood=emergencyFood

-- A dish cooked for the player (on the player's menu but not on hers) is
-- left for the player unless she is starving.
local function forPlayer(actor,item)
    if not item:HasTag("preparedfood") or actor.components.hunger:GetPercent()<.26 then return false end
    local mine=personalMenu()
    for _,id in ipairs(mine or {}) do if id==item.prefab then return false end end
    for _,id in ipairs(Cooking().PlayerMenu() or {}) do if id==item.prefab then return true end end
    return false
end
Meals.ForPlayer=forPlayer

local function direct(house,stat,deficit,preparedOnly,wanted,emergency,carriedOnly)
    local actor=house.actor
    local menu=personalMenu()
    local allowedFood=emergency and emergencyFood or stat=="sanity" and Meals.SanityFood or safeFood
    local counts={}
    local reserveServings=house:reserved("preparedfood")
    local servings=0
    house:eachStock(function(item)
        if unlocked(item) then counts[item.prefab]=(counts[item.prefab] or 0)+size(item) end
        if reserveServings>0 and Meals.IsReady(actor,item) then servings=servings+size(item) end
    end)
    local best,held,bestGain,bestFresh,bestHarm
    house:eachStock(function(item,own)
        if carriedOnly and not own or wanted and not wanted[item.prefab] or not unlocked(item) or counts[item.prefab]<=house:reserved(item.prefab)
            or reserveServings>0 and servings<=reserveServings and Meals.IsReady(actor,item)
            or preparedOnly and not item:HasTag("preparedfood") or not allowedFood(actor,item)
            or own and promisedToFridge(actor,item.prefab) or not emergency and forPlayer(actor,item)
            or not house:available(item) then return end
        local owner=item.components.inventoryitem.owner
        if not own and (not owner or not house:available(owner) or actor.components.inventory:CanAcceptCount(item,1)<=0) then return end
        local e=item.components.edible
        local gain=math.min(deficit,stat=="health" and e:GetHealth(actor) or stat=="sanity" and e:GetSanity(actor) or e:GetHunger(actor))
        if gain<=0 then return end
        local fresh=Kitchen.fresh(item)
        local delivered=own and house.mealToEat==item.prefab
        local harm=emergency and math.max(0,-e:GetHealth(actor)) or 0
        if not best or harm<bestHarm or harm==bestHarm and (delivered and not held or gain>bestGain
            or gain==bestGain and (fresh<bestFresh or fresh==bestFresh and own and not held))
            and not (held and best.prefab==house.mealToEat) then
            best,held,bestGain,bestFresh,bestHarm=item,own,gain,fresh,harm
        end
    end)
    if not best then return false end
    local function allowed()
        return personalMenu()==menu and best:IsValid() and unlocked(best) and allowedFood(actor,best) and availableUnits(house,best.prefab)>0
            and (house:reserved("preparedfood")==0 or not Meals.IsReady(actor,best) or Meals.ReadyServings(house)>house:reserved("preparedfood"))
            and (not held or best.components.inventoryitem:GetGrandOwner()==actor and not promisedToFridge(actor,best.prefab)) and needs(actor,house)==stat
    end
    if not held then
        local function quantity()
            if stat~="hunger" or actor.components.hunger:GetPercent()>=.45 then return 1 end
            local gain=best.components.edible:GetHunger(actor)
            local shortage=.75*actor.components.hunger.max-actor.components.hunger.current
            local wanted=math.min(4,math.max(1,math.ceil(shortage/math.max(1,gain))))
            if reserveServings>0 and Meals.IsReady(actor,best) then
                wanted=math.min(wanted,Meals.ReadyServings(house)-reserveServings)
            end
            return wanted
        end
        return withdraw(house,best,quantity,allowed,function() house.mealToEat=best.prefab end)
    end
    local picker=actor.components.playeractionpicker
    local a=house.findAction(picker:GetInventoryActions(best,false),ACTIONS.EAT)
        or house.findAction(picker:GetInventoryActions(best,true),ACTIONS.EAT)
    if not a then return false end
    local native=a.validfn
    local before,units
    a.validfn=function(act)
        if native and not native(act) or not allowed() then return false end
        if stat=="sanity" then
            before=actor.components.sanity.current
            units=select(2,actor.components.inventory:Has(best.prefab,1))
        end
        return true
    end
    if stat=="sanity" then
        a.wickerStep="EAT_SANITY_FOOD"
        a:AddSuccessAction(function()
            a.wickerEffect=before~=nil and actor.components.sanity.current>before
                and select(2,actor.components.inventory:Has(best.prefab,1))<units
        end)
    end
    house.mealToEat=nil
    Kitchen.Eating(house,best)
    a:AddFailAction(function()
        if house.mealEating and house.mealEating.item==best then house.mealEating=nil end
    end)
    house.submit(a,function() house:failed(best) end)
    return true
end

local function suitable(actor,r)
    if not r or r.noprefab and not r.foodtype then return false end
    local foodtype=r.foodtype or FOODTYPE.GENERIC
    for _,diet in ipairs(actor.components.eater.preferseating) do
        for _,kind in ipairs(type(diet)=="table" and diet.types or {diet}) do
            if kind==foodtype or kind==r.secondaryfoodtype then return true end
        end
    end
    return false
end

local function gain(actor,recipe,stat,fresh)
    if not suitable(actor,recipe) then return end
    local health,hunger,sanity=recipe.health or 0,recipe.hunger or 0,recipe.sanity or 0
    if type(health)~="number" or type(hunger)~="number" or type(sanity)~="number"
        or hunger<0 or sanity<0 or health<0 and (stat~="sanity" or not SanityNeed.HealthBudget(actor,health)) then return end
    if (recipe.perishtime or 0)>0 and fresh<TUNING.PERISH_FRESH then
        local eater=actor.components.eater
        if not eater.ignoresspoilage then
            if fresh<=TUNING.PERISH_STALE then return end
            health=health*(eater.stale_health or TUNING.STALE_FOOD_HEALTH)
            hunger=hunger*(eater.stale_hunger or TUNING.STALE_FOOD_HUNGER)
            sanity=0
        end
    end
    return stat=="health" and health or stat=="sanity" and sanity or hunger
end

Meals.PredictedGain=gain

local function deliveryGain(house,r,stat,fresh,ration)
    if ration then
        if r.name=="beefalofeed" or (house.rejectedRations and house.rejectedRations[r.name]) then return end
        -- The completed serving starts aging after the stewer finishes. Use its
        -- freshness at the end of the proposed trip, including the actor's local rate.
        local shelfLife=house.rationShelfLife and house.rationShelfLife[r.name] or r.perishtime or 0
        if shelfLife>0 then
            fresh=fresh-ration.seconds*ration.perishRate/shelfLife
            if fresh<=0 then return end
            if fresh<=TUNING.PERISH_STALE and not house.actor.components.eater.ignoresspoilage then return end
        end
    end
    return gain(house.actor,r,stat,fresh)
end

function Meals.IsCooker(actor,pot) return Oracle.IsCooker(actor,pot) end

local function potGain(house,st,r,stat,ration)
    if not r then return end
    local fresh=st.product_spoilage or 1
    if st:IsDone() and st.spoiltime and st.spoiltime>0 then fresh=fresh*st:GetTimeToSpoil()/st.spoiltime end
    return deliveryGain(house,r,stat or "hunger",fresh,ration)
end

function Meals.ReadyPotHealing(house,pot)
    if not pot or not pot:IsValid() or not Meals.IsCooker(house.actor,pot) then return 0 end
    local stew=pot.components.stewer
    if not stew:IsDone() or not stew.product or stew.product=="beefalofeed" then return 0 end
    return (potGain(house,stew,cooking.GetRecipe(pot.prefab,stew.product),"health") or 0)
        *(house.actor.components.eater.healthabsorption or 1)
end

function Meals.PendingServings(house,pot)
    if not pot or not pot:IsValid() or not Meals.IsCooker(house.actor,pot) then return 0 end
    local stew=pot.components.stewer
    if not stew.product or stew.product=="beefalofeed" or not (stew:IsCooking() or stew:IsDone()) then return 0 end
    local recipe=cooking.GetRecipe(pot.prefab,stew.product)
    local hunger=potGain(house,stew,recipe,"hunger")
    if not hunger or hunger*(house.actor.components.eater.hungerabsorption or 1)<=0 then return 0 end
    return math.max(1,recipe.stacksize or 1)
end

function Meals.ReadyServings(house)
    local ready=0
    house:eachStock(function(item)
        if Meals.IsReady(house.actor,item) then ready=ready+size(item) end
    end)
    return ready
end

-- An outlying hearth may have its own pantry. Only open a free chest
-- actually seen from this camp, and recheck both stock and hunger on arrival.
local function campServing(h,packing)
    local a,pit=h.actor,h.nightHearth
    if h.summerPit and h.summerPit:IsValid() and a:IsNear(h.summerPit,18) then pit=h.summerPit end
    if not pit or not pit:IsValid() or not a:IsNear(pit,18) then return end
    local p=a:GetPosition()
    local best,box,value
    for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,12,{"structure"},{"INLIMBO","burnt","fire"})) do
        local c=v.components.container
        if c and (v.prefab=="treasurechest" or v:HasTag("chest") or v:HasTag("fridge"))
            and h:available(v) and not c:IsOpenedByOthers(a) and require("wicker_dark").WorkAccess(a,v) then
            for i=1,c:GetNumSlots() do
                local item=c:GetItemInSlot(i)
                if item and unlocked(item) and size(item)>h:reserved(item.prefab) and emergencyFood(a,item,packing)
                    and h:available(item) and a.components.inventory:CanAcceptCount(item,1)>0 then
                    local e=item.components.edible
                    local gain=e:GetHunger(a)+math.min(0,e:GetSanity(a))*.1+math.min(0,e:GetHealth(a))*5
                    if not value or gain>value then best,box,value=item,v,gain end
                end
            end
        end
    end
    if not best then return end
    local inv=a.components.inventory
    local function valid()
        return best:IsValid() and box:IsValid() and box.components.container:GetItemSlot(best)
            and size(best)>h:reserved(best.prefab) and emergencyFood(a,best,packing) and inv:CanAcceptCount(best,1)>0
    end
    local name=best.prefab
    return h:atContainer(box,function()
        if not valid() then return false end
        local _,before=inv:Has(name,1)
        local qty=math.min(3,size(best)-h:reserved(name),inv:CanAcceptCount(best,3))
        box.components.container:MoveItemFromCountOfSlot(box.components.container:GetItemSlot(best),a,qty,a)
        return select(2,inv:Has(name,1))>before
    end,valid,"WITHDRAW_CAMP_FOOD")
end

function Meals.PackCampRation(h)
    local actor=h.actor
    if not h.foodSearchSince or actor.components.hunger:GetPercent()>=.60 then return false end
    local supplies=actor.components.inventory:FindItems(function(item)
        return emergencyFood(actor,item,true) and not item.components.inventoryitem.islockedinslot
    end)
    local energy=0
    for _,item in ipairs(supplies) do energy=energy+size(item)*item.components.edible:GetHunger(actor) end
    if energy>=20 then return false end
    return campServing(h,true)
end

function Meals.EatCarriedInDanger(h)
    local a=h.actor
    if require("wicker_rations").EatCarried(h) then return true end
    if a.components.hunger:GetPercent()>=.26 then return false end
    local deficit=.75*a.components.hunger.max-a.components.hunger.current
    return direct(h,"hunger",deficit,false,nil,true,true)
end

function Meals.EatDuringPursuit(h,threat)
    local a=h.actor
    if a.components.hunger:GetPercent()>=.15 or not threat or a:IsNear(threat,6) or not a:IsInLight() then return false end
    local function canReach(attacker)
        local c=attacker.components
        if not c.combat then return false end
        local reach=c.combat:GetAttackRange()+a:GetPhysicsRadius(.5)
        local speed=c.locomotor and math.max(c.locomotor:GetRunSpeed(),c.locomotor:GetWalkSpeed()) or 0
        return a:GetDistanceSqToInst(attacker)<=(reach+speed*1.5)^2
    end
    if canReach(threat) then return false end
    local p=a:GetPosition()
    for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,20,{"_combat"},{"INLIMBO","playerghost"})) do
        if v~=a and v~=threat and v.components.combat.target==a and canReach(v) then return false end
    end
    return Meals.EatCarriedInDanger(h)
end

function Meals.CampRation(h)
    local a=h.actor
    if a.components.hunger:GetPercent()>=.26 then return false end
    if Meals.EatCarriedInDanger(h) then return true end
    if campServing(h) then return true end
    local p=a:GetPosition()
    for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,8,{"_inventoryitem"},{"INLIMBO","burnt","fire"})) do
        if not v.components.inventoryitem.owner and h:available(v) and emergencyFood(a,v)
            and require("wicker_dark").WorkAccess(a,v) and require("wicker_foraging").SafePoint(a,v:GetPosition()) then
            if h:pickup(v,function() return v:IsValid() and emergencyFood(a,v) and require("wicker_dark").WorkAccess(a,v) end,nil,"COLLECT_CAMP_RATION") then return true end
        end
    end
    return false
end
-- Her own meal: a ready menu dish, then cook from her menu, then any other
-- food she may eat, roasted or raw.
function Meals.Work(house)
    local actor=house.actor
    local hunger=actor.components.hunger
    if hunger:GetPercent()<.26 and direct(house,"hunger",.75*hunger.max-hunger.current,false,nil,true,true) then return true end
    local stat,deficit=needs(actor,house)
    if not stat then return false,"no meal needed",10,"meal_pot" end
    local menu=personalMenu()
    if menu and direct(house,stat,deficit,true,menuSet(menu)) then return true end
    local acted,reason,delay,signal=Cooking().SelfMeal(house,stat,deficit)
    if acted~=nil then return acted,reason,delay,signal end
    local blocked=reason
    local roasting=require("wicker_roasting")
    if direct(house,stat,deficit,true) or roasting.Work(house,stat,deficit) or direct(house,stat,deficit,false) then return true end
    -- A hungry actor can recover the only usable pot before searching
    -- farther afield.
    local partial=require("wicker_partial_pot")
    local reclaim=partial.Observe(house,house.materialHome)
    if reclaim and partial.Work(house,reclaim) then return true end
    if stat=="hunger" and hunger:GetPercent()<.26 and (direct(house,stat,deficit,false,nil,true) or campServing(house)) then return true end
    return false,blocked or "no meal available",15,stat=="hunger" and "meal_shortage" or "meal_pot"
end

function Meals.UseHomeMenu(actor,distance)
    return personalMenu() and distance<=require("wicker_storage").RADIUS and canWaitForPreference(actor)
end

-- Fresh stone fruit still needed to cook a useful meal now.
function Meals.StoneIngredientGap(house,stat) return Cooking().StoneGap(house,stat) end

function Meals.CookRation(house,missingHunger,seconds,stillNeeded,cargo)
    if missingHunger<=0 or not stillNeeded() then return false,"travel rations sufficient" end
    local pack=require("wicker_rations")
    return Cooking().Ration(house,{missing=missingHunger,seconds=math.max(0,seconds),needed=stillNeeded,cargo=cargo,
        perishRate=pack.PerishRate(house.actor,nil)})
end

function Meals.IsReady(actor,item)
    return unlocked(item) and item:HasTag("preparedfood") and safeFood(actor,item) and item.components.edible:GetHunger(actor)>0
end

-- Only a change that affects a meal should interrupt a native action to
-- recheck a parked kitchen. Equipping a hat changes the pack slot count but
-- does not make food available. Cooking ingredients include non-food fillers.
function Meals.Inputs(house)
    local rows={}
    local inv=house.actor.components.inventory
    house:eachStock(function(item,held)
        local c=item.components
        if not unlocked(item) or not (c.edible or c.cookable or cooking.IsCookingIngredient(item.prefab)) then return end
        local owner=c.inventoryitem.owner
        if not house:available(item) or not held and (not owner or not house:available(owner)) then return end
        local where=held and "bag" or tostring(owner.GUID)
        local fresh=Kitchen.fresh(item)
        local grade=fresh>=TUNING.PERISH_FRESH and "fresh" or fresh>=TUNING.PERISH_STALE and "stale" or "spoiling"
        local key=table.concat({item.prefab,where,grade,house:reserved(item.prefab),
            (held or inv:CanAcceptCount(item,1)>0) and "ready" or "full"},"/")
        rows[key]=(rows[key] or 0)+size(item)
    end)
    local parts={}
    for k,n in pairs(rows) do parts[#parts+1]=k.."="..n end
    table.sort(parts)
    local menu=personalMenu()
    if menu then parts[#parts+1]="diet="..table.concat(menu,"/") end
    parts[#parts+1]=require("wicker_roasting").SourceSignal(house)
    return table.concat(parts,",")
end

function Meals.Observe(house,home)
    Kitchen.Observe(house,home,Meals.IsCooker)
end

function Meals.Estimate(house,id,default) return default end

Meals.Refs=Kitchen.Refs
Meals.Task=Kitchen.Task
Meals.Restore=Kitchen.Restore
Meals.NeedsFood=needs

function Meals.EatWithoutHome(house)
    local stat,target=needs(house.actor,house)
    local menu=personalMenu()
    if stat and menu and canWaitForPreference(house.actor) and direct(house,stat,target,true,menuSet(menu)) then return true end
    return stat and (direct(house,stat,target,true) or require("wicker_roasting").Work(house,stat,target)
        or direct(house,stat,target,false))
end

return Meals
