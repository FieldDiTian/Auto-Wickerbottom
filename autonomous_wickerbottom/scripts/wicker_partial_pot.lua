local Partial={}
local function state(actor)
    local owner=TheWorld and TheWorld.components and TheWorld.components.wicker_survivor
    if owner and owner.actor==actor then
        owner.meals=owner.meals or {pending={},journal={}}
        return owner.meals
    end
end

local function one(item)
    return not item.components.stackable or item.components.stackable:StackSize()==1
end

local function idle(pot)
    local st=pot:IsValid() and pot.components.stewer
    return st and not st:IsCooking() and not st:IsDone() and not st.product and pot.components.container
end

local function own(row,slot,item)
    local expected=row.slots[tostring(slot)]
    local mark=item and item.components.wicker_pot_receipt
    return expected and mark and expected.token==mark.token and expected.prefab==item.prefab and one(item)
end

local function note(s,row,reason,units)
    if #s.journal>=48 then table.remove(s.journal,1) end
    s.journal[#s.journal+1]={phase=reason,time=(TheWorld.state.cycles+TheWorld.state.time)*TUNING.TOTAL_DAY_TIME,
        pot=row.guid,batch=row.id,units=units}
end

local function forget(s,row,pot,reason)
    if reason and s.partialPots and s.partialPots[tostring(row.guid)]==row then note(s,row,reason) end
    if s.partialPots then s.partialPots[tostring(row.guid)]=nil end
    local c=pot and pot:IsValid() and pot.components.container
    if c then
        for i=1,c:GetNumSlots() do
            local item=c:GetItemInSlot(i)
            if own(row,i,item) then item.components.wicker_pot_receipt:Clear() end
        end
    end
end

-- If anyone started the stew or put a different unit into any slot, leave the
-- whole pot alone. Never infer ownership from prefab, freshness or slot alone.
local function inspect(s,row,pot)
    local c=pot and idle(pot)
    if not c then
        local st=pot and pot:IsValid() and pot.components.stewer
        forget(s,row,pot,st and (st:IsDone() and "partial_pot_ready" or "partial_pot_in_use") or "partial_pot_removed")
        return
    end
    local owned={}
    for i=1,c:GetNumSlots() do
        local item=c:GetItemInSlot(i)
        if item then
            if not own(row,i,item) then forget(s,row,pot,"partial_contents_changed");return end
            owned[#owned+1]={slot=i,item=item}
        else row.slots[tostring(i)]=nil end
    end
    if #owned==0 then forget(s,row,pot);return end
    return owned
end

function Partial.Matches(actor,pot,row,n)
    local s=state(actor)
    return row and s and s.partialPots and s.partialPots[tostring(pot.GUID)]==row and #(inspect(s,row,pot) or {})==n
end

function Partial.Mark(actor,pot,slot,item)
    local s=state(actor)
    if not s or not idle(pot) or not one(item) or item.components.inventoryitem.owner~=pot then return end
    s.partialPots=s.partialPots or {}
    local key=tostring(pot.GUID)
    local row=s.partialPots[key]
    if not row then
        s.partialSerial=(s.partialSerial or 0)+1
        row={guid=pot.GUID,prefab=pot.prefab,id=s.partialSerial,slots={}}
        s.partialPots[key]=row
    end
    local token=table.concat({row.id,pot.GUID,slot,item.GUID},"/")
    if item.components.wicker_pot_receipt then item.components.wicker_pot_receipt:Clear() end
    item:AddComponent("wicker_pot_receipt")
    item.components.wicker_pot_receipt:Bind(pot,slot,token)
    row.slots[tostring(slot)]={prefab=item.prefab,token=token}
    return row
end

-- Observe one synchronous native transfer. Stackable:Get delivers the exact
-- split unit to its ondestack callback before Container:GiveItem inserts it.
function Partial.Transfer(actor,pot,src,slot)
    local c,inv=pot.components.container,actor.components.inventory
    local source=src:GetItemInSlot(slot)
    local expected=source
    local stack=source.components.stackable
    local previous,hook
    if stack and stack:StackSize()>1 then
        expected=nil
        previous=stack.ondestack
        hook=function(child,parent)
            if parent==source then expected=child end
            if previous then return previous(child,parent) end
        end
        stack.ondestack=hook
    end
    local placed,receipt
    local function inserted(_,data)
        if data and data.item==expected and c.currentuser==actor and c:GetItemInSlot(data.slot)==expected then
            placed=data.slot
            receipt=Partial.Mark(actor,pot,placed,expected)
        end
    end
    pot:ListenForEvent("itemget",inserted)
    local ok,err=pcall(function()
        if src==inv then inv:MoveItemFromCountOfSlot(slot,pot,1)
        else src:MoveItemFromCountOfSlot(slot,pot,1,actor) end
    end)
    if pot:IsValid() then pot:RemoveEventCallback("itemget",inserted) end
    if hook and stack.ondestack==hook then stack.ondestack=previous end
    if not ok then
        print("[Wickerbot] interrupted crock pot transfer: "..tostring(err))
        return
    end
    if placed and receipt and pot:IsValid() and c:GetItemInSlot(placed)==expected and own(receipt,placed,expected) then
        return placed,expected,receipt
    end
end

function Partial.Enabled(actor) return state(actor)~=nil end

function Partial.Finished(actor,pot)
    local s=state(actor)
    local row=s and s.partialPots and s.partialPots[tostring(pot.GUID)]
    if row then forget(s,row,pot) end
end

local function returnable(h,entry)
    local ii=entry.item.components.inventoryitem
    return ii and not ii.islockedinslot and h.actor.components.inventory:CanAcceptCount(entry.item,1)>0
end

function Partial.Return(actor,pot,row,valid)
    local s=state(actor)
    if not s or not s.partialPots or s.partialPots[tostring(pot.GUID)]~=row then return 0 end
    local c=pot:IsValid() and pot.components.container
    local starting=inspect(s,row,pot)
    if not starting then return 0 end
    local moved=0
    for slot=1,4 do
        if valid and not valid() or not c or not idle(pot) or not c:IsOpenedBy(actor) or c:IsOpenedByOthers(actor)
            or not inspect(s,row,pot) then break end
        local item=c:GetItemInSlot(slot)
        local inv=actor.components.inventory
        if item and own(row,slot,item) and not item.components.inventoryitem.islockedinslot and inv:CanAcceptCount(item,1)>0 then
            local mark=item.components.wicker_pot_receipt
            local name=item.prefab
            local _,before=inv:Has(name,1)
            -- Native MoveItem can restore the *same unit* to this slot when
            -- inventory:GiveItem rejects the transfer. Keep that receipt.
            mark.returning=actor
            local ok,err=pcall(c.MoveItemFromCountOfSlot,c,slot,actor,1,actor)
            mark.returning=nil
            if not pot:IsValid() or c:GetItemInSlot(slot)~=item then
                local _,after=inv:Has(name,1)
                if after>before then moved=moved+1 end
                if item:IsValid() and item.components.wicker_pot_receipt==mark then mark:Clear() end
                row.slots[tostring(slot)]=nil
            end
            if not ok then
                print("[Wickerbot] interrupted crock pot return: "..tostring(err))
                break
            end
        end
    end
    if moved>0 then note(s,row,"partial_ingredients_returned",moved) end
    if s.partialPots[tostring(pot.GUID)]==row and inspect(s,row,pot) and not row.waiting then
        row.waiting=true
        note(s,row,"partial_return_pending")
    end
    return moved,moved==#starting and s.partialPots[tostring(pot.GUID)]~=row
end

function Partial.Observe(h,home,options)
    local s=state(h.actor)
    if not s or not next(s.partialPots or {}) then return end
    local best,distance,blocked
    for _,row in pairs(s.partialPots) do
        local pot=Ents[row.guid]
        local owned=inspect(s,row,pot)
        if owned and home and pot:GetPosition():DistSq(home)<=require("wicker_home_range").StorageRadius^2
            and h:available(pot) and not pot.components.container:IsOpenedByOthers(h.actor) then
            for _,e in ipairs(owned) do
                if returnable(h,e) then
                    local d=math.sqrt(h.actor:GetDistanceSqToInst(pot))
                    local candidate={entity=pot,row=row.id,distance=d}
                    if options then options[#options+1]=candidate end
                    if not best or d<distance then best,distance=candidate,d end
                    break
                elseif not e.item.components.inventoryitem.islockedinslot then blocked=blocked or e.item end
            end
        end
    end
    if not best and blocked then h:needRoom(blocked) end
    return best
end

function Partial.Work(h,plan)
    local pot=plan and plan.entity
    local s=state(h.actor)
    local row=pot and s and s.partialPots and s.partialPots[tostring(pot.GUID)]
    if not row or row.id~=plan.row then return false end
    local function allowed()
        local home=h.currentHome and h.currentHome() or h.materialHome
        if not home or not pot:IsValid() or pot:GetPosition():DistSq(home)>require("wicker_home_range").StorageRadius^2
            or s.partialPots[tostring(pot.GUID)]~=row or pot.components.container:IsOpenedByOthers(h.actor) then return false end
        for _,e in ipairs(inspect(s,row,pot) or {}) do if returnable(h,e) then return true end end
        return false
    end
    return h:atContainer(pot,function(action)
        local combat=h.actor.components.combat
        local hit=combat and combat.lastwasattackedtime
        local moved,finished=Partial.Return(h.actor,pot,row,function()
            return h.actor:IsNear(pot,4) and not h.actor.components.health:IsDead() and (not combat or combat.lastwasattackedtime==hit)
        end)
        if action then action.wickerPotReturned=finished end
        return moved>0
    end,allowed,"RETURN_OWN_POT_INGREDIENTS")
end

function Partial.Refs(s,refs)
    for _,row in pairs(s.partialPots or {}) do
        local pot=Ents[row.guid]
        if pot and pot:IsValid() then refs[#refs+1]=pot.GUID end
    end
end

function Partial.Restore(s,entities)
    local saved=s.partialPots
    s.partialPots={}
    for _,row in pairs(saved or {}) do
        local ref=entities[row.guid]
        local pot=ref and ref.entity
        if pot and pot.prefab==row.prefab and idle(pot) then
            row.guid=pot.GUID
            s.partialPots[tostring(row.guid)]=row
            for _,e in ipairs(inspect(s,row,pot) or {}) do
                local mark=e.item.components.wicker_pot_receipt
                mark:Bind(pot,e.slot,mark.token)
            end
        end
    end
end
return Partial
