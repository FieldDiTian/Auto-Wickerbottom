-- combat_duel_world.py --fixture brightshade_cluster.lua --cases cane plain row hunt sweep bare basic low ham --limit 400 --trials 1 --timescale 6
-- Protection cases: --cases ward emptytower near staff upgrade fence blocked occupied mark recheck mixed
-- Only the starting position, stock kit, infested plants and time of day
-- come from this fixture. The survivor makes all decisions and takes damage.
local cfg=DUEL_CONFIG or {}
local w=TheWorld
assert(w.ismastersim and TheNet:IsDedicatedOfflineCluster())
local a
for _,p in ipairs(AllPlayers) do if p.prefab=="wickerbottom" and p._wickerBrain then a=p end end
assert(a and not a.components.health:IsInvincible())
local origin
for _,node in ipairs(w.topology.nodes) do
    local p=Vector3(node.x,0,node.y)
    local clear=w.Map:IsAboveGroundAtPoint(p:Get())
    for j=0,11 do
        local x,z=p.x+21*math.cos(j*math.pi/6),p.z+21*math.sin(j*math.pi/6)
        clear=clear and w.Map:IsAboveGroundAtPoint(x,0,z) and w.Pathfinder:IsClear(p.x,0,p.z,x,0,z,{ignorewalls=false})
    end
    local omit={"INLIMBO"}
    local tags={"tree","boulder","structure","tentacle","hostile","monster","pig","merm","beefalo","epic"}
    if clear and #TheSim:FindEntities(p.x,0,p.z,21,nil,omit,tags)==0 then origin=p break end
end
assert(origin,"open ground")
-- There is no human client keeping this patch awake. As with the duel
-- projectiles, an already sleeping prefab will miss its animation events.
local spawn=SpawnPrefab
local function awake(prefab,...)
    local v=spawn(prefab,...)
    if v and (prefab=="lunarthrall_plant_vine_end" or prefab=="lunarthrall_plant_vine") then
        v.entity:SetCanSleep(false)
    end
    return v
end
SpawnPrefab=awake
local function done()
    SpawnPrefab=spawn
    TheSim:SetTimeScale(1)
    print("[Duel] DONE")
end
local cases=cfg.cases or {"cane","plain"}
local Orders=require("wicker_player_orders")
local owner=w.components.wicker_survivor
local protected={ward=true,emptytower=true,near=true,staff=true,upgrade=true,fence=true,blocked=true,occupied=true,mark=true,recheck=true}
local function cleanupDrops()
    for _,v in ipairs(TheSim:FindEntities(origin.x,0,origin.z,18,{"_inventoryitem"},{"INLIMBO"})) do
        if v.prefab=="lunarplant_husk" or v.prefab=="plantmeat" then v:Remove() end
    end
end
local i=0
local function nextTrial()
    i=i+1
    if i>#cases*(cfg.trials or 1) then done() return end
    local name=cases[(i-1)%#cases+1]
    local skip=protected[name]
    local c=a.components
    local inv=c.inventory
    a:ClearBufferedAction()
    c.locomotor:Stop()
    for _,slot in pairs(EQUIPSLOTS) do
        local item=inv:GetEquippedItem(slot)
        if item and slot~=EQUIPSLOTS.BEARD then inv:RemoveItem(item,true):Remove() end
    end
    for _,item in ipairs(inv:FindItems(function()return true end)) do inv:RemoveItem(item,true):Remove() end
    cleanupDrops()
    local gear=name=="bare" and {} or name=="staff" and {"icestaff"} or name=="basic" and {"spear","footballhat"}
        or name=="ham" and {"hambat","footballhat"} or {"sword_lunarplant","armor_lunarplant","lunarplanthat"}
    local avoid=name=="bare" or name=="basic" or name=="low"
    for _,item in ipairs(gear) do inv:GiveItem(SpawnPrefab(item)) end
    if name=="cane" then inv:GiveItem(SpawnPrefab("cane")) end
    if name=="upgrade" then inv:GiveItem(SpawnPrefab("icestaff3")) end
    local staff=inv:FindItems(function(v)return v:HasTag("icestaff") end)[1]
    local uses=staff and staff.components.finiteuses:GetUses()
    c.health:SetCurrentHealth(name=="low" and c.health.maxhealth*.2 or c.health.maxhealth)
    c.sanity:SetPercent(1)
    c.hunger:SetPercent(1)
    c.temperature:SetTemperature(25)
    w:PushEvent("ms_setclocksegs",{day=16,dusk=0,night=0})
    w:PushEvent("ms_setphase","day")
    w:PushEvent("ms_forceprecipitation",false)
    local ordered=name=="hunt" or name=="sweep" or name=="recheck" or name=="mixed"
    local home=ordered and origin+Vector3(-52,0,0) or origin
    w.components.wicker_hearth:SetHome(home)
    local b=a._wickerBrain
    b.fixture=home
    local close=avoid or skip and name~="blocked" and name~="occupied" and name~="recheck"
    a.Physics:Teleport((origin+Vector3(close and -10 or -18,0,0)):Get())
    local plants,hosts,extras,marks={},{},{},{}
    local function place(prefab,x,z)
        local v=SpawnPrefab(prefab)
        v.entity:SetCanSleep(false)
        v.Transform:SetPosition((origin+Vector3(x,0,z)):Get())
        extras[#extras+1]=v
        return v
    end
    local function mark(z)
        local p={x=origin.x,z=origin.z+z}
        assert(Orders.Scripted("cluster","avoid_area",p))
        marks[#marks+1]=p
    end
    local t=GetTime()
    local function log(...) print("[Cluster]",name,i,string.format("%.2f",GetTime()-t),...) end
    local kills,vines,loss,taken,strikes=0,0,0,0,0
    local lastKill,order,touched
    local function hurt(_,data)
        if data.amount<0 then loss=loss-data.amount log("HURT",data.cause,data.amount) end
    end
    local function attacked(_,data) taken=taken+1 log("HIT",data.attacker and data.attacker.prefab) end
    local function hit(_,data)
        local parent=require("wicker_brightshade_access").Root(data.target)
        if skip or name=="mixed" and parent and parent~=plants[1] then touched=true end
        if data.target.prefab=="lunarthrall_plant_vine_end" and data.target.components.health:IsDead() then vines=vines+1 end
        strikes=strikes+1
        if cfg.trace then log("strike",data.target.prefab,data.target.GUID,data.target.components.health.currenthealth) end
    end
    a:ListenForEvent("healthdelta",hurt)
    a:ListenForEvent("attacked",attacked)
    a:ListenForEvent("onhitother",hit)
    local spots={Vector3(-2,0,0),Vector3(1,0,-2),Vector3(1,0,2)}
    if skip then spots={Vector3(0,0,0)} end
    if name=="row" or name=="hunt" or name=="mixed" then spots={Vector3(0,0,0),Vector3(0,0,-4),Vector3(0,0,4)} end
    if name=="sweep" then
        local offset=Vector3(w.Map:GetTileCenterPoint(origin:Get()))-origin
        spots={offset+Vector3(-1.4,0,0),offset+Vector3(1.4,0,-1.4),offset+Vector3(1.4,0,1.4)}
    end
    for n,delta in ipairs(spots) do
        local host=SpawnPrefab("grass")
        host.Transform:SetPosition((origin+delta):Get())
        local v=SpawnPrefab("lunarthrall_plant")
        v.entity:SetCanSleep(false)
        v:infest(host)
        v:ListenForEvent("death",function() kills=kills+1 lastKill=GetTime()-t log("dead",n,kills) end)
        plants[n],hosts[n]=v,host
    end
    if name=="ward" or name=="emptytower" then
        local tower=place("deerclopseyeball_sentryward",3,0)
        if name=="ward" then assert(tower.components.inventoryitemholder:GiveItem(SpawnPrefab("deerclops_eyeball"),a)) end
    elseif name=="near" or name=="staff" or name=="upgrade" then
        plants[1].components.freezable:AddColdness(name=="upgrade" and 3 or 5)
    elseif name=="fence" or name=="blocked" then
        -- Fence the plant with an open gate, or put only the actor behind
        -- closed walls. A single straight fence can be bypassed after a
        -- nearby chore changes her approach angle.
        local center=name=="blocked" and -18 or 0
        for x=-3,3 do for z=-3,3 do
            if math.abs(x)==3 or math.abs(z)==3 then
                local door=name=="fence" and x==-3 and z==0
                local post=place(door and "fence_gate" or "fence",center+x+.5,z+.5)
                if door then post.components.activatable:DoActivate(a) assert(post._isopen:value()) end
            end
        end end
    elseif name=="occupied" then
        -- Chores may move her to a different approach between scans. Leave
        -- the pathfinder clear but occupy every possible melee stop.
        local r=c.combat.attackrange+plants[1]:GetPhysicsRadius(0)
        for j=0,11 do place("cookpot",r*math.cos(j*math.pi/6),r*math.sin(j*math.pi/6)) end
    elseif name=="mark" then mark(0)
    elseif name=="mixed" then mark(-7) mark(7) end
    if ordered then
        assert(Orders.Scripted("cluster","hunt",{x=origin.x,z=origin.z}))
        order=assert(owner.playerOrder)
        if name=="recheck" then
            assert(require("wicker_combat_targets").Current(order)==plants[1])
            mark(0)
        end
    end
    log("start",origin,tostring(c.health:IsInvincible()))
    TheSim:SetTimeScale(cfg.timescale or 1)
    b:WakeForDecision()
    local task
    task=w:DoPeriodicTask(.25,function()
        local dt=GetTime()-t
        local act=b.flight and b.flight.action
        if act and (act.action==ACTIONS.ATTACK or act.wickerStep=="SHADE_LURE" or act.wickerStep=="SHADE_CLOSE") then
            local parent=require("wicker_brightshade_access").Root(act.target or act.wickerDuelTarget)
            if skip or name=="mixed" and parent and parent~=plants[1] then touched=true end
        end
        if cfg.trace then
            local info={}
            for _,v in ipairs(plants) do
                if v:IsValid() then
                    local u=v.vines[1]
                    info[#info+1]=string.format("%d:%s:%.1f/%s",v.components.health.currenthealth,v.sg.currentstate.name,math.sqrt(a:GetDistanceSqToInst(v)),
                        u and string.format("%d:%s:%.1f",u.components.health.currenthealth,u.sg.currentstate.name,math.sqrt(a:GetDistanceSqToInst(u))) or "-")
                end
            end
            log("frame",a.sg.currentstate.name,b.flight and b.flight.action.wickerStep or "-",table.concat(info," "))
        end
        local husks=0
        for _,v in ipairs(inv:FindItems(function(x) return x.prefab=="lunarplant_husk" end)) do
            husks=husks+v.components.stackable:StackSize()
        end
        local complete=not ordered and kills==3 and (husks>=6 or dt-lastKill>25)
        local cleared=order and order~=owner.playerOrder
        local away=avoid and dt>=10 or skip and dt>=(ordered and 12 or 6)
        if complete or cleared or away or dt>=(cfg.limit or 150) or c.health:IsDead() then
            task:Cancel()
            a:RemoveEventCallback("healthdelta",hurt)
            a:RemoveEventCallback("attacked",attacked)
            a:RemoveEventCallback("onhitother",hit)
            local passed=complete and husks==6
            if avoid then passed=away and strikes==0 and taken==0 and loss==0 and a:GetPosition():Dist(origin)>14 end
            if name=="sweep" then passed=cleared and kills==3 and order.kills==3 end
            if skip then passed=not touched and kills==0 and strikes==0 and plants[1].components.health:GetPercent()==1
                and (not ordered or cleared and not order.kills) and (not staff or staff.components.finiteuses:GetUses()==uses) end
            if name=="blocked" then
                local p=a:GetPosition()
                passed=passed and not w.Pathfinder:IsClear(p.x,0,p.z,origin.x,0,origin.z,{ignorewalls=false})
            end
            if name=="hunt" or name=="mixed" then passed=not touched and cleared and kills==1 and order.kills==1
                and plants[2].components.health:GetPercent()==1 and plants[3].components.health:GetPercent()==1 end
            print("[Duel] TRIAL cluster",name,i,"kills="..kills,"vines="..vines,"strikes="..strikes,"hits="..taken,
                "lost="..loss,"time="..string.format("%.1f",lastKill or dt),"husks="..husks,"pass="..tostring(passed and not c.health:IsDead()))
            if order and owner.playerOrder==order then Orders.Scripted("cluster","cancel",{}) end
            for _,p in ipairs(marks) do assert(Orders.Scripted("cluster","avoid_area",p)) end
            for _,v in ipairs(extras) do if v:IsValid() then v:Remove() end end
            for _,v in ipairs(plants) do if v:IsValid() then v:Remove() end end
            for _,v in ipairs(hosts) do if v:IsValid() then v:Remove() end end
            if c.health:IsDead() then done() else w:DoTaskInTime(3,nextTrial) end
        end
    end)
end
nextTrial()
