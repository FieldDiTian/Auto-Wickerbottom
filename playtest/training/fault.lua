-- Loaded from a trial copy by train.py, never registered with Workshop.
assert(TheNet:IsDedicated() and TheNet:IsDedicatedOfflineCluster() and Shard_IsMaster())
assert(#GetPlayerClientTable()==0)
local mode=WICKER_TRAINING_FAULT
assert(mode=="control" or mode=="remove-target" or mode=="relocate-target" or mode=="move-interrupt")
local w,orders,rec=TheWorld,require("wicker_player_orders"),require("wicker_recorder")
local owner=w.components.wicker_survivor
local start=GetTime()
local actor,job,first,second,center,offset,trip,changed,seenMove,timer
local acquired={}
local function watchPickup(_,data)
    local action=data and data.action
    if not action or action.action~=ACTIONS.PICKUP or owner.playerOrder~=job then return end
    local item=action.target
    if item~=first and item~=second then return end
    local inv,prefab=actor.components.inventory,item.prefab
    local _,before=inv:Has(prefab,1)
    -- performaction fires before BufferedAction:Do(), even on a failed
    -- attempt. Count merged stacks too, without relying on item validity.
    action:AddSuccessAction(function()
        local _,after=inv:Has(prefab,1)
        if after>before and (mode~="move-interrupt" or seenMove) then
            acquired[item]=true
            rec.Note("pickup",{order=job.id,guid=item.GUID,prefab=prefab,before=before,after=after})
        end
    end)
end
local function log(stage,reason)
    local row={mode=mode,stage=stage,sim=GetTime(),reason=reason,order=job and job.id,
        first=first and first.GUID,second=second and second.GUID,
        gotFirst=acquired[first] or false,gotSecond=acquired[second] or false,
        moveReached=seenMove or false,elapsed=changed and GetTime()-changed}
    rec.Note("fault",row)
    print("[Fault] "..stage.." "..json.encode(row))
end
local function finish(success,reason)
    timer:Cancel()
    if actor and actor:IsValid() then actor:RemoveEventCallback("performaction",watchPickup) end
    log(success and "verified" or "failed",reason)
end
local function point()
    local here=actor:GetPosition()
    for i=0,23 do
        local angle=i*PI/12
        local dir=Vector3(math.cos(angle),0,math.sin(angle))
        local p=here+dir*10
        local clear=true
        for d=-4,13 do
            local q=here+dir*d
            if not w.Map:IsPassableAtPoint(q:Get()) or not w.Map:IsAboveGroundAtPoint(q:Get()) then
                clear=false
                break
            end
        end
        if clear and not TheSim:FindEntities(p.x,0,p.z,4,{"_inventoryitem"},{"INLIMBO"})[1] then
            return p,dir,here-dir*4
        end
    end
end
local function spawn(name,p)
    local item=assert(SpawnPrefab(name))
    item.Transform:SetPosition(p:Get())
    return item
end
local function run()
    if GetTime()-start>110 then return finish(false,changed and "recovery_timeout" or "trigger_not_reached") end
    if not actor then
        if not owner.actor or not owner.actor._wickerBrain or not owner.actor.sg or owner.actor.sg:HasStateTag("busy") then return end
        actor=owner.actor
        if owner.playerOrder or owner.moveOrder then return finish(false,"preexisting_order") end
        center,offset,trip=point()
        if not center then return finish(false,"no_test_strip") end
        -- Only these two fixture items may be removed or displaced. Natural
        -- ground items, player inventory, vitals and the task queue stay intact.
        first=spawn("flint",center-offset*2)
        second=spawn("rocks",center+offset*2)
        actor:ListenForEvent("performaction",watchPickup)
        local ok=orders.Scripted("fault-test","collect",{x=center.x,z=center.z})
        job=owner.playerOrder
        if not ok or not job or job.kind~="collect" then return finish(false,"order_refused") end
        return log("started")
    end
    if owner.actor~=actor or not actor:IsValid() or actor.components.health:IsDead() then return finish(false,"lost_actor") end
    if not changed then
        if owner.playerOrder~=job then return finish(false,"order_ended_before_injection") end
        local flight=actor._wickerBrain.flight
        if not flight or flight.action.target~=first or flight.action.action~=ACTIONS.PICKUP then return end
        if not first:IsValid() or first.components.inventoryitem.owner or actor:GetDistanceSqToInst(first)<4 then
            return finish(false,"missed_travel_window")
        end
        changed=GetTime()
        if mode=="remove-target" then
            first:Remove()
        elseif mode=="relocate-target" then
            first.Transform:SetPosition((center+offset*3):Get())
        elseif mode=="move-interrupt" then
            if not orders.Scripted("fault-test","move",{x=trip.x,z=trip.z}) then
                return finish(false,"move_refused")
            end
        end
        local capture=rec.Fault(mode)
        return log("triggered",capture)
    end
    if mode=="move-interrupt" and not owner.moveOrder and actor:GetPosition():DistSq(trip)<=2 then seenMove=true end
    if owner.playerOrder==job then return end
    if job.cancel or not job.message or not job.message:find("Marked area cleared",1,true) then
        return finish(false,"order_did_not_complete")
    end
    if mode=="move-interrupt" and not seenMove then return finish(false,"missed_move") end
    if not acquired[second] or (mode~="remove-target" and not acquired[first]) then
        return finish(false,"missing_native_pickup")
    end
    if mode=="remove-target" and acquired[first] then return finish(false,"removed_item_counted") end
    return finish(true,"same_order_completed")
end
timer=w:DoPeriodicTask(FRAMES,run)
log("armed")
