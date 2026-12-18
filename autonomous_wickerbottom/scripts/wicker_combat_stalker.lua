-- Outside the Atrium one placement and seven fossil additions
-- produce two very different opponents. Track the world manager's original
-- summon and the items its lootdropper actually released.
local Stalker={}
local Gear=require("wicker_combat_gear")
local Movement=require("wicker_combat_movement")
local Live=require("wicker_commitment_live")
local fights=setmetatable({},{__mode="k"})
local function wait(s) return false,s,.12,"combat_cooldown" end
local function owner(v)
    return v and v:IsValid() and v.components.inventoryitem:GetGrandOwner()
end
local function item(actor,name)
    return actor.components.inventory:FindItem(function(i) return i.prefab==name end)
end
local function bones(actor)
    local _,n=actor.components.inventory:Has("fossil_piece",1)
    return n or 0
end
local function nightLeft()
    local clock=TheWorld.net and TheWorld.net.components.clock
    return TheWorld.state.isnight and clock and clock:GetTimeUntilPhase("day") or 0
end
local function clear(actor,p)
    return require("wicker_combat_duel").ClearLeg(actor,actor:GetPosition(),p)
end
local function site(actor,piece)
    local pos=actor:GetPosition()
    for k=0,11 do
        local t=k*math.pi/6
        local pt=pos+Vector3(math.cos(t),0,math.sin(t))*3
        if piece.components.deployable:CanDeploy(pt,nil,actor) and clear(actor,pt) then return pt end
    end
end
local function lit(actor,i)
    return Gear.DarkHelm(actor,i) or Gear.ChaseLamp(actor,i)
end

function Stalker.Plan(actor,mound)
    local manager=TheWorld.components.stalkermanager
    if not manager or manager:StalkerExists() then return nil,"another stalker" end
    local cave=TheWorld:HasTag("cave")
    local area=actor.components.areaaware
    if not area or area:CurrentlyInTag("Atrium") then return nil,"Atrium reserved" end
    if not TheWorld.state.isnight or not cave and nightLeft()<59 then return nil,"short night" end
    if mound and (not mound:IsValid() or mound.prefab~="fossil_stalker" or not actor:IsNear(mound,8)
        or mound.form~=1 or not mound.moundsize or mound.moundsize>8) then return nil,"wrong mound" end
    local count=mound and mound.moundsize or 0
    local heart=item(actor,"shadowheart")
    if not heart then return nil,"ordinary shadow heart" end
    if bones(actor)<8-count then return nil,"missing fossils" end
    local point=mound and mound:GetPosition() or site(actor,item(actor,"fossil_piece"))
    if not point then return nil,"no fossil site" end
    local damage,light,armor=0,0,0
    for _,i in ipairs(actor.components.inventory:FindItems(function() return true end)) do
        if Gear.Swappable(actor,i) then
            if lit(actor,i) then
                light=light+(Gear.DarkHelm(actor,i) and math.huge or require("wicker_light_gear").Seconds(i))
            end
            if Gear.BossWeapon(actor,i,heart) and i.components.weapon.damage>=50 then
                damage=damage+i.components.weapon.damage*Gear.WearLeft(actor,i)
            end
            local a=i.components.armor
            if a and i.components.equippable.equipslot==EQUIPSLOTS.BODY and (a:GetAbsorption(nil,nil) or 0)>=.8 then
                armor=armor+(a.indestructible and math.huge or a.condition)
            end
        end
    end
    -- The wooden-armor winter trial took 103 s to kill, before
    -- collecting anything. Budget for the full 36 s recovery window.
    if light<(cave and 145 or 70) and not require("wicker_dark").Moonlit(actor) then return nil,"hands-free light" end
    if damage<4000 then return nil,"weapon durability" end
    if cave and armor<650 then return nil,"body armor" end
    local name=cave and "stalker" or "stalker_forest"
    return {key=name,chain={name},floor=.25,heal=cave and 120 or 40,armor=true,phases={night=true},
        fossil={heart=heart,mound=mound,pt=point,initial=bones(actor)+count,cave=cave,drops={}}}
end

function Stalker.Start(c,f)
    f.retry={}
    fights[c]=f
    c.x,c.z=f.pt.x,f.pt.z
    Live.Bind(c,f.mound or f.heart)
end

function Stalker.Slain(actor,v,data,night)
    return data and data.afflicter==actor and not v.cavedecay and (v.prefab=="stalker" or night)
end

local function bind(c,f,actor,v)
    f.boss=v
    Live.Bind(c,v)
    Live.Hook(c,v,"death",function(_,data)
        c.finale=GetTime()
        f.slain=Stalker.Slain(actor,v,data,TheWorld.state.isnight) or false
    end)
    Live.Hook(c,v,"loot_prefab_spawned",function(_,data)
        local drop=data and data.loot
        if not f.slain or not drop then return end
        if drop.prefab=="shadowheart" then f.reward=drop
        elseif drop.prefab=="fossil_piece" then table.insert(f.drops,drop) end
    end)
    if f.cave then
        Live.Hook(c,v,"newstate",function(_,d)
            if d and (d.statename=="attack" or d.statename=="snare") then
                actor:DoTaskInTime(FRAMES,function()
                    if Live.Bound(v) and actor:IsValid() and f.reflex then f.reflex() end
                end)
            end
        end)
    end
end

local function loot(c,f,actor)
    if not f.slain then return "stalker decayed or lost" end
    if GetTime()-c.finale>36 then return "stalker loot missing" end
    if not f.reward then return end
    if not f.reward:IsValid() or owner(f.reward) and owner(f.reward)~=actor then return "heart taken" end
    if owner(f.reward)~=actor then Live.Bind(c,f.reward) return end
    if #f.drops==8 and bones(actor)>=f.initial then return "victory" end
    local best,dist
    for _,drop in ipairs(f.drops) do
        if drop:IsValid() and not owner(drop) and (f.retry[drop] or 0)<=GetTime() then
            local d=actor:GetDistanceSqToInst(drop)
            if not dist or d<dist then best,dist=drop,d end
        end
    end
    Live.Bind(c,best or f.reward)
end

function Stalker.Update(c,actor)
    local f=fights[c]
    if not f then return "recheck fossil site" end
    if c.finale then return loot(c,f,actor) end
    local v=TheWorld.components.stalkermanager:GetStalker()
    if f.boss then
        if v~=f.boss or not v:IsValid() then return "stalker lost" end
        if not actor:IsNear(v,45) or GetTime()-c.since>190 then return "stalker out of reach" end
        if not f.cave and not TheWorld.state.isnight then return "dawn" end
        if f.unarmed and GetTime()-f.unarmed>3 then return "weapon exhausted" end
    elseif v then
        if v.prefab~=c.key or not f.given or f.mound:IsValid() or v:GetPosition():Dist(f.pt)>1 then
            return "unexpected stalker"
        end
        bind(c,f,actor,v)
    elseif f.given then
        if GetTime()-f.given>3 then return "no resurrection" end
    elseif owner(f.heart)~=actor then return "lost heart"
    elseif not TheWorld.state.isnight or not f.cave and nightLeft()<43 then return "short night"
    elseif GetTime()-c.since>32 then return "assembly timeout"
    elseif f.mound then
        if not f.mound:IsValid() or f.mound.form~=1 then return "wrong mound" end
    elseif f.placed then
        for _,e in ipairs(TheSim:FindEntities(f.pt.x,0,f.pt.z,.7)) do
            if e.prefab=="fossil_stalker" and e.moundsize==1 then
                if f.mound then return "ambiguous fossil site" end
                f.mound=e
                Live.Bind(c,e)
            end
        end
    end
end

local function assemble(h,c,f)
    local actor,m=h.actor,f.mound
    local function ready()
        if Live.Get(c)==nil or owner(f.heart)~=actor or not TheWorld.state.isnight
            or TheWorld.components.stalkermanager:StalkerExists() then return false end
        local inside=actor.components.areaaware:CurrentlyInTag("Atrium")
        if not f.gate then return not inside end
        return inside and Live.Bound(f.gate) and f.gate:IsValid() and f.gate:IsWaitingForStalker()
            and f.gate:GetPosition():DistSq(f.pt)<=8.5^2 and f.heart.prefab=="shadowheart"
    end
    if f.given or f.placed and not m then return wait("checking fossil site") end
    local n=m and m.moundsize or 0
    if n==8 then
        local function complete()
            return ready() and m:IsValid() and m.form==1 and m.moundsize==8
                and (f.cave or nightLeft()>=43) and Gear.CanSpend(h,f.heart)
        end
        if h:action(m,ACTIONS.GIVE,f.heart,complete,function()
            f.given=GetTime()
            return not m:IsValid()
        end,"FOSSIL_HEART") then return true end
        return wait("waiting for heart trade")
    end
    local piece=item(actor,"fossil_piece")
    local function allowed()
        return ready() and piece and owner(piece)==actor and Gear.CanSpend(h,piece)
            and (not m or m:IsValid() and m.form==1 and m.moundsize==n)
    end
    if not m then
        if h:point(f.pt,piece,ACTIONS.DEPLOY,allowed,function()
            f.placed=true
            return true
        end,"FOSSIL_PLACE") then return true end
    elseif h:action(m,ACTIONS.REPAIR,piece,allowed,function()
        return m:IsValid() and m.moundsize==n+1
    end,"FOSSIL_BUILD") then return true end
    return wait("placing fossil")
end

-- A follower for a ritual uses the same deployment, repairs and GIVE
-- actions. Do not treat the friendly NPC as a combat stage or consume a
-- regular heart. Inspect the manager and the actual site after GIVE.
function Stalker.RitualPlan(actor,away)
    local manager=TheWorld.components.stalkermanager
    if not manager or manager:StalkerExists() then return nil,"another stalker" end
    if not TheWorld.state.isnight or not TheWorld:HasTag("cave") or not actor.components.areaaware
        or actor.components.areaaware:CurrentlyInTag("Atrium") then return nil,"need cave night outside Atrium" end
    local heart=item(actor,"shadowheart_infused")
    if not heart or bones(actor)<8 then return nil,"need infused heart and eight fossils" end
    local piece=item(actor,"fossil_piece")
    local pos=actor:GetPosition()
    -- Assembly takes several seconds. Leave the largest possible buffer
    -- for a roaming boss, rather than accepting the first deployable tile.
    local site,gap=nil,16
    for k=0,15 do
        local t=k*math.pi/8
        local pt=pos+Vector3(math.cos(t),0,math.sin(t))*3
        local d=pt:Dist(away)
        if d>gap and piece.components.deployable:CanDeploy(pt,nil,actor) and clear(actor,pt) then
            site,gap=pt,d
        end
    end
    if site then return {heart=heart,pt=site,cave=true,started=GetTime()} end
    return nil,"no safe fossil site"
end
function Stalker.RitualUpdate(actor,f)
    local v=TheWorld.components.stalkermanager:GetStalker()
    if v then
        if v.prefab~="stalker_npc" or not f.given or not f.mound or f.mound:IsValid()
            or v:GetPosition():Dist(f.pt)>1 then return nil,"unexpected ritual summon" end
        return v
    end
    if f.given then
        if GetTime()-f.given>3 then return nil,"missing ritual summon" end
    elseif owner(f.heart)~=actor then return nil,"lost infused heart"
    elseif not TheWorld.state.isnight then return nil,"dawn"
    elseif GetTime()-f.started>40 then return nil,"ritual assembly timeout"
    elseif f.mound then
        if not f.mound:IsValid() or f.mound.form~=1 then return nil,"wrong ritual mound" end
    elseif f.placed then
        for _,e in ipairs(TheSim:FindEntities(f.pt.x,0,f.pt.z,.7)) do
            if e.prefab=="fossil_stalker" and e.moundsize==1 then
                if f.mound then return nil,"ambiguous ritual mound" end
                f.mound=e
            end
        end
    end
end
Stalker.Assemble=assemble

local function danger(v)
    local name=v.sg.currentstate.name
    local hit=name=="attack" and 32 or name=="snare" and 26
    return hit and v.sg:GetTimeInState()*30<=hit
end
local function walk(h,v,p,evade)
    Movement.Equip(h,Gear.Cane(h))
    local a=BufferedAction(h.actor,nil,ACTIONS.WALKTO,nil,p)
    a.wickerStep=evade and "FOSSIL_DODGE" or "FOSSIL_CLOSE"
    a.wickerDuelTarget=v
    local untilTime=GetTime()+.75
    a.validfn=function()
        return Live.Bound(v) and v:IsValid() and GetTime()<untilTime and (evade or not danger(v))
    end
    h.submit(a)
    return true
end

local function fight(h,f,armorUp)
    local actor,v=h.actor,f.boss
    local Duel=require("wicker_combat_duel")
    f.reflex=h.reflex
    if v.components.health:IsInvincible() or v.sg:HasStateTag("noattack") then return wait("resurrecting") end
    local pos=actor:GetPosition()
    if f.cave then
        if danger(v) and actor:IsNear(v,5) then
            local away=pos-v:GetPosition()
            local dir=math.atan2(away.z,away.x)
            for _,turn in ipairs({0,.55,-.55,1,-1,1.4,-1.4}) do
                local p=pos+Vector3(math.cos(dir+turn),0,math.sin(dir+turn))*3.8
                if clear(actor,p) then return walk(h,v,p,true) end
            end
        end
        if armorUp(h,v) then return true end
        if danger(v) then return wait("outside bone attack") end
    end
    local target=v
    for _,e in ipairs(TheSim:FindEntities(pos.x,0,pos.z,4,{"_combat"},{"INLIMBO","FX"})) do
        if (e.prefab=="hound" or e.prefab=="terrorbeak" or e.prefab=="crawlinghorror")
            and e.components.combat.target==actor and not e.components.health:IsDead() then target=e break end
    end
    if Duel.Heal(h,v,{healAt=.68,commit=true,hit=32}) then return true end
    local kit=Gear.Weapon(actor,target,Gear.Items(h),true,true,false,1,46,true,target~=v)
    if not kit or kit.weapon.prefab=="cane" then
        if target~=v then target=v kit=Gear.Weapon(actor,v,Gear.Items(h),true,true,false,1,46,true) end
        if not kit or kit.weapon.prefab=="cane" then
            f.unarmed=f.unarmed or GetTime()
            return wait("need stalker weapon")
        end
    end
    f.unarmed=nil
    if not actor:IsNear(target,kit.reach+.1) then
        local diff=target:GetPosition()-pos
        local pt=pos+diff:GetNormalized()*math.min(6,diff:Length()-kit.reach+.55)
        if not clear(actor,pt) then pt=Duel.EyeRejoin(actor,target) end
        if pt then return walk(h,v,pt) end
        return wait("blocked by bones")
    end
    local combat=actor.components.combat
    if combat:GetWeapon()~=kit.weapon and not Movement.Equip(h,kit.weapon) then return wait("changing weapon") end
    local a=BufferedAction(actor,target,ACTIONS.ATTACK)
    a.wickerStep="DUEL_STRIKE"
    a.wickerDuelTarget=v
    a.wickerEffect=false
    a.wickerCombat={target=target,weapon=kit.weapon,dart=kit.dart,boss=target==v}
    a.validfn=function()
        return Live.Bound(v) and v:IsValid() and not v.components.health:IsDead()
            and (f.cave or TheWorld.state.isnight) and not danger(v) and target:IsValid()
            and not v.components.health:IsInvincible() and combat:CanTarget(target)
            and combat:GetWeapon()==kit.weapon and Gear.CanSpend(h,kit.weapon)
    end
    h.submit(a)
    return true
end

function Stalker.Work(h,c,armorUp)
    local f,actor=fights[c],h.actor
    if not f then return wait("locating fossil encounter") end
    local inv=actor.components.inventory
    if not lit(actor,inv:GetEquippedItem(EQUIPSLOTS.HEAD)) and not require("wicker_dark").Moonlit(actor) then
        local lamp=inv:FindItem(function(i) return lit(actor,i) and Gear.CanSpend(h,i) end)
        if lamp and h:inventoryAction(lamp,ACTIONS.EQUIP,nil,"FOSSIL_LIGHT") then return true end
        return wait("need helmet light")
    end
    if not f.boss then return assemble(h,c,f) end
    if not c.finale then return fight(h,f,armorUp) end
    local dish=require("wicker_combat_duel").ClimateDish(h)
    if dish and h:inventoryAction(dish,ACTIONS.EAT,function() return Live.Get(c)~=nil end,"FOSSIL_MEAL") then return true end
    local drop=Live.Get(c)
    if drop and drop:IsValid() and (drop.prefab=="shadowheart" or drop.prefab=="fossil_piece") and not owner(drop) then
        if (f.retry[drop] or 0)>GetTime() then return wait("waiting for a pickup route") end
        -- The opponent is dead. A duel action only accepts straight legs,
        -- while a normal pickup can use adjacent footing and waypoints.
        local a=BufferedAction(actor,drop,ACTIONS.PICKUP)
        a.wickerStep="FOSSIL_RECOVER"
        a.validfn=function() return drop:IsValid() and Live.Bound(drop) and not owner(drop) end
        local function defer()
            if not a.wickerCancelled and drop:IsValid() and not owner(drop) then
                f.retry[drop]=GetTime()+2
            end
        end
        a:AddFailAction(defer)
        h.submit(a,defer)
        return true
    end
    return wait("waiting for stalker drops")
end
return Stalker
