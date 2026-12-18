-- The assignment is the generated surface heap. Never summon a Werepig or
-- infer its identity from proximity. It can already be partially uncovered.
local Pig={}
local Live=require("wicker_commitment_live")
local Gear=require("wicker_combat_gear")
local Move=require("wicker_combat_movement")
local fights=setmetatable({},{__mode="k"})
local plans={armorwagpunk=true,wagpunkhat=true,chestupgrade_stacksize=true,wagpunkbits_kit=true}
local function wait(why) return false,why,.1,"combat_cooldown" end
local function valid(i) return i and i:IsValid() end
local function bits(actor) return select(2,actor.components.inventory:Has("wagpunk_bits",1)) or 0 end
local function linked(p,v)
    return valid(v) and v.prefab=="daywalker2" and v.components.entitytracker:GetEntity("junk")==p
end
function Pig.Stage(p)
    local c=TheWorld.components
    local forest=c.forestdaywalkerspawner
    if not forest or not valid(p) or p.prefab~="junk_pile_big" or not c.wagpunk_manager
        or c.wagpunk_manager:GetBigJunk()~=p then return end
    local v=forest.daywalker
    if v then
        if not linked(p,v) or v.defeated then return end
        if not v.buried then return 3,v end
        if p.daywalker==v and (p.daywalker_state==1 or p.daywalker_state==2) then return p.daywalker_state,v end
    elseif not p.daywalker and forest:CanSpawnFromJunk() then return 0 end
end
local function armor(i)
    local a=i and i.components.armor
    return a and a.condition>0 and a:GetAbsorption(nil,nil)>=.8
end
function Pig.Check(actor,p)
    if not Pig.Stage(p) or not actor:IsNear(p,24) then return "surface heap not ready" end
    local inv=actor.components.inventory
    local cane,weapon,body,head,light,berries
    local slots=0
    for k=1,inv:GetNumSlots() do if not inv:GetItemInSlot(k) then slots=slots+1 end end
    for _,i in ipairs(inv:FindItems(function() return true end)) do
        local c=i.components
        if i.prefab=="wormlight" and not c.perishable:IsSpoiled() then berries=true end
        if Gear.Swappable(actor,i) then
            if i.prefab=="cane" then cane=true end
            if Gear.DarkHelm(actor,i) or Gear.ChaseLamp(actor,i) then light=true end
            if Gear.BossWeapon(actor,i,p) and c.weapon.damage>=45 and Gear.WearLeft(actor,i)>=100 then weapon=true end
            if armor(i) then
                if c.equippable.equipslot==EQUIPSLOTS.BODY then body=true end
                if c.equippable.equipslot==EQUIPSLOTS.HEAD then head=true end
            end
        end
    end
    if not head or not body then return "head and body armor" end
    if not cane then return "walking cane" end
    if not weapon then return "melee reserve" end
    if not light or not berries then return "hands-free light and glow berries" end
    if slots<3 then return "room for scrap loot" end
end
local function bind(c,f,v)
    f.v=v
    Live.Bind(c,v)
    Live.Hook(c,v,"minhealth",function(_,d) f.last=d and d.afflicter==f.actor end)
    Live.Hook(c,v,"healthdelta",function(_,d)
        if d and d.newpercent<d.oldpercent and d.afflicter~=f.actor then f.failed="outside damage" end
    end)
    Live.Hook(c,v,"loot_prefab_spawned",function(_,d)
        local i=d and d.loot
        if not i or not v.defeated then return end
        if i.prefab=="wagpunk_bits" then f.bits=f.bits+i.components.stackable:StackSize()
        elseif i.prefab=="scrap_monoclehat" then f.hat=i
        elseif i.prefab=="wagpunkbits_kit" or plans[i.recipetouse] then f.prize=i
        else return end
        f.loot[#f.loot+1]=i
    end)
end
function Pig.Start(c,actor,p)
    local step,v=Pig.Stage(p)
    local f={p=p,actor=actor,step=step,loot={},bits=0,before=bits(actor)}
    fights[c]=f
    if v then bind(c,f,v) else Live.Bind(c,p) end
    Live.Hook(c,p,"picked",function(_,d)
        if f.step>=3 then return end
        local n,boss=Pig.Stage(p)
        -- Pickable emits picked even when the heap ignores a stale
        -- start state. Do not advance twice or abandon the same buried pig.
        if d and d.picker==actor and boss==f.v and n==f.step then
            f.retries=(f.retries or 0)+1
            if f.retries>=3 then f.failed="heap stopped advancing" end
            return
        end
        if not d or d.picker~=actor or n~=f.step+1 or not boss or f.v and f.v~=boss then
            f.failed="heap changed" return
        end
        f.step,f.retries=n,0
        if not f.v then bind(c,f,boss) end
    end)
end
local function owned(i,a) return valid(i) and i.components.inventoryitem:GetGrandOwner()==a end
function Pig.Update(c,actor)
    local f=fights[c]
    if not f then return "recheck heap" end
    if f.failed then return f.failed end
    if not valid(f.p) or not actor:IsNear(f.p,32) then return "lost heap" end
    if GetTime()-c.since>660 or f.step<3 and GetTime()-c.since>75 then return "scrap timeout" end
    local v=f.v
    if v and not linked(f.p,v) then return "lost scrap target" end
    if v and v.defeated then
        if not f.last then return "lost finishing blow" end
        c.finale=c.finale or GetTime()
        if GetTime()-c.finale>70 then return "scrap loot timeout" end
        if v.looted and owned(f.prize,actor) and owned(f.hat,actor) and f.bits>=4
            and bits(actor)>=f.before+f.bits then return "victory" end
    elseif Pig.Stage(f.p)~=f.step then return "recheck buried stage" end
end
local function collect(h,f)
    local best,dist
    for _,i in ipairs(f.loot) do
        if valid(i) and not i.components.inventoryitem:GetGrandOwner() then
            local d=h.actor:GetDistanceSqToInst(i)
            if not dist or d<dist then best,dist=i,d end
        end
    end
    if not best then return wait("waiting for scrap loot") end
    if h.actor.components.inventory:CanAcceptCount(best,1)<1 then f.failed="scrap inventory full" return wait(f.failed) end
    local a=BufferedAction(h.actor,best,ACTIONS.PICKUP)
    a.wickerStep="SCRAP_COLLECT"
    a.validfn=function() return Live.Bound(f.v) and valid(best) and not best.components.inventoryitem:GetGrandOwner() end
    h.submit(a)
    return true
end
local function attack(h,f,v)
    local actor=h.actor
    local combat=actor.components.combat
    local kit=Gear.Weapon(actor,v,Gear.Items(h),true,true,false,1,20,false,true)
    if not kit or kit.weapon.prefab=="cane" then return wait("scrap weapon") end
    if combat:GetWeapon()~=kit.weapon then Move.Equip(h,kit.weapon) end
    if combat:GetWeapon()~=kit.weapon or combat:InCooldown() or not combat:CanTarget(v) then return wait("scrap cooldown") end
    local a=BufferedAction(actor,v,ACTIONS.ATTACK)
    a.wickerStep,a.wickerDuelTarget="DUEL_STRIKE",f.v
    a.wickerEffect=false
    a.wickerCombat={target=v,weapon=kit.weapon,boss=v==f.v}
    a.validfn=function()
        return Live.Bound(f.v) and valid(v) and not f.v.defeated and not f.v.buried and combat:CanTarget(v)
            and combat:GetWeapon()==kit.weapon and Gear.CanSpend(h,kit.weapon)
    end
    h.submit(a)
    return true
end
function Pig.Avoid(state,t)
    if state=="attack_swing" and t<16 then return "back" end
    if state=="cannon_pre" or state=="cannon" and t<12 or state=="tackle_pre" or state=="tackle_loop"
        or state=="attack_pounce_pre" or state=="attack_pounce" and t<13 then return "side" end
end
-- A thrown ball tracks during ascent. Only falling pieces have fixed
-- impact points. Account for all of them, including overlapping rings.
function Pig.FallExit(here,home,falls,clear)
    local function clearance(p)
        local d=math.huge
        for _,pt in ipairs(falls) do d=math.min(d,p:DistSq(pt)) end
        return d
    end
    local best,score=nil,clearance(here)
    if score>2.6^2 then return end
    for i=0,11 do
        local angle=i*math.pi/6
        local unit=Vector3(math.cos(angle),0,math.sin(angle))
        local goal=here+unit*4
        local gap=math.min(clearance(here+unit*2.4),clearance(goal))
        if gap>score and goal:Dist(home)<22 and clear(goal) then best,score=goal,gap end
    end
    return best
end
local function walk(h,f,goal)
    Move.Equip(h,Gear.Cane(h))
    local a=BufferedAction(h.actor,nil,ACTIONS.WALKTO,nil,goal)
    a.wickerStep,a.wickerDuelTarget="SCRAP_DODGE",f.v
    local stop=GetTime()+.55
    a.validfn=function() return Live.Bound(f.v) and not f.v.defeated and GetTime()<stop end
    h.submit(a)
    return true
end
local function eat(h,f,name,step)
    local actor=h.actor
    local i=actor.components.inventory:FindItem(function(i)
        return i.prefab==name and actor.components.eater:CanEat(i) and not i.components.perishable:IsSpoiled() and Gear.CanSpend(h,i)
    end)
    return i and h:inventoryAction(i,ACTIONS.EAT,function() return valid(f.p) end,step)
end
function Pig.Work(h,c,armorUp)
    local f=fights[c]
    if not f or f.failed then return wait("checking scrap heap") end
    local actor,p,v=h.actor,f.p,f.v
    local inv=actor.components.inventory
    local head=inv:GetEquippedItem(EQUIPSLOTS.HEAD)
    local busy=actor.sg:HasStateTag("busy")
    if TheWorld.state.isnight and not busy and not Gear.DarkHelm(actor,head)
        and not require("wicker_combat_shadow").Lit(actor) and eat(h,f,"wormlight","DUEL_LIGHT") then return true end
    if v and v.defeated then return collect(h,f) end
    if f.step<3 then
        -- Leave dolongaction between picks. Re-entering it directly
        -- can retain the previous startstate in the heap's picker table.
        if actor.sg.currentstate.name=="dolongaction" or p._pickers and p._pickers[actor] then return wait("finishing rummage") end
        if busy or not p.components.pickable:CanBePicked() then return wait("rummaging") end
        for _,slot in ipairs({EQUIPSLOTS.HEAD,EQUIPSLOTS.BODY}) do
            if not armor(inv:GetEquippedItem(slot)) then
                local replacement=inv:FindItem(function(i)
                    return armor(i) and i.components.equippable.equipslot==slot and Gear.CanSpend(h,i)
                end)
                if not replacement then f.failed="missing protection" return wait(f.failed) end
                Move.Equip(h,replacement)
                return wait("protecting before release")
            end
        end
        local a=BufferedAction(actor,p,ACTIONS.PICK)
        local step=f.step
        a.wickerStep="SCRAP_RUMMAGE"
        a.validfn=function() return valid(p) and Pig.Stage(p)==step and p.components.pickable:CanBePicked() end
        h.submit(a)
        return true
    end
    if not v or v.buried or v.sg.currentstate.name=="emerge" then return wait("emerging") end
    if armorUp(h,v) then return true end
    if not armor(head) and not armor(inv:GetEquippedItem(EQUIPSLOTS.BODY)) then
        f.failed="scrap armor exhausted" return wait(f.failed)
    end
    local here,home=actor:GetPosition(),p:GetPosition()
    local falls={}
    for _,e in ipairs(TheSim:FindEntities(here.x,0,here.z,18,{"junk"},{"INLIMBO"})) do
        if e.prefab=="junkball_fall_fx" and e.attacker==v and e.t and e.t<.5 and e.x1 and e.z1
            and not (e.targets and e.targets[actor]) then falls[#falls+1]=Vector3(e.x1,0,e.z1) end
    end
    local landing=Pig.FallExit(here,home,falls,function(pt)
        return require("wicker_combat_duel").ClearLeg(actor,here,pt)
    end)
    if landing then return walk(h,f,landing) end
    local avoid=Pig.Avoid(v.sg.currentstate.name,v.sg:GetTimeInState()/FRAMES)
    if avoid then
        if not f.escape or GetTime()>=f.untilTime or f.mode~=avoid then
            local rot=v.Transform:GetRotation()*DEGREES
            local axis=Vector3(math.cos(rot),0,-math.sin(rot))
            local function clear(pt) return pt:Dist(home)<22 and require("wicker_combat_duel").ClearLeg(actor,here,pt) end
            local away=here-v:GetPosition()
            local back=here+(away:LengthSq()>.01 and away:GetNormalized() or axis)*6
            f.escape=avoid=="back" and clear(back) and back or require("wicker_combat_daywalker").Slam(here,home,v:GetPosition(),axis,clear)
            f.untilTime,f.mode=GetTime()+.6,avoid
        end
        if f.escape then return walk(h,f,f.escape) end
    else f.escape=nil end
    if not busy then
        if actor.components.health:GetPercent()<.76 and eat(h,f,"dragonpie","SCRAP_HEAL") then return true end
        if not v.sg:HasStateTag("attack") then
            local temp=require("wicker_combat_duel").ClimateDish(h)
            if temp and h:inventoryAction(temp,ACTIONS.EAT,function() return valid(v) end,"SCRAP_TEMP") then return true end
            if actor.components.sanity:GetRealPercent()<.46 and eat(h,f,"cactus_meat_cooked","DUEL_SANITY") then return true end
        end
    end
    for _,e in ipairs(TheSim:FindEntities(here.x,0,here.z,5,{"_combat"},{"INLIMBO"})) do
        if require("wicker_combat_daywalker").Attacker(actor,e) then return attack(h,f,e) end
    end
    if here:Dist(home)>18 and not actor:IsNear(v,5) then return walk(h,f,here+(home-here):GetNormalized()*6) end
    return attack(h,f,v)
end
return Pig
