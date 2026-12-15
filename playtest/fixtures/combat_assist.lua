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
a:ListenForEvent("onhitother",function(_,d)
    j.given=j.given+1 j.dealt=j.dealt+(d.damage or 0)
    if d.target and d.target.sg and d.target.sg:HasStateTag("staggered") then j.staggerHits=(j.staggerHits or 0)+1 end
end)
a:ListenForEvent("attacked",function(_,d)
    j.taken=j.taken+1
    local by=d.attacker
    out("HIT by="..(by and by.prefab or "-"),"state="..(by and by.sg and by.sg.currentstate.name or "-"),
        "damage="..string.format("%.1f",d.damage or 0),"dist="..(by and by:IsValid() and string.format("%.1f",math.sqrt(a:GetDistanceSqToInst(by))) or "-"))
end)
a:ListenForEvent("healthdelta",function(_,d)
    if d.newpercent<d.oldpercent then j.lost=j.lost+(d.oldpercent-d.newpercent)*c.health.maxhealth end
    j.lowest=math.min(j.lowest,c.health.currenthealth)
end)
local mobs={}
local function aggro(v)
    v.entity:SetCanSleep(false)
    v.components.combat:SetTarget(dummy)
    v:DoPeriodicTask(2,function()
        if v:IsValid() and dummy:IsValid() and not v.components.health:IsDead() and v:IsNear(dummy,8) then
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
        "max_from_post="..string.format("%.1f",j.far),"follow_gaps="..(j.gaps or 0),"enraged="..(j.rages or 0),"calmed="..(j.calms or 0),"staggers="..(j.staggers or 0),"stagger_hits="..(j.staggerHits or 0),
        "hounds="..(j.hounds or 0).."/killed="..(j.houndKills or 0).."/bites_her="..(j.houndBites or 0).."/bites_player="..(j.dummyBites or 0))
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
elseif case:match("^standby_") or case:match("^tank_") or case:match("^bait_") then
    -- standby_<boss>: the boss may turn on her. tank_<boss>: the stand-in
    -- player keeps the boss on itself, as a player tanking it does.
    cfg.boss=case:match("^%a+_(.+)$")
    cfg.tank=case:match("^tank_")~=nil or case:match("^bait_")~=nil
    -- bait_<boss>: the stand-in stays back (a player baiting an armored
    -- deerclops's two ice lances) and never closes in.
    local bait=case:match("^bait_")~=nil
    post=origin+Vector3(5,0,0)
    assert(Orders.Scripted(USER,"standby",{x=post.x,z=post.z}))
    a:DoTaskInTime(6,function()
        local boss=SpawnPrefab(cfg.boss or "mutatedwarg")
        -- No real player near: a deerclops would leave the moment it sleeps.
        boss.entity:SetCanSleep(false)
        if boss.WantsToLeave then boss.WantsToLeave=function() return false end end
        -- Howl hounds would sleep where they spawn (no client near).
        if boss.SpawnHounds then
            local spawn=boss.SpawnHounds
            boss.SpawnHounds=function(...)
                local hounds=spawn(...)
                for _,h in ipairs(hounds or {}) do
                    h.entity:SetCanSleep(false)
                    j.hounds=(j.hounds or 0)+1
                    h:ListenForEvent("death",function() j.houndKills=(j.houndKills or 0)+1 end)
                    h:ListenForEvent("onattackother",function(_,d)
                        if d and d.target==a then j.houndBites=(j.houndBites or 0)+1
                        elseif d and d.target==dummy then j.dummyBites=(j.dummyBites or 0)+1 end
                    end)
                end
                return hounds
            end
        end
        boss.Transform:SetPosition((origin+Vector3(-10,0,0)):Get())
        aggro(boss)
        if cfg.tank then
            boss:DoPeriodicTask(.5,function()
                if dummy:IsValid() and boss.components.combat.target~=dummy then boss.components.combat:SetTarget(dummy) end
            end)
        end
        -- The stand-in fights in melee as a player does: it walks (6 a
        -- second) to 3 from the boss's edge, never past 8 from the start.
        local wasStaggered
        boss:DoPeriodicTask(.1,function()
            local st=boss:IsValid() and boss.sg:HasStateTag("staggered") or false
            if st and not wasStaggered then j.staggers=(j.staggers or 0)+1 out("STAGGER t="..string.format("%.1f",GetTime()-j.start)) end
            wasStaggered=st
        end)
        -- A player baiting both ice lances, then lighting it with a torch,
        -- every 25 s (prefabs/deerclops Mutated_OnIgnite, SGdeerclops TryStagger).
        if cfg.boss=="mutateddeerclops" and cfg.tank and not bait then
            boss:DoPeriodicTask(25,function()
                if not boss:IsValid() or boss.components.health:IsDead() or boss.sg:HasStateTag("staggered") then return end
                boss.sg.mem.noice=1
                boss.sg.mem.noeyeice=nil
                boss.sg.mem.dostagger=true
                boss.components.burnable:Ignite(nil,dummy,dummy)
            end,15)
        end
        boss:ListenForEvent("onignite",function() out("IGNITED t="..string.format("%.1f",GetTime()-j.start),"noice="..tostring(boss.sg.mem.noice)) end)
        if cfg.boss=="mutateddeerclops" then
            -- No client is connected, so whatever spawns near her sleeps: a
            -- sleeping fire-staff ball never moves and misses after a second
            -- (components/projectile Throw, DelayOffscreenMiss). In play the
            -- Guide holder stands by and keeps the ground awake.
            local P=require("components/projectile")
            if not P._wickerAwake then
                P._wickerAwake=true
                local throw=P.Throw
                P.Throw=function(self,...)
                    self.inst.entity:SetCanSleep(false)
                    return throw(self,...)
                end
            end
            -- Its ice state while both crystals are gone.
            local said
            boss:DoPeriodicTask(.1,function()
                if not boss:IsValid() then return end
                local m=boss.sg.mem
                local now=string.format("noice=%s eye=%s burning=%s state=%s",tostring(m.noice),tostring(m.noeyeice),
                    tostring(boss.components.burnable:IsBurning()),tostring(boss.sg.currentstate.name))
                if m.noice==1 and now~=said then out("ICE t="..string.format("%.1f",GetTime()-j.start),now) end
                said=now
            end)
        end
        -- Baiting: the stand-in keeps 10 off it, as a player drawing its
        -- ice lances does (standing still, it was walked up to and swung at,
        -- and threw no lance again after the first frenzy). Past 14 from
        -- the start it steps round instead of away.
        if bait then
            boss:DoPeriodicTask(.2,function()
                if not (dummy:IsValid() and boss:IsValid()) or boss.components.health:IsDead() then return end
                local d=dummy:GetPosition()
                local away=d-boss:GetPosition()
                if away:Length()>=10 then return end
                local u=away:GetNormalized()
                local step=d+u*1.2
                if (step-origin):Length()>14 then step=d+Vector3(-u.z,0,u.x)*1.2 end
                dummy.Physics:Teleport(step:Get())
            end)
        end
        boss:DoPeriodicTask(.2,function()
            if bait or not (dummy:IsValid() and boss:IsValid()) or boss.components.health:IsDead() then return end
            local d=dummy:GetPosition()
            local to=boss:GetPosition()-d
            local want=to:Length()-(3+boss:GetPhysicsRadius(0))
            if want<=.1 then return end
            local step=d+to:GetNormalized()*math.min(1.2,want)
            if (step-origin):Length()<=8 then dummy.Physics:Teleport(step:Get()) end
        end)
        boss:ListenForEvent("death",function() a:DoTaskInTime(1,function() finish("killed") end) end)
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
        "boss_target="..(df and df:IsValid() and df.components.combat.target and df.components.combat.target.prefab or "-"),"task="..cur,
        "her="..(a.sg and a.sg.currentstate.name or "-"),"boss_state="..(df and df:IsValid() and df.sg and df.sg.currentstate.name or "-"),
        "dummy="..string.format("%.1f",math.sqrt(a:GetDistanceSqToInst(dummy))),
        "boss_d="..(df and df:IsValid() and string.format("%.1f",math.sqrt(a:GetDistanceSqToInst(df))) or "-"))
end)
a:ListenForEvent("actionfailed",function(_,d)
    local act=d and d.action
    if not act then return end
    local pt=act.GetActionPoint and act:GetActionPoint()
    local x,_,z=a.Transform:GetWorldPosition()
    out("FAILED step="..tostring(act.wickerStep),"id="..act.action.id,"reason="..tostring(d.reason),
        "valid="..tostring(act:IsValid()),"from="..string.format("%.1f,%.1f",x,z),
        "to="..(pt and string.format("%.1f,%.1f",pt.x,pt.z) or "-"),
        "post="..(post and string.format("%.1f",math.sqrt(a:GetDistanceSqToPoint(post:Get()))) or "-"),"state="..(a.sg and a.sg.currentstate.name or "-"),
        "own="..tostring(act.validfn and act.validfn(act)),"native="..tostring(act.action.validfn==nil or act.action.validfn(act)),
        "standby="..(owner.standby and string.format("%s,%s,%s",tostring(owner.standby.x),tostring(owner.standby.z),tostring(owner.standby.user)) or "nil"),
        "follow="..tostring(owner.follow~=nil),"active="..tostring(a.replica.inventory:GetActiveItem()))
end)
a:DoPeriodicTask(7,function()
    if j.done then return end
    local l=a.components.locomotor
    local tags={}
    for _,t in ipairs({"busy","moving","idle","attack","nomorph","sleeping","frozen","groggy","pinned","notarget"}) do
        if a.sg and a.sg:HasStateTag(t) or a:HasTag(t) then tags[#tags+1]=t end
    end
    local vx=a.Physics and select(1,a.Physics:GetMotorVel()) or 0
    local act=a:GetBufferedAction()
    out("DIAG state="..(a.sg and a.sg.currentstate.name or "-"),"tags="..table.concat(tags,","),
        "dest="..tostring(l.dest~=nil),"wantmove="..tostring(l:WantsToMoveForward()),"vel="..string.format("%.1f",vx),
        "speed="..string.format("%.2f",l:GetRunSpeed()),"buffered="..(act and act.action.id or "-"),
        "pinned="..tostring(a.components.pinnable and a.components.pinnable:IsStuck() or false),
        "grog="..tostring(a.components.grogginess and a.components.grogginess.grog_amount or 0),
        "temp="..string.format("%.1f",a.components.temperature:GetCurrent()),
        "ctrl="..tostring(a.components.playercontroller and a.components.playercontroller:IsEnabled()))
end)
a:DoPeriodicTask(.25,function()
    keep()
    if post then j.far=math.max(j.far,math.sqrt(a:GetDistanceSqToPoint(post:Get()))) end
end)
a:DoTaskInTime(cfg.limit or 120,function() finish("limit") end)
