local P={}
local RAW="rock_avocado_fruit_ripe"
local function age(v)
    local p=v.components.perishable
    if not p or p:GetPercent()<=0 then return 0 end
    if p:GetPercent()<=TUNING.PERISH_STALE then return 1 end
    return p:GetPercent()>=TUNING.PERISH_FRESH and 3 or 2
end
function P.StackLimit(v)
    local stack=v and v.components.stackable
    return math.max(1,stack and (stack.originalmaxsize or stack.maxsize) or TUNING.STACK_SIZE_SMALLITEM or 40)
end
function P.BaitAvailable(v)
    if not v or v.prefab~=RAW then return false end
    local p=v.components.perishable
    return p and p:GetPercent()>0 and (p.IsSpoiled and p:IsSpoiled() or not p.IsSpoiled and age(v)==1) or false
end

-- Select a native slot explicitly: Container:GiveItem without a slot would
-- blend newly mined fruit into a nearly spoiled pile before using an empty slot.
function P.Slot(c,sample)
    local config=package.loaded.containers
    local stock=config and config.params and config.params.saltbox
    local first,emptySpace,matching,stackSpace
    local total=0
    local mixed=false
    for i=1,c:GetNumSlots() do
        local old=c:GetItemInSlot(i)
        local allowed=sample and c:CanTakeItemInSlot(sample,i) or
            not sample and (not c.itemtestfn or stock and c.itemtestfn==stock.itemtestfn)
        if allowed then
            if old and sample and old.prefab==RAW and age(old)~=age(sample) then mixed=true end
            if not old then
                local room=c.acceptsstacks==false and 1 or P.StackLimit(sample)
                total=total+room
                if not first then first,emptySpace=i,room end
            elseif old.prefab==RAW and age(old)==(sample and age(sample) or 3) and old.components.stackable
                and (sample and old.components.stackable:CanStackWith(sample) or not sample and not old.skinname) then
                local room=old.components.stackable:RoomLeft()
                total=total+room
                if room>0 and not matching then matching,stackSpace=i,room end
            end
        end
    end
    return matching or first,stackSpace or emptySpace or 0,total,mixed
end

local function useful(h,v,owner)
    local a=age(v)
    if a<2 then return false end
    local p=v.components.perishable
    if p.perishtime and p.perishremainingtime then
        local rate=require("wicker_perish").PerishRate(h.actor,v,owner or h.actor)
        return p.perishremainingtime-rate*(TUNING.SEG_TIME or 30)>p.perishtime*TUNING.PERISH_STALE
    end
    return true
end

P.Age,P.Useful=age,useful
return P
