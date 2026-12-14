-- Right-click Wickerbottom to see what she carries, in a chest-style panel
-- (widgets/wicker_pack_panel). The server owns every item: it sends a
-- snapshot of her slots twice a second while the panel is open and applies
-- each slot click with the native inventory calls, like a vanilla container.
local Pack={}
local ns="wicker_resident_pack"
local json=require("json")

local function canInspect(player,actor)
    return player and player:IsValid() and actor and actor:IsValid() and player~=actor
        and actor:HasTag("wicker_autonomous_survivor") and not IsEntityDeadOrGhost(player)
        and not IsEntityDeadOrGhost(actor) and player:IsNear(actor,5) and CanEntitySeeTarget(player,actor)
end

local function round(x) return x and math.floor(x*100+.5)/100 or nil end

-- {guid, prefab, stack, texture, durability %, freshness %}
local function entry(item)
    if not item then return false end
    local c=item.components
    local ii=c.inventoryitem
    local wear=c.finiteuses or c.fueled or c.armor
    return {item.GUID,item.prefab,c.stackable and c.stackable:StackSize() or 1,
        (ii.imagename or item.prefab)..".tex",wear and round(wear:GetPercent()) or nil,
        c.perishable and round(c.perishable:GetPercent()) or nil}
end

local function slots(src)
    local list={}
    for i=1,src and src:GetNumSlots() or 0 do list[i]=entry(src:GetItemInSlot(i)) end
    return list
end

local function snapshot(a)
    local inv=a.components.inventory
    local data={main=slots(inv),equip={}}
    for slot,item in pairs(inv.equipslots) do data.equip[slot]=entry(item) end
    local pack=inv:GetOverflowContainer()
    if pack then data.pack={prefab=pack.inst.prefab,slots=slots(pack)} end
    return data
end

-- One click on her slot, with the player's cursor as the other hand.
-- Empty cursor: take the stack (Shift: straight into the player's pack).
-- Full cursor: place, stack, or swap with what is in the slot.
local function click(p,a,bag,slot,guid,shift)
    local pinv,ainv=p.components.inventory,a.components.inventory
    local src=bag==2 and ainv:GetOverflowContainer() or ainv
    if not src or slot<1 or slot>src:GetNumSlots() then return end
    local item=src:GetItemInSlot(slot)
    if (item and item.GUID or 0)~=guid then return end
    if item and item.components.inventoryitem.islockedinslot then return end
    local active=pinv:GetActiveItem()
    if not active then
        if not item then return end
        local n=item.components.stackable and item.components.stackable:StackSize() or 1
        if shift then
            if pinv:CanAcceptCount(item,n)<n then return end
            local moved=src:RemoveItem(item,true)
            if moved then moved.prevslot,moved.prevcontainer=nil,nil;pinv:GiveItem(moved,nil,a:GetPosition()) end
        else
            local moved=src:RemoveItem(item,true)
            if moved then moved.prevslot,moved.prevcontainer=nil,nil;pinv:GiveActiveItem(moved) end
        end
        return
    end
    if not src:CanTakeItemInSlot(active,slot) then return end
    local stacks=item and item.prefab==active.prefab and item.components.stackable and active.components.stackable
        and item.components.stackable:CanStackWith(active)
    if item and not stacks then
        -- Swap: her item goes onto the player's cursor.
        local held=pinv:RemoveItem(active,true)
        local mine=src:RemoveItem(item,true)
        if not held or not mine then return end
        mine.prevslot,mine.prevcontainer=nil,nil
        src:GiveItem(held,slot)
        pinv:GiveActiveItem(mine)
        return
    end
    local n=active.components.stackable and active.components.stackable:StackSize() or 1
    if stacks then
        local room=item.components.stackable:RoomLeft()
        if room<=0 then return end
        if room<n then
            item.components.stackable:Put(active.components.stackable:Get(room))
            return
        end
    end
    local held=pinv:RemoveItem(active,true)
    if held then src:GiveItem(held,slot) end
end

-- Her worn and held gear, in the panel's order. A click takes it like a
-- vanilla equip slot: empty cursor unequips onto the cursor (Shift: into
-- the player's inventory); an item for that slot on the cursor swaps in.
local EQUIP_ORDER={EQUIPSLOTS.HANDS,EQUIPSLOTS.BODY,EQUIPSLOTS.HEAD}
-- Backpacks never sit in an inventory slot or on the cursor. Like picking
-- one up off the ground, taking hers puts it on the player's back (their own
-- backpack drops at their feet, other body gear goes to their inventory).
local function carry(p,a,item,shift)
    local pinv=p.components.inventory
    item.prevslot,item.prevcontainer=nil,nil
    if not item.components.inventoryitem.cangoincontainer then
        if not pinv:Equip(item) then
            local x,_,z=p.Transform:GetWorldPosition()
            item.Transform:SetPosition(x,0,z)
            item.components.inventoryitem:OnDropped(true)
        end
    elseif shift then pinv:GiveItem(item,nil,a:GetPosition())
    else pinv:GiveActiveItem(item) end
end

local function equipClick(p,a,index,guid,shift)
    local slot=EQUIP_ORDER[index]
    if not slot then return end
    local pinv,ainv=p.components.inventory,a.components.inventory
    local item=ainv:GetEquippedItem(slot)
    if (item and item.GUID or 0)~=guid then return end
    if item and item.components.equippable.preventunequipping then return end
    local active=pinv:GetActiveItem()
    if active then
        local eq=active.components.equippable
        if not eq or eq.equipslot~=slot or eq:IsRestricted(a) then return end
        local held=pinv:RemoveItem(active,true)
        if not held then return end
        local old=item and ainv:Unequip(slot)
        ainv:Equip(held)
        if old then carry(p,a,old,false) end
        return
    end
    if not item or shift and item.components.inventoryitem.cangoincontainer and pinv:CanAcceptCount(item,1)<1 then return end
    local old=ainv:Unequip(slot)
    if not old then return end
    carry(p,a,old,shift)
end

function Pack.Register(env)
    local function tell(p,ticket,data)
        env.SendModRPCToClient(env.GetClientModRPC(ns,"show"),p.userid,ticket,data)
    end
    local function close(p,removed)
        local s=p._wickerPack
        if s then
            s.timer:Cancel()
            p._wickerPack=nil
            if not removed then
                p:RemoveEventCallback("onremove",s.leave)
                tell(p,s.id,"")
            end
            local a=s.actor
            local viewers=a._wickerPackViewers
            if viewers then
                viewers[p]=nil
                if not next(viewers) then
                    a._wickerPackViewers=nil
                    if a:IsValid() and a._wickerBrain then a._wickerBrain:WakeForDecision() end
                end
            end
        end
    end
    local function refresh(p)
        local s=p._wickerPack
        if not s then return end
        local a=s.actor
        if TheWorld.components.wicker_survivor.actor~=a or not canInspect(p,a) then close(p);return end
        local data=json.encode(snapshot(a))
        if data~=s.sent then s.sent=data;tell(p,s.id,data) end
    end
    local serial=0
    local function open(act)
        local p,a=act.doer,act.target
        if not canInspect(p,a) or not p.userid or p.userid=="" or TheWorld.components.wicker_survivor.actor~=a then return false end
        -- Right-clicking her again closes the panel, like a chest.
        if p._wickerPack and p._wickerPack.actor==a then close(p);return true end
        close(p)
        serial=serial+1
        local first=not a._wickerPackViewers
        a._wickerPackViewers=a._wickerPackViewers or {}
        a._wickerPackViewers[p]=true
        if first and a._wickerBrain then a._wickerBrain:PauseForInspection() end
        local function leave() close(p,true) end
        p._wickerPack={id=serial,actor=a,timer=p:DoPeriodicTask(.5,refresh),leave=leave}
        p:ListenForEvent("onremove",leave)
        refresh(p)
        return true
    end
    local zh=require("languages/loc").GetLocaleCode():sub(1,2)=="zh"
    local action=env.AddAction("WICKER_PACK",zh and "打开背包" or "Open inventory",open)
    action.rmb=true
    action.distance=2.5
    action.priority=3
    env.AddComponentAction("SCENE","inspectable",function(a,p,actions,right)
        if right and a:HasTag("wicker_autonomous_survivor") and not IsEntityDeadOrGhost(a) and not IsEntityDeadOrGhost(p)
            and p.replica.inventory and not p.replica.inventory:GetActiveItem()
            and p.components.playercontroller and not p.components.playercontroller:IsControlPressed(CONTROL_FORCE_ATTACK) then
            actions[#actions+1]=action
        end
    end)
    for _,sg in ipairs({"wilson","wilson_client"}) do env.AddStategraphActionHandler(sg,ActionHandler(action,"doshortaction")) end
    env.AddModRPCHandler(ns,"close",function(p,id)
        if p._wickerPack and p._wickerPack.id==id then close(p) end
    end)
    env.AddModRPCHandler(ns,"slot",function(p,id,bag,slot,guid,shift)
        local s=p._wickerPack
        if not s or s.id~=id or (bag~=1 and bag~=2 and bag~=3) or type(slot)~="number" or slot~=math.floor(slot)
            or type(guid)~="number" then return end
        local a=s.actor
        if not canInspect(p,a) or TheWorld.components.wicker_survivor.actor~=a then close(p);return end
        if bag==3 then equipClick(p,a,slot,guid,shift==true) else click(p,a,bag,slot,guid,shift==true) end
        refresh(p)
    end)

    local view,last,closed=nil,0,0
    local function shut()
        if view then view:Shut();view=nil end
    end
    env.AddClientModRPCHandler(ns,"show",function(id,wire)
        if id<last or id<=closed then return end
        last=id
        if wire=="" then
            closed=id
            shut()
            return
        end
        local hud=ThePlayer and ThePlayer.HUD
        if not hud then
            env.SendModRPCToServer(env.GetModRPC(ns,"close"),id)
            return
        end
        if not view or view.ticket~=id then
            shut()
            view=hud.controls.containerroot:AddChild(require("widgets/wicker_pack_panel")(ThePlayer,
                function(bag,slot,guid,shift)
                    env.SendModRPCToServer(env.GetModRPC(ns,"slot"),id,bag,slot,guid,shift)
                end))
            view.ticket=id
            view.inst:ListenForEvent("onremove",function()
                if view and view.ticket==id then
                    view=nil
                    env.SendModRPCToServer(env.GetModRPC(ns,"close"),id)
                end
            end)
            view:MoveToBack()
        end
        view:Refresh(json.decode(wire))
    end)
end
Pack.Click=click
Pack.EquipClick=equipClick
Pack.Snapshot=snapshot
return Pack
