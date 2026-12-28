-- One fresh headless shard per case. Both characters use the native player
-- stategraph. No synthetic hits, repeated retargeting or health resets.
local cfg=DUEL_CONFIG
local owner=TheWorld.components.wicker_survivor
local a=assert(owner.actor)
local Orders=require("wicker_player_orders")
local Targets=require("wicker_combat_targets")
local Assist=require("wicker_combat_assist")
local Duel=require("wicker_combat_duel")
local user="KU_assist"
local function clear(p)
    if not TheWorld.Map:IsAboveGroundAtPoint(p:Get()) or
        #TheSim:FindEntities(p.x,0,p.z,22,nil,{"INLIMBO"},{"hostile","monster","epic","structure","beefalo","pig","merm"})>0 then return end
    for i=0,7 do
        local t=i*math.pi/4
        local x,z=p.x+12*math.cos(t),p.z+12*math.sin(t)
        if not TheWorld.Map:IsAboveGroundAtPoint(x,0,z) or not TheWorld.Pathfinder:IsClear(p.x,0,p.z,x,0,z,{ignorewalls=false}) then return end
    end
    return true
end
local origin
for _,node in ipairs(TheWorld.topology.nodes) do
    local p=Vector3(node.x,0,node.y)
    if clear(p) then origin=p break end
end
assert(origin,"no open area")
TheWorld:PushEvent("ms_setseason",cfg.season)
TheWorld:PushEvent("ms_setclocksegs",{day=16,dusk=0,night=0})
TheWorld:PushEvent("ms_setphase","day")
TheSim:SetTimeScale(4)
local player=assert(SpawnPrefab("wilson"))
player.userid=user
table.insert(AllPlayers,player)
local function gear(p,items)
    local inv=p.components.inventory
    for _,name in ipairs(items) do
        local item=assert(SpawnPrefab(name))
        inv:GiveItem(item)
        if name~="cane" and item.components.equippable then inv:Equip(item) end
    end
end
player.Physics:Teleport((origin+Vector3(-2,0,0)):Get())
a.Physics:Teleport((origin+Vector3(6,0,0)):Get())
gear(player,{"footballhat","armorwood","spear"})
gear(a,{"ruinshat","armorruins","hambat","cane","perogies"})
local boss
local started=GetTime()
local wilson,her,shared,actions,turns=0,0,0,0,0
local function active()
    return boss and boss:IsValid() and not boss.components.health:IsDead()
end
local original=Duel.Work
Duel.Work=function(h,v,...)
    if v==boss and Targets.AssistMode(v)=="duel" and v.components.combat.target==player then
        turns=turns+1
    end
    return original(h,v,...)
end
player:ListenForEvent("onhitother",function(_,d)
    if d.target==boss and (d.damageresolved or 0)>0 then wilson=wilson+1 end
end)
a:ListenForEvent("onhitother",function(_,d)
    if d.target==boss and (d.damageresolved or 0)>0 then
        her=her+1
        if Targets.AssistMode(boss)==cfg.mode then shared=shared+1 end
    end
end)
local clock,joined
local function finish(reason)
    clock:Cancel()
    Duel.Work=original
    local ok=Orders.Scripted(user,"end_"..cfg.order,{})
    local released=ok and not Targets.Assisted(boss) and not owner.follow and not owner.standby
    local pass=reason=="joined" and released and not owner.commitment
    print(string.format("[Duel] TRIAL boss=%s mode=%s order=%s result=%s reason=%s holder_hits=%d her_hits=%d shared=%d on_holder=%d tactic=%d released=%s hp=%.1f player_hp=%.1f",
        cfg.boss,cfg.mode,cfg.order,pass and "pass" or "fail",reason,wilson,her,shared,actions,turns,tostring(released),
        a.components.health.currenthealth,player.components.health.currenthealth))
    for i,p in ipairs(AllPlayers) do if p==player then table.remove(AllPlayers,i) break end end
    player:Remove()
    print("[Duel] DONE")
end
clock=TheWorld:DoPeriodicTask(.1,function()
    if not boss then
        if a.sg:HasStateTag("busy") then return end
        boss=assert(SpawnPrefab(cfg.boss))
        boss.Transform:SetPosition(origin:Get())
        if cfg.boss=="antlion" then boss:StartCombat(player) end
        started=GetTime()
        return
    end
    if player.components.health:IsDead() or a.components.health:IsDead() then return finish("death") end
    if wilson>0 and shared>0 and actions>0 and (cfg.mode=="generic" or turns>0) then
        joined=joined or GetTime()
        if not active() or GetTime()-joined>=cfg.observe then return finish("joined") end
    end
    if not active() or GetTime()-started>45 then return finish(active() and "timeout" or "ended") end
    if wilson>0 and not (owner.follow or owner.standby) then
        assert(Orders.Scripted(user,cfg.order,{x=origin.x,z=origin.z}))
    end
    if boss.components.combat.target==player and Targets.AssistMode(boss)==cfg.mode then actions=actions+1 end
    if not player.sg:HasStateTag("busy") and not player:GetBufferedAction() and
        player.components.combat:CanTarget(boss) and not player.components.combat:InCooldown() then
        player.components.locomotor:PushAction(BufferedAction(player,boss,ACTIONS.ATTACK),true)
    end
end)
