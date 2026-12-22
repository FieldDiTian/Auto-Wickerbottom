-- C058. Only the Guide or an explicit encounter request authorizes giving
-- away a pearl. An empty king seen while sailing is not a hostile target.
local Live=require("wicker_commitment_live")
local Cave=require("wicker_combat_cave")
local Gear=require("wicker_combat_gear")
local Deck=require("wicker_combat_deck")
local Duel=require("wicker_combat_duel")
local wait=Deck.wait
local M={}
local trips=setmetatable({},{__mode="k"})
local function valid(v) return v and v:IsValid() end
local function alive(v) return valid(v) and v.components.health and not v.components.health:IsDead() end
local function item(h,name) return Cave.find(h,function(i) return i.prefab==name end) end
local function bind(f,v) f.v=v Live.Bind(f.c,v) end
local colors={"greengem","purplegem","orangegem","redgem","bluegem","yellowgem","opalpreciousgem"}
function M.Sockets(v,stock)
    local n=#v.socketed
    local pearl=v.gemcount and v.gemcount.pearl or 0
    if pearl>1 or n>=9 and pearl==0 then return nil,"not a pearl fight" end
    local gems={}
    if pearl==0 then
        if not stock.hermit_pearl then return nil,"missing Pearl's Pearl" end
        gems[1]="hermit_pearl"
    end
    for _,key in ipairs(colors) do
        for i=1,math.min(stock[key] or 0,9-n-#gems) do gems[#gems+1]=key end
    end
    if #gems+n~=9 then return nil,"insufficient gems" end
    return gems
end
function M.Plan(a,v)
    local b=a:GetCurrentPlatform()
    if not Deck.aboard(a,b) or b.components.health:GetPercent()<.8 then return nil,"unsafe boat" end
    local p=b:GetPosition()
    v=v or TheSim:FindEntities(p.x,0,p.z,26,{"crabking"})[1]
    if not alive(v) or v.prefab~="crabking" or not a:IsNear(v,30) then return nil,"no king nearby" end
    if a.components.inventory:GetActiveItem() then return nil,"clear the cursor" end
    local stock={}
    for _,i in ipairs(a.components.inventory:FindItems(function() return true end)) do
        stock[i.prefab]=(stock[i.prefab] or 0)+(i.components.stackable and i.components.stackable:StackSize() or 1)
        if i.components.oar then stock.oars=true end
    end
    local gems,why=M.Sockets(v,stock)
    if not gems then return nil,why end
    if not stock.oars or (stock.boatpatch or 0)<4 then return nil,"need oar and patches" end
    if not Gear.Blade(a) then return nil,"need melee weapon" end
    local anchor,winch,lightning
    for _,e in ipairs(TheSim:FindEntities(p.x,0,p.z,b:GetPhysicsRadius(4)+1,nil,{"INLIMBO","burnt"})) do
        if e:GetCurrentPlatform()==b then
            if e.components.anchor then anchor=e end
            if e.components.winch and not e.components.shelf.itemonshelf then winch=e end
            if e:HasTag("lightningrod") or valid(e._lightningrod) then lightning=true end
            if e.components.mast and e.components.mast:CalcSailForce()>0 then return nil,"furl sails" end
        end
    end
    if not anchor or not winch then return nil,"need anchor and empty winch" end
    if (TheWorld.state.isspring or TheWorld.state.israining) and not lightning then return nil,"no lightning rod" end
    for i=0,15 do
        local angle=i*math.pi/8
        local q=p+Vector3(math.cos(angle),0,math.sin(angle))*(b:GetPhysicsRadius(4)-.8)
        if q:Dist(a:GetPosition())>1 and Deck.safe(a,b,q) then
            return {key="crabking",chain={"crabking"},floor=.19,armor=true,heal=200,
                deck=b,winch=winch,anchor=anchor,gems=gems,exit={x=q.x,z=q.z}},v
        end
    end
    return nil,"blocked deck"
end
function M.Start(c,a,v,spec)
    local f={c=c,a=a,king=v,boat=spec.deck,winch=spec.winch,anchor=spec.anchor,at=GetTime(),
        gems=spec.gems,paid=0,base=#v.socketed,center=v:GetPosition()}
    trips[c]=f
    bind(f,v)
    Live.Hook(c,v,"trade",function(_,d)
        local n=f.paid+1
        if d.giver~=a or not d.item or d.item.prefab~=f.gems[n] or #v.socketed~=n+f.base then
            f.failed="unexpected socket change"
        else f.paid=n f.at=GetTime() end
    end)
    Live.Hook(c,v,"healthdelta",function(_,d)
        if d.newpercent<d.oldpercent then
            if d.afflicter~=a then f.failed="outside damage" else f.hit=true f.at=GetTime() end
        end
    end)
    Live.Hook(c,v,"death",function(_,d)
        if f.hit and d and d.afflicter==a and v.components.health:IsDead() and v.gemcount.pearl==1 and f.paid==#f.gems then
            f.dead=GetTime()
            -- The native drops are created on frame 26. Ignore anything
            -- already floating or submerged at the time of the kill.
            f.oldLoot={}
            local q=f.center
            for _,e in ipairs(TheSim:FindEntities(q.x,0,q.z,35,nil,{"INLIMBO"})) do
                if e.prefab=="hermit_cracked_pearl" or e:HasTag("winchtarget") then f.oldLoot[e]=true end
            end
            bind(f,f.boat)
        else f.failed="unconfirmed king death" end
    end)
    Live.Hook(c,a,"attacked",function(_,d)
        local e=d and d.attacker
        if f.dead and valid(e) and e.prefab=="crabking_claw" then f.stray=e end
    end)
    Live.Hook(c,spec.winch,"itemget",function(_,d)
        if f.dead and d.item and d.item.prefab=="moon_altar_crown" and d.item==f.crown then
            f.hoisted=true
        end
    end)
end
local function owned(i,a) return valid(i) and i.components.inventoryitem:GetGrandOwner()==a end
local function observeLoot(f)
    local q=f.center
    for _,v in ipairs(TheSim:FindEntities(q.x,0,q.z,30,nil,{"INLIMBO"})) do
        if not f.oldLoot[v] and v.prefab=="hermit_cracked_pearl" and not f.pearl then f.pearl=v end
        if not f.oldLoot[v] and not f.crown and v:HasTag("winchtarget") and v.components.inventory then
            local i=v.components.inventory:GetItemInSlot(1)
            if i and i.prefab=="moon_altar_crown" then f.marker=v f.crown=i end
        end
    end
end
function M.Update(c,a)
    local f=trips[c]
    if not f then return "crab encounter interrupted" end
    if f.failed then return f.failed end
    if not Deck.aboard(a,f.boat) then return "left the boat" end
    if not valid(f.winch) or not valid(f.anchor) then return "lost deck equipment" end
    if f.dead then
        if not f.crown or not f.pearl then observeLoot(f) end
        if f.hoisted and valid(f.crown) and not f.crown.components.inventoryitem.owner
            and f.crown:GetCurrentPlatform()==f.boat and owned(f.pearl,a) and not Deck.leak(f.boat) then return "victory" end
        if GetTime()-f.dead>150 then return "salvage incomplete" end
    elseif not alive(f.king) then return "lost king"
    elseif GetTime()-f.at>65 then return "no opening" end
end
-- Stay on the moving deck, including while ocean ice forms around it.
local function approach(h,f,v,range)
    local b=f.boat
    local p,q=b:GetPosition(),v:GetPosition()
    local seaStack=v.prefab=="seastack"
    if p:Dist(q)>range+b:GetPhysicsRadius(4)-.9 then return Deck.row(h,f,q,math.max(5.35,range-1),seaStack) end
    local dir=(q-p):GetNormalized()
    for _,k in ipairs({0,1,-1,2,-2,3,-3}) do
        local c,s=math.cos(k*.22),math.sin(k*.22)
        local pt=p+Vector3(dir.x*c-dir.z*s,0,dir.z*c+dir.x*s)*(b:GetPhysicsRadius(4)-.67)
        if pt:Dist(q)<range and Deck.safe(f.a,b,pt) then
            if f.a:GetPosition():Dist(pt)>.52 then return Deck.step(h,f,pt,"CRAB_RAIL") end
            -- WALKTO would already be satisfied. Close the last gap by oar.
            break
        end
    end
    return Deck.row(h,f,q,seaStack and 5.1 or 5.85,seaStack)
end
-- Cut a narrow navigable lane through the natural sea stacks. Their
-- displayed interaction radius (2.35) is larger than their collision radius.
local function obstruction(b,goal)
    local p=b:GetPosition()
    local dir=(goal-p):GetNormalized()
    local best,d
    for _,e in ipairs(TheSim:FindEntities(p.x,0,p.z,12,{"seastack"})) do
        local delta=e:GetPosition()-p
        local at=delta:Dot(dir)
        if at>0 and at<p:Dist(goal)-3 and math.abs(delta.x*dir.z-delta.z*dir.x)<b:GetPhysicsRadius(4)+1.1
            and e.components.workable and e.components.workable:CanBeWorked()
            and (not d or delta:Length()<d) then best,d=e,delta:Length() end
    end
    return best,d
end
local function mine(h,f,rock,d)
    local a,b=f.a,f.boat
    local q=rock:GetPosition()
    if d>6.45 then return Deck.row(h,f,q,5.5,true) end
    local reach=rock:GetPhysicsRadius(0)+a:GetPhysicsRadius(0)+.15
    if not a:IsNear(rock,reach) then return approach(h,f,rock,reach) end
    local pick=item(h,"goldenpickaxe") or item(h,"pickaxe")
    if not pick then f.failed="need pickaxe" return wait(f.failed) end
    if not Cave.equip(h,pick) then return wait("equipping pickaxe") end
    local act=BufferedAction(a,rock,ACTIONS.MINE,pick)
    act.options.do_not_locomote=true
    act.validfn=function()
        return Live.Bound(f.v) and Deck.aboard(a,b) and valid(rock) and rock.components.workable:CanBeWorked()
            and a:IsNear(rock,reach) and a.components.inventory:GetEquippedItem(EQUIPSLOTS.HANDS)==pick
    end
    local left=rock.components.workable.workleft
    act:AddSuccessAction(function()
        if not valid(rock) or rock.components.workable.workleft<left then f.at=GetTime() end
    end)
    return Cave.submit(h,f,act,"CRAB_MINE")
end
local function socket(h,f)
    local a,b,v=f.a,f.boat,f.king
    local n=f.paid+1
    local i=item(h,f.gems[n])
    if not i then f.failed="lost gem" return wait(f.failed) end
    if not ACTIONS.GIVE.rangecheckfn(a,v) then
        local rock,d=obstruction(b,f.center)
        if rock then return mine(h,f,rock,d) end
        if not b:IsNear(v,7.1) then return Deck.row(h,f,f.center,6.15,true) end
        return approach(h,f,v,4)
    end
    local act=BufferedAction(a,v,ACTIONS.GIVE,i)
    act.options.do_not_locomote=true
    act.validfn=function()
        return Live.Bound(v) and Deck.aboard(a,b) and alive(v) and #v.socketed==n+f.base-1
            and ACTIONS.GIVE.rangecheckfn(a,v) and owned(i,a) and Gear.CanSpend(h,i) and v.components.trader:AbleToAccept(i,a)
    end
    return Cave.submit(h,f,act,"CRAB_SOCKET")
end
local function repair(h,f)
    local b=f.boat
    local patch=item(h,"boatpatch")
    if not patch then return end
    local act=BufferedAction(f.a,b,ACTIONS.REPAIR,patch)
    act.validfn=function()
        return Deck.aboard(f.a,b) and Live.Bound(f.v) and b.components.health:GetPercent()<.95 and Gear.CanSpend(h,patch)
    end
    return Cave.submit(h,f,act,"CRAB_REPAIR")
end
local function salvage(h,f)
    local a,b,w=f.a,f.boat,f.winch
    if not valid(f.crown) then return wait("waiting for tribute") end
    if owned(f.crown,a) then
        local act=BufferedAction(a,nil,ACTIONS.DROP,f.crown,b:GetPosition())
        act.validfn=function() return owned(f.crown,a) and Deck.aboard(a,b) end
        return Cave.submit(h,f,act,"CRAB_STOW")
    end
    if f.hoisted then
        if w.components.shelf.itemonshelf==f.crown then
            if not w.components.shelf.cantakeitem then return wait("raising tribute") end
            local act=BufferedAction(a,w,ACTIONS.TAKEITEM)
            act.validfn=function() return Deck.aboard(a,b) and w.components.shelf.cantakeitem end
            return Cave.submit(h,f,act,"CRAB_UNHOOK")
        end
        if valid(f.pearl) and not owned(f.pearl,a) then return Deck.pick(h,f,f.pearl) end
        return wait("checking tribute and pearl")
    end
    if not valid(f.marker) or not w.components.winch.winch_ready then return wait("checking claw") end
    local q=f.marker:GetPosition()
    if not w:IsNear(f.marker,1.65) then
        return Deck.row(h,f,q+b:GetPosition()-w:GetPosition(),.8)
    end
    if Deck.lower(h,f) then return true end
    if b.components.boatphysics:GetVelocity()>.22 then return wait("stabilizing winch") end
    local act=BufferedAction(a,w,ACTIONS.ACTIVATE)
    act.validfn=function()
        return Deck.aboard(a,b) and valid(f.marker) and w:IsNear(f.marker,2.25) and w.components.activatable:CanActivate(a)
    end
    return Cave.submit(h,f,act,"CRAB_WINCH")
end
-- Waking a sleeping knight at the rail exposes her to an immediate
-- spin. A dormant passenger is not an interrupt to the winch.
function M.Interrupting(e,a,b)
    return alive(e) and e.prefab:find("^crabking_mob")
        and (e:GetCurrentPlatform()==b or e.components.combat.target==a)
        and not (e.components.sleeper and e.components.sleeper:IsAsleep())
        and a.components.combat:CanTarget(e)
end
local function target(f)
    local a,v=f.a,f.king
    local p=a:GetPosition()
    -- The ice handle and the healing king take priority. A full purple
    -- wave alone can consume 72 darts, while the boss repairs constantly.
    for _,e in ipairs(TheSim:FindEntities(p.x,0,p.z,8,{"_combat"},{"INLIMBO","FX"})) do
        if alive(e) and e.components.combat.target==a and e.prefab=="killerbee" then return e end
    end
    if not v:HasTag("notarget") then return v end
    local best,d
    for _,wall in pairs(v.keystones or {}) do
        if alive(wall) then
            local n=a:GetDistanceSqToInst(wall)
            if not d or n<d then best,d=wall,n end
        end
    end
    return best
end
function M.Work(h,c)
    local f=trips[c]
    if not f or f.failed then return wait("checking king") end
    local a,b,v=f.a,f.boat,f.king
    if not Deck.aboard(a,b) or a.sg.currentstate.name=="raiseanchor" then return wait("checking deck") end
    if f.dead and owned(f.crown,a) then return salvage(h,f) end
    Cave.armor(h,EQUIPSLOTS.BODY)
    -- A miner's hat occupies the only armor slot when carrying a
    -- backpack. Keep head armor while fighting from the unlit rail.
    local glow=a.wormlight
    local spell=valid(glow) and glow.components.spell
    local lit=spell and spell.active and spell.duration-spell.lifetime>8
    if not TheWorld.state.isday and not lit and Cave.eat(h,f,"wormlight") then return true end
    if TheWorld.state.isday or lit then Cave.armor(h,EQUIPSLOTS.HEAD)
    else
        local helm=Cave.find(h,function(i) return Gear.DarkHelm(a,i) or Gear.ChaseLamp(a,i) end)
        if helm then Cave.equip(h,helm) end
    end
    local hole=Deck.leak(b)
    if hole then return Deck.patch(h,f,hole) end
    if a.components.health:GetPercent()<.72 and Cave.eat(h,f,"dragonpie","CRAB_HEAL") then return true end
    local dish=Duel.ClimateDish(h)
    if dish and h:inventoryAction(dish,ACTIONS.EAT,function() return Live.Bound(f.v) end,"DUEL_TEMP") then return true end
    local hull=b.components.health:GetPercent()
    -- A circling claw attacks from radius + 1 with reach 4.1. Leave
    -- the rail when the king is in range from midships. A long repair
    -- is particularly vulnerable to repeated interrupts at the rail.
    if not f.dead and f.paid==#f.gems and hull>.35 and not v:HasTag("notarget")
        and (not f.centerStep or GetTime()-f.centerStep>2) then
        local p=b:GetPosition()
        if a:GetPosition():Dist(p)>.78 and (hull<.55 or p:Dist(f.center)<12.3) and Deck.safe(a,b,p) then
            f.centerStep=GetTime()
            return Deck.step(h,f,p,"CRAB_CENTER")
        end
    end
    if hull<.55 and repair(h,f) then return true end
    local rider
    if f.dead then
        -- A claw that survived the king can repeatedly interrupt the
        -- anchor. Only spend ten darts on a confirmed attacker.
        local claw=f.stray
        if alive(claw) and a:IsNear(claw,8) and a.components.combat:CanTarget(claw) then rider=claw end
        local p=a:GetPosition()
        for _,e in ipairs(TheSim:FindEntities(p.x,0,p.z,8,{"_combat"},{"INLIMBO","FX"})) do
            if not rider and M.Interrupting(e,a,b) then rider=e break end
        end
        if rider and a:GetPosition():Dist(b:GetPosition())>1 and Deck.safe(a,b,b:GetPosition())
            and (not f.centerStep or GetTime()-f.centerStep>2) then
            f.centerStep=GetTime()
            return Deck.step(h,f,b:GetPosition(),"CRAB_CENTER")
        end
    end
    if not f.dead and f.paid<#f.gems then return socket(h,f) end
    local flute=item(h,"panflute")
    if flute and (not f.played or GetTime()-f.played>.5) then
        local p=a:GetPosition()
        local count=0
        local knight
        for _,mob in ipairs(TheSim:FindEntities(p.x,0,p.z,12,{"_combat"},{"INLIMBO","FX"})) do
            local sleeper=mob.components.sleeper
            if alive(mob) and sleeper and not sleeper:IsAsleep() and mob.sg and not mob.sg:HasStateTag("nosleep") then
                if mob.prefab=="crabking_mob" and sleeper.resistance<=10 then count=count+1 end
                -- Below 35%, a knight gets +10 resistance on landing.
                -- Its spin can throw her off the boat. A second play
                -- only follows if the first built up real sleepiness.
                if mob.prefab=="crabking_mob_knight" and sleeper.resistance<20
                    and (f.knight~=mob or GetTime()-f.played>14 or
                        (sleeper.sleepiness>0 and sleeper.sleepiness<=sleeper.resistance)) then knight=mob end
            end
        end
        if knight or (not f.dead and count>=2 and v:HasTag("icewall") and (not f.played or GetTime()-f.played>14)) then
            local play=BufferedAction(a,nil,ACTIONS.PLAY,flute)
            play.validfn=function() return Live.Bound(f.v) and Deck.aboard(a,b) and Gear.CanSpend(h,flute) end
            play:AddSuccessAction(function() f.played=GetTime() f.knight=knight end)
            return Cave.submit(h,f,play,"CRAB_SLEEP")
        end
    end
    if f.dead and (not rider or not Gear.Blade(h.actor,h)) then return salvage(h,f) end
    local t=rider or target(f)
    if not t or not a.components.combat:CanTarget(t) or t.components.health:IsInvincible() then return wait("checking ice wall") end
    local blade=Gear.Blade(h.actor,h)
    if not blade then f.failed="spent weapon" return wait(f.failed) end
    local reach=a.components.combat.attackrange+(blade.components.weapon.attackrange or 0)+t:GetPhysicsRadius(0)
    if not a:IsNear(t,reach-.1) then
        -- A wave can push her outside the original lane. Clear an
        -- obstructing stack only when even the rail is out of range.
        if not f.dead and GetTime()-f.at>5 and not b:IsNear(t,reach+b:GetPhysicsRadius(4)-.9) then
            local rock,d=obstruction(b,t:GetPosition())
            if rock and d<=6.45 and (item(h,"goldenpickaxe") or item(h,"pickaxe")) then
                return mine(h,f,rock,d)
            end
        end
        return approach(h,f,t,reach-.1)
    end
    if not f.dead and b:IsNear(v,10) and Deck.lower(h,f) then return true end
    if a.components.combat:InCooldown() or not Cave.equip(h,blade) then return wait("readying blade") end
    local act=BufferedAction(a,t,ACTIONS.ATTACK)
    act.options.do_not_locomote=true
    act.wickerEffect=false
    act.wickerCombat={target=t,weapon=blade,boss=t==v}
    act.validfn=function()
        return Live.Bound(f.v) and alive(t) and Deck.aboard(a,b) and a:IsNear(t,reach)
            and a.components.combat:GetWeapon()==blade and a.components.combat:CanTarget(t) and Gear.CanSpend(h,blade)
    end
    return Cave.submit(h,f,act,"DUEL_STRIKE")
end
return M
