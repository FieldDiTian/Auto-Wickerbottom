-- Dragonfly's home is also its reset boundary. Kite the living lavae
-- across open ground, let their native timers expire, then calm the mother.
local Fly={}
local Gear=require("wicker_combat_gear")
local Movement=require("wicker_combat_movement")
local Live=require("wicker_commitment_live")
local fights=setmetatable({},{__mode="k"})
local function wait(s) return false,s,.1,"combat_cooldown" end
local function hasItem(actor,item)
    return item and item:IsValid() and item.components.inventoryitem:GetGrandOwner()==actor
end

function Fly.InField(actor,v)
    local center=v.components.knownlocations and v.components.knownlocations:GetLocation("spawnpoint")
    return center and not v.reset and actor:GetPosition():Dist(center)<=55 and v:GetPosition():Dist(center)<60
end

function Fly.Check(actor,v)
    local home=v.components.homeseeker and v.components.homeseeker.home
    local center=v.components.knownlocations and v.components.knownlocations:GetLocation("spawnpoint")
    if not home or home.prefab~="dragonfly_spawner" or not center or not next(home.ponds)
        or actor:GetPosition():Dist(center)>48 or v.reset then return "outside lava field" end
    local armor,damage,charges,cane,lit=0,0,0
    for _,i in ipairs(actor.components.inventory:FindItems(function() return true end)) do
        local c=i.components
        if i.prefab=="panflute" and c.instrument then charges=charges+c.finiteuses:GetUses() end
        if Gear.Swappable(actor,i) then
            if Gear.ChaseLamp(actor,i) or Gear.DarkHelm(actor,i) then lit=true end
            if i.prefab=="cane" then cane=true end
            if Gear.BossWeapon(actor,i,v) and c.weapon.damage>=50 then
                damage=damage+c.weapon.damage*Gear.WearLeft(actor,i)
            end
            if c.armor and c.equippable.equipslot==EQUIPSLOTS.BODY and c.armor:GetAbsorption(nil,nil)>=.9 then
                armor=armor+(c.armor.indestructible and math.huge or c.armor.condition)
            end
        end
    end
    local inv=actor.components.inventory
    local free=0
    for i=1,inv:GetNumSlots() do
        if not inv:GetItemInSlot(i) then free=free+1 end
    end
    if free<2 then return "space for scale and blueprint" end
    if charges<3 then return "pan flute charges" end
    if not cane then return "walking cane" end
    if not lit then return "hands-free light" end
    if damage<math.max(500,v.components.health.currenthealth) then return "weapon durability" end
    if armor<3000 then return "body armor" end
end

function Fly.Start(c,actor,v)
    local f={v=v,home=v.components.knownlocations:GetLocation("spawnpoint"),ponds={},rewards={}}
    fights[c]=f
    for pond in pairs(v.components.homeseeker.home.ponds) do
        if pond:IsValid() then table.insert(f.ponds,pond:GetPosition()) end
    end
    Live.Bind(c,v)
    Live.Hook(c,v,"newstate",function(_,data)
        if data and (data.statename=="attack" or data.statename=="transform_fire" or data.statename=="pound_pre") then
            actor:DoTaskInTime(data.statename=="transform_fire" and 8*FRAMES or FRAMES,function()
                if Live.Bound(v) and actor:IsValid() and f.reflex then f.reflex() end
            end)
        end
    end)
    Live.Hook(c,v,"healthdelta",function(_,d)
        if d and d.newpercent>d.oldpercent and d.newpercent>=1 then f.reset=true end
    end)
    Live.Hook(c,v,"death",function(_,d)
        c.finale=GetTime()
        f.slain=d and d.afflicter==actor
    end)
    Live.Hook(c,v,"loot_prefab_spawned",function(_,d)
        local i=d and d.loot
        if c.finale and i then
            if i.prefab=="dragon_scales" then f.rewards.dragon_scales=i end
            if i.recipetouse=="dragonflyfurnace" then f.rewards.dragonflyfurnace_blueprint=i end
        end
    end)
end

function Fly.Update(c,actor)
    local f=fights[c]
    if not f then return "recheck lava field" end
    if c.finale then
        if not f.slain then return "lost killing blow" end
        if GetTime()-c.finale>35 then return "missing dragonfly loot" end
        for _,key in ipairs({"dragon_scales","dragonflyfurnace_blueprint"}) do
            local i=f.rewards[key]
            if not i then return end
            if not i:IsValid() then return "lost dragonfly loot" end
            if not hasItem(actor,i) then Live.Bind(c,i) return end
        end
        return "victory"
    end
    if not f.v:IsValid() or f.v.reset or f.reset then return "dragonfly reset" end
    if actor:GetPosition():Dist(f.home)>55 then return "outside lava field" end
    if f.unarmed and GetTime()-f.unarmed>3 then return "weapon exhausted" end
    if GetTime()-c.since>1250 then return "dragonfly timeout" end
end

-- Keep momentum around the outside of the ponds. Penalize nearby
-- pursuers along the leg as well as at its end (a larva can leap).
function Fly.Route(here,home,ponds,threats,previous,clear,goal)
    local best,score
    local outward=here-home
    local start=math.atan2(outward.z,outward.x)+math.pi/2
    for _,len in ipairs({7,3.5}) do
        for i=0,15 do
            local t=start+i*math.pi/8
            local dir=Vector3(math.cos(t),0,math.sin(t))
            local pt=here+dir*len
            local radius=pt:Dist(home)
            local cost=math.abs(radius-32)*.65+math.max(0,radius-43)*15
            if goal then cost=cost+math.abs(pt:Dist(goal.point)-goal.range)*goal.weight end
            if previous then cost=cost-3*(dir.x*previous.x+dir.z*previous.z) end
            for _,p in ipairs(ponds) do
                local d=pt:Dist(p)
                cost=cost+math.max(0,(goal and goal.warm and 7 or 11)-d)*5
                -- A pond damages at 5, even on a path whose end is safe.
                local t=math.max(0,math.min(len,(p.x-here.x)*dir.x+(p.z-here.z)*dir.z))
                cost=cost+math.max(0,5.8-p:Dist(here+dir*t))*14
            end
            for _,p in ipairs(threats) do
                local mid=here+dir*(len*.45)
                cost=cost+math.max(0,12-pt:Dist(p))*2+math.max(0,6-mid:Dist(p))*3
            end
            if radius<50 and (not score or cost<score) and clear(pt) then best,score=pt,cost end
        end
        if best then return best end
    end
end

local function windup(v)
    local s=v.sg.currentstate.name
    return s=="attack" and v.sg:GetTimeInState()<=15*FRAMES or s=="pound_pre" or s=="pound"
end
local function walk(h,f,p,step)
    local actor,v=h.actor,f.v
    Movement.Equip(h,Gear.Cane(h))
    local a=BufferedAction(actor,nil,ACTIONS.WALKTO,nil,p)
    a.wickerDuelTarget=v
    a.wickerStep=step
    local limit=GetTime()+(step=="LAVA_RUN" and .85 or .6)
    a.validfn=function()
        return Live.Bound(v) and v:IsValid() and GetTime()<limit
            and (step~="FLY_CLOSE" or not windup(v))
    end
    h.submit(a)
    return true
end
-- Fire outranks pursuit. Use the same boundary and avoid the actual
-- heat sources rather than running straight out of the desert.
function Fly.Fire(h,c)
    local f=fights[c]
    if not f or c.finale or not f.v:IsValid() then return false end
    local actor,v=h.actor,f.v
    local Duel=require("wicker_combat_duel")
    if v.enraged and Duel.Calm(h,v) then return true end
    local here=actor:GetPosition()
    local danger={v:GetPosition()}
    for _,e in ipairs(TheSim:FindEntities(here.x,0,here.z,14,nil,{"INLIMBO"})) do
        if e.prefab=="lavae" or e:HasTag("fire") or e:HasTag("lava")
            or e.components.burnable and e.components.burnable:IsBurning() then
            danger[#danger+1]=e:GetPosition()
        end
    end
    local p=Fly.Route(here,f.home,f.ponds,danger,f.dir,function(pt) return Duel.ClearLeg(actor,here,pt) end)
    if not p then return false end
    f.dir=(p-here):GetNormalized()
    return walk(h,f,p,"LAVA_FIRE")
end

-- The self-destruct timer and the next spawn task are both 30 s.
-- Freeze the youngest larva first. SGlavae fires inevitabledeath on
-- freezing, before thaw, so the mother can stop the next wave on time.
function Fly.Youngest(spawn,f)
    if spawn:GetCurrentWave()>0 then return end
    -- The next spawn task was scheduled by the *last* birth. After
    -- freezing that larva, older ones can expire safely on their own.
    if f.wave==spawn.wave_num and f.last then
        if spawn.spawns[f.last] and f.last:IsValid() and not f.last.components.health:IsDead() then
            return f.last
        end
        return
    end
    local last,life
    for v in pairs(spawn.spawns) do
        local left=v:IsValid() and v.components.timer:GetTimeLeft("selfdestruct")
        if left and not v.components.health:IsDead() and (not life or left>life) then last,life=v,left end
    end
    f.wave,f.last=spawn.wave_num,last
    return last
end

function Fly.Thermal(f,here,temp)
    local pond,d
    for _,p in ipairs(f.ponds) do
        local dist=here:Dist(p)
        if not d or dist<d then pond,d=p,dist end
    end
    if not pond then return end
    if temp<11 then f.warming=true elseif temp>=34 then f.warming=nil end
    if f.warming and d>9 then return {point=pond,range=7.6,weight=4,warm=true},"LAVA_WARM" end
    if d<6 or d<11 and temp>=48 then return {point=pond,range=15,weight=4},"LAVA_COOL" end
    if f.warming then return {point=pond,range=7.6,weight=3,warm=true} end
end

local function combat(h,f,armorUp)
    local v,actor=f.v,h.actor
    local Duel=require("wicker_combat_duel")
    f.reflex=h.reflex
    if Duel.Committed(h) then return wait("playing pan flute") end
    if v.enraged and Duel.Calm(h,v) then return true end
    local here,there=actor:GetPosition(),v:GetPosition()
    local function clear(p) return Duel.ClearLeg(actor,here,p) end
    local spawn=v.components.rampingspawner
    local active=spawn:IsActive()
    local dangers,close={},false
    for larva in pairs(spawn.spawns) do
        if larva:IsValid() and not larva.components.health:IsDead() then
            local p=larva:GetPosition()
            dangers[#dangers+1]=p
            if here:Dist(p)<10 then close=true end
        end
    end
    local goal,travel=Fly.Thermal(f,here,actor.components.temperature.current)
    local swinging=windup(v)
    if active then Duel.Release(h,v) end
    -- A long lavae chase may outlast the interval from warning to
    -- overheating. Do not wait for every nearby larva to disappear.
    if not swinging and not v.enraged and actor.components.temperature.current>=63
        and actor.components.health:GetPercent()>.5 and not actor.sg:HasStateTag("busy")
        and (not actor:IsNear(v,6) or v.components.combat:GetCooldown()>.65) then
        local dish=Duel.ClimateDish(h)
        if dish and h:inventoryAction(dish,ACTIONS.EAT,function()
            return Live.Bound(v) and v:IsValid() and not windup(v)
        end,"FLY_COOL_MEAL") then return true end
    end
    if not travel and not close and not active and not v.enraged and here:Dist(f.home)<44 then
        if not swinging and (armorUp(h,v) or Duel.Heal(h,v,{commit=true,healAt=.73,hit=15})) then return true end
        local acted,why,delay,signal=require("wicker_combat").Work(h,v)
        if acted or signal then return acted,why,delay,signal end
    end
    local dist=here:Dist(there)
    if swinging and dist<(v.enraged and 8 or 7) then
        local away=here-there
        local dir=math.atan2(away.z,away.x)
        for _,turn in ipairs({0,.55,-.55,1,-1,1.4,-1.4}) do
            local pt=here+Vector3(math.cos(dir+turn),0,math.sin(dir+turn))*5
            if pt:Dist(f.home)<50 and clear(pt) then return walk(h,f,pt,"FLY_DODGE") end
        end
    end
    if armorUp(h,v) then return true end
    if not close and Duel.Heal(h,v,{commit=true,healAt=.73,hit=15}) then return true end
    if active or close or here:Dist(f.home)>47 or travel and not v.enraged then
        dangers[#dangers+1]=there
        local pt=Fly.Route(here,f.home,f.ponds,dangers,f.dir,clear,goal)
        if pt then
            f.dir=(pt-here):GetNormalized()
            return walk(h,f,pt,travel or "LAVA_RUN")
        end
        return wait("blocked lava route")
    end
    f.dir=nil
    if v.enraged or v.sg.currentstate.name=="transform_fire" then
        if dist<11 then return wait("waiting for pan flute opening") end
    end
    if swinging then return wait("waiting for swipe") end
    local target=v
    for _,e in ipairs(TheSim:FindEntities(here.x,0,here.z,5,{"_combat"},{"INLIMBO","FX"})) do
        if (e.prefab=="hound" or e.prefab=="terrorbeak" or e.prefab=="crawlinghorror")
            and e.components.combat.target==actor and not e.components.health:IsDead() then target=e break end
    end
    local kit=Gear.Weapon(actor,target,Gear.Items(h),true,true,false,1,50,true,target~=v)
    if not kit or kit.weapon.prefab=="cane" then
        f.unarmed=f.unarmed or GetTime()
        return wait("need dragonfly weapon")
    end
    f.unarmed=nil
    if not actor:IsNear(target,kit.reach+.1) then
        local diff=target:GetPosition()-here
        local pt=here+diff:GetNormalized()*math.min(6,diff:Length()-kit.reach+.5)
        if not clear(pt) then pt=Duel.EyeRejoin(actor,target) end
        if pt then return walk(h,f,pt,"FLY_CLOSE") end
        return wait("waiting for dragonfly to cross")
    end
    local hands=actor.components.combat
    if hands:GetWeapon()~=kit.weapon and not Movement.Equip(h,kit.weapon) then return wait("changing weapon") end
    local a=BufferedAction(actor,target,ACTIONS.ATTACK)
    a.wickerStep="DUEL_STRIKE"
    a.wickerDuelTarget=v
    a.wickerEffect=false
    a.wickerCombat={target=target,weapon=kit.weapon,dart=kit.dart,boss=target==v}
    a.validfn=function()
        return Live.Bound(v) and v:IsValid() and not v.reset and not v.enraged and not windup(v)
            and not spawn:IsActive()
            and target:IsValid() and hands:CanTarget(target)
            and hands:GetWeapon()==kit.weapon and Gear.CanSpend(h,kit.weapon)
    end
    h.submit(a)
    return true
end

function Fly.Work(h,c,armorUp)
    local f=fights[c]
    if not f then return wait("rechecking lava field") end
    if not c.finale then return combat(h,f,armorUp) end
    local drop=Live.Get(c)
    local dish=require("wicker_combat_duel").ClimateDish(h)
    if dish and h:inventoryAction(dish,ACTIONS.EAT,function() return Live.Get(c)~=nil end,"FLY_MEAL") then return true end
    if drop and drop~=f.v and drop:IsValid() and not hasItem(h.actor,drop) then
        local a=BufferedAction(h.actor,drop,ACTIONS.PICKUP)
        a.wickerStep="FLY_COLLECT"
        a.validfn=function() return Live.Bound(drop) and drop:IsValid() and not hasItem(h.actor,drop) end
        h.submit(a)
        return true
    end
    return wait("watching for dragonfly loot")
end
return Fly
