local Kitchen=require("wicker_kitchen")
local Stone=require("wicker_stone_fruit")
local Storage=require("wicker_inventory")
local Batch=require("wicker_pie_batch")
local Pie={Usable=Batch.Usable,LooseUsable=Batch.LooseUsable,Opened=Batch.Opened,Missing=Batch.Missing}
local production,lasts,units=Batch.Production,Batch.Lasts,Batch.Units
local fruit,flesh,product,batch=Batch.Fruit,Batch.Flesh,Batch.Product,Batch.Batch
local sameHome,counts,onlyPie=Batch.SameHome,Batch.Counts,Batch.OnlyPie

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

function Pie.Observe(h,s,chosen)
    if not sameHome(h,s) then return end
    local p=delivery(h) or production(h,s,chosen)
    if p and p.kind=="crack" then
        p.stone=Stone.ForPie(h,s,p.gap,false,p.rolls,p.pot)
        if not p.stone then return end
        p.entity=p.stone.entity
    end
    return p
end

function Pie.Work(h,s,plan)
    if not plan or not s.home then return false end
    if s.world and (plan.kind=="fetch" or plan.kind=="cook") then
        local pot=plan.pot or plan.entity
        if not pot or not pot:IsValid() then return false end
        local pantry=counts(h,pot)
        local bill={[fruit]=1,[flesh]=3}
        local job={intent="dragonpie",total=bill,pots={{guid=pot.GUID,pot=pot,batch=batch,need=bill}}}
        local function sources(_,_,name,n,visit)
            local row=pantry[name]
            if row.free<n then return false end
            table.sort(row.lots,function(a,b)
                local x,y=Kitchen.fresh(a),Kitchen.fresh(b)
                return x<y or x==y and a.GUID<b.GUID
            end)
            local left=n-row.held
            for _,v in ipairs(row.lots) do
                if left<=0 then break end
                local amount=math.min(left,units(v))
                visit(v,amount)
                left=left-amount
            end
            return left<=0
        end
        local selected,status=require("robot/kitchen").Start(h,job,sources)
        if not selected then
            if status=="budget" then return "continue" end
            return false
        end
        if selected.kind=="fetch" then
            for _,lot in ipairs(selected.lots) do
                if selected.amounts[lot.id] then
                    plan={kind="fetch",pot=pot,entity=selected.entity,item=lot.item,units=lot.n}
                    break
                end
            end
        else plan={kind="cook",entity=pot,pot=pot} end
    end
    local function current()
        local fresh={home=s.home,counts=h:counts()}
        local p=Pie.Observe(h,fresh,plan)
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
        local started=Kitchen.cook(h.actor,pot,batch,accept,nil,function(item) return lasts(h,item,nil,pot) end,h)
        if not started or pot.components.stewer.product~=product then return false end
        Kitchen.Preparing(h,job,"dragonpie")
        Kitchen.Started(h,job,pot,ingredients)
        local state=TheWorld.components.wicker_survivor
        if state and state.meals then state.meals.dragonCracking=nil end
        return true
    end,current,"COOK_DRAGONPIE")
end
return Pie
