local Pack={}
local ns="wicker_resident_pack"
local json=require("json")

local function canInspect(player,actor)
    return player and player:IsValid() and actor and actor:IsValid() and player~=actor
        and actor:HasTag("wicker_autonomous_survivor") and not IsEntityDeadOrGhost(player)
        and not IsEntityDeadOrGhost(actor) and player:IsNear(actor,5) and CanEntitySeeTarget(player,actor)
end

local function entry(item)
    if not item then return false end
    local ii=item.components.inventoryitem
    return {item.GUID,item.prefab,item.components.stackable and item.components.stackable:StackSize() or 1,
        (ii.imagename or item.prefab)..".tex"}
end

local function inventory(owner)
    local inv=owner.components.inventory
    local function slots(src)
        local list={}
        for i=1,src and src:GetNumSlots() or 0 do list[i]=entry(src:GetItemInSlot(i)) end
        return list
    end
    return {slots(inv),slots(inv:GetOverflowContainer())}
end

function Pack.Register(env)
    local function tell(p,ticket,data)
        env.SendModRPCToClient(env.GetClientModRPC(ns,"show"),p.userid,ticket,data)
    end
    local function close(p)
        local s=p._wickerPack
        if s then
            s.timer:Cancel()
            p._wickerPack=nil
            tell(p,s.id,"")
        end
    end
    local function refresh(p)
        local s=p._wickerPack
        if not s then return end
        local a=s.actor
        if TheWorld.components.wicker_survivor.actor~=a or not canInspect(p,a) then close(p);return end
        local equipped={}
        for slot,item in pairs(a.components.inventory.equipslots) do equipped[#equipped+1]={slot,entry(item)} end
        table.sort(equipped,function(x,y) return tostring(x[1])<tostring(y[1]) end)
        local data=json.encode({inventory(a),inventory(p),equipped,entry(a.components.inventory:GetActiveItem())})
        if data~=s.sent then s.sent=data;tell(p,s.id,data) end
    end
    local serial=0
    local function open(act)
        local p,a=act.doer,act.target
        if not canInspect(p,a) or not p.userid or p.userid=="" or TheWorld.components.wicker_survivor.actor~=a then return false end
        close(p)
        serial=serial+1
        p._wickerPack={id=serial,actor=a,timer=p:DoPeriodicTask(.5,refresh)}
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
    env.AddModRPCHandler(ns,"transfer",function(p,id,side,bag,slot,guid)
        local s=p._wickerPack
        if not s or s.id~=id or (side~=1 and side~=2) or (bag~=1 and bag~=2)
            or type(slot)~="number" or slot~=math.floor(slot) then return end
        local a=s.actor
        if not canInspect(p,a) or TheWorld.components.wicker_survivor.actor~=a then close(p);return end
        local from=side==1 and a or p
        local to=(side==1 and p or a).components.inventory
        local src=from.components.inventory
        if bag==2 then src=src:GetOverflowContainer() end
        local item=src and src:GetItemInSlot(slot)
        if item and item.GUID==guid and item.components.inventoryitem:GetGrandOwner()==from
            and not item.components.inventoryitem.islockedinslot then
            local n=item.components.stackable and item.components.stackable:StackSize() or 1
            if to:CanTakeItemInSlot(item) and to:CanAcceptCount(item,n)>=n then
                local moved=src:RemoveItem(item,true)
                if moved then
                    moved.prevslot,moved.prevcontainer=nil,nil
                    to:GiveItem(moved,nil,from:GetPosition())
                end
            end
        end
        refresh(p)
    end)
    local screen,last,closed=nil,0,0
    env.AddClientModRPCHandler(ns,"show",function(id,wire)
        if id<last or id<=closed then return end
        last=id
        if wire=="" then
            closed=id
            if screen then screen:Close();screen=nil end
            return
        end
        if not screen or screen.ticket~=id then
            if screen then screen:Close() end
            screen=require("screens/wicker_pack")(id,function()
                closed=math.max(closed,id)
                env.SendModRPCToServer(env.GetModRPC(ns,"close"),id)
                screen=nil
            end,function(side,bag,slot,guid)
                env.SendModRPCToServer(env.GetModRPC(ns,"transfer"),id,side,bag,slot,guid)
            end)
            TheFrontEnd:PushScreen(screen)
        end
        screen:Refresh(json.decode(wire))
    end)
end
return Pack
