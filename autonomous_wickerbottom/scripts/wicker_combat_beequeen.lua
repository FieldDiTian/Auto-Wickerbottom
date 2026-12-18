-- A hunt starts with a specific grown hive. Only its base can identify
-- the queen the hammer brought out. Keep the assignment through pickup.
local Bee={}
local Live=require("wicker_commitment_live")
local Gear=require("wicker_combat_gear")
local Movement=require("wicker_combat_movement")
local fights=setmetatable({},{__mode="k"})
local function wait(why) return false,why,.1,"combat_cooldown" end
local function tracked(base,k)
    return base and base:IsValid() and base.components.entitytracker:GetEntity(k) or nil
end
local function hammer(i)
    return i and i.prefab=="hammer" and i.components.finiteuses:GetUses()>0
end
function Bee.Check(actor,hive)
    if not hive or not hive:IsValid() or hive.prefab~="beequeenhivegrown"
        or tracked(hive.hivebase,"hive")~=hive or tracked(hive.hivebase,"queen")
        or not hive.components.workable:CanBeWorked()
        or not actor:IsNear(hive,24) then return "need an intact giant hive" end
    local tool,flute,head,berries,pies=0,0,0,0,0
    local light,cane,melee
    local inv=actor.components.inventory
    for _,i in ipairs(inv:FindItems(function() return true end)) do
        local c=i.components
        if c.edible and (not c.perishable or not c.perishable:IsSpoiled()) and actor.components.eater:CanEat(i) then
            local n=c.stackable and c.stackable:StackSize() or 1
            if i.prefab=="wormlight" then berries=berries+n end
            if i.prefab=="dragonpie" then pies=pies+n end
        end
        if hammer(i) then tool=tool+c.finiteuses:GetUses() end
        if i.prefab=="panflute" and c.instrument then flute=flute+c.finiteuses:GetUses() end
        if Gear.Swappable(actor,i) then
            if Gear.ChaseLamp(actor,i) or Gear.DarkHelm(actor,i) then light=true end
            if i.prefab=="cane" then cane=true end
            if Gear.BossWeapon(actor,i,hive) and c.weapon.damage>=50 then
                melee=(melee or 0)+c.weapon.damage*Gear.WearLeft(actor,i)
            end
            if i.prefab=="ruinshat" and c.armor and c.armor:GetAbsorption(nil,nil)>=.9 then
                local wear=c.armor.indestructible and math.huge or c.armor.condition
                head=head+wear
            end
        end
    end
    if tool<hive.components.workable:GetWorkLeft() then return "hammer durability" end
    if flute<20 then return "pan flute charges" end
    if not cane then return "walking cane" end
    if not light then return "hands-free light" end
    if (melee or 0)<22500 then return "melee fallback" end
    -- Limit automatic admission to the ranged loadout that survived
    -- the cleanup. A miner hat alone leaves a backpack wearer unarmored.
    if not inv:GetOverflowContainer() or head<7200 then return "pack and crown durability" end
    if berries<3 then return "glow berries" end
    if pies<20 then return "healing pies" end
end

local function own(actor,i)
    return i and i:IsValid() and i.components.inventoryitem:GetGrandOwner()==actor
end
function Bee.Start(c,actor,hive)
    local f={base=hive.hivebase,hive=hive,origin=hive:GetPosition(),jelly={},count=0}
    fights[c]=f
    Live.Bind(c,hive)
    Live.Hook(c,hive,"worked",function(_,d)
        if d and d.worker==actor then f.worked=true end
    end)
end
local function bind(c,f,v,actor)
    f.v,f.guards=v,{}
    local function guards()
        for _,e in ipairs(v.components.commander:GetAllSoldiers("beeguard")) do f.guards[e]=true end
    end
    guards()
    Live.Hook(c,v,"soldierschanged",guards)
    c.boss=v.prefab
    Live.Bind(c,v)
    Live.Hook(c,v,"death",function(_,d)
        c.finale=GetTime()
        f.sinceDeath=c.finale
        f.retry=nil
        f.slain=d and d.afflicter==actor
    end)
    Live.Hook(c,v,"loot_prefab_spawned",function(_,d)
        local i=d and d.loot
        if not i or not c.finale then return end
        if i.prefab=="hivehat" then f.hat=i
        elseif i.recipetouse=="bundlewrap" then f.plan=i
        elseif i.prefab=="royal_jelly" then
            f.jelly[#f.jelly+1]=i
            f.count=f.count+(i.components.stackable and i.components.stackable:StackSize() or 1)
        end
    end)
    local _,n=actor.components.inventory:Has("royal_jelly",1)
    f.before=n
end
local function reward(c,f,actor)
    if not f.slain then return "lost killing blow" end
    if GetTime()-c.finale>155 then return "hive cleanup timeout" end
    -- Guards survive the queen. Even a sleeping guard can rejoin the
    -- attack during pickup, so finish her own hostile swarm first.
    local guard,nearest
    for e in pairs(f.guards) do
        if e:IsValid() and not e.components.health:IsDead() and not e:IsFriendly()
            and not e.sg:HasStateTag("flight") and e:IsNear(actor,40) then
            local score=actor:GetDistanceSqToInst(e)+(e.components.sleeper:IsAsleep() and 1600 or 0)
            if not nearest or score<nearest then guard,nearest=e,score end
        end
    end
    if guard then Live.Bind(c,guard) return end
    if not f.hat or not f.plan or f.count<6 then return end
    for _,i in ipairs({f.hat,f.plan}) do
        if not i:IsValid() then return "lost hive loot" end
        if not own(actor,i) then Live.Bind(c,i) return end
    end
    if actor.components.inventory:Has("royal_jelly",f.before+f.count) then return "victory" end
    local best,dist
    for _,i in ipairs(f.jelly) do
        if i:IsValid() and not i.components.inventoryitem:GetGrandOwner() then
            local d=actor:GetDistanceSqToInst(i)
            if not dist or d<dist then best,dist=i,d end
        end
    end
    if best then Live.Bind(c,best) end
end
function Bee.Update(c,actor)
    local f=fights[c]
    if not f then return "recheck giant hive" end
    if c.finale then return reward(c,f,actor) end
    if actor:GetPosition():Dist(f.origin)>53 then return "outside hive field" end
    if f.failed then return f.failed end
    if GetTime()-c.since>960 then return "hive timeout" end
    local v=tracked(f.base,"queen")
    if f.v then
        if f.v~=v or not v:IsValid() then return "queen left" end
        if v.sg.currentstate.name=="flyaway" then return "queen escaping" end
    elseif v then
        if not f.worked or v.hivebase~=f.base or v.components.combat.target~=actor then return "unassigned queen" end
        bind(c,f,v,actor)
    elseif GetTime()-c.since>65 or not f.hive:IsValid() then return "hive did not open" end
end

local function open(h,f)
    local actor,v=h.actor,f.hive
    if not v:IsValid() or not v.components.workable:CanBeWorked() then return wait("waiting for queen") end
    local inv=actor.components.inventory
    local tool=inv:GetEquippedItem(EQUIPSLOTS.HANDS)
    if not hammer(tool) then
        tool=inv:FindItem(function(i) return hammer(i) and Gear.CanSpend(h,i) end)
        if not tool then f.failed="hammer exhausted" return wait(f.failed) end
        if not Movement.Equip(h,tool) then return wait("equipping hammer") end
    end
    if not Gear.CanSpend(h,tool) then f.failed="reserved hammer" return wait(f.failed) end
    local a=BufferedAction(actor,v,ACTIONS.HAMMER,tool)
    a.wickerStep="HIVE_HAMMER"
    -- Before emergence there is no pursuer. Let normal land navigation
    -- approach the hive via waypoints instead of insisting on a direct leg.
    a.validfn=function()
        return Live.Bound(v) and v:IsValid() and v.components.workable:CanBeWorked()
            and tracked(f.base,"hive")==v and inv:GetEquippedItem(EQUIPSLOTS.HANDS)==tool and hammer(tool)
    end
    h.submit(a)
    return true
end

-- Avoid crossing honey even if the destination itself is clean. Keep
-- turns inside her original target retention circle (radius 60).
function Bee.Route(here,home,boss,guards,honey,gap,clear)
    local best,cost
    local start=math.atan2(here.z-boss.z,here.x-boss.x)
    for _,len in ipairs({6,3}) do
        for k=0,15 do
            local angle=start+k*math.pi/8
            local u=Vector3(math.cos(angle),0,math.sin(angle))
            local to=here+u*len
            local r=to:Dist(home)
            local d=to:Dist(boss)
            local s=math.abs(d-gap)*2+math.max(0,r-34)*3
            for _,p in ipairs(guards) do
                s=s+math.max(0,8-to:Dist(p))*2+math.max(0,4-(here+u*2):Dist(p))
            end
            for _,p in ipairs(honey) do
                local t=math.max(0,math.min(len,(p.x-here.x)*u.x+(p.z-here.z)*u.z))
                s=s+math.max(0,2-p:Dist(here+u*t))*5
            end
            if r<48 and (not cost or s<cost) and clear(to) then best,cost=to,s end
        end
        if best then return best end
    end
end
local function move(h,f,guards,gap,step,target,rejoin)
    local actor,v=h.actor,target or f.v
    local here=actor:GetPosition()
    local honey={}
    for _,i in ipairs(TheSim:FindEntities(here.x,0,here.z,9)) do
        if i.prefab=="honey_trail" then honey[#honey+1]=i:GetPosition() end
    end
    local Duel=require("wicker_combat_duel")
    -- A blocked shot calls for a lateral move, not the shortest route
    -- into sting range. Keep the same guard and honey costs as a dodge.
    local nav=require("wicker_land_navigation")
    local p
    if rejoin then
        local aim=rejoin:GetPosition()
        p=Bee.Route(here,f.origin,aim,guards,honey,gap,function(pt)
            return pt:Dist(aim)>=gap-1 and Duel.ClearLeg(actor,here,pt) and nav.Leg(actor,pt,aim,true)
        end)
    end
    p=p or Bee.Route(here,f.origin,v:GetPosition(),guards,honey,gap,function(pt)
        return Duel.ClearLeg(actor,here,pt)
    end)
    if not p then return wait("blocked hive lane") end
    Movement.Equip(h,Gear.Cane(h))
    local a=BufferedAction(actor,nil,ACTIONS.WALKTO,nil,p)
    a.wickerStep,a.wickerDuelTarget=step,v
    local untilTime=GetTime()+.76
    a.validfn=function() return Live.Bound(v) and GetTime()<untilTime end
    h.submit(a)
    return true
end
local function lull(h,f,target)
    target=target or f.v
    local actor=h.actor
    if actor.sg:HasStateTag("busy") or (f.retry or 0)>GetTime() then return false end
    local item,duration,verb=Gear.Calmer(h,12)
    if not item then return false end
    local picker=actor.components.playeractionpicker
    local a=h.findAction(picker:GetInventoryActions(item,false),verb)
        or h.findAction(picker:GetInventoryActions(item,true),verb)
    if not a then return false end
    a.wickerStep,a.wickerDuelTarget="DUEL_CALM",target
    f.retry=GetTime()+duration+(target~=f.v and 3 or f.v.focustarget_cd>0 and 5 or 10)
    h.duelCalm={v=target,untilTime=GetTime()+duration+.3}
    h.submit(a)
    return true
end

local function eat(h,name,label)
    local actor=h.actor
    local item=actor.components.inventory:FindItem(function(i)
        return i.prefab==name and Gear.CanSpend(h,i) and actor.components.eater:CanEat(i)
            and (not i.components.perishable or not i.components.perishable:IsSpoiled())
    end)
    return item and h:inventoryAction(item,ACTIONS.EAT,function() return Live.Boss()~=nil end,label)
end

local function cleanup(h,f,v,armorUp)
    local actor=h.actor
    local Duel=require("wicker_combat_duel")
    if Duel.Committed(h) then return wait("calming survivors") end
    if armorUp(h,v) then return true end
    local n,close,guards=0,0,{}
    for e in pairs(f.guards) do
        if e:IsValid() and not e.components.health:IsDead() and not e:IsFriendly()
            and actor:IsNear(e,13) and not e.components.sleeper:IsAsleep() then
            n=n+1
            guards[n]=e:GetPosition()
            if actor:IsNear(e,4) then close=close+1 end
        end
    end
    -- The queen wakes the swarm again during her death animation.
    -- Stay clear until a full second of flute playing is feasible.
    if close>=2 and (f.retry or 0)<=GetTime() then
        return move(h,f,guards,8,"HIVE_DISENGAGE",v)
    end
    if n>=2 and GetTime()-f.sinceDeath>.6 and lull(h,f,v) then return true end
    if actor.components.health:GetPercent()<.8 and eat(h,"dragonpie","HIVE_HEAL") then return true end
    local kit=Gear.Weapon(actor,v,Gear.Items(h),true,true,false,1,40,true,true)
    if not kit or kit.weapon.prefab=="cane" then return wait("arming against surviving guard") end
    local combat=actor.components.combat
    if combat:GetWeapon()~=kit.weapon and not Movement.Equip(h,kit.weapon) then return wait("equipping against guards") end
    if combat:InCooldown() or not combat:CanTarget(v) then return wait("guard attack cooldown") end
    local a=BufferedAction(actor,v,ACTIONS.ATTACK)
    a.wickerStep,a.wickerDuelTarget="DUEL_STRIKE",v
    a.wickerEffect=false
    a.wickerCombat={target=v,weapon=kit.weapon,dart=kit.dart,hive=true,boss=false}
    local _,blocked=require("wicker_land_navigation").Plan(actor,a,{},true)
    if blocked then return move(h,f,guards,5,"HIVE_REJOIN",v,v) end
    a.validfn=function()
        return Live.Bound(v) and v:IsValid() and not v:IsFriendly() and combat:CanTarget(v)
            and combat:GetWeapon()==kit.weapon and Gear.CanSpend(h,kit.weapon)
    end
    h.submit(a)
    return true
end

local function combat(h,f,armorUp)
    local actor,v=h.actor,f.v
    local Duel=require("wicker_combat_duel")
    if Duel.Committed(h) then return wait("calming guards") end
    local here=actor:GetPosition()
    local dist=here:Dist(v:GetPosition())
    local state=v.sg.currentstate.name
    local strike=state=="attack" and v.sg:GetTimeInState()<=14*FRAMES
    local guards,close,fast={},0,false
    for _,e in ipairs(v.components.commander:GetAllSoldiers("beeguard")) do
        if e:IsValid() and not e.components.health:IsDead() and not e.components.sleeper:IsAsleep()
            and e:IsNear(actor,13) then
            guards[#guards+1]=e:GetPosition()
            if e:IsNear(actor,4) then close=close+1 end
            if e._focustarget==actor then fast=true end
        end
    end
    if strike and dist<7 then return move(h,f,guards,10,"HIVE_DODGE") end
    if armorUp(h,v) then return true end
    local hp=actor.components.health:GetPercent()
    local crown=actor.components.inventory:GetEquippedItem(EQUIPSLOTS.HEAD)
    local shield=crown and crown:HasTag("forcefield")
    -- A guard can interrupt the meal even when the queen is stationary.
    -- Open a gap first and use the short eating action before attacking.
    local focus=v.sg:HasStateTag("focustarget")
    if close>=2 and not shield and (hp<.78 or fast and (dist<6 or close>=4)) then
        return move(h,f,guards,9,"HIVE_EVADE")
    end
    if not strike and not actor.sg:HasStateTag("busy") then
        if hp<.78 and eat(h,"dragonpie","HIVE_HEAL") then return true end
        local dish=Duel.ClimateDish(h)
        if dish and hp>.53 and h:inventoryAction(dish,ACTIONS.EAT,function() return Live.Bound(v) end,"HIVE_TEMP") then return true end
        if hp<.76 and Duel.Heal(h,v,{commit=true,healAt=.76,hit=14}) then return true end
    end
    -- Each command loop wakes her soldiers. Save the instrument for
    -- the end of the command, and fire during the stationary windup.
    if (not focus or state=="focustarget_pst") and not v.components.health:IsInvincible() and not actor.sg:HasStateTag("busy")
        and (fast or close>=2 or close>0 and hp<.6)
        and (dist>=6 or v.components.combat:GetCooldown()>1.15 or state=="spawnguards" or fast)
        and lull(h,f) then return true end
    if here:Dist(f.origin)>45 and dist<6 then
        return move(h,f,guards,10,"HIVE_SPACE")
    end
    if state=="emerge" or v.components.health:IsInvincible() then return wait("queen emerging") end
    local target=v
    for _,e in ipairs(TheSim:FindEntities(here.x,0,here.z,5,{"_combat"},{"INLIMBO","FX"})) do
        if (e.prefab=="hound" or e.prefab=="terrorbeak" or e.prefab=="crawlinghorror")
            and e.components.combat.target==actor and not e.components.health:IsDead()
            and not (e.components.sleeper and e.components.sleeper:IsAsleep()) then target=e break end
    end
    if dist>10 and target==v then return move(h,f,{},3,"HIVE_CLOSE") end
    local kit=Gear.Weapon(actor,target,Gear.Items(h),true,true,false,1,11,false,true)
    if target==v and dist<4.15 and (#guards>=2 or v.components.combat:GetCooldown()<.75) then
        return move(h,f,guards,6,"HIVE_SPACE")
    end
    if not kit or kit.weapon.prefab=="cane" then return wait("hive weapon unavailable") end
    if not actor:IsNear(target,math.max(kit.reach,7)) then
        return move(h,f,{},2,"HIVE_CLOSE")
    end
    local hands=actor.components.combat
    if hands:GetWeapon()~=kit.weapon and not Movement.Equip(h,kit.weapon) then return wait("equipping hive weapon") end
    if hands:InCooldown() or not hands:CanTarget(target) then return wait("hive attack cooldown") end
    local a=BufferedAction(actor,target,ACTIONS.ATTACK)
    a.wickerStep,a.wickerDuelTarget="DUEL_STRIKE",v
    a.wickerEffect=false
    a.wickerCombat={target=target,weapon=kit.weapon,dart=kit.dart,returning=kit.returning,hive=target==v,boss=target==v}
    -- Flight does not guarantee a walkable firing position. Test the
    -- actuator's exact last leg before submitting, then change angle.
    local _,blocked=require("wicker_land_navigation").Plan(actor,a,{},true)
    if blocked then return move(h,f,guards,6,"HIVE_REJOIN",v,target) end
    a.validfn=function()
        return Live.Bound(v) and v:IsValid() and target:IsValid() and hands:CanTarget(target)
            and hands:GetWeapon()==kit.weapon and Gear.CanSpend(h,kit.weapon)
    end
    h.submit(a)
    return true
end

function Bee.Work(h,c,armorUp)
    local f=fights[c]
    if not f then return wait("rechecking hive") end
    -- A pack occupies the body slot. Keep the protective helmet on at
    -- night with a real Glow Berry spell. Never assume a bite took effect.
    if (TheWorld.state.isnight or TheWorld.state.isdusk) and not require("wicker_combat_shadow").Lit(h.actor)
        and not h.actor.sg:HasStateTag("busy") and eat(h,"wormlight","DUEL_LIGHT") then return true end
    if not f.v then return open(h,f) end
    if not c.finale then return combat(h,f,armorUp) end
    local i=Live.Get(c)
    if i and f.guards[i] and i:IsValid() then return cleanup(h,f,i,armorUp) end
    if i and i~=f.v and i:IsValid() and not own(h.actor,i) then
        local a=BufferedAction(h.actor,i,ACTIONS.PICKUP)
        a.wickerStep="HIVE_COLLECT"
        a.validfn=function() return Live.Bound(i) and i:IsValid() and not i.components.inventoryitem:GetGrandOwner() end
        h.submit(a)
        return true
    end
    return wait("waiting for hive rewards")
end
return Bee
