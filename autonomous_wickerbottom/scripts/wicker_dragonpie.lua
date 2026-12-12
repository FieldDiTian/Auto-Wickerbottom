local Kitchen=require("wicker_kitchen")
local Meals=require("wicker_meals")
local Stone=require("wicker_stone_fruit")
local Storage=require("wicker_storage")
local Pie={}
-- One prefab of her stock; mock houses without the index walk it all.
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
    local rate=require("wicker_rations").PerishRate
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
    for _,name in ipairs({fruit,flesh}) do stock[name]={total=0,held=0} end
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
        elseif h.actor.components.inventory:CanAcceptCount(item,1)>0 and
            (not row.source or Kitchen.fresh(item)<Kitchen.fresh(row.source)) then row.source=item end
    end)
    for name,row in pairs(stock) do
        row.keep=h:reserved(name)+(h.tripFood and h.tripFood[name] or 0)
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

local function production(h,s)
    if not s or not s.home then return end
    local options,ready,busy=pots(h)
    if ready and h:canReceive(product) then
        return {kind="harvest",entity=ready,reason="collect the cooked dragonpie"}
    end
    if busy or #options==0 then return end
    if not (s.counts and (s.counts[fruit] or 0)>h:reserved(fruit)) then return end
    local available,closest,stock,missing
    local allowed={}
    for _,pot in ipairs(options) do
        if allowed[pot.prefab]==nil then allowed[pot.prefab]=onlyPie(Kitchen.outcomes(pot.prefab,batch)) end
        local d=h.actor:GetDistanceSqToInst(pot)
        if allowed[pot.prefab] then
            local inputs=counts(h,pot)
            local gap=math.max(0,3+inputs[flesh].keep-inputs[flesh].total)
            if inputs[fruit].free>0 and (not stock or gap<missing or gap==missing and d<closest) then
                available,closest,stock,missing=pot,d,inputs,gap
            end
        end
    end
    if not available then return end
    if missing>0 then
        return {kind="crack",pot=available,gap=missing,rolls=credit(h,s.home,stock),reason="open stone fruit for one verified dragonpie"}
    end
    for _,id in ipairs({fruit,flesh}) do
        local need=id==fruit and 1 or 3
        local r=stock[id]
        if r.held<need then
            if not r.source then return end
            return {kind="fetch",entity=r.source.components.inventoryitem.owner,item=r.source,units=need-r.held,
                reason="bring usable "..id.." to the crock pot"}
        end
    end
    return {kind="cook",entity=available,reason="cook the harvested dragonfruit with three stone-fruit flesh"}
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

local function delivery(h)
    local inv=h.actor.components.inventory
    local _,held=inv:Has(product,1)
    local free=held-(h.tripFood and h.tripFood[product] or 0)
    if free<=0 then return end
    for _,src in ipairs({inv,inv:GetOverflowContainer()}) do
        for slot=1,src:GetNumSlots() do
            local item=src:GetItemInSlot(slot)
            if item and item.prefab==product and not item.components.inventoryitem.islockedinslot then
                local n=math.min(free,units(item))
                local box,quantity=Storage.Destination(h,item,n,"icebox")
                if not box then box,quantity=Storage.Destination(h,item,n,"ordinary") end
                if box then return {kind="deliver",entity=box,src=src,slot=slot,item=item,units=quantity,
                    reason="store finished dragonpie for the team"} end
            end
        end
    end
end

function Pie.Observe(h,s)
    if not sameHome(h,s) then return end
    local p=delivery(h) or production(h,s)
    if p and p.kind=="crack" then
        p.stone=Stone.ForPie(h,s,p.gap,false,p.rolls,p.pot)
        if not p.stone then return end
        p.entity=p.stone.entity
    end
    return p
end

function Pie.Work(h,s,plan)
    if not plan or not s.home then return false end
    local function current()
        local fresh={home=s.home,counts=h:counts()}
        local p=Pie.Observe(h,fresh)
        if p and p.kind==plan.kind and p.entity==plan.entity and (not plan.item or p.item==plan.item) then return p end
    end
    local p=current()
    if not p then return false end
    if p.kind=="crack" then return Stone.Work(h,s,p.stone) end
    local pot=p.entity
    local inv=h.actor.components.inventory
    if p.kind=="harvest" then
        local _,before=inv:Has(product,1)
        return h:action(pot,ACTIONS.HARVEST,nil,current,function()
            local _,after=inv:Has(product,1)
            return after>before and not pot.components.stewer:IsDone()
        end,"HARVEST_DRAGONPIE")
    end
    if p.kind=="deliver" then
        return h:atContainer(pot,function()
            local live=current()
            return live and Storage.Put(h,live.src,live.slot,live.item,live.entity,live.units)>0
        end,current,"STORE_DRAGONPIE")
    end
    if p.kind=="fetch" then
        return h:atContainer(pot,function()
            local live=current()
            if not live then return false end
            local item,c=live.item,pot.components.container
            local slot=c:GetItemSlot(item)
            if not slot then return false end
            local n=inv:CanAcceptCount(item,math.min(live.units,units(item)))
            if n<=0 then return false end
            local _,before=inv:Has(item.prefab,1)
            local id=item.prefab
            c:MoveItemFromCountOfSlot(slot,h.actor,n,h.actor)
            local _,after=inv:Has(id,1)
            return after>before
        end,current,"WITHDRAW_DRAGONPIE_"..p.item.prefab)
    end
    return h:atContainer(pot,function()
        if not current() then return false end
        local job={plan=batch}
        local ingredients={}
        local function accept(outcomes,items)
            if not onlyPie(outcomes) then return false end
            local left=counts(h)
            if left[fruit].total<left[fruit].keep or left[flesh].total<left[flesh].keep then return false end
            for i,item in ipairs(items) do
                if not Pie.Usable(item) then return false end
                ingredients[i]={name=item.prefab,freshness=Kitchen.fresh(item)}
            end
            return #items==4
        end
        local started=Kitchen.cook(h.actor,pot,batch,accept,nil,function(item) return lasts(h,item,nil,pot) end)
        if not started or pot.components.stewer.product~=product then return false end
        Kitchen.Preparing(h,job,"dragonpie")
        Kitchen.Started(h,job,pot,ingredients)
        local state=TheWorld.components.wicker_survivor
        if state and state.meals then state.meals.dragonCracking=nil end
        return true
    end,current,"COOK_DRAGONPIE")
end
return Pie
