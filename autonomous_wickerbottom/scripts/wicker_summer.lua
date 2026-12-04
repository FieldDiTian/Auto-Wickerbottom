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
    if not risk and not request and not (home and TheWorld.state.issummer and a:GetPosition():DistSq(home)<=24^2) then return end
    local inv=a.components.inventory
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
    if risk and t.rate<-.05 and (cold or bellyActive(t) or t.sheltered) then
        return {kind="recover",reason="body temperature is falling under native cooling"}
    end
    if risk and food and t:IsOverheating() and not (cold and t.rate<0) then
        return {kind="eat",item=food,reason="eat a cooling food to relieve heat damage"}
    end
    local chilled,recharge,lowest,nearest,needsSlot
    if home and (risk or warm or request) then
        for _,box in ipairs(h.stores or {}) do
            if fridge(h,box) and near(h,box) then
                local c=box.components.container
                if (risk or request) and not cold then
                    for i=1,c:GetNumSlots() do
                        local item=c:GetItemInSlot(i)
                        if item and item.prefab=="heatrock" and not item.components.inventoryitem.islockedinslot
                            and h:available(item) and coolingStone(item,a) then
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
    if recharge and (not risk or needsSlot or request and not t:IsOverheating()) then return recharge end
end

function Summer.Work(h,home,plan,request,stillNeeded)
    local a=h.actor
    local inv,t=a.components.inventory,a.components.temperature
    if plan.kind=="recover" then return false,plan.reason,1,"temperature" end
    local item,box=plan.item,plan.box
    local function valid()
        if not item:IsValid() or stillNeeded and not stillNeeded() then return false end
        local again=Summer.Plan(h,home,request)
        return again and again.kind==plan.kind and again.item==item and again.box==box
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

function Summer.Install(survival)
    local base=survival._wickerBeforeSummer or {reason=survival.PreparationReason,work=survival.Prepare,emergency=survival.Emergency}
    survival._wickerBeforeSummer=base
    survival.PreparationReason=function(h,home)
        local old=base.reason(h,home)
        if old and not Summer.Risk(h.actor) then return old end
        local plan=Summer.Plan(h,home)
        return plan and plan.reason or old
    end
    survival.Prepare=function(h,home,requiredLight,requiredClimate)
        if not requiredLight and not requiredClimate and (Summer.Risk(h.actor) or not base.reason(h,home)) then
            local plan=Summer.Plan(h,home)
            if plan then return Summer.Work(h,home,plan) end
        end
        return base.work(h,home,requiredLight,requiredClimate)
    end
    survival.Emergency=function(h,why,threat,home)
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
