-- A Hound Batilisk can occupy the head slot. In the blighted encounter
-- either member of a split can be the last survivor and drop the organ.
local Bat={}
local Live=require("wicker_commitment_live")
local Cave=require("wicker_combat_cave")
local Gear=require("wicker_combat_gear")
local Stalker=require("wicker_combat_stalker")
local Duel=require("wicker_combat_duel")
local fights=setmetatable({},{__mode="k"})
local function valid(v) return v and v:IsValid() end
local function alive(v) return valid(v) and v.components.health and not v.components.health:IsDead() end
local function wait(why) return false,why,.1,"combat_cooldown" end
local function nearby(a,r)
    local x,_,z=a.Transform:GetWorldPosition()
    return TheSim:FindEntities(x,0,z,r,nil,{"INLIMBO"})
end
local function fuel(i)
    return i.prefab=="thurible" and i.components.fueled and not i.components.fueled:IsEmpty()
end
local function sword(i)
    return i.prefab=="sword_lunarplant" and (not i.components.finiteuses or i.components.finiteuses:GetUses()>0)
end
local function resident(den)
    for v in pairs(den.components.childspawner.childrenoutside) do
        if v.prefab=="bat_boss" and alive(v) then return v end
    end
end
-- When the resident is still inside, the side passage may bend slightly
-- toward the den. Keep the entire 12-unit retreat outside ritual range.
function Bat.DenExit(a,p,q,angle,clear)
    local delta=p-q
    if delta:LengthSq()<=16*16 then return end
    for _,k in ipairs({5,-5,6,-6,7,-7}) do
        local dir=angle+k*math.pi/8
        local unit=Vector3(math.cos(dir),0,math.sin(dir))
        local pt=p+unit*12
        local nearest=p+unit*math.max(0,math.min(12,-delta:Dot(unit)))
        if nearest:DistSq(q)>16*16 and clear(a,p,pt) then return pt end
    end
end
function Bat.Plan(a,v,dark)
    if not TheWorld:HasTag("cave") or not valid(v) or not a:IsNear(v,32) then return nil,"no nearby bat cave" end
    local den=v.prefab=="batbosscave" and v or nil
    if den then
        if not resident(den) and den.components.childspawner.childreninside<1 then return nil,"empty den" end
    elseif not alive(v) or v.prefab~="bat_boss" and v.prefab~="bat_boss_shadow" then return nil,"wrong bat" end
    local inv=a.components.inventory
    local npc,ritual
    if v.prefab~="bat_boss_shadow" then
        local tracker=TheWorld.components.atriumritualorgantracker
        for _,e in ipairs(nearby(a,26)) do
            if e.prefab=="stalker_npc" and e.cancorrupt then npc=e break end
        end
        if dark then
            if not inv:FindItems(fuel)[1] then return nil,"need fueled thurible" end
            if not npc then
                local why
                ritual,why=Stalker.RitualPlan(a,v:GetPosition())
                if not ritual then return nil,why end
            end
        elseif npc or tracker and tracker:NeedsRitualOrgan("atrium_ritual_organ_bat") then
            return nil,"preserve bat for ritual"
        end
    elseif not dark then return nil,"wrong bat form" end
    if not inv:Has("wormlight",1) then return nil,"need independent light" end
    local hits=0
    for _,i in ipairs(inv:FindItems(sword)) do hits=hits+Gear.WearLeft(a,i) end
    if hits<(dark and 90 or 35) then return nil,"sword durability" end
    local key=dark and "bat_boss_shadow" or "bat_boss"
    return {bat=true,den=den,npc=npc,ritual=ritual,key=key,chain={key},heal=160,armor=true,floor=.24}
end

local function bind(f,v)
    f.v=v
    Live.Bind(f.c,v)
end
local function watch(f,v)
    if f.seen[v] then return end
    f.seen[v]=true
    f.progress=GetTime()
    Live.Hook(f.c,v,"newstate",function(_,d)
        if d and d.statename=="chomp_attack" then
            f.sides[v]=nil
            if f.reflex and Live.Bound(f.v) then f.reflex() end
        end
    end)
    Live.Hook(f.c,v,"healthdelta",function(_,d)
        if d and d.newpercent<d.oldpercent and d.afflicter==f.a then
            f.hits[v]=true
            f.progress=GetTime()
        end
    end)
    Live.Hook(f.c,v,"death",function(_,d)
        if not d or d.afflicter~=f.a then f.failed="unconfirmed bat death" end
        f.down[v]=true
        f.final,f.progress=v,GetTime()
    end)
    Live.Hook(f.c,v,"loot_prefab_spawned",function(_,d)
        local i=d and d.loot
        if not valid(i) then return end
        local key=i.GetSpecificSketchPrefab and i:GetSpecificSketchPrefab() or i.prefab
        if key==f.first or key==f.second then f.drops[key]={source=v,item=i} end
    end)
end
local function contact(f,v)
    bind(f,v)
    f.progress=GetTime()
    if f.npc or f.ritual then
        Live.Hook(f.c,v,"newstate",function(_,d)
            if d and d.statename=="stalker_corruption_pre" then
                f.pt,f.when=v:GetPosition(),GetTime()
            elseif d and d.statename=="stalker_corruption_stun" then f.progress=GetTime() end
        end)
    else watch(f,v) end
end
function Bat.Start(c,a,v,spec)
    local dark=c.key=="bat_boss_shadow"
    local f={a=a,c=c,den=spec.den,npc=spec.npc,ritual=spec.ritual,progress=GetTime(),
        seen={},hits={},down={},drops={},sides={},first=dark and "atrium_ritual_organ_bat" or "bat_bosscorpsehat",
        second=dark and "chesspiece_batboss_shadow_sketch" or nil}
    fights[c]=f
    f.displaced={}
    Live.Hook(c,a,"unequip",function(_,d)
        local i=d and d.item
        if valid(i) and d.eslot==EQUIPSLOTS.HEAD and i.components.armor then f.displaced[i]=true end
    end)
    if spec.den then bind(f,v) else contact(f,v) end
end
local function ownership(f)
    for _,name in ipairs({f.first,f.second}) do
        local d=f.drops[name]
        if not d or d.source~=f.final or not valid(d.item) then return end
        if d.item.components.inventoryitem:GetGrandOwner()~=f.a then
            Live.Bind(f.c,d.item)
            return
        end
    end
    for i in pairs(f.displaced) do
        if valid(i) and not i.components.inventoryitem:GetGrandOwner() and f.a:IsNear(i,32) then
            Live.Bind(f.c,i)
            return
        end
    end
    return "victory"
end
function Bat.Update(c,a)
    local f=fights[c]
    if not f then return "reobserve bat cave" end
    if f.failed then return f.failed end
    -- Health:DoDelta notifies death before healthdelta. A newly split
    -- bat may have less than one swing left, so check both after dispatch.
    for v in pairs(f.down) do
        if not f.hits[v] then
            if GetTime()-f.progress>1 then return "unconfirmed bat damage" end
            return
        end
    end
    if f.death then
        if GetTime()-f.death>45 then return "missing bat loot" end
        return ownership(f)
    end
    if GetTime()-f.progress>75 then return "no bat progress" end
    if f.v==f.den then
        if not valid(f.den) then return "lost bat cave" end
        local child=resident(f.den)
        if child then contact(f,child) end
    end
    if f.ritual then
        local npc,why=Stalker.RitualUpdate(a,f.ritual)
        if why then return why end
        if npc then f.npc,f.ritual,f.progress=npc,nil,GetTime() end
        return
    end
    if f.npc then
        if not valid(f.v) then
            if not f.pt or GetTime()-f.when>5 then return "lost bat corruption" end
            for _,v in ipairs(nearby(a,40)) do
                if v.prefab==c.key and alive(v) and v:GetPosition():Dist(f.pt)<1
                    and v.sg.currentstate.name=="stalker_corruption_pst" then
                    f.npc=nil
                    contact(f,v)
                    break
                end
            end
        elseif not f.pt and (not valid(f.npc) or not f.npc.cancorrupt) then return "lost Stalker" end
        return
    end
    if f.v==f.den then return end
    -- Track only a native peer of a known bat. The two GUIDs are peers,
    -- not a permanent parent and a disposable copy.
    local survivor
    for v in pairs(f.seen) do
        if not f.down[v] then
            if not alive(v) then return "lost a bat" end
            local tracker=v.components.entitytracker
            local peer=tracker and tracker:GetEntity("clone")
            if alive(peer) and peer.prefab==c.key and peer.components.entitytracker:GetEntity("clone")==v then
                watch(f,peer)
            end
            if v==f.v or not survivor then survivor=v end
        end
    end
    if survivor then
        if not a:IsNear(survivor,45) then return "bat out of reach" end
        if f.v~=survivor then bind(f,survivor) end
    elseif f.final then
        f.death=GetTime()
        c.finale=f.death
        return ownership(f)
    end
end

function Bat.Danger(v)
    local state=v.sg.currentstate.name
    return state=="chomp_attack" or state=="chomp_fail" and v.sg:GetTimeInState()<5*FRAMES
end
local function dodge(h,f,v)
    local a=h.actor
    local p,q=a:GetPosition(),v:GetPosition()
    local angle=v.Transform:GetRotation()*DEGREES
    local normal=Vector3(math.sin(angle),0,math.cos(angle))
    local offset=(p.x-q.x)*normal.x+(p.z-q.z)*normal.z
    local side=f.sides[v] or (offset<0 and -1 or 1)
    for _,sign in ipairs({side,-side}) do
        local pt=p+normal*(sign*3)
        if Duel.ClearLeg(a,p,pt) then
            f.sides[v]=sign
            Cave.equip(h,Cave.find(h,function(i) return i.prefab=="cane" end))
            return Cave.walk(h,f,pt,"BAT_DODGE")
        end
    end
    return wait("no clear sidestep")
end
local function strike(h,f,v)
    local a=h.actor
    local combat=a.components.combat
    local blade=Cave.find(h,sword)
    if not blade then f.failed="spent sword" return wait("withdraw") end
    if not Cave.equip(h,blade) or combat:InCooldown() or not combat:CanTarget(v) then return wait("bat cooldown") end
    local act=BufferedAction(a,v,ACTIONS.ATTACK)
    act.wickerCombat={target=v,weapon=blade,boss=f.seen[v]}
    act.wickerEffect=false
    act.validfn=function()
        return Live.Bound(Live.Get(f.c)) and alive(v) and combat:GetWeapon()==blade and Gear.CanSpend(h,blade)
            and combat:CanTarget(v) and (not f.seen[v] or not (Bat.Danger(v) or v.sg:HasStateTag("temp_invincible")))
    end
    return Cave.submit(h,f,act,"DUEL_STRIKE")
end
function Bat.Work(h,c)
    local f,a=fights[c],h.actor
    if not f or f.failed then return wait("checking bat cave") end
    f.reflex=h.reflex
    local inv=a.components.inventory
    local head=inv:GetEquippedItem(EQUIPSLOTS.HEAD)
    if head and (head==f.v or f.seen[head]) then
        -- A bat cannot enter a container. The native UNEQUIP action
        -- releases it without pathfinding to a drop point on a cave edge.
        local act=BufferedAction(a,nil,ACTIONS.UNEQUIP,head)
        act.validfn=function() return Live.Bound(f.v) and inv:GetEquippedItem(EQUIPSLOTS.HEAD)==head end
        return Cave.submit(h,f,act,"BAT_REMOVE")
    end
    for v in pairs(f.seen) do
        if alive(v) and a:IsNear(v,7) and Bat.Danger(v) then return dodge(h,f,v) end
    end
    if a.sg:HasStateTag("busy") then return wait("finishing action") end
    local body,helmet=Cave.armor(h,EQUIPSLOTS.BODY),Cave.armor(h,EQUIPSLOTS.HEAD)
    local glow=a.wormlight
    local spell=valid(glow) and glow.components.spell
    if not (spell and spell.active and spell.duration-spell.lifetime>8) and Cave.eat(h,f,"wormlight") then return true end
    for _,e in ipairs(nearby(a,5)) do
        if require("wicker_combat_daywalker").Attacker(a,e) or e.prefab=="bat" and alive(e)
            and e.components.combat.target==a and a.components.combat:CanTarget(e) then return strike(h,f,e) end
    end
    local hp=a.components.health:GetPercent()
    if hp<.76 and Cave.eat(h,f,"dragonpie","BAT_HEAL") then return true end
    local thermal=Duel.ClimateDish(h)
    if thermal and h:inventoryAction(thermal,ACTIONS.EAT,function() return Live.Bound(Live.Get(c)) end,"DUEL_TEMP") then return true end
    if hp<.95 and not a:HasDebuff("healthregenbuff") and Cave.eat(h,f,"jellybean") then return true end
    if f.death then
        local i=Live.Get(c)
        if not valid(i) or not i.components.inventoryitem or i.components.inventoryitem:GetGrandOwner() then return wait("bat loot") end
        -- Flying enemies can die on the other side of a solid object.
        -- If a direct pickup made no progress, change the approach angle.
        local pos=a:GetPosition()
        if i~=f.drop or pos:Dist(f.from)>.6 then
            f.drop,f.from,f.tried=i,pos,GetTime()
        elseif GetTime()-f.tried>1.5 and not a:IsNear(i,.6) then
            f.tried=GetTime()
            local q=i:GetPosition()
            local theta=math.atan2(q.z-pos.z,q.x-pos.x)
            f.turn=-(f.turn or 1)
            for _,k in ipairs({f.turn,-f.turn,1.5*f.turn,-1.5*f.turn}) do
                local angle=theta+k*math.pi/2
                local pt=pos+Vector3(math.cos(angle),0,math.sin(angle))*2.5
                if Duel.ClearLeg(a,pos,pt) then
                    local move=BufferedAction(a,nil,ACTIONS.WALKTO,nil,pt)
                    move.wickerStep="BAT_FLANK"
                    move.validfn=function() return Live.Bound(i) end
                    h.submit(move)
                    return true
                end
            end
        end
        local act=BufferedAction(a,i,ACTIONS.PICKUP)
        act.wickerStep="BAT_COLLECT"
        act.validfn=function() return Live.Bound(i) and valid(i) and not i.components.inventoryitem:GetGrandOwner() end
        h.submit(act)
        return true
    end
    if not helmet then
        for i in pairs(f.displaced) do
            if valid(i) and not i.components.inventoryitem:GetGrandOwner() and a:IsNear(i,5) then
                local act=BufferedAction(a,i,ACTIONS.PICKUP)
                act.wickerStep="BAT_RECOVER"
                act.validfn=function() return Live.Bound(f.v) and valid(i) and not i.components.inventoryitem:GetGrandOwner() end
                h.submit(act)
                return true
            end
        end
    end
    if not body and not helmet then f.failed="lost protection" return wait("withdraw") end
    if f.ritual then return Stalker.Assemble(h,c,f.ritual) end
    local v=f.v
    if not valid(v) or f.npc and f.pt then return wait("bat transformation") end
    if f.npc then
        if not Cave.equip(h,Cave.find(h,fuel)) then f.failed="no thurible" return wait("withdraw") end
        if not f.npc:IsNear(v,16) and f.npc:IsNear(a,9) and f.npc.components.follower:GetLeader()==a then
            local pt=Cave.approach(a,v)
            if pt then return Cave.walk(h,f,pt,"BAT_LURE") end
        end
        return wait("waiting for Stalker")
    end
    if v==f.den then
        if not a:IsNear(v,5) then
            local p,q=a:GetPosition(),v:GetPosition()
            local pt=q+(p-q)*(4/p:Dist(q))
            if Duel.ClearLeg(a,p,pt) then return Cave.walk(h,f,pt,"BAT_APPROACH") end
        end
        return wait("waiting for resident")
    end
    if not alive(v) or v.sg:HasStateTag("temp_invincible") then return wait("bat transition") end
    return strike(h,f,v)
end
return Bat
