-- A generated cave cap, the toad that emerged from it, and its own links.
local Toad={}
local Live=require("wicker_commitment_live")
local Gear=require("wicker_combat_gear")
local Move=require("wicker_combat_movement")
local fights=setmetatable({},{__mode="k"})
local function valid(v) return v and v:IsValid() end
local function wait(why) return false,why,.1,"combat_cooldown" end
local function workable(t)
    return valid(t) and t.components.workable and t.components.workable:CanBeWorked()
        and t.components.workable:GetWorkAction()==ACTIONS.CHOP
end
local function count(inv,name) return select(2,inv:Has(name,1)) or 0 end
local function liveBird(i)
    return valid(i) and i.prefab=="canary_poisoned" and not i.components.health:IsDead()
end
-- A fully packed, equipped sack is an alternative to a cache trip.
-- It occupies the body slot throughout, so the only armor is the helmet.
local function sack(inv)
    local pack=inv.GetOverflowContainer and inv:GetOverflowContainer()
    local bag=pack and pack.inst
    if valid(bag) and bag.prefab=="krampus_sack" and inv:GetEquippedItem(EQUIPSLOTS.BODY)==bag then return bag end
end
function Toad.Check(actor,p,dark,powder)
    if not (TheWorld:HasTag("cave") and TheWorld.components.toadstoolspawner and valid(p)
        and p.prefab=="toadstool_cap" and p:HasToadstool() and actor:IsNear(p,18)
        and (workable(p) or p.components.entitytracker:GetEntity("toadstool"))) then return "no active cap" end
    local inv=actor.components.inventory
    local v=p.components.entitytracker:GetEntity("toadstool")
    if v then
        if v.prefab~=(dark and "toadstool_dark" or "toadstool") or v.components.health:IsDead() then return "wrong toad" end
    elseif p._dark:value() then
        if not dark then return "poisoned cap" end
    elseif dark and not inv:FindItem(liveBird) then return "live poisoned canary" end
    local kit={}
    for _,i in ipairs(inv:FindItems(function() return true end)) do
        if (i.prefab=="panflute" and i.components.instrument or Gear.Swappable(actor,i)) and (not i.components.finiteuses or i.components.finiteuses:GetUses()>0)
            and (not i.components.armor or i.components.armor.condition>0) then kit[i.prefab]=i end
    end
    if not (kit.multitool_axe_pickaxe or kit.moonglassaxe) then return "axe pickaxe" end
    local bag=sack(inv)
    if not kit.cane or not kit.lunarplanthat or not (kit.armor_lunarplant or bag) or not kit.sword_lunarplant then
        return "cane and brightshade set"
    end
    if not inv:FindItem(function(i)
        return i.prefab=="wormlight" and not i.components.perishable:IsSpoiled()
    end) then return "glow berries" end
    if count(inv,"lunarplant_kit")<(dark and 10 or 5) then return "repair kits" end
    if not kit.panflute then return "pan flute for sprout waves" end
end
-- Generic food readiness counts the immediate tick. Budget half of the
-- delayed ticks here, only for the encounter that renews the buff.
function Toad.Regen(actor)
    local c=actor.components
    if not c.hunger or c.hunger:GetPercent()<.7 then return 0 end
    local total=0
    for _,i in ipairs(c.inventory:FindItems(function(i) return i.prefab=="jellybean" end)) do
        if c.eater:CanEat(i) then total=total+i.components.stackable:StackSize() end
    end
    return total*math.floor(TUNING.JELLYBEAN_DURATION/TUNING.JELLYBEAN_TICK_RATE)*TUNING.JELLYBEAN_TICK_VALUE*.5
end
function Toad.Own(actor,source)
    return actor~=nil and actor==source
end
local function follow(c,f,v)
    if f.v or v.prefab~=c.key then f.failed="wrong toad" return end
    f.v=v
    Live.Bind(c,v)
    -- Give credit only for decreasing work on an attached tree. Neither
    -- a failed swing nor the next sprout can reset the stall deadline.
    local function monitor(tree)
        if not workable(tree) or tree._link~=v then return end
        local left=tree.components.workable:GetWorkLeft()
        Live.Hook(c,tree,"worked",function(_,d)
            if not d or not d.workleft or not Live.Bound(v) then return end
            if d.workleft<left and Toad.Own(f.actor,d.worker) then f.lastCut=GetTime() end
            left=d.workleft
        end)
    end
    Live.Hook(c,v,"linkmushroomsprout",function(_,tree) monitor(tree) end)
    for tree in pairs(v._links or {}) do monitor(tree) end
    Live.Hook(c,v,"healthdelta",function(_,d)
        if not d or d.newpercent>=d.oldpercent or Toad.Own(f.actor,d.afflicter) then return end
        f.failed="outside damage"
    end)
    Live.Hook(c,v,"death",function(_,d)
        if not d or not Toad.Own(f.actor,d.afflicter) then f.failed="lost finishing blow" end
        f.death=GetTime()
        c.finale=f.death
    end)
    Live.Hook(c,v,"loot_prefab_spawned",function(_,d)
        local i=d and d.loot
        if i and (i.prefab=="shroom_skin" or i.recipetouse) then
            if i.recipetouse then f.plans[i.recipetouse]=i end
            f.loot[#f.loot+1]=i
        end
    end)
end
function Toad.Start(c,actor,p,powder,chest)
    local f={c=c,chest=chest,p=p,actor=actor,dark=c.key=="toadstool_dark",loot={},plans={},
        before=count(actor.components.inventory,"shroom_skin")}
    f.bag=sack(actor.components.inventory)
    fights[c]=f
    Live.Bind(c,p)
    Live.Hook(c,p,"worked",function(_,d)
        if not d or d.worker~=actor then f.failed="cap changed" end
    end)
    Live.Hook(c,p,"toadstoolstatechanged",function(_,state)
        local v=p.components.entitytracker:GetEntity("toadstool")
        if state==0 and v then follow(c,f,v) end
    end)
    Live.Hook(c,p,"toadstoolkilled",function(_,v) f.killed=v==f.v end)
    local v=p.components.entitytracker:GetEntity("toadstool")
    if v then follow(c,f,v) end
end
local function owned(i,a) return valid(i) and i.components.inventoryitem:GetGrandOwner()==a end
function Toad.Recovered(actor,plans,dark,skins)
    local hats=0
    for _,color in ipairs({"red","green","blue"}) do
        if owned(plans[color.."_mushroomhat"],actor) then hats=hats+1 end
    end
    if dark then return skins>=2 and hats>=2 and owned(plans.sleepbomb,actor) and owned(plans.mushroom_light2,actor) end
    return skins>=1 and hats>=1 and (owned(plans.mushroom_light,actor) or owned(plans.mushroom_light2,actor))
end
function Toad.Stalled(now,changed,lastCut)
    return changed and now-changed>130 and (now-changed>250 or not lastCut or now-lastCut>35)
end
function Toad.Update(c,actor)
    local f=fights[c]
    if not f then return "recheck cave cap" end
    if f.failed then return f.failed end
    if not valid(f.p) or not actor:IsNear(f.p,30) then return "lost cave cap" end
    if f.death then
        if f.killed and Toad.Recovered(actor,f.plans,f.dark,count(actor.components.inventory,"shroom_skin")-f.before)
            and TheWorld.components.worldsettingstimer:ActiveTimerExists("toadstool_respawntask") then return "victory" end
        if GetTime()-f.death>100 then return "toad loot timeout" end
        -- Pursuit must survive removal of the corpse. The live target
        -- becomes the next specific drop, until its owner is confirmed.
        for _,i in ipairs(f.loot) do
            if valid(i) and not i.components.inventoryitem:GetGrandOwner() then
                Live.Bind(c,i)
                return
            end
        end
        Live.Bind(c,f.p)
    elseif not f.v then
        if GetTime()-c.since>45 then return "cap activation timeout" end
    elseif not valid(f.v) or f.p.components.entitytracker:GetEntity("toadstool")~=f.v then return "lost cave toad"
    elseif f.lastHP~=f.v.components.health.currenthealth then
        f.lastHP,f.changed=f.v.components.health.currenthealth,GetTime()
    elseif Toad.Stalled(GetTime(),f.changed,f.lastCut) then return "toad stalled"
    elseif GetTime()-c.since>3500 then return "toad timeout" end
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
local function walk(h,f,pt,step)
    equip(h,find(h,"cane"))
    local a=BufferedAction(h.actor,nil,ACTIONS.WALKTO,nil,pt)
    local untilTime=GetTime()+.7
    a.validfn=function() return Live.Get(f.c) and GetTime()<untilTime end
    return submit(h,f,a,step)
end
local function chop(h,f,t)
    local actor=h.actor
    if actor.sg:HasStateTag("prechop") then return wait("completing swing") end
    local tool=find(h,"moonglassaxe") or find(h,"multitool_axe_pickaxe")
    if not tool then f.failed="axe spent" return wait(f.failed) end
    if not equip(h,tool) then return wait("equipping axe") end
    local a=BufferedAction(actor,t,ACTIONS.CHOP,tool)
    a.validfn=function()
        return Live.Bound(f.v or f.p) and workable(t) and valid(tool)
            and actor.components.inventory:GetEquippedItem(EQUIPSLOTS.HANDS)==tool
            and (t==f.p and not f.v and t._dark:value()==f.dark or f.v and t._link==f.v)
    end
    return submit(h,f,a,t==f.p and "TOAD_CAP" or "TOAD_AXE")
end
local function open(h,f)
    local p,actor=f.p,h.actor
    if not workable(p) then return wait("cap opening") end
    if p._dark:value()==f.dark then
        -- The burst scatters one or two flammable feathers. Pick up
        -- only drops from the bird we released, before waking the toad.
        for _,i in ipairs(f.feathers or {}) do
            if valid(i) and not i.components.inventoryitem:GetGrandOwner() then
                if actor.components.inventory:CanAcceptCount(i,1)<1 then
                    f.failed="no room for canary feathers"
                    return wait(f.failed)
                end
                local act=BufferedAction(actor,i,ACTIONS.PICKUP)
                act.validfn=function()
                    return Live.Bound(p) and not f.v and valid(i) and not i.components.inventoryitem:GetGrandOwner()
                end
                return submit(h,f,act,"TOAD_FEATHER")
            end
        end
        return chop(h,f,p)
    end
    if not f.dark then f.failed="wrong cap" return wait(f.failed) end
    if f.dropped then
        if GetTime()-f.dropped>14 then f.failed="missed poison burst" end
        return wait("waiting for poisoned cap")
    end
    local i=find(h,"canary_poisoned")
    if not liveBird(i) then f.failed="lost poisoned bird" return wait(f.failed) end
    if f.bird~=i then
        f.bird,f.feathers=i,{}
        Live.Hook(f.c,i,"loot_prefab_spawned",function(_,d)
            if d and d.loot and d.loot.prefab=="feather_canary" and f.dropped then
                f.feathers[#f.feathers+1]=d.loot
            end
        end)
    end
    local pt=p:GetPosition()
    local delta=actor:GetPosition()-pt
    local goal=pt+(delta:LengthSq()>.01 and delta:GetNormalized() or Vector3(1,0,0))*1.65
    if not actor:IsNear(p,2.6) then return walk(h,f,goal,"TOAD_APPROACH") end
    local a=BufferedAction(actor,nil,ACTIONS.DROP,i,goal)
    a.validfn=function() return Live.Bound(p) and workable(p) and not p._dark:value() and liveBird(i)
        and owned(i,actor) and actor:IsNear(p,2.9) end
    a:AddSuccessAction(function() if liveBird(i) and not owned(i,actor) then f.dropped=GetTime() end end)
    return submit(h,f,a,"TOAD_CANARY")
end
-- Distances refer to the actor, not the cap. Spore clouds last a minute,
-- so place them near the edge and run back on the same clear spoke.
function Toad.Exit(here,home,boss,dangers,carry,pound,clear,store)
    local away=here-boss
    local heading=math.atan2(away.z,away.x)
    local best,score
    for k=0,15 do
        local angle=heading+k*math.pi/8
        local dir=Vector3(math.cos(angle),0,math.sin(angle))
        for _,len in ipairs({6,4.5,8}) do
            local goal=here+dir*len
            local radius=goal:Dist(home)
            if radius<21 then
                local rank=carry and radius or -radius*.25
                if store and carry then rank=rank-6*math.max(0,10-goal:Dist(store)) end
                if pound then
                    local distance=goal:Dist(boss)
                    rank=rank+math.min(11,distance)*3
                    if distance<10 then rank=rank-40*(10-distance) end
                end
                for _,pt in ipairs(dangers) do
                    local mid=here+dir*math.clamp((pt-here):Dot(dir),0,len)
                    rank=rank-15*math.max(0,4.4-goal:Dist(pt))-4*math.max(0,3.6-mid:Dist(pt))
                end
                if (not score or rank>score) and clear(goal) then best,score=goal,rank end
            end
        end
    end
    return best
end
-- Parking a spore at the edge is safe only outside every shockwave.
function Toad.CanHold(carry,atEdge,pound,outside)
    if pound and not outside then return false end
    return carry and atEdge or not carry and pound and outside
end
local function escape(h,f)
    local actor,v=h.actor,f.v
    local here,home=actor:GetPosition(),f.p:GetPosition()
    local carry=actor:HasDebuff("sporebomb")
    local pound=not f.death and v.sg:HasStateTag("pounding")
    -- A full ring reaches 8.75 + 3.5. Leave before the projectiles
    -- land, then observe the actual mushrooms instead of predicting gaps.
    local state=not f.death and v.sg.currentstate.name
    local launching=state=="mushroombomb"
    if launching then f.ring=GetTime()+1.4 end
    local guard=f.ring and GetTime()<f.ring
    local dangers,atRisk={},false
    f.dangers=dangers
    for _,i in ipairs(TheSim:FindEntities(here.x,0,here.z,13,nil,{"INLIMBO"})) do
        if i.prefab=="sporecloud" or i.prefab=="mushroombomb" or i.prefab=="mushroombomb_dark" then
            local pt=i:GetPosition()
            dangers[#dangers+1]=pt
            if here:DistSq(pt)<3.95^2 then atRisk=true end
        end
    end
    if not valid(v) then return end
    if guard and not carry and not pound and actor:IsNear(v,12.8) then
        local pt=Toad.Exit(here,home,v:GetPosition(),dangers,false,true,function(goal)
            return goal:Dist(v:GetPosition())>here:Dist(v:GetPosition())+.6
                and require("wicker_combat_duel").ClearLeg(actor,here,goal)
        end)
        if pt then return pt,"TOAD_RING" end
    end
    if guard and not atRisk and not carry and not pound then return "hold" end
    if atRisk or carry or pound then
        local edge=here:Dist(home)>16 and (not valid(f.chest) or not actor:IsNear(f.chest,9))
        if not atRisk and Toad.CanHold(carry,edge,pound,not actor:IsNear(v,10)) then
            return "hold"
        end
        local pt=Toad.Exit(here,home,v:GetPosition(),dangers,carry,pound,function(goal)
            return require("wicker_combat_duel").ClearLeg(actor,here,goal)
        end,valid(f.chest) and f.chest:GetPosition())
        if pt then return pt,carry and "TOAD_SPORE" or pound and "TOAD_POUND" or "TOAD_ESCAPE" end
    end
end
-- Avoid stepping back into the ring while a mushroom is growing.
function Toad.Blocked(here,goal,dangers)
    local delta=goal-here
    local len=delta:Length()
    if len<.1 then return false end
    local dir=delta*(1/len)
    for _,pt in ipairs(dangers) do
        local projection=math.clamp((pt-here):Dot(dir),0,len)
        if (here+dir*projection):DistSq(pt)<3.85^2 then return true end
    end
    return false
end
local function detour(h,f,target,reach)
    local here=h.actor:GetPosition()
    local delta=target:GetPosition()-here
    local d=delta:Length()
    if d<=reach or not Toad.Blocked(here,here+delta*(1-reach/d),f.dangers) then return false end
    local dir=math.atan2(delta.z,delta.x)
    for _,turn in ipairs({.45,-.45,.85,-.85,1.2,-1.2,1.55,-1.55}) do
        local goal=here+Vector3(math.cos(dir+turn),0,math.sin(dir+turn))*4
        if not Toad.Blocked(here,goal,f.dangers) and goal:Dist(f.p:GetPosition())<21
            and require("wicker_combat_duel").ClearLeg(h.actor,here,goal) then
            return walk(h,f,goal,"TOAD_FLANK")
        end
    end
    return true,"blocked"
end
local function sleeping(v)
    return v.components.sleeper:IsAsleep() and v.sg:HasStateTag("sleeping")
end
-- Wait for the last sprout. Sleeping during the channel merely postpones
-- the rest of the wave. One song also buys time for a return to the cache.
local function cover(h,f)
    local v,actor=f.v,f.actor
    if v._numlinks<5 or v.components.sleeper:GetSleepTimeMultiplier()<.45 or v.sg:HasStateTag("channeling") or v.sg:HasStateTag("nosleep")
        or v.components.timer:TimerExists("channel") or v.components.sleeper:IsAsleep()
        or not actor:IsNear(v,11) or GetTime()<(f.nextCover or 0) then return false end
    local flute=find(h,"panflute")
    if not flute then return false end
    local act=BufferedAction(actor,nil,ACTIONS.PLAY,flute)
    act.validfn=function()
        return Live.Bound(v) and v._numlinks>0 and owned(flute,actor) and not v.components.sleeper:IsAsleep()
            and not v.sg:HasStateTag("channeling") and actor:IsNear(v,11.5) and not actor:HasDebuff("sporebomb")
    end
    act:AddSuccessAction(function() f.nextCover=GetTime()+21 end)
    return submit(h,f,act,"TOAD_COVER")
end
-- A partial wave is often cheaper to fight through. Spend a long
-- sleep removing links but do not wake the boss to finish a reset.
function Toad.NeedTree(links,channel,asleep,hp)
    if links==0 then return false end
    if links>=5 then return true end
    return hp>1200 and (channel or asleep)
end
local function clearTrees(h,f)
    local v,actor=f.v,h.actor
    local here=actor:GetPosition()
    local nearest,dist
    for t in pairs(v._links) do
        if workable(t) and t._link==v then
            local d=here:Dist(t:GetPosition())
            -- Finish a partially cut tree after dodging unless that
            -- route has become hazardous. Do not switch on tiny distance ties.
            local rank=d+math.ceil(t.components.workable:GetWorkLeft()/2.5)*1.25
            if f.tree==t then rank=rank-2 end
            if d>1.8 then
                local approach=here+(t:GetPosition()-here)*(1-1.8/d)
                if Toad.Blocked(here,approach,f.dangers) then rank=rank+40 end
            end
            if not dist or rank<dist then nearest,dist=t,rank end
        end
    end
    if not nearest then return false end
    f.tree=nearest
    local moved,blocked=detour(h,f,nearest,1.8)
    if blocked then return wait("blocked tree approach") elseif moved then return true end
    return chop(h,f,nearest)
end
local function collect(h,f)
    local a=h.actor
    local best=Live.Get(f.c)
    if not valid(best) or best==f.v or best==f.p then return wait("toad rewards") end
    if not require("wicker_combat_shadow").Lit(a) then equip(h,find(h,"torch")) end
    if a.components.inventory:CanAcceptCount(best,1)<1 then f.failed="toad inventory full" return wait(f.failed) end
    local act=BufferedAction(a,best,ACTIONS.PICKUP)
    act.validfn=function() return Live.Bound(best) and valid(best) and not best.components.inventoryitem:GetGrandOwner() end
    return submit(h,f,act,"TOAD_COLLECT")
end
local function meal(h,f,name)
    local i=find(h,name)
    if i and h.actor.components.eater:CanEat(i) and not (i.components.perishable and i.components.perishable:IsSpoiled()) then
        local step=name=="wormlight" and "DUEL_LIGHT" or name=="jellybean" and "DUEL_REGEN" or "TOAD_EAT"
        return h:inventoryAction(i,ACTIONS.EAT,function() return valid(f.p) end,step)
    end
end
local function strike(h,f,v,sword)
    local a=h.actor
    local moved,blocked=detour(h,f,v,2.8)
    if blocked then return wait("mushroom ring") elseif moved then return true end
    local c=a.components.combat
    if not equip(h,sword) or c:InCooldown() or not c:CanTarget(v) then return wait("sword cooldown") end
    local act=BufferedAction(a,v,ACTIONS.ATTACK)
    act.wickerEffect=false
    act.wickerCombat={target=v,weapon=sword,boss=v==f.v}
    act.validfn=function()
        return Live.Bound(f.v) and valid(v) and c:GetWeapon()==sword and Gear.CanSpend(h,sword)
            and c:CanTarget(v) and not a:HasDebuff("sporebomb")
    end
    return submit(h,f,act,"DUEL_STRIKE")
end
function Toad.Work(h,c)
    local f=fights[c]
    if not f or f.failed then return wait("checking toad") end
    local actor,v=h.actor,f.v
    local body,head,sword=find(h,"armor_lunarplant"),find(h,"lunarplanthat"),find(h,"sword_lunarplant")
    if v then
        local pt,step=escape(h,f)
        if pt=="hold" then return wait("outside impact") end
        if pt then return walk(h,f,pt,step) end
    end
    if actor.sg:HasStateTag("busy") then return wait("completing action") end
    local glow=actor.wormlight
    local spell=valid(glow) and glow.components.spell
    if not (spell and spell.active and spell.duration-spell.lifetime>8) and meal(h,f,"wormlight") then return true end
    if f.death then return collect(h,f) end
    if f.bag and (not valid(f.bag) or sack(actor.components.inventory)~=f.bag) then
        f.failed="lost supply pack" return wait(f.failed)
    end
    if not (body or f.bag) or not head or not sword then f.failed="lost brightshade gear" return wait(f.failed) end
    local hp=actor.components.health:GetPercent()
    if hp<.79 then
        local b=find(h,"bandage")
        if b then return submit(h,f,BufferedAction(actor,actor,ACTIONS.HEAL,b),"TOAD_BANDAGE") end
        local pie=find(h,"dragonpie")
        if pie and pie.components.edible:GetHealth(actor)>0 and meal(h,f,"dragonpie") then return true end
    end
    if hp<.95 and not actor:HasDebuff("healthregenbuff") and meal(h,f,"jellybean") then return true end
    if not v or not sleeping(v) or GetTaskRemaining(v.components.sleeper.testtask)>3 then
        local temp=actor.components.temperature
        local item=require("wicker_combat_champion").WarmingFood(h,temp and temp.current<=4)
        if item and Gear.CanSpend(h,item) and meal(h,f,item.prefab) then return true end
    end
    if actor.components.sanity:GetRealPercent()<.48 and meal(h,f,"cactus_meat_cooked") then return true end
    if actor.components.hunger:GetPercent()<.35 and meal(h,f,"dragonpie") then return true end
    local kit=find(h,"lunarplant_kit")
    for _,i in ipairs({head,sword,body}) do
        local wear=i.components.armor or i.components.finiteuses
        if wear:GetPercent()<(i==sword and .06 or .32) and kit and
            require("wicker_combat_forge").Repair(h,v or f.p,i,kit,Gear.CanSpend,function(a)
                return not a:HasDebuff("sporebomb")
            end) then return true end
        if not i.components.equippable then f.failed="broken gear" return wait(f.failed) end
    end
    if not equip(h,head) or not f.bag and not equip(h,body) then return wait("brightshade armor") end
    if not v then return open(h,f) end
    if v.sg.currentstate.name=="surface" then return wait("emerging toad") end
    local here=actor:GetPosition()
    for _,e in ipairs(TheSim:FindEntities(here.x,0,here.z,5,{"_combat"},{"INLIMBO"})) do
        if require("wicker_combat_daywalker").Attacker(actor,e) then return strike(h,f,e,sword) end
    end
    if cover(h,f) then return true end
    if f.chest and (sleeping(v) or not actor:IsNear(v,8)) then
        local moved,settling=require("wicker_combat_toad_cache").Fetch(h,f,walk,Toad.Blocked)
        if moved then return true end
        if settling then return wait("lighting chest approach") end
    end
    if Toad.NeedTree(v._numlinks,v.sg:HasStateTag("channeling"),sleeping(v),v.components.health.currenthealth) then
        local ok,why,delay,signal=clearTrees(h,f)
        if ok or signal then return ok,why,delay,signal end
    end
    return strike(h,f,v,sword)
end
return Toad
