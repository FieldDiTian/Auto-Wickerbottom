-- Fighting beside the Guide holder, with the real brain on a smoke-mode
-- server. A stand-in player (a spawned Wilson in AllPlayers, user KU_assist,
-- 5000 health) holds the creature's aggro: it "hits" the creature every 2 s.
-- DUEL_CONFIG = {cases={"standby_dragonfly","follow_spider"}, kit={...},
--   stance="hold", limit=120, timescale=2, trace=false}
local cfg=DUEL_CONFIG or {}
TheWorld._wickerDuelTrace=cfg.trace or nil
local function out(...) print("[Duel] "..table.concat({...}," ")) end
local a
for _,p in ipairs(AllPlayers) do
    if p.prefab=="wickerbottom" and (p.userid or "")=="" then a=p end
end
assert(a and a._wickerBrain,"no server-controlled Wickerbottom")
assert(require("wicker_combat_stance").Set(cfg.stance or "hold"))
local Orders=require("wicker_player_orders")
local owner=TheWorld.components.wicker_survivor
local USER="KU_assist"

local function open(p)
    if not TheWorld.Map:IsAboveGroundAtPoint(p:Get()) or
        #TheSim:FindEntities(p.x,0,p.z,40,nil,{"INLIMBO"},{"hostile","monster","animal","epic","beefalo","tentacle","structure","pig","merm"})>0 then return end
    for i=0,11 do
        local t=i*math.pi/6
        local x,z=p.x+25*math.cos(t),p.z+25*math.sin(t)
        if not TheWorld.Map:IsAboveGroundAtPoint(x,0,z) or not TheWorld.Pathfinder:IsClear(p.x,0,p.z,x,0,z,{ignorewalls=false}) then return end
    end
    return true
end
local origin
for _,n in ipairs(TheWorld.topology.nodes) do
    local p=Vector3(n.x,0,n.y)
    if open(p) then origin=p break end
end
assert(origin,"no open area")
TheWorld:PushEvent("ms_setclocksegs",{day=16,dusk=0,night=0})
TheWorld:PushEvent("ms_setphase","day")
TheWorld:PushEvent("ms_setseason","autumn")
TheSim:SetTimeScale(cfg.timescale or 2)

local inv=a.components.inventory
for _,slot in pairs(EQUIPSLOTS) do
    local old=inv:GetEquippedItem(slot)
    if old and slot~=EQUIPSLOTS.BEARD then inv:RemoveItem(old,true):Remove() end
end
for _,item in ipairs(inv:FindItems(function(i) return i.components.weapon or i.components.armor end)) do inv:RemoveItem(item,true):Remove() end
for _,name in ipairs(cfg.kit or {"spear","armorwood","cane"}) do inv:GiveItem(SpawnPrefab(name)) end
local c=a.components
c.health:SetCurrentHealth(c.health.maxhealth)
c.hunger:SetPercent(1) c.sanity:SetPercent(1) c.temperature:SetTemperature(25)
a.components.locomotor:Stop()
a.Physics:Teleport((origin+Vector3(4,0,0)):Get())

local dummy=SpawnPrefab("wilson")
dummy.userid=USER
dummy.Physics:Teleport(origin:Get())
dummy.components.health:SetMaxHealth(5000)
table.insert(AllPlayers,dummy)
local function keep() if dummy:IsValid() then dummy.components.health:SetPercent(1) end end

local j={given=0,dealt=0,taken=0,lost=0,lowest=c.health.currenthealth,far=0,start=GetTime()}
a:ListenForEvent("onhitother",function(_,d) j.given=j.given+1 j.dealt=j.dealt+(d.damage or 0) end)
a:ListenForEvent("attacked",function(_,d) j.taken=j.taken+1 end)
a:ListenForEvent("healthdelta",function(_,d)
    if d.newpercent<d.oldpercent then j.lost=j.lost+(d.oldpercent-d.newpercent)*c.health.maxhealth end
    j.lowest=math.min(j.lowest,c.health.currenthealth)
end)
local mobs={}
local function aggro(v)
    v.entity:SetCanSleep(false)
    v.components.combat:SetTarget(dummy)
    v:DoPeriodicTask(2,function()
        if dummy:IsValid() and not v.components.health:IsDead() and v:IsNear(dummy,8) then
            v.components.health:DoDelta(-20,nil,"wilson",nil,dummy)
            v:PushEvent("attacked",{attacker=dummy,damage=20})
        end
    end)
    mobs[#mobs+1]=v
end
local case=(cfg.cases or {"standby_dragonfly"})[1]
local post
local function finish(why)
    if j.done then return end
    j.done=true
    local alive=0
    for _,v in ipairs(mobs) do if v:IsValid() and not v.components.health:IsDead() then alive=alive+1 end end
    out("TRIAL",case,"end="..why,"time="..string.format("%.1f",GetTime()-j.start),"alive_mobs="..alive,
        "hits_given="..j.given,"damage_dealt="..string.format("%.0f",j.dealt),"hits_taken="..j.taken,
        "hp_lost="..string.format("%.0f",j.lost),"lowest="..string.format("%.0f",j.lowest),
        "max_from_post="..string.format("%.1f",j.far),"follow_gaps="..(j.gaps or 0),"enraged="..(j.rages or 0),"calmed="..(j.calms or 0))
    owner.standby,owner.follow=nil,nil
    for _,v in ipairs(mobs) do if v:IsValid() then v:Remove() end end
    for i,p in ipairs(AllPlayers) do if p==dummy then table.remove(AllPlayers,i) break end end
    dummy:Remove()
    TheSim:SetTimeScale(1)
    out("DONE")
end
a:ListenForEvent("death",function() finish("dead") end)

if case=="standby_dragonfly" or case=="standby_dragonfly_rage" then
    if case=="standby_dragonfly_rage" then cfg.enrage=cfg.enrage or 20 end
    post=origin+Vector3(5,0,0)
    assert(Orders.Scripted(USER,"standby",{x=post.x,z=post.z}))
    local df
    a:DoTaskInTime(6,function()
        df=SpawnPrefab("dragonfly")
        df.Transform:SetPosition((origin+Vector3(-14,0,0)):Get())
        aggro(df)
        df:ListenForEvent("gotosleep",function() j.calms=(j.calms or 0)+1 out("CALMED t="..string.format("%.1f",GetTime()-j.start)) end)
        if cfg.enrage then
            local function rage()
                if not df:IsValid() or df.components.health:IsDead() then return end
                j.rages=(j.rages or 0)+1
                out("ENRAGE t="..string.format("%.1f",GetTime()-j.start))
                df:PushEvent("transform",{transformstate="fire"})
                df:DoTaskInTime(35,rage)
            end
            df:DoTaskInTime(cfg.enrage,rage)
        end
        df:ListenForEvent("death",function() a:DoTaskInTime(1,function() finish("killed") end) end)
    end)
elseif case=="follow_spider" then
    assert(Orders.Scripted(USER,"follow",{}))
    local spots={Vector3(14,0,0),Vector3(14,0,14),Vector3(0,0,20),Vector3(-6,0,6)}
    for k,d in ipairs(spots) do
        a:DoTaskInTime(6*k,function()
            -- She should have caught up with the last spot by now.
            if a:GetDistanceSqToInst(dummy)>8*8 then j.gaps=(j.gaps or 0)+1 out("GAP",string.format("%.1f",math.sqrt(a:GetDistanceSqToInst(dummy)))) end
            dummy.Physics:Teleport((origin+d):Get())
        end)
    end
    a:DoTaskInTime(32,function()
        if a:GetDistanceSqToInst(dummy)>8*8 then j.gaps=(j.gaps or 0)+1 end
        for k=1,2 do
            local v=SpawnPrefab(k==1 and "spider_warrior" or "spider")
            v.Transform:SetPosition((dummy:GetPosition()+Vector3(-8,0,3*k)):Get())
            aggro(v)
            v:ListenForEvent("death",function()
                local left=0
                for _,m in ipairs(mobs) do if m:IsValid() and not m.components.health:IsDead() then left=left+1 end end
                if left==0 then a:DoTaskInTime(1,function() finish("killed") end) end
            end)
        end
    end)
end
a:DoPeriodicTask(5,function()
    if j.done or not post then return end
    local m=a._wickerBrain.house and a._wickerBrain.machine or a._wickerBrain.machine
    local cur=m and m.current and m.current.id or "-"
    local df=mobs[1]
    out("POS t="..string.format("%.0f",GetTime()-j.start),"post="..string.format("%.1f",math.sqrt(a:GetDistanceSqToPoint(post:Get()))),
        "boss_post="..(df and df:IsValid() and string.format("%.1f",math.sqrt(df:GetDistanceSqToPoint(post:Get()))) or "-"),
        "boss_target="..(df and df:IsValid() and df.components.combat.target and df.components.combat.target.prefab or "-"),"task="..cur)
end)
a:DoPeriodicTask(.25,function()
    keep()
    if post then j.far=math.max(j.far,math.sqrt(a:GetDistanceSqToPoint(post:Get()))) end
end)
a:DoTaskInTime(cfg.limit or 120,function() finish("limit") end)
