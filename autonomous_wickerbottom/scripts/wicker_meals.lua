local Reasons=require("robot/reasons")
local Spend=require("robot/resource_spend")
local cooking = require("cooking")
local Kitchen = require("wicker_kitchen")
local Oracle = require("wicker_recipe_oracle")
-- Eating, and the household's view of meals. What to cook and with which
-- ingredients lives in wicker_cooking.
local Meals = {}
local Diet=require("wicker_food_policy")
local Transfer=require("wicker_food_transfer")
local needs,safeFood,hungerSeconds,gain=Diet.NeedsFood,Diet.SafeFood,Diet.HungerSeconds,Diet.PredictedGain
local plantingSeed=require("wicker_ingredients").KeepsSeed
local Hunger=require("robot/homeostasis").Hunger
local availableUnits,withdraw=Transfer.Available,Transfer.Withdraw
Meals.SafeFood,Meals.HungerSeconds,Meals.PredictedGain=safeFood,hungerSeconds,gain
Meals.SanityFood=Diet.SanityFood
Meals.KeepsSeed=plantingSeed
local function Cooking() return require("wicker_cooking") end

local function size(item)
    return item.components.stackable and item.components.stackable:StackSize() or 1
end

local function duration(actor,destination)
    local speed=actor.components.locomotor.runspeed or 6
    return math.sqrt(actor:GetDistanceSqToInst(destination))/math.max(1,speed)
end

local unlocked,canWaitForPreference=Diet.Unlocked,Diet.CanWaitForPreference
local promisedToFridge=Diet.PromisedToFridge
Meals.IsReady,Meals.PromisedToFridge=Diet.IsReady,promisedToFridge
Meals.CookRation=require("wicker_rations").CookRation
local function personalMenu() return Cooking().Menu() end

local function menuSet(dishes)
    local set={}
    for _,id in ipairs(dishes) do set[id]=true end
    return set
end
Meals.PersonalMenu=personalMenu

local emergencyFood=Diet.EmergencyFood
Meals.EmergencyFood=emergencyFood

-- A dish cooked for the player (on the player's menu but not on hers) is
-- left for the player unless she is starving.
local function forPlayer(actor,item)
    if not item:HasTag("preparedfood") or actor.components.hunger:GetPercent()<Hunger.CRITICAL then return false end
    local mine=personalMenu()
    for _,id in ipairs(mine or {}) do if id==item.prefab then return false end end
    for _,id in ipairs(Cooking().PlayerMenu() or {}) do if id==item.prefab then return true end end
    return false
end
Meals.ForPlayer=forPlayer

local function direct(house,stat,deficit,preparedOnly,wanted,emergency,carriedOnly,healGoal,collect,selected,inspect)
    local actor=house.actor
    local menu=personalMenu()
    local allowedFood=emergency and emergencyFood or stat=="sanity" and
        function(a,item) return Meals.SanityFood(a,item,house) end or safeFood
    local counts={}
    local reserveServings=house:reserved("preparedfood")
    local servings=0
    house:eachStock(function(item)
        if unlocked(item) then counts[item.prefab]=(counts[item.prefab] or 0)+size(item) end
        if reserveServings>0 and Meals.IsReady(actor,item) then servings=servings+size(item) end
    end)
    local rows=not emergency and house.context and house.context.world and {} or nil
    local best,held,bestGain,bestFresh,bestHarm
    house:eachStock(function(item,own)
        if carriedOnly and not own or wanted and not wanted[item.prefab] or not unlocked(item) or counts[item.prefab]<=Spend.Hold(house,item.prefab)
            or reserveServings>0 and servings<=reserveServings and Meals.IsReady(actor,item)
            or preparedOnly and not item:HasTag("preparedfood") or not allowedFood(actor,item)
            or own and promisedToFridge(actor,item.prefab) or not emergency and forPlayer(actor,item)
            or not house:available(item) then return end
        local owner=item.components.inventoryitem.owner
        if not own and (not owner or not house:available(owner) or actor.components.inventory:CanAcceptCount(item,1)<=0) then return end
        local e=item.components.edible
        local gain=math.min(deficit,stat=="health" and e:GetHealth(actor) or stat=="sanity" and e:GetSanity(actor) or e:GetHunger(actor))
        if gain<=0 then return end
        -- Six petals make a parasol. She ate the flowers she had picked for her
        -- mind, one health each, and the rain took 75 sanity a day (E05).
        -- Ice: 2 hunger a trip, and the trip cost as much. She walked to the
        -- ice box all day (E05).
        if stat=="hunger" and not own and not emergency and e:GetHunger(actor)<5
            and actor.components.hunger:GetPercent()>=Hunger.CRITICAL then return end
        if stat=="hunger" and not emergency and require("wicker_rations").Saved(house,item,e:GetHunger(actor)) then return end
        local fresh=Kitchen.fresh(item)
        local delivered=own and house.mealToEat==item.prefab
        local harm=emergency and math.max(0,-e:GetHealth(actor)) or 0
        if rows then
            -- Fresh jerky feeds her mind as well. It went stale in the ice
            -- box while she lived on berries and lost her sanity (E05).
            local calm=0
            if stat=="hunger" then
                local mind=actor.components.sanity
                if mind and mind.GetPercentWithPenalty and mind:GetPercentWithPenalty()<.85 and not (mind.IsLunacyMode and mind:IsLunacyMode()) then
                    calm=2*math.max(0,e:GetSanity(actor))
                end
            end
            rows[#rows+1]={item=item,held=own,gain=gain,rank=gain+calm,calms=calm>=20,fresh=fresh,delivered=delivered}
            return
        end
        if not best or harm<bestHarm or harm==bestHarm and (delivered and not held or gain>bestGain
            or gain==bestGain and (fresh<bestFresh or fresh==bestFresh and own and not held))
            and not (held and best.prefab==house.mealToEat) then
            best,held,bestGain,bestFresh,bestHarm=item,own,gain,fresh,harm
        end
    end)
    if collect then
        local preferred=menu and menuSet(menu)
        for _,r in ipairs(rows or {}) do
            r.prepared=r.item:HasTag("preparedfood")
            r.preferred=preferred and preferred[r.item.prefab]
            collect[#collect+1]=r
        end
        return
    end
    if selected then
        for _,r in ipairs(rows or {}) do
            if r.item==selected.item and r.held==selected.held then best,held=r.item,r.held end
        end
    elseif rows and #rows>0 then
        local row,status=require("robot/nutrition").Servings(house,house.context,stat,rows)
        if status=="budget" then return "continue" end
        if row then best,held=row.item,row.held end
    end
    if not best then return false end
    if inspect then return true end
    local function allowed()
        return personalMenu()==menu and best:IsValid() and unlocked(best) and allowedFood(actor,best) and availableUnits(house,best.prefab)>0
            and (house:reserved("preparedfood")==0 or not Meals.IsReady(actor,best) or Meals.ReadyServings(house)>house:reserved("preparedfood"))
            and (not held or best.components.inventoryitem:GetGrandOwner()==actor and not promisedToFridge(actor,best.prefab))
            and (healGoal and actor.components.health.currenthealth<healGoal or not healGoal and needs(actor,house)==stat)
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
        if native and not native(act) then return Reasons.Else("game_check",{food=best}) end
        if not allowed() then
            return Reasons.Say("meal_choice_changed",{food=best,wanted=stat,need_now=needs(actor,house) or "none",
                held=best:IsValid() and best.components.inventoryitem:GetGrandOwner()==actor or false})
        end
        if stat=="sanity" or stat=="health" then
            before=stat=="health" and actor.components.health.currenthealth or actor.components.sanity.current
            units=select(2,actor.components.inventory:Has(best.prefab,1))
        end
        return true
    end
    if stat=="sanity" or stat=="health" then
        a.wickerStep=stat=="health" and "EAT_HEALING_FOOD" or "EAT_SANITY_FOOD"
        a:AddSuccessAction(function()
            local after=stat=="health" and actor.components.health.currenthealth or actor.components.sanity.current
            a.wickerEffect=before~=nil and after>before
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

local function needsCampPack(h)
    local actor=h.actor
    if not h.foodSearchSince or actor.components.hunger:GetPercent()>=.60 then return false end
    local supplies=actor.components.inventory:FindItems(function(item)
        return emergencyFood(actor,item,true) and not item.components.inventoryitem.islockedinslot
    end)
    local energy=0
    for _,item in ipairs(supplies) do energy=energy+size(item)*item.components.edible:GetHunger(actor) end
    return energy<20
end

local function raidFood(actor,item)
    return safeFood(actor,item) and item.components.edible:GetHunger(actor)>=5
end

-- Observe all reachable camp lots. The home stock model cannot see these
-- chests. Recheck the same stack, current need and reserves at the chest.
local function campServing(h,packing,raid)
    local a,pit=h.actor,h.nightHearth
    if h.summerPit and h.summerPit:IsValid() and a:IsNear(h.summerPit,18) then pit=h.summerPit end
    -- A guard already warming in the yard may take a serving on the
    -- way out. Never recall one from the post, or spend the exit window.
    local function inCamp(box)
        if not raid then return pit and pit:IsValid() and a:IsNear(pit,18) end
        if not raid.warning or raid.boss or not raid.leaveBy or not raid.home
            or a.components.hunger:GetPercent()>=Hunger.CRITICAL then return false end
        local p=a:GetPosition()
        local yard=require("wicker_home_range").StorageRadius
        if p:DistSq(raid.home)>(box and yard or 18)^2 then return false end
        local state=TheWorld.state
        local left=raid.leaveBy-(state.cycles+state.time)*TUNING.TOTAL_DAY_TIME
        if not box then return left>3 end
        local q=box:GetPosition()
        return q:DistSq(raid.home)<=yard^2
            and left>3+math.sqrt(p:DistSq(q))/math.max(1,a.components.locomotor:GetRunSpeed())
    end
    if not inCamp() then return end
    local inv=a.components.inventory
    -- Pre-departure food has to be suitable for a normal meal. The
    -- emergency diet still applies to a stranded worker at camp.
    local acceptable=raid and raidFood or emergencyFood
    local function quantity(item)
        if not (item and item:IsValid() and unlocked(item) and acceptable(a,item,packing)
            and h:available(item)) then return 0 end
        local stock=math.min(3,size(item)-Spend.Hold(h,item.prefab))
        return math.min(stock,inv:CanAcceptCount(item,3)),stock>0
    end
    local p,rows=a:GetPosition(),{}
    local blocked,source
    for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,12,{"structure"},{"INLIMBO","burnt","fire"})) do
        local c=v.components.container
        if c and (v.prefab=="treasurechest" or v.prefab=="saltbox" or v:HasTag("chest") or v:HasTag("fridge"))
            and (not raid or inCamp(v)) and h:available(v) and not c:IsOpenedByOthers(a) and require("wicker_dark").WorkAccess(a,v) then
            for i=1,c:GetNumSlots() do
                local item=c:GetItemInSlot(i)
                local n,available=quantity(item)
                if raid and available and n==0 then blocked,source=item,v end
                if n>0 then
                    local e=item.components.edible
                    rows[#rows+1]={item=item,box=v,quantity=n,hunger=e:GetHunger(a),
                        sanity=e:GetSanity(a),health=e:GetHealth(a)}
                end
            end
        end
    end
    if blocked and #rows==0 then
        local function needed()
            if not source:IsValid() or not inCamp(source) or not blocked:IsValid()
                or not source.components.container or not source.components.container:GetItemSlot(blocked)
                or source.components.container:IsOpenedByOthers(a) or not h:available(source)
                or not require("wicker_dark").WorkAccess(a,source) then return false end
            local n,available=quantity(blocked)
            return available and n==0
        end
        return require("wicker_storage").ShedGear(h,needed,"food")
    end
    local plan,status=require("robot/provisions").Camp(h,rows,packing)
    if status=="budget" then return "continue" end
    if not plan then return end
    local item,box,n=plan.item,plan.entity,plan.quantity
    local function valid()
        return box:IsValid() and inCamp(box) and box.components.container
            and item:IsValid() and box.components.container:GetItemSlot(item) and quantity(item)>=n
            and (not packing or TheWorld.state.isday and needsCampPack(h))
    end
    local name=item.prefab
    return h:atContainer(box,function()
        if not valid() then return false end
        local c=box.components.container
        local _,before=inv:Has(name,1)
        local previous=size(item)
        c:MoveItemFromCountOfSlot(c:GetItemSlot(item),a,n,a)
        local left=item:IsValid() and c:GetItemSlot(item) and size(item) or 0
        return previous-left==n and select(2,inv:Has(name,1))==before+n
    end,valid,"WITHDRAW_"..name)
end

function Meals.PackCampRation(h)
    if not TheWorld.state.isday or not needsCampPack(h) then return false end
    return campServing(h,true)
end

-- Try a real serving first. Keep an in-progress recipe, its waits and
-- its harvest on the same path as her other personal meals. Only nil
-- permits a gland. During combat only food already in the pack is safe.
function Meals.TryHealingDish(h,goal,carriedOnly)
    local hp=h.actor.components.health
    local deficit=goal-hp.currenthealth
    if deficit<=0 then return end
    if direct(h,"health",deficit,true,nil,false,carriedOnly,goal) then return true end
    if not carriedOnly then return Cooking().SelfMeal(h,"health",deficit,goal) end
end

function Meals.HomeHealing(h,missing)
    local ready
    local actor=h.actor
    h:eachStock(function(item,held)
        if not held and not ready and Meals.IsReady(actor,item) and item.components.edible:GetHealth(actor)>0
            and h:available(item) and not forPlayer(actor,item) and availableUnits(h,item.prefab)>0
            and (h:reserved("preparedfood")==0 or Meals.ReadyServings(h)>h:reserved("preparedfood")) then ready=true end
    end)
    return ready or Cooking().CanHeal(h,missing)
end

-- Use the bite's selection rules, including household reserves and
-- locked slots. Exclude ingredients reserved for delivery.
function Meals.PackMeal(h,inspect)
    local hunger=h.actor.components.hunger
    return direct(h,"hunger",.75*hunger.max-hunger.current,false,nil,true,true,nil,nil,nil,inspect)
end

function Meals.EatCarriedInDanger(h)
    local a=h.actor
    if require("wicker_rations").EatCarried(h) then return true end
    if a.components.hunger:GetPercent()>=Hunger.CRITICAL then return false end
    return Meals.PackMeal(h)
end

function Meals.EatDuringPursuit(h,threat)
    local a=h.actor
    if a.components.hunger:GetPercent()>=Hunger.CRISIS or not threat or a:IsNear(threat,6) or not a:IsInLight() then return false end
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

-- Forty-eight seconds by the hearth with the Deerclops on its way, at 37% and
-- with stone fruit in the pack: she warmed herself, met it hungry, and broke
-- off at 17% while it took the mushroom planters (SV1).
Meals.BEFORE_RAID=.75
function Meals.BeforeRaid(h,raid)
    local hunger=h.actor.components.hunger
    if hunger:GetPercent()>=Meals.BEFORE_RAID-.1 then return false end
    local function edible(v)
        return v:IsValid() and unlocked(v) and raidFood(h.actor,v) and not promisedToFridge(h.actor,v.prefab)
            and not Meals.IsReady(h.actor,v)
            and v.components.edible:GetHunger(h.actor)<=hunger.max-hunger.current+5
    end
    local best
    for _,v in ipairs(h.actor.components.inventory:FindItems(edible)) do
        if not best or v.components.edible:GetHunger(h.actor)>best.components.edible:GetHunger(h.actor) then best=v end
    end
    if best then return h:inventoryAction(best,ACTIONS.EAT,function() return edible(best) end,"EAT_BEFORE_RAID") end
    return raid and hunger:GetPercent()<Hunger.CRITICAL and campServing(h,false,raid) or false
end

function Meals.CampRation(h)
    local a=h.actor
    if a.components.hunger:GetPercent()>=Hunger.CRITICAL then return false end
    if Meals.EatCarriedInDanger(h) then return true end
    if campServing(h) then return true end
    local p=a:GetPosition()
    for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,8,{"_inventoryitem"},{"INLIMBO","burnt","fire"})) do
        if not v.components.inventoryitem.owner and h:available(v) and emergencyFood(a,v)
            and require("wicker_dark").WorkAccess(a,v) and require("wicker_field_safety").SafePoint(a,v:GetPosition()) then
            if h:pickup(v,function() return v:IsValid() and emergencyFood(a,v) and require("wicker_dark").WorkAccess(a,v) end,nil,"COLLECT_CAMP_RATION") then return true end
        end
    end
    return false
end
-- Four suits, three weapons and four torches filled every slot, and the chests
-- that took gear stood in a Brightshade's reach. No food fits a full pack: she
-- starved beside a thousand stone fruit (SV1). A spare piece waits on the
-- ground while she eats.
function Meals.MakeRoom(house)
    local Storage=require("wicker_storage")
    local slots=Storage.PickRoom(house)
    if Storage.Jettison(house,slots) then return true end
    local hunger=house.actor.components.hunger
    local function hungry() return hunger:GetPercent()<Storage.SPARE_AT end
    return hungry() and Storage.ShedGear(house,hungry,"food",slots) or false
end
-- Her own meal: a ready menu dish, then cook from her menu, then any other
-- food she may eat, roasted or raw.
function Meals.Work(house)
    local actor=house.actor
    local hunger=actor.components.hunger
    -- Harsh raw food (monster meat) is cooked whenever a meal is due and a
    -- fire burns in reach, which is at night by the hearth. Waiting for
    -- starvation meant waiting for daytime, when no fire burns: in the
    -- trials of 2026-12-18 it was never cooked and five raw pieces cost 100
    -- health. Starving with a harmless meal in the pack, she eats first.
    local starving=hunger:GetPercent()<Hunger.CRITICAL
    local harmless=false
    if starving then
        house:eachStock(function(v,own)
            if own and unlocked(v) and safeFood(actor,v) and v.components.edible:GetHunger(actor)>0 then harmless=true end
        end)
    end
    if not harmless and require("wicker_roasting").Lessen(house) then return true end
    if starving and Meals.PackMeal(house) then return true end
    if not harmless and require("wicker_stolen").PantryRun(house,house.materialHome) then return true end
    local stat,deficit=needs(actor,house)
    if not stat then return false,"no meal needed",10,"meal_pot" end
    if house.context and house.context.world then
        local alternatives={}
        direct(house,stat,deficit,false,nil,nil,nil,nil,alternatives)
        local roast=require("wicker_roasting")
        roast.Work(house,stat,deficit,nil,alternatives)
        local acted,reason,delay,signal=Cooking().SelfMeal(house,stat,deficit,nil,alternatives)
        if reason=="serving" then
            if delay.fire then return roast.Work(house,stat,deficit,delay) end
            return direct(house,stat,deficit,false,nil,nil,nil,nil,nil,delay)
        end
        if acted~=nil then return acted,reason,delay,signal end
        local partial=require("wicker_partial_pot")
        local reclaim=partial.Observe(house,house.materialHome)
        if reclaim and partial.Work(house,reclaim) then return true end
        if hunger:GetPercent()<Hunger.CRITICAL and campServing(house) then return true end
        if stat=="hunger" and Meals.MakeRoom(house) then return true end
        Reasons.Lead("no_usable_food",stat,{lacking=deficit,choices=#alternatives,pot=type(reason)=="string" and reason or nil})
        return false,reason or "no meal available",15,stat=="hunger" and "meal_shortage" or "meal_pot"
    end
    local menu=personalMenu()
    if menu and direct(house,stat,deficit,true,menuSet(menu)) then return true end
    if stat=="health" and direct(house,stat,deficit,true) then return true end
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
    if stat=="hunger" and hunger:GetPercent()<Hunger.CRITICAL and (direct(house,stat,deficit,false,nil,true) or campServing(house)) then return true end
    if stat=="hunger" and Meals.MakeRoom(house) then return true end
    Reasons.Lead("no_usable_food",stat,{lacking=deficit,pot=type(blocked)=="string" and blocked or nil})
    return false,blocked or "no meal available",15,stat=="hunger" and "meal_shortage" or "meal_pot"
end

function Meals.UseHomeMenu(actor,distance)
    return personalMenu() and distance<=require("wicker_home_range").StorageRadius and canWaitForPreference(actor)
end

-- Fresh stone fruit still needed to cook a useful meal now.
function Meals.StoneIngredientGap(house,stat) return Cooking().StoneGap(house,stat) end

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
        -- Announce physical stock and the household floor. Debiting a
        -- pending action and undoing it must not look like new food.
        -- Actual meal selection still checks every resource claim.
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

Meals.Refs=Kitchen.Refs
Meals.Task=Kitchen.Task
Meals.Restore=Kitchen.Restore
Meals.NeedsFood=needs

function Meals.EatWithoutHome(house)
    local stat,target=needs(house.actor,house)
    local menu=personalMenu()
    if stat and menu and canWaitForPreference(house.actor) and direct(house,stat,target,true,menuSet(menu)) then return true end
    local result=stat and (direct(house,stat,target,true) or require("wicker_roasting").Work(house,stat,target)
        or direct(house,stat,target,false))
    if not result then Reasons.Lead(stat and "no_usable_food" or "no_meal_needed",stat or nil,{lacking=stat and target or nil,away_from_home=true}) end
    return result
end

return Meals
