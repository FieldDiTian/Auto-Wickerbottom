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
local timer
timer=TheWorld:DoPeriodicTask(.05,function()
    assert(not actor.components.health:IsInvincible())
    local m=owner.machine
    local task=m and m.current
    local id=task and task.id
    local o=owner.playerOrder
    if stage==0 and task and task.chore and m.pending then
        print("[Priority040] autonomous",id,m.pending.name)
        actor.components.inventory:GiveItem(SpawnPrefab("pickaxe"))
        first=issue()
        stage=1
    elseif stage==1 and id=="player_order" and m.pending and o and o.id==first then
        print("[Priority040] accepted",first,m.pending.name)
        local p=actor:GetPosition()
        threat=SpawnPrefab("hound")
        threat.Transform:SetPosition(p.x+2,0,p.z)
        threat.components.combat:SetTarget(actor)
        threat:DoTaskInTime(4,threat.Remove)
        stage=2
    elseif stage==2 and id=="survive_pursuit" then
        assert(o and o.id==first)
        print("[Priority040] interrupted",first)
        stage=3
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
