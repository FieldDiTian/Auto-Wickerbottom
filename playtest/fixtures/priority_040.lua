-- Start while a home job has an in-flight action, then exercise the real
-- Guide worker, danger veto, resume, and cancellation in the same shard.
assert(TheNet:IsDedicatedOfflineCluster())
local c=TheWorld.components
local owner=c.wicker_survivor
local actor=assert(owner.actor)
local f=c.wicker_test_site.frame
local Orders=require("wicker_player_orders")
local stage,first,second,stone,threat,untilTime,last=0
local function place(v)
    local p=actor:GetPosition()
    local best,dist
    for i=0,15 do
        local x,z=f.x+13*math.cos(i*math.pi/8),f.z+13*math.sin(i*math.pi/8)
        if TheWorld.Map:IsPassableAtPoint(x,0,z) and #TheSim:FindEntities(x,0,z,1.5,nil,{"FX","INLIMBO"})==0 then
            local d=p:DistSq(Vector3(x,0,z))
            if not dist or d>dist then best,dist={x=x,z=z},d end
        end
    end
    assert(best)
    v.Transform:SetPosition(best.x,0,best.z)
    return best
end
local function issue()
    stone=SpawnPrefab("rock1")
    local pos=place(stone)
    assert(Orders.Scripted("QA040","mine",pos))
    return owner.playerOrder.id
end
local encounter=require("robot/encounter")
local observe=encounter.Observe
local seen,contactAt,placedAt
local recorder=require("wicker_recorder")
local note=recorder.Note
local plans=0
recorder.Note=function(kind,r)
    note(kind,r)
    if kind=="search" and r.method=="feed" then
        plans=plans+1
        if plans==1 or r.status=="found" then print("[Feed040]",plans,r.status,r.methods,r.expanded,r.path) end
    end
end
encounter.Observe=function(a,kind,v,...)
    local row,contact=observe(a,kind,v,...)
    if v and v==threat and row and row.active and not contact then
        seen=seen or GetTime()
    end
    if v and v==threat and contact and not contactAt then
        contactAt=GetTime()
        print("[Priority040] contact",kind,actor:GetPosition():Dist(v:GetPosition()))
    end
    return row,contact
end
local timer
timer=TheWorld:DoPeriodicTask(.05,function()
    assert(not actor.components.health:IsInvincible())
    local m=owner.machine
    local task=m and m.current
    local id=task and task.id
    local o=owner.playerOrder
    if stage==0 and task and task.chore and m.pending then
        recorder.Note=note
        if id=="feed_beefalo" then assert(plans>0 and plans<=8,"too many feed replans before the first action") end
        print("[Priority040] autonomous",id,m.pending.name)
        actor.components.inventory:GiveItem(SpawnPrefab("pickaxe"))
        first=issue()
        stage=1
    elseif stage==1 and id=="player_order" and m.pending and o and o.id==first then
        print("[Priority040] accepted",first,m.pending.name)
        local p=actor:GetPosition()
        threat=SpawnPrefab("hound")
        for i=0,15 do
            local x,z=p.x+11*math.cos(i*math.pi/8),p.z+11*math.sin(i*math.pi/8)
            if TheWorld.Map:IsPassableAtPoint(x,0,z) then
                threat.Transform:SetPosition(x,0,z)
                break
            end
        end
        threat.components.combat:SetTarget(actor)
        stage=1.5
    elseif stage==1.5 then
        assert(o and o.id==first and id=="player_order","distant pursuer interrupted a valid order")
        if seen and GetTime()>seen+.1 then
            print("[Priority040] distant",first,id,actor:GetPosition():Dist(threat:GetPosition()))
            -- A running hound may still have a physics velocity. Move it to
            -- passable ground and verify the real observer sees the contact.
            local p=actor:GetPosition()
            local placed=false
            threat.components.locomotor:Stop()
            for i=0,15 do
                local x,z=p.x+2*math.cos(i*math.pi/8),p.z+2*math.sin(i*math.pi/8)
                if TheWorld.Map:IsPassableAtPoint(x,0,z) then
                    threat.Physics:Teleport(x,0,z)
                    placed=true
                    break
                end
            end
            threat.components.combat:SetTarget(actor)
            assert(placed and threat.components.combat.target==actor)
            placedAt=GetTime()
            print("[Priority040] placed",actor:GetPosition():Dist(threat:GetPosition()))
            stage=2
        end
    elseif stage==2 and id=="survive_pursuit" then
        encounter.Observe=observe
        assert(contactAt and o and o.id==first)
        print("[Priority040] interrupted",first)
        if threat:IsValid() then threat:DoTaskInTime(1,threat.Remove) end
        stage=3
    elseif stage==2 and (not threat:IsValid() or not o or GetTime()>placedAt+4) then
        error(contactAt and "contact did not interrupt work" or "no near contact observed")
    elseif stage==2 and not contactAt then
        -- The actor can be running while the first action is still EQUIP.
        -- Keep the fixture in contact range until the observer samples it.
        -- The production observer, arbiter and worker receive no direct calls.
        local p=actor:GetPosition()
        if actor:GetPosition():Dist(threat:GetPosition())>2.5 then
            for i=0,15 do
                local x,z=p.x+1.8*math.cos(i*math.pi/8),p.z+1.8*math.sin(i*math.pi/8)
                if TheWorld.Map:IsPassableAtPoint(x,0,z) then
                    threat.Physics:Teleport(x,0,z)
                    break
                end
            end
        end
        if threat.components.combat.target~=actor then threat.components.combat:SetTarget(actor) end
    elseif stage==3 and id and id~="survive_pursuit" then
        assert(id=="player_order" and o.id==first and task.origin.order==first,id)
        print("[Priority040] resumed",first)
        stage=4
    elseif stage==4 and not o then
        assert(not stone:IsValid(),"first rock still present")
        print("[Priority040] completed",first,owner.lastPlayerOrder)
        second=issue()
        assert(second>first)
        stage=5
    elseif stage==5 and id=="player_order" and o and o.id==second and m.pending then
        last=stone.components.workable:GetWorkLeft()
        assert(Orders.Scripted("QA040","cancel",{}))
        print("[Priority040] cancel",second)
        stage=6
    elseif stage==6 and not o then
        untilTime=GetTime()+15
        stage=7
    elseif stage==7 then
        assert(not o and id~="player_order" and stone:IsValid() and stone.components.workable:GetWorkLeft()==last)
        if GetTime()>=untilTime then
            print("[Priority040] PASS",first,second,last,owner.lastPlayerOrder)
            timer:Cancel()
        end
    end
end)
