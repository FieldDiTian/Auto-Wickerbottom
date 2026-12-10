-- Native container callbacks and nested item persistence, with the real Brain,
-- Kitchen, receipt component, world save hooks and RUMMAGE settlement.
local setup=assert(loadfile("playtest/unit/brain_meal_recovery.lua"))
local function nativeEvents(inst)
    function inst:ListenForEvent(name,fn,source)
        source=source or self
        source.listeners=source.listeners or {}
        local list=source.listeners[name] or {};source.listeners[name]=list
        list[#list+1]=fn
    end
    function inst:RemoveEventCallback(name,fn,source)
        local list=(source or self).listeners
        for i,v in ipairs(list and list[name] or {}) do if v==fn then table.remove(list[name],i);return end end
    end
    function inst:PushEvent(name,data)
        local callbacks={unpack(self.listeners and self.listeners[name] or {})}
        for _,fn in ipairs(callbacks) do fn(self,data) end
    end
    function inst:AddComponent(name)
        assert(name=="wicker_pot_receipt" and not self.components[name])
        self.components[name]=require("components/"..name)(self)
    end
    function inst:RemoveComponent(name)
        self.components[name]:OnRemoveFromEntity();self.components[name]=nil
    end
end

local function copy(t)
    if type(t)~="table" then assert(type(t)~="function");return t end
    local r={};for k,v in pairs(t) do r[k]=copy(v) end;return r
end

local function world()
    local w=setup("fixture")
    local actor,pot=w.actor,w.pot
    local inv,box=actor.components.inventory,pot.components.container
    w.chest.components.container.slots={}
    function w.chest.components.container:CanTakeItemInSlot() return true end
    actor.components.hunger.current=100
    nativeEvents(pot)
    local function food(name,n)
        local item=w.ingredient(name,n,.45)
        nativeEvents(item)
        return item
    end
    w.food,w.box,w.inv=food,box,inv
    function actor:GetSaveRecord() return {prefab=self.prefab},{} end
    local resources=package.loaded.wicker_resources
    resources.SavePigWaits=function() return {},{} end
    resources.RestorePigWaits=function() end

    -- Source and destination events mirror Container:GiveItem, RemoveItem,
    -- Stackable:Get, Inventory:MoveItemFromCountOfSlot and the pot's reverse move.
    local function put(slot,item)
        assert(not box.slots[slot])
        box.slots[slot]=item;item.components.inventoryitem.owner=pot
        item:PushEvent("onputininventory",pot)
        pot:PushEvent("itemget",{slot=slot,item=item})
    end
    local function remove(slot)
        local item=assert(box.slots[slot]);box.slots[slot]=nil
        item.components.inventoryitem.owner=nil
        pot:PushEvent("itemlose",{slot=slot,prev_item=item})
        return item
    end
    w.put,w.remove=put,remove
    function inv:MoveItemFromCountOfSlot(slot,target,n)
        assert(target==pot and n==1 and box:IsOpenedBy(actor))
        box.currentuser=actor
        local src=self.slots[slot]
        local unit=src
        if src.count>1 then
            unit=food(src.prefab,1)
            if src.components.stackable.ondestack then src.components.stackable.ondestack(unit,src) end
            src.count=src.count-1
        else self.slots[slot]=nil end
        for i=1,4 do if not box.slots[i] then put(i,unit);break end end
        box.currentuser=nil
    end
    function inv:CanAcceptCount(_,quantity) return w.full and 0 or quantity end
    function box:MoveItemFromCountOfSlot(slot,target,n,doer)
        assert(target==actor and n==1 and doer==actor and self:IsOpenedBy(actor))
        self.currentuser=actor
        local unit=remove(slot)
        w.returnCalls=(w.returnCalls or 0)+1
        if w.reject or w.rejectSlot==slot then
            put(slot,unit) -- native GiveItem failed; same unit restored to source
        elseif w.divertSlot==slot then
            unit.components.inventoryitem.owner=w.other
            unit:PushEvent("onputininventory",w.other)
        else
            inv:put(unit)
            unit:PushEvent("onputininventory",actor)
        end
        self.currentuser=nil
    end
    return w
end

local function start()
    local w=world()
    local kitchen=require("wicker_kitchen")
    local stack=w.food("berries",2)
    local destacked=0
    local function preserve(unit,source) assert(unit~=source and source==stack);destacked=destacked+1 end
    stack.components.stackable.ondestack=preserve
    w.inv:put(stack)
    w.box.opened=true
    w.reject=true
    assert(not kitchen.cook(w.actor,w.pot,{"berries","berries","missing","missing"},function() error("half pot attempted to cook") end))
    w.box:Close(w.actor);w.reject=false
    assert(destacked==1 and stack.components.stackable.ondestack==preserve)
    assert(w.returnCalls==2 and not w.inv:Has("berries",1))
    assert(w.box.slots[1].components.wicker_pot_receipt and w.box.slots[2].components.wicker_pot_receipt)
    local owner=TheWorld.components.wicker_survivor
    assert(owner.meals.journal[#owner.meals.journal].phase=="partial_return_pending")
    return w
end

local function restored(w)
    local oldGUID=w.pot.GUID
    local saved,refs=TheWorld.components.wicker_survivor:OnSave()
    assert(#refs==1 and refs[1]==oldGUID,"world save must reference the pot, not its nested item GUIDs")
    local nested={}
    for slot,item in pairs(w.box.slots) do
        local marker=item.components.wicker_pot_receipt
        nested[slot]={prefab=item.prefab,receipt=marker and marker:OnSave()}
    end
    local load=copy(saved)
    local next=world()
    local owner=TheWorld.components.wicker_survivor
    Ents[next.pot.GUID]=nil;next.pot.GUID=oldGUID+1000;Ents[next.pot.GUID]=next.pot
    for slot,row in pairs(nested) do
        local item=next.food(row.prefab,1)
        item.GUID=item.GUID+1000
        if row.receipt then
            assert(row.receipt.add_component_if_missing)
            item:AddComponent("wicker_pot_receipt")
            item.components.wicker_pot_receipt:OnLoad(copy(row.receipt))
        end
        next.put(slot,item)
    end
    owner:OnLoad(load)
    owner:LoadPostPass({[oldGUID]={entity=next.pot}})
    return next
end

local function returned()
    local n=0
    for _,event in ipairs(TheWorld.components.wicker_survivor.meals.journal) do
        if event.phase=="partial_ingredients_returned" then n=n+event.units end
    end
    return n
end
local function recovery(w)
    return require("wicker_partial_pot").Observe(w.brain.house,w.home)
end

local w=restored(start())
w.full=true
assert(not recovery(w) and w.brain.house.spaceFor and w.brain.house.spaceFor.components.inventoryitem.owner==w.pot)
w.full=false
w.tick()
local function queued(w)
    local a=assert(w.actor.buffered)
    assert(w.brain.machine.current.id=="recover_pot" and a.action==ACTIONS.RUMMAGE and a.target==w.pot)
    assert(a.wickerStep=="RETURN_OWN_POT_INGREDIENTS" and a:IsValid())
    return a
end
queued(w)
local run=w.brain.machine.current.run
w.rejectSlot=2
w.settle()
assert(w.returnCalls==2 and w.inv:Has("berries",1) and not w.inv:Has("berries",2) and returned()==1)
assert(w.box.slots[2].components.wicker_pot_receipt and recovery(w))
w.rejectSlot=nil
w.tick();queued(w)
assert(w.brain.machine.current.run==run and w.brain.machine.current.confirmed==1,"one unit is progress, not a completed recovery")
w.settle();w.tick()
assert(w.returnCalls==3 and w.inv:Has("berries",2) and returned()==2 and not recovery(w))
assert(w.box:IsEmpty() and not next(TheWorld.components.wicker_survivor.meals.partialPots))
local completed=0
for _,event in ipairs(TheWorld.components.wicker_survivor.history) do
    if event.task=="recover_pot" and event.event=="completed" then
        assert(event.run==run and event.confirmed==2);completed=completed+1
    end
end
assert(completed==1)
print("PASS partial pot survives native rollback failure, remapped save, full pack, real Brain recovery and exact returned units")

for _,change in ipairs({"replace","add","remove_all","cooking","done"}) do
    w=restored(start())
    w.tick()
    local a=queued(w)
    if change=="replace" then
        local old=w.remove(1)
        assert(not old.components.wicker_pot_receipt)
        w.put(1,w.food("berries",1)) -- indistinguishable prefab and freshness
    elseif change=="add" then
        w.put(3,w.food("berries",1))
    else
        w.remove(1);w.remove(2)
        if change~="remove_all" then
            w.pot.components.stewer.phase=change;w.pot.components.stewer.product="meatballs"
        end
    end
    assert(not a:IsValid() and not recovery(w) and not w.returnCalls and returned()==0,change)
    if change=="add" or change=="replace" then
        assert(w.box.slots[1] and w.box.slots[2] and not w.box.slots[2].components.wicker_pot_receipt)
        assert(change~="add" or w.box.slots[3])
    elseif change~="remove_all" then assert(w.pot.components.stewer.product=="meatballs") end
end
w=restored(start())
w.tick();local interrupted=queued(w)
w.other={components={}};w.divertSlot=2
w.settle()
assert(w.returnCalls==2 and returned()==1 and w.inv:Has("berries",1) and not w.inv:Has("berries",2))
assert(not recovery(w) and w.box:IsEmpty())
assert(interrupted.wickerEffect and not interrupted.wickerPotReturned)
print("PASS stale RUMMAGE respects foreign additions, replacements, emptied pots and cooked dishes; only inventory gains count")
