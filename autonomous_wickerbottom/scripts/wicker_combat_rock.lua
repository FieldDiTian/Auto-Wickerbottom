-- The Rock Master can turn into a mineable boulder repeatedly. A shell
-- break is a combat opening, never a kill or a new target.
local Rock={}
local Live=require("wicker_commitment_live")
local Gear=require("wicker_combat_gear")
local Move=require("wicker_combat_movement")
local Cave=require("wicker_combat_cave")
local find,equip,armor,submit,eat,walk,approach=Cave.find,Cave.equip,Cave.armor,Cave.submit,Cave.eat,Cave.walk,Cave.approach
local fights=setmetatable({},{__mode="k"})
local function valid(i) return i and i:IsValid() end
local function wait(reason) return false,reason,.1,"combat_cooldown" end
local function alive(v) return valid(v) and v.components.health and not v.components.health:IsDead() end
local function charged(i)
    local u=i.components.finiteuses
    return not u or u:GetUses()>0
end
local function pick(i)
    local tool=i.components.tool
    return tool and tool:CanDoAction(ACTIONS.MINE) and charged(i)
end
local function fuel(i)
    return i.prefab=="thurible" and i.components.fueled and not i.components.fueled:IsEmpty()
end
local function sword(i) return i.prefab=="sword_lunarplant" and charged(i) end
function Rock.Shell(v)
    local w=valid(v) and v.components.workable
    return w and v.sg.currentstate.name=="shield" and w:CanBeWorked()
        and w:GetWorkAction()==ACTIONS.MINE and w:GetWorkLeft()>0 and w or nil
end
local function around(a,r)
    local x,_,z=a.Transform:GetWorldPosition()
    return TheSim:FindEntities(x,0,z,r,nil,{"INLIMBO"})
end
local function helper(a)
    for _,e in ipairs(around(a,24)) do
        if e.prefab=="stalker_npc" and e.cancorrupt then return e end
    end
end
function Rock.Plan(a,v,dark)
    if not TheWorld:HasTag("cave") or not alive(v) or not a:IsNear(v,28)
        or v.prefab~="rocky_boss" and v.prefab~="rocky_boss_shadow" then return nil,"no nearby Rock Master" end
    local inv=a.components.inventory
    local npc,ritual
    if v.prefab=="rocky_boss" then
        local tracker=TheWorld.components.atriumritualorgantracker
        if dark then
            npc=helper(a)
            if not inv:FindItems(fuel)[1] then return nil,"need fueled thurible" end
            if not npc then
                if a:IsNear(v,16) then return nil,"leave room to raise Stalker" end
                local why
                ritual,why=require("wicker_combat_stalker").RitualPlan(a,v:GetPosition())
                if not ritual then return nil,why end
            end
        elseif tracker and tracker:NeedsRitualOrgan("atrium_ritual_organ_rocky") or helper(a) then
            return nil,"preserve for corruption"
        end
    elseif not dark then return nil,"wrong Rock Master" end
    -- Only the ordinary brain uses UseShield. The shadow form never
    -- enters the mining loop and can carry an extra armor piece instead.
    local mining,attacks=0,0
    if not dark then
        for _,i in ipairs(inv:FindItems(pick)) do
            local u=i.components.finiteuses
            local cost=u and u.consumption and u.consumption[ACTIONS.MINE] or 1
            mining=mining+(u and u:GetUses()/math.max(.01,cost) or math.huge)
        end
        if mining<20 then return nil,"pick durability" end
    end
    for _,i in ipairs(inv:FindItems(sword)) do attacks=attacks+Gear.WearLeft(a,i) end
    if attacks<(dark and 90 or 60) then return nil,"brightshade sword durability" end
    if not inv:Has("wormlight",1) then return nil,"glow berry" end
    local key=dark and "rocky_boss_shadow" or "rocky_boss"
    return {key=key,chain={key},floor=.24,heal=200,armor=true,rock=true,npc=npc,ritual=ritual}
end
function Rock.Defense(a,v)
    return Rock.Plan(a,v,v.prefab=="rocky_boss_shadow" or helper(a)~=nil)
end
local function bind(f,v)
    local c=f.c
    f.v=v
    Live.Bind(c,v)
    Live.Hook(c,v,"newstate",function(_,d)
        local state=d and d.statename
        if state=="dash_attack" or state=="snip_attack" then
            f.direction=nil
            if f.reflex and Live.Bound(v) and valid(f.a) then f.reflex() end
        end
    end)
    Live.Hook(c,v,"healthdelta",function(_,d)
        if d and d.newpercent<d.oldpercent and d.afflicter==f.a then f.hit=true f.progress=GetTime() end
    end)
    Live.Hook(c,v,"death",function(_,d)
        if not d or d.afflicter~=f.a then f.failed="foreign kill" return end
        f.death=GetTime()
        c.finale=f.death
    end)
    Live.Hook(c,v,"loot_prefab_spawned",function(_,d)
        local i=d and d.loot
        if not valid(i) then return end
        local name=i.GetSpecificSketchPrefab and i:GetSpecificSketchPrefab() or i.prefab
        if name==f.first or name==f.second then
            f.drops[name]=i
            Live.Bind(c,i)
        end
    end)
end
function Rock.Start(c,a,v,npc,ritual)
    local dark=c.key=="rocky_boss_shadow"
    local f={c=c,a=a,v=v,npc=npc,ritual=ritual,progress=GetTime(),drops={},
        first=dark and "atrium_ritual_organ_rocky" or "armor_rocky",
        second=dark and "chesspiece_rockyboss_shadow_sketch" or nil}
    fights[c]=f
    if npc or ritual then
        Live.Bind(c,v)
        Live.Hook(c,v,"newstate",function(_,d)
            if d and d.statename=="stalker_corruption_stun" and not f.channel then
                f.channel,f.progress=true,GetTime()
            elseif d and d.statename=="stalker_corruption_pre" then
                f.at,f.when=v:GetPosition(),GetTime()
            end
        end)
    else bind(f,v) end
end
function Rock.Update(c,a)
    local f=fights[c]
    if not f then return "reobserve Rock Master" end
    if f.failed then return f.failed end
    if f.death then
        for _,name in ipairs({f.first,f.second}) do
            local i=f.drops[name]
            if not valid(i) or i.components.inventoryitem:GetGrandOwner()~=a then
                if GetTime()-f.death>35 then return "missing rock loot" end
                if valid(i) then Live.Bind(c,i) end
                return
            end
        end
        return f.hit and "victory" or "unconfirmed damage"
    end
    if f.ritual then
        if not alive(f.v) then return "lost ritual target" end
        local npc,why=require("wicker_combat_stalker").RitualUpdate(a,f.ritual)
        if why then return why end
        if npc then
            f.ritual,f.npc,f.progress=nil,npc,GetTime()
        end
        return
    end
    if f.npc and not valid(f.v) then
        if not f.at or GetTime()-f.when>5 then return "lost corruption" end
        for _,v in ipairs(around(a,30)) do
            if v.prefab==c.key and alive(v) and v:GetPosition():Dist(f.at)<1
                and v.sg.currentstate.name=="stalker_corruption_pst" then
                f.npc=nil
                f.progress=GetTime()
                bind(f,v)
                return
            end
        end
        return
    end
    if not alive(f.v) or not a:IsNear(f.v,f.npc and 55 or 40) then return "lost Rock Master" end
    if f.npc and (not valid(f.npc) or not f.npc.cancorrupt and not f.at) then return "lost Stalker" end
    if GetTime()-f.progress>60 then return "no rock progress" end
end
-- Sidestep the attack axis instead of backing away down the dash path.
local function danger(v)
    local s,t=v.sg.currentstate.name,v.sg:GetTimeInState()
    return s=="snip_attack" and t<16*FRAMES or s=="dash_attack" and t<26*FRAMES
end
local function dodge(h,f)
    local a,v=h.actor,f.v
    local p,q=a:GetPosition(),v:GetPosition()
    local t=v.Transform:GetRotation()*DEGREES
    local dx,dz=math.cos(t),-math.sin(t)
    local x,z=p.x-q.x,p.z-q.z
    local forward,side=dx*x+dz*z,dx*z-dz*x
    -- A second tick near the centerline must not reverse the first dodge.
    local sign=f.direction or (side<0 and -1 or 1)
    if math.abs(side)>3.2 or forward< -2 then return wait("outside pincers") end
    for _,sgn in ipairs({sign,-sign}) do
        local pt=p+Vector3(-dz,0,dx)*(sgn*4.2-side)
        if require("wicker_combat_duel").ClearLeg(a,p,pt) then
            f.direction=sgn
            if v.sg.currentstate.name=="dash_attack" then
                local cane=find(h,function(i) return i.prefab=="cane" end)
                if cane and not Move.HoldingCane(a) then equip(h,cane) end
            end
            return walk(h,f,pt,"ROCK_DODGE")
        end
    end
    return wait("blocked dodge")
end
local function mine(h,f)
    local a,v=h.actor,f.v
    if a.sg.currentstate.name=="mine" and a.sg:GetTimeInState()<14*FRAMES then return wait("mine swing") end
    local tool=find(h,pick)
    if not tool then f.failed="spent pick" return wait("pick") end
    if not equip(h,tool) then return wait("equip pick") end
    local act=BufferedAction(a,v,ACTIONS.MINE,tool)
    act.validfn=function()
        return Live.Bound(v) and Rock.Shell(v)~=nil and a.components.inventory:GetEquippedItem(EQUIPSLOTS.HANDS)==tool
            and charged(tool) and Gear.CanSpend(h,tool)
    end
    return submit(h,f,act,"ROCK_MINE")
end
local function strike(h,f,v)
    local a=h.actor
    local combat=a.components.combat
    local blade=find(h,sword)
    if not blade then f.failed="spent sword" return wait("weapon") end
    if not equip(h,blade) or combat:InCooldown() or not combat:CanTarget(v) then return wait("rock cooldown") end
    local act=BufferedAction(a,v,ACTIONS.ATTACK)
    act.wickerEffect=false
    act.wickerCombat={target=v,weapon=blade,boss=v==f.v}
    act.validfn=function()
        return Live.Bound(f.v) and alive(v) and combat:GetWeapon()==blade and Gear.CanSpend(h,blade)
            and combat:CanTarget(v) and (v~=f.v or not (danger(v) or v.components.workable or v.sg:HasStateTag("temp_invincible")))
    end
    return submit(h,f,act,"DUEL_STRIKE")
end
function Rock.Work(h,c)
    local f,a=fights[c],h.actor
    if not f or f.failed then return wait("checking Rock Master") end
    f.reflex=h.reflex
    local v=f.v
    if not f.death and valid(v) and danger(v) then return dodge(h,f) end
    if a.sg:HasStateTag("busy") then return wait("finishing action") end
    local glow=a.wormlight
    local spell=valid(glow) and glow.components.spell
    if not (spell and spell.active and spell.duration-spell.lifetime>8) and eat(h,f,"wormlight") then return true end
    local hp=a.components.health:GetPercent()
    if hp<.76 and eat(h,f,"dragonpie") then return true end
    local thermal=require("wicker_combat_duel").ClimateDish(h)
    if thermal and h:inventoryAction(thermal,ACTIONS.EAT,function() return Live.Bound(Live.Get(c)) end,"DUEL_TEMP") then return true end
    if hp<.95 and not a:HasDebuff("healthregenbuff") and eat(h,f,"jellybean") then return true end
    if f.death then
        local i=Live.Get(c)
        if not valid(i) or not i.components.inventoryitem or i.components.inventoryitem:GetGrandOwner() then return wait("rock loot") end
        local act=BufferedAction(a,i,ACTIONS.PICKUP)
        act.validfn=function() return Live.Bound(i) and valid(i) and not i.components.inventoryitem:GetGrandOwner() end
        -- The boss is dead. Let ordinary pickup navigation approach a
        -- drop from a walkable bank instead of insisting on a duel leg.
        act.wickerStep="ROCK_COLLECT"
        h.submit(act)
        return true
    end
    if not valid(v) then return wait("corruption") end
    local body,head=armor(h,EQUIPSLOTS.BODY),armor(h,EQUIPSLOTS.HEAD)
    if not body and not head then f.failed="no protection" return wait("withdraw") end
    for _,e in ipairs(around(a,6)) do
        if require("wicker_combat_daywalker").Attacker(a,e) then return strike(h,f,e) end
    end
    if f.ritual then return require("wicker_combat_stalker").Assemble(h,c,f.ritual) end
    if f.npc then
        if f.at then return wait("corruption") end
        if not equip(h,find(h,fuel)) then f.failed="no thurible" return wait("withdraw") end
        if not f.npc:IsNear(v,16) then
            if not f.npc:IsNear(a,9) or f.npc.components.follower:GetLeader()~=a then
                return wait("waiting for Stalker to follow")
            end
            local pt=approach(a,v)
            if pt then return walk(h,f,pt,"ROCK_LURE") end
        end
        return wait("waiting for Stalker")
    end
    if Rock.Shell(v) then return mine(h,f) end
    if v.components.workable or v.sg:HasStateTag("temp_invincible") then return wait("rock transition") end
    return strike(h,f,v)
end
return Rock
