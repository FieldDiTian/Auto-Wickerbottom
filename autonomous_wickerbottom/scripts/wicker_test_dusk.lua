-- Isolated fixture for a single dusk-to-dawn run. Only Stage supplies inputs.
local Dusk={}
local sources={torch=true,minerhat=true,lantern=true,molehat=true,yellowamulet=true,lighter=true}
local function units(v) return v.components.stackable and v.components.stackable:StackSize() or 1 end
local function cache(r,v,n)
    local bag=r.kits[#r.kits]
    if not bag or bag.components.container:CanAcceptCount(v,n)<n then
        bag=SpawnPrefab("backpack")
        local p=r.actor:GetPosition()
        local offset=FindWalkableOffset(p,#r.kits,2,12,true,false) or Vector3(0,0,0)
        bag.Transform:SetPosition(p.x+offset.x,0,p.z+offset.z)
        bag.entity:SetCanSleep(false)
        bag._wickerHold=true
        if not bag.components.named then bag:AddComponent("named") end
        bag.components.named:SetName((r.kitLabel or "Dusk test").." #"..r.id.." - original supplies")
        r.kits[#r.kits+1]=bag
    end
    local c=bag.components.container
    if c:CanAcceptCount(v,n)<n then return false end
    local part
    if n<units(v) then part=v.components.stackable:Get(n)
    else part=v.components.inventoryitem:RemoveFromOwner(true,true) end
    if not part then return false end
    if c:GiveItem(part,nil,nil,false) then return true end
    r.actor.components.inventory:GiveItem(part,nil,r.actor:GetPosition())
    return false
end
Dusk.Cache=cache
function Dusk.WatchKits(r)
    for _,bag in ipairs(r.kits) do
        local function changed(v) r.changedKits[v]=true end
        r.kitWatch[bag]=changed
        for _,event in ipairs({"onopen","onputininventory","itemget","itemlose"}) do bag:ListenForEvent(event,changed) end
    end
end
local function materials(r,id,n)
    local inv=r.actor.components.inventory
    local _,held=inv:Has(id,1)
    local extra=held-n
    if extra>0 then
        for _,v in ipairs(inv:FindItems(function(item) return item.prefab==id end)) do
            local move=math.min(extra,units(v))
            if not cache(r,v,move) then return false end
            extra=extra-move
            if extra==0 then break end
        end
    elseif extra<0 then
        local v=SpawnPrefab(id)
        v.components.stackable:SetStackSize(-extra)
        inv:GiveItem(v,nil,r.actor:GetPosition())
        if v:IsValid() and not v.components.inventoryitem.owner then
            local p=r.actor:GetPosition()
            v.Transform:SetPosition(p:Get())
            r.ground[id]=v.GUID
        end
    end
    return true
end
function Dusk.Stage(r,listen,log)
    r.kits,r.ground,r.torches,r.changedKits,r.kitWatch={},{},{},{},{}
    local a,w=r.actor,TheWorld
    local inv=a.components.inventory
    local recipe=GetValidRecipe("torch")
    local clock=w.net and w.net.components.clock
    if not recipe or not clock then return false,"native torch recipe or clock unavailable" end
    for _,v in ipairs(inv:FindItems(function(item) return sources[item.prefab] end)) do
        if v.components.inventoryitem.islockedinslot or not cache(r,v,units(v)) then return false,"cannot stow "..v.prefab end
    end
    for _,v in ipairs(recipe.ingredients) do
        local n=math.max(1,RoundBiasedUp(v.amount*a.components.builder.ingredientmod))
        if not materials(r,v.type,n) then return false,"cannot set aside surplus "..v.type end
        local _,actual=inv:Has(v.type,1)
        log(r,"MATERIAL",v.type.." carried="..actual.." ground="..tostring(r.ground[v.type] or "-"))
    end
    Dusk.WatchKits(r)
    listen(r,"builditem",function(_,data)
        local v=data and data.item
        if v and v.prefab=="torch" and data.recipe and data.recipe.name=="torch" then
            r.torches[v]=true
            log(r,"TORCH_BUILT","native builditem GUID="..v.GUID)
        end
    end)
    listen(r,"equip",function(_,data)
        if data and r.torches[data.item] then r.equipped=true; log(r,"TORCH_EQUIPPED","original crafted GUID="..data.item.GUID) end
    end)
    listen(r,"attackedbygrue",function() r.grue=(r.grue or 0)+1; log(r,"DARK_ATTACK") end)
    listen(r,"death",function(_,data) r.deathCause=data and data.cause end)
    if w.state.isfullmoon then w:PushEvent("ms_setmoonphase",{moonphase="new",iswaxing=true}) end
    w:PushEvent("ms_setphase","dusk")
    local untilNight=clock:GetTimeUntilPhase("night")
    r.nightLength=clock:GetTimeUntilPhase("day")-untilNight
    if r.nightLength<=0 then return false,"world has no night in its current clock segments" end
    clock:LongUpdate(math.max(0,untilNight-12))
    local ids={}
    for _,bag in ipairs(r.kits) do ids[#ids+1]=bag.GUID end
    log(r,"DUSK_STAGED",string.format("night in %.1fs length %.1fs original supply bags=%s",
        clock:GetTimeUntilPhase("night"),r.nightLength,table.concat(ids,",")))
    return true
end
function Dusk.Observe(r,log,finish)
    local w,a=TheWorld,r.actor
    if a.components.health:IsDead() or a:HasTag("playerghost") then
        return finish(r,"FAIL","died before dawn; cause="..tostring(r.deathCause or "unknown"))
    end
    if w.state.isnight then
        if not r.atNight then r.atNight=GetTime(); log(r,"NIGHT_BEGAN") end
        local dark=not a:IsInLight()
        local level=a.LightWatcher:GetLightValue()
        r.minLight=math.min(r.minLight or level,level)
        if dark~=r.dark then
            r.dark=dark
            if dark then r.darkSince=GetTime() end
            if not dark and r.darkSince then
                r.darkSeconds=(r.darkSeconds or 0)+GetTime()-r.darkSince
                r.darkSince=nil
            end
            log(r,dark and "IN_DARK" or "IN_LIGHT",string.format("native light=%.3f",level))
        end
        local hand=a.components.inventory:GetEquippedItem(EQUIPSLOTS.HANDS)
        if hand and r.torches[hand] and hand.components.burnable:IsBurning() and not dark and not r.lit then
            r.lit=true; r.equipped=true
            log(r,"BURNING_TORCH_IN_LIGHT",string.format("GUID=%d native light=%.3f",hand.GUID,level))
        end
    elseif r.atNight and w.state.isday then
        local elapsed=GetTime()-r.atNight
        local dark=(r.darkSeconds or 0)+(r.darkSince and GetTime()-r.darkSince or 0)
        log(r,"DAWN",string.format("survived %.1fs night; lowest light %.3f; dark %.1fs; darkness hits %d",
            elapsed,r.minLight or 0,dark,r.grue or 0))
        if elapsed<r.nightLength-1 then return finish(r,"INCOMPLETE","night ended ahead of the native schedule") end
        if not next(r.torches) then return finish(r,"INCOMPLETE","survived without crafting a torch") end
        if not r.equipped or not r.lit then return finish(r,"INCOMPLETE","survived without using a lit crafted torch at night") end
        return finish(r,"PASS","native torch crafted and equipped, observed lit, survived through dawn")
    end
    if GetTime()-r.start>r.nightLength+35 then finish(r,"INCOMPLETE","no complete dusk-to-dawn transition observed") end
end
function Dusk.Restore(r,log)
    local inv=r.actor.components.inventory
    for _,bag in ipairs(r.kits or {}) do
        if bag:IsValid() then
            local c=bag.components.container
            local changed=r.kitWatch and r.kitWatch[bag]
            if changed then
                for _,event in ipairs({"onopen","onputininventory","itemget","itemlose"}) do bag:RemoveEventCallback(event,changed) end
            end
            local untouched=not (r.changedKits and r.changedKits[bag]) and not bag.components.inventoryitem.owner
            if untouched and not c:IsOpenedByOthers(r.actor) and not r.actor.components.health:IsDead() then
                for slot=1,c:GetNumSlots() do
                    local v=c:GetItemInSlot(slot)
                    if v and inv:CanAcceptCount(v,units(v))>=units(v) then
                        local item=c:RemoveItem(v,true)
                        if item then inv:GiveItem(item,nil,bag:GetPosition()) end
                    end
                end
            end
            if c:IsEmpty() and untouched then bag:Remove()
            else
                bag.entity:SetCanSleep(true)
                log(r,"ORIGINALS_IN_BAG","original supplies retained in marked backpack GUID="..bag.GUID)
            end
        end
    end
end
return Dusk
