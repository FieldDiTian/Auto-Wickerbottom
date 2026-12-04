-- Stock traps have no placer userid. Remember only a trap this player actually
-- set, or an animal attributed to its CHECKTRAP / ocean fish landing.
local Claims={}
local function tableFor(owner)
    owner.fauna=owner.fauna or setmetatable({},{__mode="k"})
    return owner.fauna
end
function Claims.Items()
    return tableFor(TheWorld.components.wicker_survivor)
end
function Claims.Mark(owner,item,kind)
    local claimed=tableFor(owner)
    if not item or not item:IsValid() or claimed[item]==kind then return end
    claimed[item]=kind
    local function transferred(_,holder)
        local parent=holder and holder.components.inventoryitem
        if holder~=owner.actor and (not parent or parent:GetGrandOwner()~=owner.actor) then claimed[item]=nil end
    end
    item:ListenForEvent("onputininventory",transferred)
    -- An animal deliberately dropped by a player becomes unclaimed.
    if kind~="trap" then item:ListenForEvent("ondropped",function() claimed[item]=nil end) end
    if kind:match("^werepig_loot/") then require("wicker_werepig_hunt").RestoreClaim(owner,item,kind) end
end
function Claims.Save(owner)
    local ground,held,refs={},{},{}
    local inv=owner.actor and owner.actor:IsValid() and owner.actor.components.inventory
    for item,kind in pairs(owner.fauna or {}) do
        if item:IsValid() and item.components.inventoryitem then
            local container=item.components.inventoryitem:GetContainer()
            if not container and not item:IsInLimbo() then
                ground[#ground+1]={guid=item.GUID,kind=kind,name=item.prefab}
                refs[#refs+1]=item.GUID
            elseif inv and (container==inv or container==inv:GetOverflowContainer()) then
                local slot=container:GetItemSlot(item)
                if slot then held[#held+1]={overflow=container~=inv,slot=slot,name=item.prefab,kind=kind} end
            end
        end
    end
    return {ground=ground,held=inv and held or owner.savedFaunaHeld,reads=owner.faunaReads},refs
end
function Claims.Restore(owner,data,entities)
    owner.faunaReads=data and data.reads
    owner.savedFaunaHeld=data and data.held
    for _,row in ipairs(data and data.ground or {}) do
        local ref=entities and entities[row.guid]
        local v=ref and ref.entity
        if v and v:IsValid() and v.prefab==row.name and not v:IsInLimbo() and v.components.inventoryitem
            and not v.components.inventoryitem.owner then Claims.Mark(owner,v,row.kind) end
    end
end
function Claims.Attach(owner,actor)
    local inv=actor.components.inventory
    for _,row in ipairs(owner.savedFaunaHeld or {}) do
        local container=inv
        if row.overflow then container=inv:GetOverflowContainer() end
        local item=container and container:GetItemInSlot(row.slot)
        if item and item.prefab==row.name then Claims.Mark(owner,item,row.kind) end
    end
    owner.savedFaunaHeld=nil
end
local function worldSeconds()
    return (TheWorld.state.cycles+TheWorld.state.time)*TUNING.TOTAL_DAY_TIME
end
function Claims.Ready(family)
    local reads=TheWorld.components.wicker_survivor.faunaReads
    return not reads or (reads[family] or 0)<=worldSeconds()
end
function Claims.Read(family)
    local owner=TheWorld.components.wicker_survivor
    owner.faunaReads=owner.faunaReads or {}
    -- A missed bird or a school that swam away still consumed a real book use.
    owner.faunaReads[family]=worldSeconds()+TUNING.TOTAL_DAY_TIME
end
return Claims
