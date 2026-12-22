local Spend=require("robot/resource_spend")
local Kitchen=require("wicker_kitchen")
local Meals=require("wicker_meals")
local Pie={}
local function stockOf(h,name,fn)
    if h.eachStockOf then return h:eachStockOf(name,fn) end
    h:eachStock(function(v,held) if v.prefab==name then fn(v,held) end end)
end
local fruit,flesh,product="dragonfruit","rock_avocado_fruit_ripe","dragonpie"
local batch={fruit,flesh,flesh,flesh}
local function units(v) return v.components.stackable and v.components.stackable:StackSize() or 1 end

function Pie.Usable(v)
    local p=v.components.perishable
    return v:IsValid() and p and p:GetPercent()>TUNING.PERISH_STALE
end

local function lasts(h,item,store,pot,ground)
    if not Pie.Usable(item) then return false end
    local p=item.components.perishable
    if not pot or not p.perishtime or not p.perishremainingtime then return true end
    local actor=h.actor
    local speed=math.max(1,actor.components.locomotor:GetRunSpeed())
    local rate=require("wicker_perish").PerishRate
    local pickup=store and math.sqrt(actor:GetDistanceSqToInst(store))/speed+1 or 0
    local carry=math.sqrt((store or actor):GetDistanceSqToInst(pot))/speed+1
    local spend=carry*rate(actor,item,actor)
    if store then
        local atSource=rate(actor,item,store)
        spend=spend+pickup*atSource*(ground and TUNING.PERISH_GROUND_MULT or 1)
    end
    return p.perishremainingtime-spend>p.perishtime*TUNING.PERISH_STALE
end
function Pie.LooseUsable(h,item,pot)
    return lasts(h,item,item,pot,true)
end
local function onlyPie(outcomes)
    if #outcomes==0 then return false end
    for _,r in ipairs(outcomes) do if r.name~=product then return false end end
    return true
end
local function counts(h,pot)
    local stock={}
    for _,name in ipairs({fruit,flesh}) do stock[name]={total=0,held=0,lots={}} end
    h:eachStock(function(item,held)
        local row=stock[item.prefab]
        if not row or not item:IsValid() then return end
        local ii=item.components.inventoryitem
        local store=not held and ii.owner
        if ii.islockedinslot or not h:available(item) or not held and (not store or not h:available(store)
            or store.components.container.readonlycontainer or store.components.container.canbeopened==false) then return end
        if not lasts(h,item,store,pot) then return end
        row.total=row.total+units(item)
        if held then row.held=row.held+units(item)
        elseif h.actor.components.inventory:CanAcceptCount(item,1)>0 then
            row.lots[#row.lots+1]=item
            if not row.source or Kitchen.fresh(item)<Kitchen.fresh(row.source) then row.source=item end
        end
    end,true)
    for name,row in pairs(stock) do
        row.keep=Spend.Hold(h,name)+(h.tripFood and h.tripFood[name] or 0)
        row.free=math.max(0,row.total-row.keep)
    end
    return stock
end
local function pots(h)
    local available,ready,busy={},nil,false
    for _,pot in ipairs(h.nearby or {}) do
        if pot:IsValid() and Meals.IsCooker(h.actor,pot) then
            local c,st=pot.components.container,pot.components.stewer
            if st.product==product and (st:IsCooking() or st:IsDone()) then
                busy=true
                if st:IsDone() and not c:IsOpenedByOthers(h.actor) and h:available(pot) then ready=pot end
            elseif not st:IsCooking() and not st:IsDone() and c:IsEmpty() and not c:IsOpenedByOthers(h.actor)
                and h:available(pot) then
                available[#available+1]=pot
            end
        end
    end
    return available,ready,busy
end

-- One failed roll never resubmits the same hit. Bound the next pot's losses,
-- then let other work run for one eighth of a native day. Actual supply arriving
-- inside the home can reopen the choice immediately, including after loading.
local function clock() return (TheWorld.state.cycles+TheWorld.state.time)*TUNING.TOTAL_DAY_TIME end
local function shells(h,home)
    local n=0
    stockOf(h,"rock_avocado_fruit",function(v) n=n+units(v) end)
    for _,v in ipairs(TheSim:FindEntities(home.x,0,home.z,28,{"_inventoryitem"},{"INLIMBO","FX"})) do
        if v.prefab=="rock_avocado_fruit" and v:IsValid() and not v.components.inventoryitem.owner then n=n+units(v) end
    end
    return n
end
local function sameWindow(h,home,job,dragon,raw,beforeShells)
    if not job or job.x~=home.x or job.z~=home.z or dragon>job.fruit then return false end
    if job.opened<12 then return true end
    job.retryAt=job.retryAt or clock()+TUNING.TOTAL_DAY_TIME/8
    return clock()<job.retryAt and (not job.flesh or raw<=job.flesh) and (not job.shells or (beforeShells or shells(h,home))<=job.shells)
end
local function credit(h,home,stock)
    local state=TheWorld.components.wicker_survivor
    local job=state and state.meals and state.meals.dragonCracking
    if sameWindow(h,home,job,stock[fruit].total,stock[flesh].total) then return math.max(0,12-job.opened) end
    return 12
end
function Pie.Opened(h,home,n)
    local state=TheWorld.components.wicker_survivor
    if not state then return end
    state.meals=state.meals or {pending={},journal={}}
    local stock=counts(h)
    local dragon,raw=stock[fruit].total,stock[flesh].total
    local job=state.meals.dragonCracking
    local remaining=shells(h,home)
    if not sameWindow(h,home,job,dragon,raw,remaining+n) then
        job={x=home.x,z=home.z,opened=0};state.meals.dragonCracking=job
    end
    job.opened=job.opened+n
    job.fruit,job.flesh,job.shells=dragon,raw,remaining
    job.retryAt=clock()+TUNING.TOTAL_DAY_TIME/8
end

local function production(h,s,chosen)
    if not s or not s.home then return end
    local options,ready,busy=pots(h)
    if ready and h:canReceive(product) then
        return {kind="harvest",entity=ready,reason="collect the cooked dragonpie"}
    end
    if busy or #options==0 then return end
    if not (s.counts and (s.counts[fruit] or 0)>Spend.Hold(h,fruit)) then return end
    local rows={}
    local allowed={}
    for _,pot in ipairs(options) do
        if allowed[pot.prefab]==nil then allowed[pot.prefab]=onlyPie(Kitchen.outcomes(pot.prefab,batch)) end
        if allowed[pot.prefab] and (not chosen or not chosen.pot or chosen.pot==pot) then
            local inputs=counts(h,pot)
            local gap=math.max(0,3+inputs[flesh].keep-inputs[flesh].total)
            if inputs[fruit].free>0 and (gap>0 or (inputs[fruit].held>0 or inputs[fruit].source)
                and (inputs[flesh].held>=3 or inputs[flesh].source)) then
                rows[#rows+1]={pot=pot,stock=inputs,gap=gap}
            end
        end
    end
    local selected=require("robot/kitchen").Pie(h,s,rows)
    if not selected then return end
    local available,stock,missing=selected.pot,selected.stock,selected.gap
    if missing>0 then
        return {kind="crack",pot=available,gap=missing,rolls=credit(h,s.home,stock),reason="open stone fruit for one verified dragonpie"}
    end
    if chosen and chosen.kind=="fetch" then
        local r=stock[chosen.item.prefab]
        local need=chosen.item.prefab==fruit and 1 or 3
        if r.held>=need then return end
        for _,v in ipairs(r.lots) do
            if v==chosen.item and v.components.inventoryitem.owner==chosen.entity then
                return {kind="fetch",entity=chosen.entity,item=v,units=need-r.held,pot=available}
            end
        end
        return
    end
    for _,id in ipairs({fruit,flesh}) do
        local need=id==fruit and 1 or 3
        local r=stock[id]
        if r.held<need then
            if not r.source then return end
            return {kind="fetch",pot=available,entity=r.source.components.inventoryitem.owner,item=r.source,units=need-r.held,
                reason="bring usable "..id.." to the crock pot"}
        end
    end
    return {kind="cook",pot=available,entity=available,reason="cook the harvested dragonfruit with three stone-fruit flesh"}
end
local function sameHome(h,s)
    if not s or not s.home then return false end
    if not h.currentHome then return true end
    local base=h.currentHome()
    return base and base:DistSq(s.home)<=1
end
function Pie.Missing(h,s)
    if not sameHome(h,s) then return 0,0 end
    local p=production(h,s)
    if p and p.kind=="crack" then return p.gap,p.rolls,p.pot end
    return 0,0
end

Pie.SameHome,Pie.Counts,Pie.OnlyPie=sameHome,counts,onlyPie
Pie.Production,Pie.Lasts,Pie.Units=production,lasts,units
Pie.Fruit,Pie.Flesh,Pie.Product,Pie.Batch=fruit,flesh,product,batch
return Pie
