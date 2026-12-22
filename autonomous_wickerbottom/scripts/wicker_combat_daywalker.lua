-- One assigned underground prison. The surface junk pile is a different
-- encounter. Never toggle chained / hostile / defeated in this worker.
local Pig={}
local Live=require("wicker_commitment_live")
local Gear=require("wicker_combat_gear")
local Move=require("wicker_combat_movement")
local fights=setmetatable({},{__mode="k"})
local function wait(why) return false,why,.1,"combat_cooldown" end
local function alive(v) return v and v:IsValid() and not v.components.health:IsDead() end
local function count(actor,name)
    local inv=actor.components.inventory
    local hands=inv.GetEquippedItem and inv:GetEquippedItem(EQUIPSLOTS.HANDS)
    local extra=hands and hands.prefab==name and hands.components.stackable:StackSize() or 0
    return extra+(select(2,inv:Has(name,1)) or 0)
end
function Pig.Pillars(v)
    local pt=v:GetPosition()
    local posts={}
    for _,e in ipairs(TheSim:FindEntities(pt.x,0,pt.z,6.1,{"daywalker_pillar"})) do
        if e:GetPrisoner()==v and e.components.workable:CanBeWorked() then posts[#posts+1]=e end
    end
    return posts
end
local function strong(i)
    local t=i.components.tool
    return t and t:CanDoAction(ACTIONS.MINE) and t:CanDoToughWork()
        and (not i.components.finiteuses or i.components.finiteuses:GetUses()>0)
end
function Pig.Check(actor,v)
    if not TheWorld:HasTag("cave") or not alive(v) or v.prefab~="daywalker" or not v.chained
        or not actor:IsNear(v,24) or #Pig.Pillars(v)~=3 then return "need a chained Nightmare Werepig" end
    local inv=actor.components.inventory
    local helm,pick,cane,armor,damage,slots=false,false,false,false,0,0
    local caps,cactus=0,0
    for k=1,inv:GetNumSlots() do if not inv:GetItemInSlot(k) then slots=slots+1 end end
    for _,i in ipairs(inv:FindItems(function() return true end)) do
        local c=i.components
        if (i.prefab=="green_cap" or i.prefab=="cactus_meat_cooked") and actor.components.eater:CanEat(i)
            and i.components.perishable:IsFresh() then
            if i.prefab=="green_cap" then caps=caps+i.components.stackable:StackSize()
            else cactus=cactus+i.components.stackable:StackSize() end
        end
        if Gear.Swappable(actor,i) then
            if strong(i) and (not c.finiteuses or c.finiteuses:GetUses()>=36*(c.finiteuses.consumption[ACTIONS.MINE] or 1)) then pick=true end
            if i.prefab=="cane" then cane=true end
            if Gear.DarkHelm(actor,i) or Gear.ChaseLamp(actor,i) then helm=true end
            if c.armor and c.equippable.equipslot==EQUIPSLOTS.BODY and c.armor:GetAbsorption(nil,nil)>=.8 then armor=true end
            if Gear.BossWeapon(actor,i,v) and c.weapon.damage>=30 then damage=damage+c.weapon.damage*Gear.WearLeft(actor,i) end
        end
    end
    if not pick then return "tough mining tool" end
    if caps<5 or cactus<8 then return "fresh green caps and cooked cactus" end
    if not helm or not armor or not cane then return "cave gear" end
    if damage<11000 then return "weapon durability" end
    if slots<4 then return "room for stone, fuel and plans" end
end

-- Strip all the marble first. The pillar stays at one work remaining;
-- its next tough hit starts a six second window, even at unchanged work.
function Pig.Next(here,posts)
    local best,cost
    for _,p in ipairs(posts) do
        if p:IsValid() and not p:IsResonating() then
            local score=here:Dist(p:GetPosition())+(p.components.workable:GetWorkLeft()<=1 and 30 or 0)
            if not cost or score<cost then best,cost=p,score end
        end
    end
    return best
end
function Pig.Start(c,actor,v)
    local f={v=v,home=v:GetPosition(),posts=Pig.Pillars(v),loot={},plans={},stones=0,fuel=0,
        before=count(actor,"dreadstone"),reserve=count(actor,"horrorfuel")}
    fights[c]=f
    Live.Bind(c,v)
    local function drop(_,d)
        local i=d and d.loot
        if not i then return end
        if i.prefab=="dreadstone" then f.stones=f.stones+i.components.stackable:StackSize()
        elseif i.prefab=="horrorfuel" then f.fuel=f.fuel+i.components.stackable:StackSize()
        elseif i.recipetouse=="armordreadstone" or i.recipetouse=="dreadstonehat" then f.plans[i.recipetouse]=i
        else return end
        f.loot[#f.loot+1]=i
    end
    for _,p in ipairs(f.posts) do Live.Hook(c,p,"loot_prefab_spawned",drop) end
    Live.Hook(c,v,"loot_prefab_spawned",drop)
    Live.Hook(c,v,"daywalkerchainbreak",function() f.free=GetTime() end)
    Live.Hook(c,v,"minhealth",function(_,d)
        if v.defeated or v.hostile then f.last=d and d.afflicter==actor end
    end)
end
local function owned(i,actor)
    return i and i:IsValid() and i.components.inventoryitem:GetGrandOwner()==actor
end
function Pig.Update(c,actor)
    local f=fights[c]
    if not f then return "recheck prisoner" end
    local v=f.v
    if not alive(v) then return "prisoner lost" end
    if f.failed then return f.failed end
    if GetTime()-c.since>720 or not f.free and GetTime()-c.since>80 then return "prison timeout" end
    if actor:GetPosition():Dist(f.home)>36 then return "outside prison" end
    if v.defeated then
        if not f.last then return "lost finishing blow" end
        c.finale=c.finale or GetTime()
        if GetTime()-c.finale>90 then return "prison loot timeout" end
        if v.looted and f.stones>=5 and f.fuel>=4 and owned(f.plans.armordreadstone,actor)
            and owned(f.plans.dreadstonehat,actor) and count(actor,"dreadstone")>=f.before+f.stones
            and count(actor,"horrorfuel")>=f.reserve+f.fuel then return "victory" end
    end
end

local function equip(h,i)
    return i and (h.actor.components.inventory:GetEquippedItem(i.components.equippable.equipslot)==i or Move.Equip(h,i))
end
local function mine(h,f)
    local actor=h.actor
    -- Pursuit may wake the brain at frame 7, before SGwilson accepts
    -- another swing at frame 14. Recoil has its own animation.
    if actor.sg.currentstate.name=="mine" and actor.sg:GetTimeInState()<14*FRAMES
        or actor.sg.currentstate.name=="mine_recoil" then return wait("finishing mining swing") end
    local p=Pig.Next(actor:GetPosition(),f.posts)
    if not p then return wait("waiting for chains") end
    local tool=actor.components.inventory:FindItems(function(i) return strong(i) and Gear.CanSpend(h,i) end)[1]
    if not tool then f.failed="mining tool spent" return wait(f.failed) end
    if not equip(h,tool) then return wait("equipping pick") end
    local a=BufferedAction(actor,p,ACTIONS.MINE,tool)
    a.wickerStep="PRISON_MINE"
    if p.components.workable:GetWorkLeft()<=1 then
        a.wickerDuelTarget=f.v
        -- A pillar centre can be off the clear path even when its
        -- reachable contact point is on land. Approach that point first.
        local nav=require("wicker_land_navigation")
        local _,blocked=nav.Plan(actor,a,{},true)
        if blocked then
            a.wickerDuelTarget=nil
            local waypoint,reason=nav.Plan(actor,a,{},true)
            if not waypoint or reason then return wait("blocked pillar approach") end
            a=BufferedAction(actor,nil,ACTIONS.WALKTO,nil,waypoint)
            a.wickerStep="PRISON_APPROACH"
        end
    end
    a.validfn=function()
        return Live.Bound(f.v) and not f.free and p:IsValid() and p:GetPrisoner()==f.v and not p:IsResonating()
            and actor.components.inventory:GetEquippedItem(EQUIPSLOTS.HANDS)==tool
    end
    h.submit(a)
    return true
end
local function walk(h,f,goal,step)
    local here=h.actor:GetPosition()
    if here:Dist(goal)<.65 then return wait("holding prison lane") end
    local dest=goal
    if not require("wicker_combat_duel").ClearLeg(h.actor,here,dest) then
        local best
        for n=0,15 do
            local t=n*math.pi/8
            local p=here+Vector3(math.cos(t),0,math.sin(t))*3
            if (not best or p:Dist(goal)<best) and require("wicker_combat_duel").ClearLeg(h.actor,here,p) then
                dest,best=p,p:Dist(goal)
            end
        end
        if not best then
            local exit=BufferedAction(h.actor,nil,ACTIONS.WALKTO,nil,f.home)
            exit.wickerStep="PRISON_REGROUP"
            exit.validfn=function() return Live.Bound(f.v) and not f.v.defeated end
            h.submit(exit)
            return true
        end
    end
    Move.Equip(h,Gear.Cane(h))
    local a=BufferedAction(h.actor,nil,ACTIONS.WALKTO,nil,dest)
    local untilTime=GetTime()+(step=="PRISON_SIDESTEP" and .4 or .6)
    a.wickerStep,a.wickerDuelTarget=step,f.v
    a.validfn=function() return Live.Bound(f.v) and GetTime()<untilTime end
    h.submit(a)
    return true
end
-- The pounce travels along its original heading. Choose a side once,
-- and bias consecutive dodges back towards the prison.
function Pig.Side(here,home,axis,clear)
    local side=Vector3(-axis.z,0,axis.x)
    local best,score
    for _,sign in ipairs({1,-1}) do
        for _,length in ipairs({7,5,3}) do
            local p=here+side*(sign*length)
            local price=p:Dist(home)-length*2
            if (not score or price<score) and clear(p) then best,score=p,price end
        end
    end
    return best
end
-- Once airborne the Werepig can turn at most one degree per update.
-- Keep moving on the same side of its flight path, including at
-- point-blank range when the direction to the target changes sign.
function Pig.Slam(here,home,there,axis,clear)
    local side=Vector3(-axis.z,0,axis.x)
    local offset=(here.x-there.x)*side.x+(here.z-there.z)*side.z
    if math.abs(offset)>.5 then
        local sign=offset>0 and 1 or -1
        for _,length in ipairs({7,5,3}) do
            local p=here+side*(length*sign)
            if clear(p) then return p end
        end
    end
    return Pig.Side(here,home,axis,clear)
end
local function attack(h,f,target)
    local actor=h.actor
    local combat=actor.components.combat
    local kit=Gear.Weapon(actor,target,Gear.Items(h),true,true,false,1,14,false,true)
    if not kit or kit.weapon.prefab=="cane" then return wait("no prison weapon") end
    if not equip(h,kit.weapon) or combat:InCooldown() or not combat:CanTarget(target) then return wait("prison cooldown") end
    local a=BufferedAction(actor,target,ACTIONS.ATTACK)
    a.wickerStep,a.wickerDuelTarget="DUEL_STRIKE",f.v
    a.wickerEffect=false
    a.wickerCombat={target=target,weapon=kit.weapon,boss=target==f.v}
    a.validfn=function()
        return Live.Bound(f.v) and alive(target) and not f.v.defeated and (target~=f.v or target.hostile or target:HasLeechAttached())
            and combat:CanTarget(target) and combat:GetWeapon()==kit.weapon and Gear.CanSpend(h,kit.weapon)
    end
    h.submit(a)
    return true
end
function Pig.Attacker(actor,e)
    return (e.prefab=="hound" or e.prefab=="terrorbeak" or e.prefab=="crawlinghorror")
        and alive(e) and e.components.combat.target==actor and actor.components.combat:CanTarget(e)
end
local function leeches(h,f)
    local actor=h.actor
    local inv=actor.components.inventory
    if not actor.components.sanity:IsCrazy() then
        if actor.sg:HasStateTag("busy") or actor.components.hunger:GetPercent()>=1 then
            return wait("waiting to eat a green cap")
        end
        local cap=inv:FindItem(function(i)
            return i.prefab=="green_cap" and i.components.perishable:IsFresh()
                and Gear.CanSpend(h,i) and actor.components.eater:CanEat(i)
        end)
        if not cap then f.failed="lost green caps" return wait(f.failed) end
        if h:inventoryAction(cap,ACTIONS.EAT,function()
            return Live.Bound(f.v) and f.v:HasLeechTracked() and not actor.components.sanity:IsCrazy()
        end,"PRISON_CAP") then return true end
        return wait("revealing leeches")
    end
    local victim,d
    for e in pairs(f.v._leeches) do
        if alive(e) and not e.sg:HasStateTag("temp_invincible") and actor.components.combat:CanTarget(e) then
            local r=actor:GetDistanceSqToInst(e)
            if not d or r<d then victim,d=e,r end
        end
    end
    if victim then return attack(h,f,victim) end
    if f.v:HasLeechAttached() and not f.v.sg:HasStateTag("struggle") then return attack(h,f,f.v) end
    return wait("leeches airborne")
end
local function collect(h,f)
    local best,dist
    for _,i in ipairs(f.loot) do
        if i:IsValid() and not i.components.inventoryitem:GetGrandOwner() then
            local d=h.actor:GetDistanceSqToInst(i)
            if not dist or d<dist then best,dist=i,d end
        end
    end
    if not best then return wait("waiting for surrender drops") end
    if h.actor.components.inventory:CanAcceptCount(best,1)<1 then
        f.failed="no room for prison loot"
        return wait(f.failed)
    end
    local a=BufferedAction(h.actor,best,ACTIONS.PICKUP)
    a.wickerStep="PRISON_COLLECT"
    a.validfn=function() return Live.Bound(f.v) and best:IsValid() and not best.components.inventoryitem:GetGrandOwner() end
    h.submit(a)
    return true
end
function Pig.Work(h,c,armorUp)
    local f=fights[c]
    if not f then return wait("checking prison") end
    local actor,v=h.actor,f.v
    -- A broken helmet can leave her in darkness even during cleanup.
    local head=actor.components.inventory:GetEquippedItem(EQUIPSLOTS.HEAD)
    local lit=require("wicker_combat_shadow").Lit(actor)
    if not Gear.DarkHelm(actor,head) and not lit and not actor.sg:HasStateTag("busy") then
        local berry=actor.components.inventory:FindItem(function(i)
            return i.prefab=="wormlight" and Gear.CanSpend(h,i) and actor.components.eater:CanEat(i)
                and not i.components.perishable:IsSpoiled()
        end)
        if berry and h:inventoryAction(berry,ACTIONS.EAT,function() return Live.Bound(v) end,"DUEL_LIGHT") then return true end
    end
    if not Gear.DarkHelm(actor,head) and not Gear.ChaseLamp(actor,head) and not actor:IsInLight() then
        local spare=actor.components.inventory:FindItem(function(i)
            return (Gear.DarkHelm(actor,i) or Gear.ChaseLamp(actor,i)) and Gear.CanSpend(h,i)
        end)
        if spare and equip(h,spare) then return wait("restoring cave protection") end
        local berry=actor.components.inventory:FindItem(function(i) return i.prefab=="wormlight" and Gear.CanSpend(h,i) end)
        if berry and h:inventoryAction(berry,ACTIONS.EAT,function() return Live.Bound(v) end,"DUEL_LIGHT") then return true end
        if not spare and not berry then f.failed="lost cave light" return wait(f.failed) end
    end
    if not actor.sg:HasStateTag("busy") and not v.sg:HasStateTag("attack")
        and not (v.chained and v:CountPillars()>0) then
        local temp=require("wicker_combat_duel").ClimateDish(h)
        if temp and h:inventoryAction(temp,ACTIONS.EAT,function() return Live.Bound(v) end,"PRISON_TEMP") then return true end
    end
    if v.defeated then return collect(h,f) end
    -- A hound can arrive before the last pillar or during recovery
    -- from insanity. Clear the attacker first, then reread resonance.
    -- Never chase neutral creatures away from the prisoner.
    if not v.hostile then
        local here=actor:GetPosition()
        for _,e in ipairs(TheSim:FindEntities(here.x,0,here.z,5,{"_combat"},{"INLIMBO"})) do
            if Pig.Attacker(actor,e) then return attack(h,f,e) end
        end
    end
    if not f.free then
        if not actor.wormlight and not actor.sg:HasStateTag("busy") then
            local berry=actor.components.inventory:FindItem(function(i) return i.prefab=="wormlight" and Gear.CanSpend(h,i) end)
            if berry and h:inventoryAction(berry,ACTIONS.EAT,function() return Live.Bound(v) end,"DUEL_LIGHT") then return true end
        end
        return mine(h,f)
    end
    if v.chained then return wait("breaking chains") end
    if lit and Gear.ChaseLamp(actor,head) then
        local crown=actor.components.inventory:FindItem(function(i)
            return i.prefab=="ruinshat" and Gear.CanSpend(h,i) and i.components.armor.condition>0
        end)
        if crown and equip(h,crown) then return wait("protecting head") end
    end
    if v:HasLeechTracked() then return leeches(h,f) end
    if armorUp(h,v) then return true end
    if v.hostile then
        local body=actor.components.inventory:GetEquippedItem(EQUIPSLOTS.BODY)
        if not (body and body.components.armor or head and head.components.armor) then
            f.failed="prison armor exhausted"
            return wait(f.failed)
        end
    end
    local hp=actor.components.health:GetPercent()
    local here,there=actor:GetPosition(),v:GetPosition()
    local state=v.sg.currentstate.name
    local delta=here-there
    local dir=delta:LengthSq()>.01 and delta:GetNormalized() or Vector3(1,0,0)
    local side=Vector3(-dir.z,0,dir.x)
    if v.hostile and not v.sg:HasStateTag("tired") and (state=="attack_pounce_pre"
        or state=="attack_pounce" and v.sg:GetTimeInState()<12*FRAMES
        or v.sg:HasStateTag("running") and not v.components.combat:InCooldown() and actor:IsNear(v,9)) then
        local locked=state=="attack_pounce_pre" or state=="attack_pounce"
        if not f.dodge or GetTime()>=f.dodgeUntil or locked and not f.locked then
            if locked then
                local rot=v.Transform:GetRotation()*DEGREES
                dir=Vector3(math.cos(rot),0,-math.sin(rot))
            end
            f.locked=locked
            f.dodge=Pig.Side(here,f.home,dir,function(p) return require("wicker_combat_duel").ClearLeg(actor,here,p) end)
            f.dodgeUntil=GetTime()+.7
        end
        return walk(h,f,f.dodge or here+side*4,"PRISON_DODGE")
    end
    f.dodge,f.locked=nil,nil
    local post,nearest
    for _,p in ipairs(f.posts) do
        if p:IsValid() and p.persists and not p:HasTag("NOCLICK") then
            local r=here:Dist(p:GetPosition())
            if not nearest or r<nearest then post,nearest=p,r end
        end
    end
    local lure=post and v.canslam and f.stones<5
    if state=="attack_slam" and v.sg:GetTimeInState()<26*FRAMES then
        -- Hold the bait until the landing point is near the pillar.
        if not lure or v.sg:GetTimeInState()>=19*FRAMES then
            if not f.slam or GetTime()>=f.slamUntil then
                local rot=v.Transform:GetRotation()*DEGREES
                local axis=Vector3(math.cos(rot),0,-math.sin(rot))
                f.slam=Pig.Slam(here,f.home,there,axis,function(p)
                    return require("wicker_combat_duel").ClearLeg(actor,here,p)
                end)
                f.slamUntil=GetTime()+26*FRAMES-v.sg:GetTimeInState()
            end
            return walk(h,f,f.slam or here+side*6,"PRISON_SIDESTEP")
        end
    else
        f.slam=nil
    end
    if hp<.77 and not actor.sg:HasStateTag("busy") then
        local pie=actor.components.inventory:FindItem(function(i) return i.prefab=="dragonpie" and Gear.CanSpend(h,i) end)
        if pie and h:inventoryAction(pie,ACTIONS.EAT,function() return Live.Bound(v) end,"PRISON_HEAL") then return true end
    end
    if not actor.sg:HasStateTag("busy") and actor.components.sanity:GetRealPercent()<.47
        and not v.sg:HasStateTag("attack") and not actor:IsNear(v,3) then
        local cactus=actor.components.inventory:FindItem(function(i)
            return i.prefab=="cactus_meat_cooked" and Gear.CanSpend(h,i) and actor.components.eater:CanEat(i)
        end)
        if cactus and h:inventoryAction(cactus,ACTIONS.EAT,function() return Live.Bound(v) end,"DUEL_SANITY") then return true end
    end
    if not v.hostile then return wait("waiting for hostility") end
    for _,e in ipairs(TheSim:FindEntities(here.x,0,here.z,5,{"_combat"},{"INLIMBO"})) do
        if Pig.Attacker(actor,e) then return attack(h,f,e) end
    end
    if here:Dist(f.home)>10 and not actor:IsNear(v,4) and not v.sg:HasStateTag("tired") then
        return walk(h,f,here+(f.home-here):GetNormalized()*6,"PRISON_RETURN")
    end
    if lure then
        local pt=post:GetPosition()
        local toward=there-pt
        local lane=pt+(toward:LengthSq()>.01 and toward:GetNormalized() or dir)*1.6
        if nearest>2.1 then return walk(h,f,lane,"PRISON_BAIT") end
        if v.components.health:GetPercent()<.36 or not actor:IsNear(v,2.5) then return wait("baiting pillar slam") end
    end
    -- Chasing a retreating Werepig lets it turn into the attack
    -- animation and land both hits. Wait for the next pass instead.
    if not v.canslam and not v.sg:HasStateTag("tired") and not v.sg:HasStateTag("pounce_recovery")
        and not actor:IsNear(v,3) and v.components.combat.target==actor then
        if here:Dist(f.home)>10 then return walk(h,f,f.home,"PRISON_RETURN") end
        return wait("watching for pounce")
    end
    return attack(h,f,v)
end
return Pig
