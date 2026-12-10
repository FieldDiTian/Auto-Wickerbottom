local Forage=require("wicker_foraging")
local Summer={}

function Summer.Risk(actor)
    local t=actor.components.temperature
    if not t or not t.overheattemp then return false end
    local current=t:GetCurrent()
    if current>t.overheattemp then return true end
    local margin=t.overheattemp-current
    return margin<=12 and t.rate>0 and t.delta>=margin and margin/t.rate<=30
end

local function coolingStone(item,actor)
    local c=item.components
    if item.prefab~="heatrock" or not c.heater or not c.temperature then return false end
    -- Stock HeatFn refreshes the heater's thermic mode on this call.
    local heat,mult=c.heater:GetCarriedHeat(actor)
    return heat and mult>0 and c.heater:IsEndothermic() and heat<actor.components.temperature:GetCurrent()
end

local function campTarget(h)
    local actor=h.actor
    local t=actor.components.temperature
    -- A hungry resident may have to walk to a distant pantry and open it.
    -- Use the cooling still available from the lit pit before setting out.
    if h.summerCooling and h.summerPit and h.summerPit:IsValid() and actor:IsNear(h.summerPit,4)
        and actor.components.hunger:GetPercent()<.5 and (t.rate or 0)<-.2 and (t.delta or 0)<-3 then
        return math.max(t.overheattemp-45,t:GetCurrent()+t.delta+2)
    end
    -- Cool well below the heat before leaving: summer air warms her again
    -- the moment she steps away from the cold fire.
    if actor.components.hunger:GetPercent()<.40 then return t.overheattemp-30 end
    return t.overheattemp-45
end

local function keepChilling(h,stone)
    local pit=h.summerPit
    if not stone or not pit or not pit:IsValid() or not h.actor:IsNear(pit,4)
        or not pit.components.burnable:IsBurning() or h.actor.components.hunger:GetPercent()<.45
        or h.actor.components.temperature:GetCurrent()<=12 then return false end
    local t=stone.components.temperature
    return t:GetCurrent()>20 and (t.rate or 0)<-.05 and (t.delta or 0)<-2
end

local function freeFood(h,v)
    local e=v.components.edible
    local ii=v.components.inventoryitem
    if not ii or ii.islockedinslot or not e or (e.temperaturedelta or 0)>=0 or (e.temperatureduration or 0)<=0
        or (e.chill or 0)>=1 or not require("wicker_meals").SafeFood(h.actor,v) or not h:available(v) then return false end
    if h.pendingTrade and h.pendingTrade.item==v then return false end
    local n=0
    for _,id in ipairs(h.mealSearch and h.mealSearch.plan or {}) do if id==v.prefab then n=n+1 end end
    local keep=math.max(h:reserved(v.prefab),h.tripFood and h.tripFood[v.prefab] or 0,n)
    return keep==0 or (h:counts()[v.prefab] or 0)>keep
end

local function bellyActive(t)
    return t.bellytemperaturedelta and t.bellytemperaturedelta<0 and t.bellytime and t.bellytime>GetTime()+1
end

local function fridge(h,box)
    local c=box:IsValid() and box.components.container
    return c and box:HasTag("fridge") and not box:HasOneOfTags("nocool","fire","smolder","burnt")
        and not c:IsOpenedByOthers(h.actor) and h:available(box)
end

local function near(h,box)
    local a=h.actor
    local p,q=a:GetPosition(),box:GetPosition()
    local d=p:Dist(q)
    if d>20 then return false end
    q=d>2 and q+(p-q)*(2/d) or p
    if not TheWorld.Pathfinder:IsClear(p.x,0,p.z,q.x,0,q.z,a.components.locomotor.pathcaps or {}) then return false end
    local steps=math.max(1,math.ceil(p:Dist(q)/3))
    for i=1,steps do
        local mid=p+(q-p)*(i/steps)
        if not Forage.SafePoint(a,mid) or TheWorld.state.isnight and TheSim:GetLightAtPoint(mid.x,0,mid.z,.075)<.075 then return false end
    end
    return true
end

function Summer.Plan(h,home,request)
    local a=h.actor
    local t=a.components.temperature
    local risk=Summer.Risk(a)
    local atSummerBase=home and TheWorld.state.issummer and a:GetPosition():DistSq(home)<=24^2
    local campReach=home and TheWorld.state.issummer and GetTemperatureAtXZ and (a:GetPosition():DistSq(home)<=60^2 or h.summerPit and h.summerPit:IsValid() and a:GetDistanceSqToInst(h.summerPit)<=(a.components.locomotor:GetRunSpeed()*30)^2)
    local knownPit=home and TheWorld.state.issummer and h.summerPit and h.summerPit:IsValid()
    local pitDistance=knownPit and math.sqrt(a:GetDistanceSqToInst(h.summerPit)) or 0
    local returnTemp=pitDistance>60 and 40 or t.overheattemp and t.overheattemp-15
    local returning=knownPit and GetTemperatureAtXZ and pitDistance>24
        and (h.summerCooling and t:GetCurrent()>campTarget(h)
            or returnTemp and t:GetCurrent()>=returnTemp and GetTemperatureAtXZ(a:GetPosition().x,a:GetPosition().z)>=t.overheattemp)
    if not risk and not request and not atSummerBase and not campReach and not returning then return end
    local leavingWarm=atSummerBase and TheWorld.state.isday and (t:GetCurrent()>=t.overheattemp-20
        or GetTemperatureAtXZ and GetTemperatureAtXZ(home.x,home.z)>=t.overheattemp-3)
    local inv=a.components.inventory
    local delivery=h.thermalDelivery
    if delivery then
        local item,box=delivery.item,delivery.box
        if item:IsValid() and fridge(h,box) and near(h,box)
            and box.components.container:CanAcceptCount(item,1)>0 then
            if item.components.inventoryitem:GetGrandOwner()==a and not item.components.inventoryitem.islockedinslot
                and not t:IsOverheating() then
                return {kind="chill",item=item,box=box,reason="refrigerate the stored thermal stone"}
            end
        end
        if not item:IsValid() or not box:IsValid() or item.components.inventoryitem.owner~=delivery.source then
            h.thermalDelivery=nil
        end
    end
    local cold,warm,food,benefit=nil,nil,nil,0
    for _,v in ipairs(inv:FindItems(function(i) return i.prefab=="heatrock" or risk and i.components.edible end)) do
        local ii=v.components.inventoryitem
        if ii and not ii.islockedinslot then
            if v.prefab=="heatrock" then
                if coolingStone(v,a) then cold=v else warm=v end
            elseif not bellyActive(t) and freeFood(h,v) then
                local e=v.components.edible
                local strength=-e.temperaturedelta*(1-(e.chill or 0))*math.min(30,e.temperatureduration)
                if strength>benefit then food,benefit=v,strength end
            end
        end
    end
    if risk and t.rate<-.05 and (cold or bellyActive(t) or t.sheltered and t:GetCurrent()+t.delta<t.overheattemp-2) then
        return {kind="recover",reason="body temperature is falling under native cooling"}
    end
    if risk and food and t:IsOverheating() and not (cold and t.rate<0) then
        return {kind="eat",item=food,reason="eat a cooling food to relieve heat damage"}
    end
    local pit=h.summerPit
    local grounded=h.chillingAtPit
    if grounded and (not grounded:IsValid() or grounded.components.inventoryitem.owner) then
        h.chillingAtPit=nil
    elseif grounded and pit and pit:IsValid() and a:IsNear(pit,8) and a:IsNear(grounded,6)
        and coolingStone(grounded,a) and inv:CanAcceptCount(grounded,1)>0 then
        return {kind="recover_stone",box=pit,item=grounded,reason="collect the chilled stone beside the endothermic fire"}
    end
    local chilled,recharge,lowest,nearest,needsSlot,emptyFridge
    if home and (atSummerBase or risk or warm or request) then
        for _,box in ipairs(h.stores or {}) do
            if fridge(h,box) and near(h,box) then
                local c=box.components.container
                local storedStones=0
                for i=1,c:GetNumSlots() do
                    local item=c:GetItemInSlot(i)
                    if item and item.prefab=="heatrock" then storedStones=storedStones+1 end
                end
                if storedStones<2 and (not c.IsFull or not c:IsFull()) and (not emptyFridge or a:GetDistanceSqToInst(box)<a:GetDistanceSqToInst(emptyFridge)) then
                    emptyFridge=box
                end
                if (risk or request or leavingWarm) and not cold then
                    for i=1,c:GetNumSlots() do
                        local item=c:GetItemInSlot(i)
                        if item and item.prefab=="heatrock" and not item.components.inventoryitem.islockedinslot
                            and h:available(item) and coolingStone(item,a) and (risk or item.components.temperature:GetCurrent()<=10) then
                            local temp=item.components.temperature:GetCurrent()
                            if inv:CanAcceptCount(item,1)<=0 then
                                needsSlot=true
                            elseif not lowest or temp<lowest then
                                lowest,chilled=temp,{kind="take",box=box,item=item,reason="carry a chilled thermal stone"}
                            end
                        end
                    end
                end
                if warm and c:CanAcceptCount(warm,1)>0 then
                    local dist=a:GetDistanceSqToInst(box)
                    if not nearest or dist<nearest then
                        nearest,recharge=dist,{kind="chill",box=box,item=warm,reason="refrigerate the spent thermal stone"}
                    end
                end
            end
        end
    end
    if chilled or needsSlot then
        local keep=h:reserved("heatrock")
        if keep>0 and (h:counts().heatrock or 0)<=keep then needsSlot=false
        elseif chilled then return chilled end
    end
    if risk and food and not cold then return {kind="eat",item=food,reason="eat a cooling food before overheating"} end
    if recharge and (not t:IsOverheating() or needsSlot) then return recharge end
    -- A neutral stone in an ordinary chest never chills there. Use the same
    -- stock reservation and container transfer as for other household items.
    local byFire=not emptyFridge and pit and pit:IsValid() and not cold
    if atSummerBase and (emptyFridge or byFire) and not warm and not t:IsOverheating() and h.eachStock then
        local spare
        h:eachStock(function(v,held)
            if not held and v.prefab=="heatrock" and not v.components.inventoryitem.islockedinslot
                and h:available(v) and v.components.inventoryitem.owner and not v.components.inventoryitem.owner:HasTag("fridge")
                and (byFire or emptyFridge.components.container:CanAcceptCount(v,1)>0) and inv:CanAcceptCount(v,1)>0 then
                if not spare or a:GetDistanceSqToInst(v.components.inventoryitem.owner)<a:GetDistanceSqToInst(spare.components.inventoryitem.owner) then spare=v end
            end
        end)
        if spare and (h:counts().heatrock or 0)>h:reserved("heatrock") then
            if byFire then return {kind="fire_stone",item=spare,box=pit,reason="carry a thermal stone to the endothermic fire"} end
            return {kind="stage",item=spare,box=emptyFridge,reason="move a stored thermal stone to the ice box"}
        end
    end
    if warm and not h.chillingAtPit and pit and pit:IsValid() and a:IsNear(pit,3)
        and pit.components.burnable:IsBurning() and warm.components.temperature:GetCurrent()>t:GetCurrent()+5 then
        return {kind="ground_stone",box=pit,item=warm,reason="leave the hot stone beside the cold fire"}
    end
    if campReach and keepChilling(h,warm or cold) then
        return {kind="cool_stone",item=warm or cold,reason="wait for the thermal stone to cool at the endothermic fire"}
    end
    -- Walk back through short navigable legs before targeting the fuel
    -- slot. An ADDFUEL aimed across the entire settlement can never start.
    if returning and require("wicker_climate").ReturnToColdPit(h,true) then
        return {kind="return_pit",reason="return to the endothermic fire while there is time to reach camp"}
    end
    if campReach and t:GetCurrent()>(h.summerCooling and campTarget(h) or t.overheattemp-16) and (h.summerCooling or GetTemperatureAtXZ(a:GetPosition().x,a:GetPosition().z)>=t.overheattemp-3)
        and (h.summerCooling or t:GetCurrent()>=t.overheattemp-15 and t.rate>0) then
        local function needed() return t:GetCurrent()>campTarget(h) end
        local climate=require("wicker_climate")
        if climate.SeekSource(h,home,"hot",needed,require("wicker_survival").UseFuel,true) then
            return {kind="camp",reason="cool down at the summer fire before leaving"}
        end
    elseif not returning then
        h.summerCooling=nil
    end
end

function Summer.Work(h,home,plan,request,stillNeeded)
    local a=h.actor
    local inv,t=a.components.inventory,a.components.temperature
    if plan.kind=="cool_stone" then return "continue" end
    if plan.kind=="return_pit" then
        h.summerCooling=true
        local climate=require("wicker_climate")
        local cover,exposure=climate.SummerCover(h,home,true)
        if cover and climate.WearSummerCover(h,home,cover,exposure,true) then return true end
        return climate.ReturnToColdPit(h)
    end
    if plan.kind=="camp" then
        if h.summerPit and a:IsNear(h.summerPit,3) and a:IsInLight() and not t:IsOverheating()
            and a.components.hunger:GetPercent()<.26 and require("wicker_meals").CampRation(h) then return true end
        local function needed() return t:GetCurrent()>campTarget(h) and (not stillNeeded or stillNeeded()) end
        h.summerCooling=true
        local acted,resting=require("wicker_climate").SeekSource(h,home,"hot",needed,require("wicker_survival").UseFuel)
        if resting then return "continue" end
        return acted
    end
    if plan.kind=="recover" then return false,plan.reason,1,"temperature" end
    local item,box=plan.item,plan.box
    local function valid()
        if not item:IsValid() or stillNeeded and not stillNeeded() then return false end
        local again=Summer.Plan(h,home,request)
        return again and again.kind==plan.kind and again.item==item and again.box==box
    end
    if plan.kind=="ground_stone" then
        local origin=a:GetPosition()
        return h:point(origin,item,ACTIONS.DROP,valid,function()
            if item:IsValid() and not item.components.inventoryitem.owner and item:IsNear(box,5) then
                h.chillingAtPit=item
                return true
            end
        end,"COOL_STONE_AT_FIRE")
    end
    if plan.kind=="recover_stone" then
        return h:pickup(item,valid,function() h.chillingAtPit=nil end,"RECOVER_CHILLED_STONE")
    end
    if plan.kind=="fire_stone" then
        local function usable(v)
            return v==item and v:IsValid() and h:available(v) and not v.components.inventoryitem.islockedinslot
        end
        return h:fetch("heatrock",1,function()
            return box:IsValid() and not t:IsOverheating() and usable(item) and (h:counts().heatrock or 0)>h:reserved("heatrock")
        end,usable)
    end
    if plan.kind=="stage" then
        local source=item.components.inventoryitem.owner
        local function canStage()
            return (not stillNeeded or stillNeeded()) and item:IsValid() and source and source:IsValid()
                and item.components.inventoryitem.owner==source and not item.components.inventoryitem.islockedinslot
                and not t:IsOverheating() and fridge(h,box) and h:available(item)
                and box.components.container:CanAcceptCount(item,1)>0 and (h:counts().heatrock or 0)>h:reserved("heatrock")
        end
        local _,held=inv:Has("heatrock",1)
        -- Store the destination on submission. Harmless observations while the
        -- native withdrawal is in flight must not erase the promised delivery.
        h.thermalDelivery={item=item,box=box,source=source}
        return h:fetch("heatrock",held+1,canStage,function(v)return v==item end)
    end
    if plan.kind=="eat" then
        if not valid() then return false end
        local picker=a.components.playeractionpicker
        local act=h.findAction(picker:GetInventoryActions(item,false),ACTIONS.EAT) or h.findAction(picker:GetInventoryActions(item,true),ACTIONS.EAT)
        if not act then return false end
        act.wickerStep="EAT_COOLING_FOOD"
        local native=act.validfn
        act.validfn=function(action)return (not native or native(action)) and valid() end
        act:AddSuccessAction(function() act.wickerEffect=bellyActive(t) and true or false end)
        h.submit(act,function()h:failed(item)end)
        return true
    end
    return h:atContainer(box,function()
        if not valid() then return false end
        local c=box.components.container
        if plan.kind=="take" then
            local slot=c:GetItemSlot(item)
            if not slot then return false end
            c:MoveItemFromCountOfSlot(slot,a,1,a)
            return item:IsValid() and item.components.inventoryitem:GetGrandOwner()==a and coolingStone(item,a)
        end
        local src,slot=inv,inv:GetItemSlot(item)
        if not slot then src=inv:GetOverflowContainer();slot=src and src:GetItemSlot(item) end
        if not slot then return false end
        src:MoveItemFromCountOfSlot(slot,box,1,a)
        return item:IsValid() and c:GetItemSlot(item)~=nil
    end,valid,plan.kind=="take" and "TAKE_CHILLED_STONE" or "CHILL_THERMAL_STONE")
end

-- Make portable shade and a rechargeable stone while there is still
-- daylight to visit the supplies and the science station.
local function summerRecipe(h,home)
    local state=TheWorld.state
    if not home or not state.isday or not (state.issummer or state.isspring and (state.remainingdaysinseason or 99)<=3)
        or h.actor:GetPosition():DistSq(home)>26^2 or h.actor.components.hunger:GetPercent()<.55 then return false end
    local stock=h:counts()
    local know=require("wicker_knowledge")
    local shade={"eyebrellahat","umbrella","grass_umbrella","strawhat"}
    local haveShade=false
    for _,name in ipairs(shade) do
        if h:held(name) or (stock[name] or 0)>h:reserved(name) then haveShade=true;break end
    end
    if not haveShade then
        local mod=h.actor.components.builder.ingredientmod
        local torch=GetValidRecipe("torch")
        local lightReserve={}
        for _,part in ipairs(torch and torch.ingredients or {}) do
            lightReserve[part.type]=2*math.max(1,RoundBiasedUp(part.amount*mod))
        end
        for _,name in ipairs(shade) do
            local recipe=GetValidRecipe(name)
            if recipe then
                local supplied=true
                for _,ing in ipairs(recipe.ingredients) do
                    local spare=(stock[ing.type] or 0)-h:reserved(ing.type)-(lightReserve[ing.type] or 0)
                    if spare<math.max(1,RoundBiasedUp(ing.amount*mod)) then supplied=false;break end
                end
                if supplied and know.Plan(h,name) then return name end
            end
        end
    end
    if (stock.heatrock or 0)>h:reserved("heatrock") or (stock.rocks or 0)-h:reserved("rocks")<10 then return end
    local canChill=h.summerPit and h.summerPit:IsValid()
    if not canChill then
        for _,box in ipairs(h.stores or {}) do
            if fridge(h,box) and not box.components.container:IsFull() then canChill=true;break end
        end
    end
    if canChill and know.Plan(h,"heatrock") then return "heatrock" end
end

function Summer.Install(survival)
    local base=survival._wickerBeforeSummer or {reason=survival.PreparationReason,work=survival.Prepare,emergency=survival.Emergency}
    survival._wickerBeforeSummer=base
    local function coolingNow(h,home)
        local t=h.actor.components.temperature
        if home and TheWorld.state.issummer and t.overheattemp and t.rate
            and (Summer.Risk(h.actor) or h.summerCooling or h.summerPit and t:GetCurrent()>=40) then
            return Summer.Plan(h,home)
        end
    end
    survival.PreparationReason=function(h,home)
        require("wicker_climate").RememberSummerPit(h,home)
        local cooling=coolingNow(h,home)
        if cooling then return cooling.reason,true end
        if survival.HomeLampDue(h,home) then return "take the lantern or miner hat from home before dark",true end
        if survival.DuskTorch(h) then return "make a torch from the pack before dark",true end
        if home and survival.DayTorch(h) and h.actor.components.hunger:GetPercent()>=.18 then return "save the lit torch for nightfall",true end
        if survival.TorchStock(h,home) then return "pack grass and twigs for two emergency torches",true end
        if survival.NeedsNightSupplies(h,home) then return "insufficient light for the return trip",true end
        if survival.HomeFirepit(h,home) then return "build a permanent hearth near the pantry",true end
        if require("wicker_climate").SummerCover(h,home) then return "prepare summer shade",true end
        local plan=Summer.Plan(h,home)
        if plan then return plan.reason,true end
        local recipe=summerRecipe(h,home)
        if recipe then return "prepare "..recipe.." for summer heat",true end
        if require("wicker_rations").HomePack(h,home) then return "pack food for half a day before leaving the pantry",true end
        if require("wicker_climate").CampWood(h,home) then return "pack wood for the next cold or dark spell",true end
        if require("wicker_climate").WinterAxe(h,home) then return "carry an axe for winter firewood",true end
        if survival.BackupLamp(h,home) then return "make a spare torch while daylight and supplies are available",true end
        if survival.FireKit(h,home) then return "prebuild a seasonal fire for the next trip",true end
        return base.reason(h,home)
    end
    survival.Prepare=function(h,home,requiredLight,requiredClimate)
        local climate=require("wicker_climate")
        local cooling=coolingNow(h,home)
        if cooling then return Summer.Work(h,home,cooling) end
        if survival.TakeHomeLamp(h,home) then return true end
        if survival.DuskTorch(h) and require("wicker_knowledge").Craft(h,"torch",true) then return true end
        local torch=home and survival.DayTorch(h)
        if torch and h.actor.components.hunger:GetPercent()<.18 then torch=nil end
        if torch and h:inventoryAction(torch,ACTIONS.UNEQUIP,function() return survival.DayTorch(h)==torch end,"STOW_DAY_TORCH") then return true end
        local material,amount=survival.TorchStock(h,home)
        if material and h:fetch(material,amount,function()
            return survival.TorchStock(h,home)==material
        end) then return true end
        if home and h.nightHearth and h.nightHearth:IsValid() and h.actor:IsNear(h.nightHearth,5) and h.actor:IsInLight() then
            local meals=require("wicker_meals")
            local hp=h.actor.components.hunger:GetPercent()
            if hp<.26 and meals.CampRation(h) then return true end
            if TheWorld.state.isday and meals.PackCampRation(h) then return true end
        end
        if survival.NeedsNightSupplies(h,home) then
            local sheltered=climate.CampNightFire(h,home,survival)
            if sheltered then return sheltered end
        elseif not requiredLight then
            if survival.BuildHomeFirepit(h,home) then return true end
            local gear,request=climate.SummerCover(h,home)
            if gear then return climate.WearSummerCover(h,home,gear,request) end
            local plan=Summer.Plan(h,home)
            if plan then return Summer.Work(h,home,plan) end
            local recipe=summerRecipe(h,home)
            if recipe then
                return require("wicker_knowledge").Craft(h,recipe,false,function() return summerRecipe(h,home)==recipe end)
            end
            local rations=require("wicker_rations")
            local food=rations.HomePack(h,home)
            if food then return rations.Work(h,food) end
            local wood,fuel=climate.CampWood(h,home)
            if wood and h:fetch(fuel,wood,function()
                local _,needed=climate.CampWood(h,home)
                return needed==fuel
            end) then return true end
            local axe=climate.WinterAxe(h,home)
            if axe then
                local function needed() return climate.WinterAxe(h,home)==axe end
                if axe=="craft" then return h:craft("axe",needed) end
                return h:fetch(axe,1,needed)
            end
            if survival.MakeBackupLamp(h,home) then return true end
            if survival.PackFireKit(h,home) then return true end
        end
        return base.work(h,home,requiredLight,requiredClimate)
    end
    survival.Emergency=function(h,why,threat,home)
        if why=="hot" and home and TheWorld.state.issummer then h.summerCooling=true end
        if why=="dark" then
            -- A burning pit can leave the actor in the dark at its edge.
            -- Try actual light, gear and carried fuel before a camp approach.
            local acted,reason,delay,signal=base.emergency(h,why,threat,home)
            if acted or signal~="dark_light" then return acted,reason,delay,signal end
            if survival.NeedsNightSupplies(h,home) then
                local sheltered=require("wicker_climate").CampNightFire(h,home,survival)
                if sheltered then return sheltered end
            end
            return false,reason,delay,signal
        end
        if why=="hot" then
            local plan=Summer.Plan(h,home)
            if plan then
                local acted,reason,delay,signal=Summer.Work(h,home,plan)
                if acted or signal then return acted,reason,delay,signal end
            end
        end
        return base.emergency(h,why,threat,home)
    end
end

return Summer
