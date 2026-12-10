local cooking = require("cooking")
local Kitchen = require("wicker_kitchen")
local SanityNeed = require("wicker_sanity_need")
local Meals = {}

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

local function personalMenu()
    local resident=TheWorld and TheWorld.components and TheWorld.components.wicker_survivor
    local dishes=resident and resident.preferredDishes
    return dishes and #dishes>0 and dishes or nil
end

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

local function older(a,b)
    if a.fresh~=b.fresh then return a.fresh<b.fresh end
    if a.carried~=b.carried then return a.carried end
    if a.travel~=b.travel then return a.travel<b.travel end
    return a.item.GUID<b.item.GUID
end

local function reserved(house,id,ration)
    local keep=house:reserved(id)
    local cargo=ration and ration.cargo
    return cargo and cargo.prefab==id and math.max(keep,cargo.keep) or keep
end

local function stock(house,ration,team,pots)
    local types,counts,ready={}, {},0
    local actor=house.actor
    local toPot={}
    house:eachStock(function(item,carried)
        if not unlocked(item) then return end
        local id,n=item.prefab,size(item)
        counts[id]=(counts[id] or 0)+n
        if Meals.IsReady(house.actor,item) then ready=ready+n end
        if not cooking.IsCookingIngredient(id) then return end
        local owner=item.components.inventoryitem.owner
        if not carried and (not owner or not house:available(owner)) then return end
        local p=item.components.perishable
        local travel=carried and 0 or Kitchen.SourceTime(house,owner,duration(house.actor,owner))
        local heldRate,sourceRate,life,remaining
        if p and p.perishtime and p.perishtime>0 and p.perishremainingtime then
            local rate=require("wicker_rations").PerishRate
            heldRate=rate(actor,item,carried and owner or actor)
            sourceRate=carried and heldRate or rate(actor,item,owner)
            life,remaining=p.perishtime,p.perishremainingtime
            -- Exclude a dying stack before taking the four oldest usable
            -- units. A newer stack of the same ingredient can still qualify.
            local origin=carried and actor or owner
            if not toPot[origin] then
                local nearest
                for _,pot in ipairs(pots or {}) do
                    local seconds=math.sqrt(origin:GetDistanceSqToInst(pot))/math.max(1,actor.components.locomotor:GetRunSpeed())
                    nearest=math.min(nearest or seconds,seconds)
                end
                toPot[origin]=(nearest or 0)+1
            end
            if remaining<=travel*sourceRate+toPot[origin]*heldRate then return end
        end
        local v=types[id]
        if not v then v={name=id,units={},bias=team and Kitchen.TeamIngredientBias(house,id) or 0}; types[id]=v end
        local fresh=Kitchen.fresh(item)
        local record={item=item,source=owner,count=n,carried=carried,travel=travel,fresh=fresh,perishable=p~=nil,risk=1-fresh+v.bias}
        record.life,record.remaining,record.heldRate,record.sourceRate=life,remaining,heldRate,sourceRate
        local kept=ration and ration.cargo and item==ration.cargo.item and 1 or 0
        v.available=(v.available or 0)+n-kept
        if carried then v.carried=(v.carried or 0)+n-kept end
        for i=1,math.min(n-kept,4) do v.units[#v.units+1]=record end
    end)
    local list={}
    for id,v in pairs(types) do
        local count=math.min(4,#v.units,counts[id]-reserved(house,id,ration))
        if count>0 then
            v.available=math.min(v.available,counts[id]-reserved(house,id,ration))
            table.sort(v.units,older)
            for i=#v.units,count+1,-1 do v.units[i]=nil end
            list[#list+1]=v
        else types[id]=nil end
    end
    table.sort(list,function(a,b)
        local wa,wb=a.units[1].risk,b.units[1].risk
        if wa==wb then return a.name<b.name end
        return wa>wb
    end)
    return list,types,counts,ready
end

Meals.IngredientStock=stock

local function availableUnits(house,name,ration)
    local count=0
    house:eachStock(function(item)
        if item.prefab==name and unlocked(item) then count=count+size(item) end
    end)
    return count-reserved(house,name,ration)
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
            or own and promisedToFridge(actor,item.prefab)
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

local function result(house,pot,outcomes,rows,stat,approach,deadline,selfMeal,planning,ration,advance,wanted)
    local actor=house.actor
    if #outcomes==0 then return end
    local perishable,sum,consumed=0,0,0
    for _,u in ipairs(rows) do
        if u.perishable then
            local fresh=u.fresh
            if planning and u.life then
                local chilled=math.min(approach,u.travel)
                fresh=math.min(1,(u.remaining-chilled*u.sourceRate-(approach-chilled+1)*u.heldRate)/u.life)
                if fresh<=0 then return end
            end
            perishable,sum=perishable+1,sum+fresh
        end
        if ration then consumed=consumed+ration.unitHunger(actor,u.item,ration.seconds,false) end
    end
    local fresh=perishable==0 and 1 or sum/perishable
    local stew=pot.components.stewer
    if not stew.keepspoilage then fresh=.5+.5*fresh end
    local least,longest=math.huge,0
    for _,r in ipairs(outcomes) do
        if wanted and not wanted[r.name] then return end
        if advance and (r.stacksize or 1)~=1 then return end
        local amount=deliveryGain(house,r,stat,fresh,ration)
        if amount and ration then
            amount=amount*(actor.components.eater.hungerabsorption or 1)*(r.stacksize or 1)-consumed
        end
        if not amount or amount<=0 then return end
        least=math.min(least,amount)
        local raw=(r.cooktime or 1)*TUNING.BASE_COOK_TIME*stew.cooktimemult
        local estimate=approach+Kitchen.FinishTime(house,pot,raw,selfMeal)
        if selfMeal and planning then estimate=Kitchen.MealTime(house,r.name,estimate) end
        longest=math.max(longest,estimate)
    end
    local seconds=longest
    if seconds+(wanted and 10 or 0)>=deadline then return end
    return least,seconds
end

-- Explore batches in order of the oldest ingredients they can still use.
-- Once the best remaining branch cannot save more perishable food, a complete
-- adequate meal can start immediately while lower-value combinations stay untested.
local function search(house,pot,list,stat,target,selfMeal,ration,advance,wanted)
    local actor=house.actor
    return coroutine.create(function()
        local queue,best,bestGain,bestWaste,bestTime={},nil,0,-1,math.huge
        local potTravel,deadline=duration(actor,pot),hungerSeconds(actor)
        local function earlier(a,b)
            return a.bound>b.bound or a.bound==b.bound and a.depth>b.depth
        end
        local function push(node)
            local i=#queue+1
            while i>1 do
                local parent=math.floor(i/2)
                if not earlier(node,queue[parent]) then break end
                queue[i],i=queue[parent],parent
            end
            queue[i]=node
        end
        local function pop()
            local root,last=queue[1],table.remove(queue)
            if #queue>0 then
                local i=1
                while i*2<=#queue do
                    local child=i*2
                    if queue[child+1] and earlier(queue[child+1],queue[child]) then child=child+1 end
                    if not earlier(queue[child],last) then break end
                    queue[i],i=queue[child],child
                end
                queue[i]=last
            end
            return root
        end
        -- Each row holds at most four sorted units. Only the best remaining
        -- four units across rows can contribute to a batch.
        local function bound(first,used,remaining,waste)
            local risks={}
            for i=first,#list do
                for j=i==first and used+1 or 1,#list[i].units do
                    local risk=list[i].units[j].risk
                    if #risks==remaining and risk<=risks[remaining] then break end
                    local k=math.min(remaining,#risks+1)
                    while k>1 and risks[k-1]<risk do risks[k]=risks[k-1]; k=k-1 end
                    risks[k]=risk
                end
                if #risks==remaining and list[i+1] and list[i+1].units[1].risk<=risks[remaining] then break end
            end
            if #risks<remaining then return end
            for _,risk in ipairs(risks) do waste=waste+risk end
            return waste
        end
        local initial=bound(1,0,4,0)
        if initial then push({first=1,used=0,depth=0,waste=0,bound=initial}) end
        local visits,recipes=0,0
        while #queue>0 do
            local node=pop()
            if bestGain>=target and node.bound<=bestWaste+1e-8 then break end
            if node.depth==4 then
                local batch,rows,sources={}, {},{}
                local travel=potTravel
                local part=node
                for depth=4,1,-1 do
                    local entry=list[part.first]
                    local u=entry.units[part.used]
                    batch[depth],rows[depth]=entry.name,u
                    if not u.carried and not sources[u.source] then
                        sources[u.source]=true
                        travel=travel+2*u.travel
                    end
                    part=part.parent
                end
                local amount,seconds=result(house,pot,Kitchen.outcomes(pot.prefab,batch),rows,stat,travel,deadline,selfMeal,true,ration,advance,wanted)
                local score=amount and math.min(target,amount)
                if score and (score>bestGain or score==bestGain and
                    (node.waste>bestWaste or node.waste==bestWaste and seconds<bestTime)) then
                    best,bestGain,bestWaste,bestTime=batch,score,node.waste,seconds
                end
                recipes=recipes+1
            else
                for i=node.first,#list do
                    local used=i==node.first and node.used+1 or 1
                    local u=list[i].units[used]
                    if u then
                        local depth,waste=node.depth+1,node.waste+u.risk
                        local maximum=depth==4 and waste or bound(i,used,4-depth,waste)
                        if maximum then push({first=i,used=used,depth=depth,waste=waste,bound=maximum,parent=node}) end
                    end
                end
            end
            visits=visits+1
            if recipes>=48 or visits>=96 then
                local optimal=not queue[1] or queue[1].bound<=bestWaste+1e-8
                coroutine.yield(best,bestGain,bestWaste,bestTime,optimal)
                visits,recipes=0,0
            end
        end
        return best,bestGain,bestWaste,bestTime,true
    end)
end

function Meals.IsCooker(actor,pot)
    return pot.components.stewer and pot.components.container and cooking.recipes[pot.prefab]
        and pot.components.container:GetNumSlots()==4 and (not pot:HasTag("mastercookware") or actor:HasTag("masterchef"))
end

local function free(actor,pot)
    local c,stew=pot.components.container,pot.components.stewer
    return not stew:IsDone() and not stew:IsCooking() and c:IsEmpty() and not c:IsOpenedByOthers(actor)
end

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

local function teamBatch(house,ready)
    ready=ready or Meals.ReadyServings(house)
    local goal=house:target("preparedfood",2)
    if ready>=goal then Kitchen.TeamSupplied(house); return end
    local total=ready
    for _,pot in ipairs(house.nearby or {}) do total=total+Meals.PendingServings(house,pot) end
    if total<goal then return "regular" end
    if total==goal and Kitchen.AdvanceTeamMeal(house,goal) then return "advance" end
end

local function pots(house,stat,ration,wanted)
    local actor=house.actor
    local menu=personalMenu()
    local order,receipts=fridgeOrder(actor)
    local freePots,pending,has={},nil,false
    for _,v in ipairs(house.nearby or {}) do
        if Meals.IsCooker(actor,v) then
            has=true
            local st,c=v.components.stewer,v.components.container
            local receipt=receipts and receipts[tostring(v.GUID)]
            if not (receipt and receipt.orderId==order.id) and house:available(v) and not c:IsOpenedByOthers(actor) then
                if free(actor,v) then freePots[#freePots+1]=v
                elseif st.product and st.product~="beefalofeed" and (not wanted or wanted[st.product]) then
                    local r=cooking.GetRecipe(v.prefab,st.product)
                    local benefit=potGain(house,st,r,stat,ration)
                    if benefit and benefit>0 then
                        if st:IsDone() and house:canReceive(st.product) then
                            local expected=st.product
                            local inv=actor.components.inventory
                            local _,before=inv:Has(expected,1)
                            if house:action(v,ACTIONS.HARVEST,nil,function()
                                return v:IsValid() and st:IsDone() and st.product==expected and not c:IsOpenedByOthers(actor)
                                    and (not wanted or personalMenu()==menu)
                                    and (not ration or ration.needed() and (potGain(house,st,r,stat,ration) or 0)>0)
                            end,function()
                                local _,after=inv:Has(expected,1)
                                if after<=before then return false end
                                if ration then
                                    local serving=inv:FindItem(function(item) return item.prefab==expected end)
                                    if serving then
                                        local perish,edible=serving.components.perishable,serving.components.edible
                                        if perish and perish.perishtime then
                                            house.rationShelfLife=house.rationShelfLife or {}
                                            house.rationShelfLife[expected]=perish.perishtime
                                        end
                                        if not edible or not actor.components.eater:PrefersToEat(serving) or
                                            Kitchen.fresh(serving)>=TUNING.PERISH_FRESH and
                                            (not safeFood(actor,serving) or edible:GetHunger(actor)<=0) then
                                            -- Modded product stats can disagree with the cookbook entry.
                                            house.rejectedRations=house.rejectedRations or {}
                                            house.rejectedRations[expected]=true
                                        end
                                    end
                                end
                                if stat then house.mealToEat=expected end
                                return true
                            end) then return nil,nil,has,true end
                        end
                        if st:IsCooking() or st:IsDone() and (not wanted or house:canReceive(st.product)) then
                            local wait=st:IsCooking() and st:GetTimeToCook() or 3
                            pending=math.min(pending or math.huge,wait)
                        end
                    end
                end
            end
        end
    end
    table.sort(freePots,function(a,b)
        local da=Kitchen.PotCost(house,a,duration(actor,a),stat~=nil)
        local db=Kitchen.PotCost(house,b,duration(actor,b),stat~=nil)
        return da==db and a.GUID<b.GUID or da<db
    end)
    return freePots,pending,has,false
end

local function requirements(batch)
    local needed={}
    for _,id in ipairs(batch) do needed[id]=(needed[id] or 0)+1 end
    return needed
end

local function prepare(house,job,types,pot,stat,target,ration)
    local actor=house.actor
    local needed=requirements(job.plan)
    Kitchen.Preparing(house,job,ration and "ration" or stat)
    local function stillNeeded()
        if not pot:IsValid() or not house:available(pot) or not free(actor,pot) then return false end
        if stat and (personalMenu()~=job.menu or job.wanted and not canWaitForPreference(actor)) then return false end
        if ration then
            if not ration.needed() then return false end
            for _,v in ipairs(house.nearby or {}) do
                local st=v:IsValid() and v.components.stewer
                if st and st.product and Meals.IsCooker(actor,v) and (st:IsCooking() or st:IsDone())
                    and not v.components.container:IsOpenedByOthers(actor)
                    and (potGain(house,st,cooking.GetRecipe(v.prefab,st.product),"hunger",ration) or 0)>0 then return false end
            end
            return true
        end
        local now=needs(actor,house)
        if now~=stat then return false end
        if not stat and teamBatch(house)~=job.teamBatch then return false end
        return true
    end
    for _,id in ipairs(job.plan) do
        local n=needed[id]
        local entry=types[id]
        if not entry or #entry.units<n then house.mealSearch=nil; return false,"meal ingredients changed",1,"meal_pot" end
        local _,held=actor.components.inventory:Has(id,n)
        for k=1,n do
            local u=entry.units[k]
            if not u.carried and ((job.fetched[id] or 0)<n or held<n) then
                local function remaining()
                    local _,now=actor.components.inventory:Has(id,n)
                    -- Never withdraw fresh replacements beyond the shortfall.
                    local _,latest=stock(house,ration,nil,{pot})
                    local e=latest[id]
                    if not e or #e.units<n then return 0 end
                    local matching=0
                    for index=1,n do if e.units[index].item==u.item then matching=matching+1 end end
                    return math.min(matching,math.max(n-now,n-(job.fetched[id] or 0)))
                end
                if withdraw(house,u.item,remaining,stillNeeded,function(taken)
                    job.fetched[id]=(job.fetched[id] or 0)+taken
                end) then return true end
            end
        end
        if held<n then house.mealSearch=nil; return false,"meal ingredients unavailable",2,"meal_pot" end
    end
    local function allowed()
        if not stillNeeded() then return false end
        for id,n in pairs(needed) do
            if not actor.components.inventory:Has(id,n) or availableUnits(house,id,ration)<n then return false end
        end
        return true
    end
    return house:atContainer(pot,function()
        house.mealSearch=nil
        local ingredients={}
        local cooked=Kitchen.cook(actor,pot,job.plan,function(outcomes,items)
            local currentStat=needs(actor,house)
            if ration and not ration.needed() or not ration and currentStat~=stat then return false end
            if not ration and not stat and teamBatch(house)~=job.teamBatch then return false end
            for id in pairs(needed) do if availableUnits(house,id,ration)<0 then return false end end
            local rows={}
            for i,item in ipairs(items) do
                rows[i]={item=item,perishable=item.components.perishable~=nil,fresh=Kitchen.fresh(item)}
                ingredients[i]={name=item.prefab,freshness=rows[i].fresh}
            end
            local amount=result(house,pot,outcomes,rows,stat or "hunger",0,hungerSeconds(actor),stat~=nil,false,ration,job.advance,job.wanted)
            return amount~=nil and amount>=math.min(job.expected or 0,target)
        end,ration and ration.cargo and ration.cargo.item)
        if cooked then Kitchen.Started(house,job,pot,ingredients) end
        return cooked
    end,allowed,"COOK")
end

local function work(house,ration,wanted)
    local actor=house.actor
    local stat,target=needs(actor,house)
    if ration then stat,target=nil,ration.missing end
    if stat and direct(house,stat,target,true,wanted) then return true end
    if not wanted and stat=="sanity" and (direct(house,stat,target,false) or require("wicker_roasting").Work(house,stat,target)) then return true end
    local empty,pending,has,harvesting=pots(house,stat,ration,wanted)
    if harvesting then return true end
    local list,types,_,ready=stock(house,ration,not stat and not ration,empty)
    if ration and pending then return false,"travel ration cooking or awaiting collection",math.max(1,pending),"meal_pot" end
    local mode=not ration and not stat and teamBatch(house,ready) or nil
    if not ration and not stat and not mode then
        if pending then return false,"team meals cooking",math.max(1,pending),"meal_pot" end
        return false,"team meal stock sufficient",20,"meal_pot"
    end
    if stat and pending and pending+(wanted and 10 or 4)<hungerSeconds(actor) then
        if not wanted and pending>8 and direct(house,stat,target,false) then return true end
        local wait=wanted and math.min(5,pending) or pending
        return false,"meal cooking",math.max(1,wait),"meal_pot"
    end
    if #empty==0 then
        if wanted then return nil end
        if stat and require("wicker_roasting").Work(house,stat,target) then return true end
        if stat and direct(house,stat,target,false) then return true end
        -- A hungry actor can recover the only usable pot before searching
        -- farther afield. Rebuild the meal plan from the returned real stock.
        local partial=require("wicker_partial_pot")
        local reclaim=partial.Observe(house,house.materialHome)
        if reclaim and partial.Work(house,reclaim) then return true end
        return false,has and "no free crock pot" or "no crock pot",has and Kitchen.WaitForPot(house,stat~=nil) or 10,
            stat=="hunger" and "meal_shortage" or "meal_pot"
    end
    local priority=stat or "hunger"
    if not ration and not stat then target=25 end
    -- Search once for each available cooker's loaded recipes. Another player
    -- taking a pot only invalidates the work that actually requires that cooker.
    local byType,choices={},{}
    for _,v in ipairs(empty) do
        local id=v.prefab.."@"..v.components.stewer.cooktimemult
        if not byType[id] then byType[id]=v; choices[#choices+1]=id end
    end
    table.sort(choices)
    local intent=ration and "ration" or stat or "team"
    local tokens={intent,math.ceil(target/5),table.concat(choices,",")}
    local menu=stat and personalMenu() or nil
    if wanted then tokens[#tokens+1]=table.concat(menu,",") end
    if mode then tokens[#tokens+1]=mode end
    if ration then tokens[#tokens+1]=math.ceil(ration.seconds*ration.perishRate) end
    for _,id in ipairs(choices) do tokens[#tokens+1]=byType[id].GUID end
    for _,v in ipairs(list) do
        local state={v.name}
        if mode then state[#state+1]=math.floor(1000*v.bias) end
        for _,u in ipairs(v.units) do state[#state+1]=math.floor(u.fresh*20) end
        tokens[#tokens+1]=table.concat(state,"=")
    end
    local key=table.concat(tokens,"/")
    if wanted and house.unavailableDietKey==key then return nil end
    local job=house.mealSearch
    if job and job.plan and job.intent==intent and job.menu==menu and (job.wanted~=nil)==(wanted~=nil)
        and job.teamBatch==mode and byType[job.cooker] and (not ration or job.horizon==tokens[4]) then
        return prepare(house,job,types,byType[job.cooker],stat,target,ration)
    end
    if not job or key~=job.key or job.menu~=menu then
        job={key=key,intent=intent,horizon=ration and tokens[4],teamBatch=mode,advance=mode=="advance",threads={},fetched={},index=1}
        job.wanted,job.menu=wanted,menu
        for _,id in ipairs(choices) do job.threads[id]=search(house,byType[id],list,priority,target,stat~=nil,ration,job.advance,wanted) end
        house.mealSearch=job
    end
    local budget=math.min(4,#choices*2)
    for i=1,budget do
        local id=choices[job.index]
        local thread=job.threads[id]
        job.index=job.index%#choices+1
        if coroutine.status(thread)~="dead" then
            local ok,batch,score,waste,seconds,optimal=coroutine.resume(thread)
            if not ok then error(batch) end
            if batch then
                local f=job.fallback
                if not f or score>f.score or score==f.score and (waste>f.waste or waste==f.waste and seconds<f.seconds) then
                    job.fallback={cooker=id,plan=batch,score=score,waste=waste,seconds=seconds}
                end
                if score>=target and (not stat or optimal or hungerSeconds(actor)<seconds+15) then
                    job.plan,job.cooker,job.expected=batch,id,score
                    break
                end
            end
        end
    end
    if not job.plan then
        local running=false
        for _,thread in pairs(job.threads) do if coroutine.status(thread)~="dead" then running=true end end
        if running then
            if stat and hungerSeconds(actor)<30 and direct(house,stat,target,false) then return true end
            return false,"evaluating meal ingredients",.5,"meal_pot"
        end
        local f=job.fallback
        if f then job.plan,job.cooker,job.expected=f.plan,f.cooker,f.score end
    end
    if job.plan then return prepare(house,job,types,byType[job.cooker],stat,target,ration) end
    if wanted then house.unavailableDietKey=key; return nil end
    if stat and require("wicker_roasting").Work(house,stat,target) then return true end
    if stat and direct(house,stat,target,false) then return true end
    return false,"no useful four-ingredient meal",15,stat=="hunger" and "meal_shortage" or "meal_pot"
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

function Meals.Work(house)
    local hunger=house.actor.components.hunger
    if hunger:GetPercent()<.26 and direct(house,"hunger",.75*hunger.max-hunger.current,false,nil,true,true) then return true end
    local menu=personalMenu()
    if menu and needs(house.actor,house) and canWaitForPreference(house.actor) then
        local action,reason,wait,signal=work(house,nil,menuSet(menu))
        if action~=nil then return action,reason,wait,signal end
    end
    local acted,reason,delay,signal=work(house)
    if not acted and signal=="meal_shortage" and house.actor.components.hunger:GetPercent()<.26 then
        local stat,deficit=needs(house.actor,house)
        if stat=="hunger" and (direct(house,stat,deficit,false,nil,true) or campServing(house)) then return true end
    end
    return acted,reason,delay,signal
end

function Meals.UseHomeMenu(actor,distance)
    return personalMenu() and distance<=require("wicker_storage").RADIUS and canWaitForPreference(actor)
end

-- Reuse exactly the kitchen's four-slot search for one currently useful
-- meal. Try the real pantry first, then one to four newly cracked vegetables.
-- Hypothetical units never enter the inventory or the cooker.
function Meals.StoneIngredientGap(house,stat)
    local raw="rock_avocado_fruit_ripe"
    if not cooking.IsCookingIngredient(raw) then return 0 end
    local actor=house.actor
    local pots,closest,pending={}, {},0
    for _,v in ipairs(house.nearby or {}) do
        if v:IsValid() and Meals.IsCooker(actor,v) then
            pending=pending+Meals.PendingServings(house,v)
            if house:available(v) and free(actor,v) then
                local id=v.prefab.."/"..v.components.stewer.cooktimemult
                if not closest[id] or actor:GetDistanceSqToInst(v)<actor:GetDistanceSqToInst(closest[id]) then closest[id]=v end
            end
        end
    end
    for _,v in pairs(closest) do pots[#pots+1]=v end
    if #pots==0 or stat and pending>0 then return 0 end
    table.sort(pots,function(a,b)return a.GUID<b.GUID end)
    local list,types,_,ready=stock(house,nil,false,pots)
    if not stat and ready+pending>=house:target("preparedfood",2) then return 0 end
    local key={stat or "team",math.min(60,math.floor(hungerSeconds(actor)/5))}
    for _,v in ipairs(pots) do key[#key+1]=v.GUID end
    for _,row in ipairs(list) do
        key[#key+1]=row.name
        for _,u in ipairs(row.units) do key[#key+1]=u.item.GUID.."."..math.floor(u.fresh*20) end
    end
    local signature=table.concat(key,"/")
    local job=house.stoneMealSearch
    if not job or job.key~=signature then
        job={key=signature}
        house.stoneMealSearch=job
        job.thread=coroutine.create(function()
            local actual=types[raw]
            local count=actual and #actual.units or 0
            for extra=0,4-count do
                if extra>0 then
                    if not actual then actual={name=raw,units={}};list[#list+1]=actual end
                    actual.units[#actual.units+1]={carried=true,fresh=1,perishable=true,risk=0,travel=0}
                end
                for _,pot in ipairs(pots) do
                    local thread=search(house,pot,list,stat or "hunger",1,stat~=nil)
                    repeat
                        local ok,batch=coroutine.resume(thread)
                        if not ok then error(batch) end
                        if batch then return extra end
                        if coroutine.status(thread)~="dead" then coroutine.yield() end
                    until coroutine.status(thread)=="dead"
                end
            end
            return 0
        end)
    end
    if job.gap~=nil then return job.gap end
    if job.at~=GetTime() then
        job.at=GetTime()
        local ok,gap=coroutine.resume(job.thread)
        if not ok then error(gap) end
        if gap~=nil then job.gap=gap;job.thread=nil end
    end
    return job.gap or 0
end

function Meals.CookRation(house,missingHunger,seconds,stillNeeded,cargo)
    if missingHunger<=0 or not stillNeeded() then return false,"travel rations sufficient" end
    local pack=require("wicker_rations")
    local ration={missing=missingHunger,seconds=math.max(0,seconds),needed=stillNeeded,cargo=cargo,
        perishRate=pack.PerishRate(house.actor,nil),unitHunger=pack.UnitHunger}
    return work(house,ration)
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
    if not home or not house.mealAnyPot or house.mealFreePot then return end
    -- The scheduler can do other base work while all pots are occupied.
    -- Observe demand here, including periods in which cooking never gets a turn.
    local supplies,ready,ingredients={},0,0
    house:eachStock(function(item)
        if Meals.IsReady(house.actor,item) then ready=ready+size(item) end
        if unlocked(item) and cooking.IsCookingIngredient(item.prefab) then
            supplies[item.prefab]=(supplies[item.prefab] or 0)+size(item)
        end
    end)
    for id,n in pairs(supplies) do ingredients=ingredients+math.max(0,n-house:reserved(id)) end
    Kitchen.TeamWait(house,ingredients>=4 and teamBatch(house,ready)~=nil)
end
function Meals.Estimate(house,id,default,observation)
    if id~="self_meal" and id~="team_meal" then return default end
    local travel
    if id=="self_meal" and observation and observation.counts and (observation.counts.preparedfood or 0)>0 then
        house:eachStock(function(item,own)
            if not Meals.IsReady(house.actor,item) or (observation.counts[item.prefab] or 0)<=house:reserved(item.prefab) then return end
            local e=item.components.edible
            if observation.need=="health" and e:GetHealth(house.actor)<=0
                or observation.need=="sanity" and e:GetSanity(house.actor)<=0 then return end
            local store=item.components.inventoryitem.owner
            if own then travel=0
            elseif store and house:available(store) then
                travel=math.min(travel or math.huge,Kitchen.SourceTime(house,store,duration(house.actor,store)))
            end
        end)
    end
    return Kitchen.Estimate(house,id,default,travel)
end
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
