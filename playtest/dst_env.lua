-- Only installed by the private offline launcher. A blocking read at a
-- scheduler boundary gates the *native* update, including physics and AI.
assert(TheNet:IsDedicatedOfflineCluster() and #GetPlayerClientTable()==0)
local input=assert(io.open(SIM_INPUT,"r"))
-- Sessionless actors use the native migration action and persistence hooks.
-- The controller relays the record while both shards wait at a tick boundary.
local a,c,dead,cause,grueTick,deathTick,leaving
local targets={}
local receipt="none"
local seq=0

-- JSON objects alone cannot preserve sparse numeric keys in inventory saves.
local function flatten(v)
    if type(v)~="table" then return v end
    local pairsList={}
    for key,value in pairs(v) do
        assert(type(key)=="string" or type(key)=="number" or type(key)=="boolean")
        pairsList[#pairsList+1]={key,flatten(value)}
    end
    return pairsList
end
local function restore(v)
    if type(v)~="table" then return v end
    local result={}
    for _,entry in ipairs(v) do result[entry[1]]=restore(entry[2]) end
    return result
end

local function spawn(record)
    assert(not a and #AllPlayers==0,"duplicate player")
    a=assert(SpawnPrefab("wickerbottom"))
    a.entity:SetCanSleep(false)
    a:AddComponent("playeractionpicker")
    a:AddComponent("playercontroller")
    c=a.components
    SimLight.Attach(a)
    dead,cause,grueTick,deathTick=false,nil,nil,nil
    if not record then
        SpawnNewPlayerOnServerFromSim(a.GUID,"wickerbottom_none","","","","",nil,{0})
    else
        assert(record.prefab=="wickerbottom" and record.data.migration.worldid==SIM_PEER)
        local portal=assert(GetMigrationPortalFromMigrationData(record.data.migration),"missing destination")
        local x,y,z=portal.Transform:GetWorldPosition()
        local loaded={}
        a.Transform:SetPosition(x,y,z)
        a:SetPersistData(record.data,loaded)
        for _,child in pairs(loaded) do child.entity:LoadPostPass(loaded,child.data) end
        a:LoadPostPass(loaded,record.data)
        TheWorld.components.playerspawner:SpawnAtLocation(TheWorld,a,x,y,z,true)
        c.inventory:Open()
    end
    SimLight.Sync(a)
    a:DoPeriodicTask(6*FRAMES,SimLight.Sync)
    a:ListenForEvent("attacked",function(_,data)
        print("DST_ATTACK",data.stimuli,data.attacker and data.attacker.prefab,data.damageresolved,a:IsInLight())
    end)
    a:ListenForEvent("attackedbygrue",function() grueTick=TheSim:GetTick() end)
    a:ListenForEvent("death",function(_,data)
        dead=true
        deathTick=TheSim:GetTick()
        cause=tostring(data and data.cause or "unknown")
    end)
end
if SIM_ACTIVE then spawn() end

local function bindPortal(portal)
    local m=portal.components.worldmigrator
    if not m or m._simBound then return end
    m._simBound=true
    local native=m.Activate
    m.Activate=function(self,doer)
        if not a or doer~=a then return native(self,doer) end
        local act=a:GetBufferedAction()
        if not act or act.action~=ACTIONS.MIGRATE or act.target~=portal or leaving or dead
            or not self:IsActive() or self:IsFull() or not self:IsLinked()
            or tostring(self.linkedWorld)~=SIM_PEER then return false,"NODESTINATION" end
        self.inst:PushEvent("migration_activate",{doer=a})
        leaving={worldid=TheShard:GetShardId(),portalid=self.id,sessionid=TheWorld.meta.session_identifier}
        return true
    end
end
local function possessions(s)
    local inv={}
    for slot,item in pairs(c.inventory.itemslots) do
        local stack=item.components.stackable
        inv[item.prefab]=(inv[item.prefab] or 0)+(stack and stack:StackSize() or 1)
    end
    s.inventory=inv
    local hand=c.inventory:GetEquippedItem(EQUIPSLOTS.HANDS)
    s.hand=hand and hand.prefab or ""
    s.lit=a:IsInLight()
    if hand and hand.components.fueled then s.fuel=hand.components.fueled:GetPercent() end
end

local exclude={"INLIMBO","FX","NOCLICK","DECOR"}
local nearby={}
local function observe(s)
    possessions(s)
    s.phase=TheWorld.state.phase
    s.clockphase=TheWorld:HasTag("cave") and TheWorld.state.cavephase or s.phase
    s.time=TheWorld.state.time
    s.season=TheWorld.state.season
    s.day=TheWorld.state.cycles+1
    s.nearby=nearby
    local used=0
    for _,v in ipairs(TheSim:FindEntities(s.x,0,s.z,20,nil,exclude)) do
        if v~=a and v.prefab and v.entity:IsVisible() then
            local x,_,z=v.Transform:GetWorldPosition()
            local pick=v.components.pickable
            local item=v.components.inventoryitem
            local kind=pick and pick:CanBePicked() and 1 or item and item.canbepickedup and 2 or 0
            used=used+1
            targets[used]=v
            local row=nearby[used] or {}
            row[1],row[2],row[3],row[4]=v.prefab,x-s.x,z-s.z,kind
            nearby[used]=row
            if used>=24 then break end
        end
    end
    for i=#nearby,used+1,-1 do nearby[i],targets[i]=nil,nil end
end

local function track(act)
    local id=seq
    receipt="pending"
    act:AddSuccessAction(function() if seq==id then receipt="success" end end)
    act:AddFailAction(function() if seq==id then receipt="failed" end end)
end

local function submit(actions,wanted,anyGather)
    for _,act in ipairs(actions or {}) do
        if (act.action==wanted or (anyGather and act.action==ACTIONS.PICKUP)) and act:IsValid() then
            track(act)
            c.playercontroller:DoAction(act)
            return true
        end
    end
end

local function interact(action)
    seq=seq+1
    receipt="invalid"
    if c.playercontroller:IsBusy() or a:GetBufferedAction() then return end
    local number=tonumber(action)
    local kind,key=action:match("^(%a+):([%w_]+)")
    if number or kind=="scene" then
        local target=targets[number and number-9 or tonumber(key)+1]
        if not target or not target:IsValid() then return end
        local wanted=number and ACTIONS.PICK or ACTIONS[action:match(":(%u+)$")]
        if wanted==ACTIONS.MIGRATE then
            if SIM_PEER=="" or (target.prefab~="cave_entrance_open" and target.prefab~="cave_exit") then return end
            bindPortal(target)
        end
        local hand=c.inventory:GetEquippedItem(EQUIPSLOTS.HANDS)
        for _,right in ipairs({false,true}) do
            if hand and submit(c.playeractionpicker:GetEquippedItemActions(target,hand,right),wanted,number) then return end
            if submit(c.playeractionpicker:GetSceneActions(target,right),wanted,number) then return end
        end
    elseif kind=="craft" then
        local recipe=AllRecipes[key]
        local b=c.builder
        if not recipe or recipe.placer or not b:HasIngredients(recipe) or not b:KnowsRecipe(recipe) then return end
        if recipe.canbuild and not recipe.canbuild(recipe,a,a:GetPosition(),nil,b.current_prototyper,nil) then return end
        b:MakeRecipeFromMenu(recipe,nil)
        local act=a:GetBufferedAction() or c.locomotor.bufferedaction
        if act and act.action==ACTIONS.BUILD and act.recipe==recipe.name then track(act) end
    else
        local wanted=kind=="eat" and ACTIONS.EAT or ACTIONS.EQUIP
        for slot=1,c.inventory.maxslots do
            local item=c.inventory.itemslots[slot]
            if item and item.prefab==key then
                if submit(c.playeractionpicker:GetInventoryActions(item,false),wanted) then return end
                if submit(c.playeractionpicker:GetInventoryActions(item,true),wanted) then return end
            end
        end
    end
end

-- The server's generic encoder walks every table twice. Emit the fixed
-- fields directly, using Lua's same number formatting and JSON escaping.
local quoted=setmetatable({}, {__index=function(t,key)
    local token=json.encode(key)
    t[key]=token
    return token
end})
local function pack(s)
    local row={'{"tick":',s.tick,',"idx":',s.idx,',"prev":',s.prev,',"sim":',s.sim,
        ',"x":',s.x,',"z":',s.z,',"hp":',s.hp,',"hunger":',s.hunger,',"sanity":',s.sanity,
        ',"sg":',quoted[s.sg],',"done":',tostring(s.done),',"receipt":',quoted[s.receipt],',"seq":',s.seq}
    if s.cause then row[#row+1]=',"cause":'..quoted[s.cause] end
    if s.nearby then
        row[#row+1]=',"hand":'..quoted[s.hand]..',"lit":'..tostring(s.lit)
        if s.fuel then row[#row+1]=',"fuel":'..tostring(s.fuel) end
        row[#row+1]=table.concat({',"phase":',quoted[s.phase],',"season":',quoted[s.season],
            ',"clockphase":',quoted[s.clockphase],',"time":',s.time,
            ',"day":',s.day,',"inventory":',json.encode(s.inventory),',"nearby":['})
        for i,t in ipairs(s.nearby) do
            row[#row+1]=table.concat({i==1 and '[' or ',[',quoted[t[1]],',',t[2],',',t[3],',',t[4],']'})
        end
        row[#row+1]=']'
    end
    row[#row+1]='}'
    return table.concat(row)
end

local function snapshot(tick,prior,index)
    local x,_,z=a.Transform:GetWorldPosition()
    local s={tick=tick,x=x,z=z,hp=c.health.currenthealth,hunger=c.hunger.current,
        sanity=c.sanity.current,sg=a.sg.currentstate.name,done=dead or c.health:IsDead() or a:HasTag("playerghost"),
        receipt=receipt,seq=seq,cause=cause}
    if cause=="NIL" and deathTick and deathTick==grueTick then s.cause="darkness" end
    s.idx=index
    s.prev=prior
    s.sim=GetTime()
    if SIM_FULL then observe(s) end
    return s
end

-- Keep one task for the lifetime of each shard, including portal transfers.
local timer
-- Net-variable notifications can be deferred to the end of a batch.
-- Keep eight ticks in reserve when estimating four scaled frames.
-- The original clock, its events, and every game tick remain authoritative.
local skip=0
local phaseKey=TheWorld:HasTag("cave") and "cavephase" or "phase"
local currentSpeed
-- A delayed action can queue extra ticks on the next server update.
-- Drain the current batch plus one tick at quarter speed near a boundary.
local slowUntil=0
local function pace(late)
    local clock=TheWorld.net.components.clock:OnSave()
    local left=clock.remainingtimeinphase/FRAMES
    local cap=math.max(1,math.floor((left-8)/4))
    if left>=6 and cap==1 then cap=2 end
    if late=="!" and left<18 then slowUntil=TheSim:GetStaticTick()+1 end
    if slowUntil>0 then
        if TheSim:GetTick()<slowUntil then cap=.25 else slowUntil=0 end
    end
    if TheWorld.state[phaseKey]~=clock.phase then cap=1 end
    local speed=math.min(cap,SIM_SPEED)
    if speed~=currentSpeed then
        currentSpeed=speed
        SetDefaultTimeScale(speed)
        TheSim:SetTimeScale(speed)
    end
end
local prev=0
local index=0
local function step()
    if SIM_PEER~="" then assert(Shard_IsWorldAvailable(SIM_PEER),"lost shard link") end
    if skip>0 then skip=skip-1 pace() return end
    local tick=TheSim:GetTick()
    index=index+1
    local prior=prev
    prev=tick
    if leaving then
        assert(not dead and receipt=="success","migration interrupted")
        local portalid=leaving.portalid
        local before={}
        possessions(before)
        local vital={hp=c.health.currenthealth,hunger=c.hunger.current,sanity=c.sanity.current}
        a:OnDespawn(leaving)
        a.migration=leaving
        local record=a:GetSaveRecord()
        record.data.migration=leaving
        local payload=json.encode(flatten({player=record,seq=seq}))
        assert(#payload<1048576 and not payload:find("[\r\n]"),"invalid save record")
        for i=1,#payload,512 do print("DST_RECORD "..payload:sub(i,i+511).."|") end
        a:Remove()
        a,c,leaving=nil,nil,nil
        targets={}
        print("DST_DEPART "..json.encode({size=#payload,portal=portalid,seq=seq,
            inventory=before.inventory,hand=before.hand,fuel=before.fuel,vital=vital}))
    end
    if not a then
        local world=TheWorld.state
        TheSim:LuaPrint("DST_REPLY"..json.encode({tick=tick,prev=prior,idx=index,sim=GetTime(),done=false,
            cave=TheWorld:HasTag("cave"),day=world.cycles+1,phase=world.phase,clockphase=world[phaseKey],time=world.time}))
        local cmd=input:read("*l")
        if not cmd then timer:Cancel() return end
        if cmd:sub(1,1)=="!" then
            local payload=restore(json.decode(cmd:sub(2)))
            seq,receipt=payload.seq,"success"
            spawn(payload.player)
        else
            local n,v,late=cmd:match("^0 (%d+) (%d+)(!?)$")
            v=tonumber(v)
            SIM_SPEED=v pace(late)
            skip=tonumber(n)-1
            return
        end
    end
    local s=snapshot(tick,prior,index)
    local fast=true
    if SIM_CHECK then
        local block=math.floor((index-1)/800)
        if block==0 then print("DST_REF"..json.encode(s)) end
        fast=block%4==1 or block%4==0
    end
    -- Skip the debug console history for machine-only observations.
    TheSim:LuaPrint("DST_REPLY"..(fast and pack(s) or json.encode(s)))
    local line=input:read("*l")

    if not line or s.done then timer:Cancel() return end
    local token,n,v,late=line:match("^(%S+) (%d+) (%d+)(!?)$")
    v=tonumber(v)
    SIM_SPEED=v pace(late)
    local act=tonumber(token)
    if act==1 then c.locomotor:Stop()
    elseif not act or act>=10 then interact(token)
    elseif act>=2 then c.locomotor:RunInDirection((act-2)*45) end
    skip=tonumber(n)-1
end
pace()
timer=TheWorld:DoPeriodicTask(FRAMES,step,3*FRAMES)
