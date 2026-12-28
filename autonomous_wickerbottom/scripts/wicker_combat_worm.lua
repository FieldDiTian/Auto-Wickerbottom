-- The controller never becomes a player attack target. Resolve each attack
-- through a visible dirt proxy, then check the controller's actual health.
local Worm={}
local Live=require("wicker_commitment_live")
local Gear=require("wicker_combat_gear")
local Move=require("wicker_combat_movement")
local fights=setmetatable({},{__mode="k"})
local function valid(e) return e and e:IsValid() end
local function wait(why) return false,why,.1,"combat_cooldown" end
local function nearby(a)
    local x,_,z=a.Transform:GetWorldPosition()
    return TheSim:FindEntities(x,0,z,30,{"worm_boss_dirt"},{"INLIMBO"})
end
function Worm.Linked(i,v)
    return valid(i) and valid(v) and i.worm==v and i.chunk and not i:IsInLimbo()
        and i.prefab==v.prefab.."_dirt" and (i.chunk.dirt_start==i or i.chunk.dirt_end==i)
end
local function fueled(i)
    return valid(i) and i.prefab=="thurible" and i.components.fueled and not i.components.fueled:IsEmpty()
end
function Worm.Discover(a,dirt)
    for _,i in ipairs(dirt or nearby(a)) do
        local v=i.worm
        if Worm.Linked(i,v) and not v.components.health:IsDead() and v.components.combat.target==a then
            local inv=a.components.inventory
            local tracker=TheWorld.components.atriumritualorgantracker
            local npc
            if v.prefab=="worm_boss" then
                local x,_,z=a.Transform:GetWorldPosition()
                for _,e in ipairs(TheSim:FindEntities(x,0,z,28,nil,{"INLIMBO"})) do
                    if e.prefab=="stalker_npc" and e.cancorrupt then npc=e break end
                end
                if npc and not inv:FindItems(fueled)[1] then return end
                local coat=inv:GetEquippedItem(EQUIPSLOTS.BODY)
                if npc and coat and coat.prefab=="armor_lunarplant" and not inv:Has("armor_voidcloth",1) then return end
                if not npc and tracker and tracker:NeedsRitualOrgan("atrium_ritual_organ_worm") then return end
            end
            local key=npc and "worm_boss_shadow" or v.prefab
            local shadow=key=="worm_boss_shadow"
            if Gear.Blade(a) and inv:Has("wormlight",1) then
                return v,{worm=true,key=key,chain={key},floor=.24,armor=true,heal=160,npc=npc}
            end
        end
    end
end
local function bind(f,v)
    local c=f.c
    f.v=v
    Live.Bind(c,v)
    Live.Hook(c,v,"healthdelta",function(_,d)
        local proxy=v.components.combat.redirected_from
        if d and d.newpercent<d.oldpercent and d.afflicter==f.a and proxy and proxy.worm==v then f.hit=true end
    end)
    Live.Hook(c,v,"death",function(_,d)
        if not d or d.afflicter~=f.a then f.failed="foreign kill" return end
        f.death=GetTime()
        c.finale=f.death
    end)
    Live.Hook(c,v,"loot_prefab_spawned",function(_,d)
        local i=d and d.loot
        if not f.death or not valid(i) then return end
        local name=i.GetSpecificSketchPrefab and i:GetSpecificSketchPrefab() or i.prefab
        if name=="atrium_ritual_organ_worm" or name==f.sketch then
            f.loot[name]=i
            Live.Bind(c,i)
        end
    end)
end
function Worm.Start(c,a,v,npc)
    local dark=c.key=="worm_boss_shadow"
    local f={c=c,v=v,npc=npc,a=a,start=GetTime(),loot={},dark=dark,
        sketch=dark and "chesspiece_wormboss_shadow_sketch" or "chesspiece_wormboss_sketch"}
    fights[c]=f
    if npc then Live.Bind(c,v) else bind(f,v) end
end
function Worm.Update(c,a)
    local f=fights[c]
    if not f then return "lost worm" end
    if f.failed then return f.failed end
    if f.death then
        for _,key in ipairs(f.dark and {"atrium_ritual_organ_worm",f.sketch} or {f.sketch}) do
            local i=f.loot[key]
            if not valid(i) or i.components.inventoryitem:GetGrandOwner()~=a then
                if GetTime()-f.death>45 then return "missing worm loot" end
                if valid(i) then Live.Bind(c,i) end
                return
            end
        end
        return f.hit and "victory" or "unconfirmed damage"
    end
    if f.npc then
        local head=valid(f.v) and f.v.head
        if TheWorld._wickerDuelTrace and valid(head) and f.state~=head.sg.currentstate.name then
            f.state=head.sg.currentstate.name
            print("[Wickerbot] WORM head",head.GUID,f.state)
        end
        if valid(head) and head.sg.currentstate.name=="stalker_corruption_pre" then
            f.at,f.when=head:GetPosition(),GetTime()
            f.existing=f.existing or {}
            for _,i in ipairs(nearby(a)) do
                if valid(i.worm) then f.existing[i.worm]=true end
            end
        elseif not valid(f.v) then
            if not f.at or GetTime()-f.when>3 then return "lost conversion" end
            -- OnSave intentionally omits a single chunk. In this case the
            -- successor has no head until the first mound emerges again.
            local nextRoot
            for _,i in ipairs(nearby(a)) do
                local v=i.worm
                if Worm.Linked(i,v) and v.prefab==c.key and not f.existing[v]
                    and i.chunk.dirt_start==i and i:GetPosition():Dist(f.at)<1 then
                    if nextRoot and nextRoot~=v then return "ambiguous conversion" end
                    nextRoot=v
                end
            end
            if nextRoot then
                f.npc=nil
                bind(f,nextRoot)
                return
            end
        elseif not valid(f.npc) or GetTime()-f.start>90 then return "conversion unavailable" end
    elseif not valid(f.v) or f.v.components.health:IsDead() then return "lost worm" end
    if f.missing and GetTime()-f.missing>15 then return "lost mounds" end
end
local function find(h,name)
    return h.actor.components.inventory:FindItems(function(i) return i.prefab==name and Gear.CanSpend(h,i) end)[1]
end
local function equip(h,i)
    if not i or not i.components.equippable then return false end
    local inv,slot=h.actor.components.inventory,i.components.equippable.equipslot
    if inv:GetEquippedItem(slot)~=i then Move.Equip(h,i) end
    return inv:GetEquippedItem(slot)==i
end
local function submit(h,f,a,step)
    a.wickerStep,a.wickerDuelTarget=step,Live.Get(f.c)
    h.submit(a)
    return true
end
local function eat(h,f,name)
    local i=find(h,name)
    if i and h.actor.components.eater:CanEat(i) and not (i.components.perishable and i.components.perishable:IsSpoiled()) then
        return h:inventoryAction(i,ACTIONS.EAT,function() return Live.Bound(Live.Get(f.c)) end,
            name=="wormlight" and "DUEL_LIGHT" or name=="jellybean" and "DUEL_REGEN" or "WORM_EAT")
    end
end
local function step(h,f,p,dist)
    local a=h.actor
    local pos=a:GetPosition()
    local theta=math.atan2(pos.z-p.z,pos.x-p.x)
    for _,t in ipairs({0,.5,-.5,1,-1,1.5,-1.5}) do
        local pt=p+Vector3(math.cos(theta+t),0,math.sin(theta+t))*dist
        if TheWorld.Map:IsPassableAtPoint(pt:Get()) and require("wicker_combat_duel").ClearLeg(a,pos,pt) then
            local act=BufferedAction(a,nil,ACTIONS.WALKTO,nil,pt)
            local untilTime=GetTime()+.65
            act.validfn=function() return GetTime()<untilTime and Live.Bound(f.v) end
            return submit(h,f,act,"WORM_MOVE")
        end
    end
end
local function protect(h,f,slot,prefab)
    local inv=h.actor.components.inventory
    local old=inv:GetEquippedItem(slot)
    local wear=old and old.components.armor
    local reflecting=f.npc and old and old.prefab=="armor_lunarplant"
    if not reflecting and wear and wear.condition>90 then return true end
    for _,i in ipairs(inv:FindItems(function(i)
        return i~=old and i.prefab==prefab and i.components.armor and i.components.armor.condition>90 and Gear.CanSpend(h,i)
    end)) do
        if equip(h,i) then
            if TheWorld._wickerDuelTrace then print("[Wickerbot] WORM spare",i.prefab,i.GUID) end
            return true
        end
    end
    return not reflecting and wear and wear.condition>0
end
function Worm.Work(h,c)
    local f,a=fights[c],h.actor
    if not f or f.failed or a.sg:HasStateTag("busy") then return wait("worm action") end
    local glow=a.wormlight
    local spell=valid(glow) and glow.components.spell
    if not (spell and spell.active and spell.duration-spell.lifetime>8) and eat(h,f,"wormlight") then return true end
    local hp=a.components.health:GetPercent()
    if hp<.78 and eat(h,f,"dragonpie") then return true end
    local thermal=require("wicker_combat_duel").ClimateDish(h)
    if thermal and h:inventoryAction(thermal,ACTIONS.EAT,function() return Live.Bound(Live.Get(c)) end,"DUEL_TEMP") then return true end
    if hp<.96 and not a:HasDebuff("healthregenbuff") and eat(h,f,"jellybean") then return true end
    if f.death then
        local i=Live.Get(c)
        if not valid(i) or not i.components.inventoryitem or i.components.inventoryitem:GetGrandOwner() then return wait("worm loot") end
        local act=BufferedAction(a,i,ACTIONS.PICKUP)
        act.validfn=function() return Live.Bound(i) and valid(i) and not i.components.inventoryitem:GetGrandOwner() end
        return submit(h,f,act,"WORM_COLLECT")
    end
    local body=protect(h,f,EQUIPSLOTS.BODY,f.dark and "armor_voidcloth" or "armor_lunarplant")
    local head=protect(h,f,EQUIPSLOTS.HEAD,"lunarplanthat")
    if not (body or head) or f.npc and not body then f.failed="no protection" return wait("armor") end
    local v,combat=f.v,a.components.combat
    if not valid(v) then return wait("conversion") end
    -- A pursuer can turn on the emerging worm after a ground pound.
    -- Deal with an actual attacker before continuing the same commitment.
    local x,_,z=a.Transform:GetWorldPosition()
    for _,e in ipairs(TheSim:FindEntities(x,0,z,7,{"_combat"},{"INLIMBO"})) do
        if require("wicker_combat_daywalker").Attacker(a,e) then
            local sword=find(h,"sword_lunarplant")
            if sword then
                if not equip(h,sword) or combat:InCooldown() then return wait("guard cooldown") end
                local act=BufferedAction(a,e,ACTIONS.ATTACK)
                act.wickerEffect=false
                act.wickerCombat={target=e,weapon=sword}
                act.validfn=function()
                    return Live.Bound(v) and valid(e) and combat:GetWeapon()==sword and Gear.CanSpend(h,sword)
                        and require("wicker_combat_daywalker").Attacker(a,e)
                end
                return submit(h,f,act,"DUEL_STRIKE")
            end
        end
    end
    local best,nearest,range,close
    for _,i in ipairs(nearby(a)) do
        if Worm.Linked(i,v) then
            local d=a:GetPosition():Dist(i:GetPosition())
            if not close or d<close then nearest,close=i,d end
            if (not range or d<range) and combat:CanTarget(i) then best,range=i,d end
        end
    end
    if not nearest then f.missing=f.missing or GetTime() return wait("resurfacing") end
    f.missing=nil
    if f.npc then
        local censer=find(h,"thurible")
        if not f.at and (not fueled(censer) or not equip(h,censer)) then f.failed="no censer" end
        if not f.at and close>5 and step(h,f,nearest:GetPosition(),4) then return true end
        return wait("corruption")
    end
    -- A head moving toward the player burrows six units from its
    -- previous mound. Standing six units away puts her in its mouth.
    if close<2.7 and not best and step(h,f,nearest:GetPosition(),3.6) then return true end
    if not best or v.components.health:IsInvincible() then return wait("waiting for dirt") end
    if close>4.1 and step(h,f,nearest:GetPosition(),3.6) then return true end
    local blade=Gear.Blade(h.actor,h)
    if not blade then f.failed="spent weapon" return wait("withdraw") end
    if not equip(h,blade) or combat:InCooldown() then return wait("blade cooldown") end
    local act=BufferedAction(a,best,ACTIONS.ATTACK)
    act.wickerEffect=false
    act.wickerCombat={target=best,weapon=blade,boss=true,worm=v}
    act.validfn=function()
        return Live.Bound(v) and Worm.Linked(best,v) and combat:GetWeapon()==blade
            and Gear.CanSpend(h,blade) and combat:CanTarget(best) and not v.components.health:IsInvincible()
    end
    return submit(h,f,act,"DUEL_STRIKE")
end
return Worm
