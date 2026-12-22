-- Shared combat movement. Only the live locomotor knows the combined
-- effects of equipment, terrain, grogginess and other speed modifiers.
local Movement={}

function Movement.Speed(actor)
    return math.max(.01,actor.components.locomotor:GetRunSpeed())
end

function Movement.HoldingCane(actor)
    local hand=actor.components.inventory:GetEquippedItem(EQUIPSLOTS.HANDS)
    return hand~=nil and (hand.prefab=="cane" or hand.prefab=="orangestaff")
end

-- EQUIP is normally instant. The picker can decline, or the stategraph
-- can block a swap. No caller budgets the speedup before reading back.
function Movement.Equip(h,cane)
    local actor=h.actor
    local c=actor.components
    if not cane or c.inventory:GetEquippedItem(EQUIPSLOTS.HANDS)==cane then return false end
    local picker=c.playeractionpicker
    local equip=h.findAction(picker:GetInventoryActions(cane,false),ACTIONS.EQUIP)
        or h.findAction(picker:GetInventoryActions(cane,true),ACTIONS.EQUIP)
    if not equip then return false end
    actor:PushBufferedAction(equip)
    return c.inventory:GetEquippedItem(EQUIPSLOTS.HANDS)==cane
end

-- Leave four frames for the brain, changing direction and an imperfect
-- stop. Recheck each frame while waiting: a lost cane or slow changes the
-- latest safe start. Moving / multi-stage attacks may require an immediate
-- step even when the endpoint appears close.
function Movement.Delay(actor,distance,left)
    local frames=math.floor(left/FRAMES+.001)
    local walk=math.ceil(distance/(Movement.Speed(actor)*FRAMES)-.001)
    return math.max(0,frames-walk-4)*FRAMES
end

function Movement.Wait(h,run,key,delay,urgent)
    local wake=urgent and h.reflex or h.wakeForDecision
    if not wake then return end
    if urgent and run.wake then run.wake:Cancel() run.wake=nil end
    if run.wake then return end
    run.wake=h.actor:DoTaskInTime(urgent and math.min(delay,FRAMES) or delay,function()
        run.wake=nil
        if h[key]==run then wake() end
    end)
end

function Movement.Trace(actor,kind,v,elapsed,impact,distance)
    if not TheWorld._wickerDuelTrace then return end
    print(string.format("[Wickerbot] STEP %s %s windup=%.3f impact=%.3f walk=%.2f speed=%.2f cane=%s",
        kind,v.prefab,elapsed,impact,distance,Movement.Speed(actor),tostring(Movement.HoldingCane(actor))))
end

return Movement
