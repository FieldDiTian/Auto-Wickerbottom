local Dismiss = {}
local TAG = "wicker_autonomous_survivor"
local RANGE = 6

local function nearby(player, actor)
    return type(actor) == "table" and actor.IsValid and actor:IsValid() and actor.prefab == "wickerbottom"
        and actor:HasTag(TAG) and not actor:HasTag("INLIMBO") and player:IsNear(actor, RANGE)
        and CanEntitySeeTarget(player, actor)
end

function Dismiss.DropPossessions(actor)
    local inv = actor.components.inventory
    if not inv then return false end
    local items = {}
    for _, item in pairs(inv.itemslots) do table.insert(items, item) end
    for _, item in pairs(inv.equipslots) do table.insert(items, item) end
    if inv:GetActiveItem() then table.insert(items, inv:GetActiveItem()) end
    for _, item in ipairs(items) do
        -- A mod can bind a slot to the actor. Keep the resident alive if
        -- vanilla cannot put that item on the ground.
        if not item.components.inventoryitem or item.components.inventoryitem.islockedinslot then return false end
    end
    for _, item in ipairs(items) do
        -- Unequipping a modded bag may itself release other items.
        -- Drop only stacks that still belong directly to the actor.
        if item:IsValid() and item.components.inventoryitem.owner == actor then
            inv:DropItem(item, true, true)
        end
    end
    return not inv:GetActiveItem() and next(inv.itemslots) == nil and next(inv.equipslots) == nil
end

local function perform(act)
    local player,guide,actor=act.doer,act.invobject,act.target
    local inv=player and player:IsValid() and player.components.inventory
    if not TheWorld.ismastersim or not inv or not player:HasTag("player") or not player.userid or player.userid==""
        or IsEntityDeadOrGhost(player) or player==actor or not nearby(player,actor)
        or not require("wicker_guide_inventory").HeldBy(guide,player) then return false end
    local bag=inv:GetOverflowContainer()
    if inv:GetActiveItem()~=guide and not inv:GetItemSlot(guide) and not (bag and bag:GetItemSlot(guide)) then return false end
    local world=TheWorld.components
    local dismissed=world.wicker_survivor and world.wicker_survivor.actor==actor and world.wicker_shard_travel
        and world.wicker_shard_travel:Dismiss(actor,Dismiss.DropPossessions) or false
    if not dismissed then
        local why=world.wicker_survivor and world.wicker_survivor.swap
            and "请先换回控制权 / Swap control back first"
            or "无法在当前分片完成遣散和物品交接 / Could not finish dismissal and item handover on this shard"
        require("wicker_feedback").Refused(player,"dismiss",why)
    end
    return dismissed
end

function Dismiss.Register(env)
    local zh=require("languages/loc").GetLocaleCode():sub(1,2)=="zh"
    local action=env.AddAction("WICKER_DISMISS",zh and "遣散维克巴顿" or "Dismiss Wickerbottom",perform)
    action.distance=2.5
    action.priority=5
    action.invalid_hold_action=true
    env.AddComponentAction("USEITEM","spellbook",function(guide,player,target,actions,right)
        if not right or guide.prefab~="wicker_command_quill" or not nearby(player,target)
            or IsEntityDeadOrGhost(player) or not guide.replica.inventoryitem:IsGrandOwner(player) then return end
        local active=player.replica.inventory:GetActiveItem()
        -- The stock mouse RightClick RPC reconstructs force-attack on the server.
        -- The controller's separate use-item-on-scene RPC selects a pocket item
        -- directly and supplies the item and target without keyboard modifiers.
        if active==nil or active==guide and player.components.playercontroller:IsControlPressed(CONTROL_FORCE_ATTACK) then
            actions[#actions+1]=action
        end
    end)
    for _,sg in ipairs({"wilson","wilson_client"}) do
        env.AddStategraphActionHandler(sg,ActionHandler(action,"give"))
    end
end

return Dismiss
