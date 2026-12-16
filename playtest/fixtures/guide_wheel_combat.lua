-- Appended to guide_wheel_setup.lua. Leave the target free once the order arrives.
local guide=give(player.components.inventory,"wicker_command_quill")
for _,k in ipairs({"spear","armorwood","footballhat","torch"}) do give(actor.components.inventory,k) end
mark=Vector3(world.Map:GetTileCenterPoint(mark:Get()))
local order,foe,time
world._wickerDuelTrace=true
local hits,taken,lost,swings,chase,windows,lastPos
world:DoPeriodicTask(FRAMES,function()
    if order and foe:IsValid() and foe.sg:HasStateTag("running") and foe.components.combat.target==actor
        and foe.components.combat:InCooldown() then
        local here,there=actor:GetPosition(),foe:GetPosition()
        if lastPos then
            chase=chase+math.max(0,lastPos:Dist(there)-here:Dist(there))
        else windows=windows+1 end
        lastPos=here
    else lastPos=nil end
end)
actor:ListenForEvent("attacked",function(_,data)
    if foe then
        taken=taken+1
        print("[Audit] HIT "..tostring(data.attacker and data.attacker.prefab).." "..GetTime().." "..actor.sg.currentstate.name)
    end
end)
actor:ListenForEvent("healthdelta",function(_,d)
    if foe and d and (d.amount or 0)<0 then lost=lost-d.amount end
end)
actor:ListenForEvent("onhitother",function(_,d)
    if foe and d.target==foe then hits=hits+1 end
end)
local cane
local function ready(name,withCane)
    assert(not foe and not order and not actor.components.health:IsInvincible())
    local inv=actor.components.inventory
    if cane then inv:RemoveItem(cane,true):Remove() cane=nil end
    if withCane then cane=give(inv,"cane") end
    assert((require("wicker_combat_gear").Cane(actor._wickerBrain.house)~=nil)==withCane)
    print("[Audit] KIT "..name.." cane="..tostring(withCane))
    hits,taken,lost,swings,chase,windows,lastPos=0,0,0,0,0,0,nil
    -- The Guide holder has to stand within eight units to cast. A disguise
    -- keeps the observer out of the merm fight without touching its brain.
    if name~="pigman" and not player:HasTag("merm") then
        player.components.inventory:Equip(SpawnPrefab("mermhat"))
        assert(player:HasTag("merm"))
    end
    player.Physics:Teleport(mark.x,0,mark.z-4)
    local spot=mark+Vector3(4,0,0)
    actor.Physics:Teleport(mark.x-7,0,mark.z)
    foe=place(name,4,0)
    local nearby=TheSim:FindEntities(spot.x,0,spot.z,22,nil,{"INLIMBO"},{"pig","merm","monster"})
    for _,other in ipairs(nearby) do
        if other~=foe then print("[Audit] NEIGHBOUR "..other.prefab.." "..other.GUID) end
    end
    foe:ListenForEvent("newstate",function(v)
        if v==foe and v.sg:HasStateTag("attack") and v.components.combat.target==actor then
            swings=swings+1
            print("[Audit] SWING "..GetTime().." "..actor.sg.currentstate.name.." ordered="..tostring(state.playerOrder~=nil))
        end
    end)
    foe:ListenForEvent("death",function() print("[Audit] DEAD "..foe.GUID.." hits="..hits.." hp="..actor.components.health.currenthealth) end)
    print(string.format("[Audit] TARGET %.3f %.3f %d",spot.x,spot.z,foe.GUID))
end
local audit={prepare=ready}
world._wheelAudit=audit
print("[Audit] POST "..mark.x.." "..mark.z)
function audit.attack()
    assert(state.standby.defend and require("wicker_command_area").InTile(state.standby,actor:GetPosition()))
    audit.down,audit.left,audit.back,audit.attacker=nil,nil,nil,nil
    audit.wave=(audit.wave or 0)+1
    local v=place("pigman",7,0)
    local function trigger()
        if not v:IsValid() then return end
        assert(not v.components.health:IsDead() and v.components.health:GetPercent()==1)
        print("[Audit] NEUTRAL untouched")
        v.components.combat:SetTarget(actor)
        audit.attacker=v
    end
    v:ListenForEvent("death",function()
        -- The short counter can finish inside one turf. Displace her at
        -- the end so we also verify the walk back, even in that case.
        actor.Physics:Teleport(mark.x-5,0,mark.z)
        print("[Audit] DISPLACED after kill")
        audit.down=true
    end)
    world:DoTaskInTime(2,trigger)
end
world:DoPeriodicTask(.05,function()
    local post=state.standby
    if post and post.defend then
        local inside=require("wicker_command_area").InTile(post,actor:GetPosition())
        if not audit.arrived and inside then
            assert(post.x==mark.x and post.z==mark.z)
            audit.arrived=true
            print("[Audit] ON POST")
        elseif audit.attacker and not inside then audit.left=true
        elseif audit.down and inside and not audit.back then
            audit.back=true
            print("[Audit] RETURNED left="..tostring(audit.left).." hp="..actor.components.health.currenthealth.." wave="..audit.wave)
        end
    end
    if state.lastPlayerOrder and state.lastPlayerOrder~=audit.last then
        audit.last=state.lastPlayerOrder
        print("[Audit] RECEIPT "..audit.last)
    end
    if foe and not order and state.playerOrder then
        order=state.playerOrder
        time=GetTime()
        print("[Audit] ORDER "..order.id.." "..order.kind.." "..foe.prefab.." matched="..tostring(require("wicker_combat_targets").Hunted(foe)))
    end
    if foe and not order and foe:IsValid() then
        local q=mark+Vector3(4,0,0)
        if foe:GetDistanceSqToPoint(q:Get())>1 then foe.Physics:Teleport(q:Get()) end
    end
    if order and state.playerOrder~=order then
        print("[Audit] RESULT id="..order.id.." hits="..hits.." killed="..tostring(order.kills==1).." seconds="..(GetTime()-time).." hp="..actor.components.health.currenthealth.." taken="..taken.." lost="..lost.." windups="..swings..string.format(" runs=%d chase=%.2f",windows,chase).." god="..tostring(actor.components.health:IsInvincible()).." receipt="..tostring(state.lastPlayerOrder))
        order,foe=nil,nil
    end
end)
