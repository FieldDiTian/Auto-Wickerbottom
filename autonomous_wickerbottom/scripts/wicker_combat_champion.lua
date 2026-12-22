-- C071 -> C073. Use the normal duel for all three live phases.
-- Only the final construction and the post-fight recovery need new actions.
local Cave=require("wicker_combat_cave")
local Gear=require("wicker_combat_gear")
local Live=require("wicker_commitment_live")
local Duel=require("wicker_combat_duel")
local M={}
local runs=setmetatable({},{__mode="k"})
local function valid(v) return v and v:IsValid() end
local function wait(why) return false,why,.15,"combat_cooldown" end
local function name(i)
    return i.prefab=="sketch" and i.GetSpecificSketchPrefab and i:GetSpecificSketchPrefab() or i.prefab
end
local function owned(i,a)
    return valid(i) and i.components.inventoryitem:GetGrandOwner()==a
end
-- Insulation slows heat transfer. It cannot reheat a cold player.
-- Keep the lamp at night and restore the helmet if the robe is at risk.
function M.WeatherHat(h)
    local a=h.actor
    local c=a.components
    local body=c.inventory:GetEquippedItem(EQUIPSLOTS.BODY)
    if not (body and body.components.armor and body.components.armor.condition>300 and c.temperature) then return false end
    local t=c.temperature.current
    local world=TheWorld.state
    local hat=(t<12 or world.iswinter and t<52) and "beefalohat"
        or (world.issummer or world.israining or t>54) and "eyebrellahat"
    if not hat then return false end
    local item=Cave.find(h,function(i)
        local fuel=i.components.fueled
        return i.prefab==hat and (not fuel or not fuel:IsEmpty()) and Gear.Swappable(a,i)
    end)
    return Cave.equip(h,item)
end

function M.WarmingFood(h,iceAura)
    local a=h.actor
    local c=a.components
    local t=c.temperature
    if not t or t.current>12 or t.current>0 and (t.rate or 0)>=0
        or (t.bellytemperaturedelta or 0)>0 or (not iceAura and (TheWorld.state.temperature or 0)>8)
        or not c.eater or c.eater.eatsrawmeat or a:HasDebuff("mitegland_debuff") then return end
    if a:HasDebuff("firenettle_toxin") then return end
    -- Dried fire nettles persist, but each costs 3 health and 5 sanity.
    -- Hold the combat healing margin plus one cast's sanity reserve.
    if not c.health or not c.health.GetPercent or c.health:GetPercent()<.85 or not c.sanity or c.sanity.current<55 then return end
    return Cave.find(h,function(i)
        return i.prefab=="firenettles_dried" and i.components.edible and c.eater:CanEat(i)
    end)
end
local function around(p,r)
    return TheSim:FindEntities(p.x,0,p.z,r,nil,{"INLIMBO","FX"})
end
local function findSite(a)
    for _,v in ipairs(around(a:GetPosition(),16)) do
        if v.prefab=="moon_device_construction2" then return v end
    end
end
local function mineTool(i)
    local tool=i.components.tool
    return tool and tool:CanDoAction(ACTIONS.MINE) and (not i.components.finiteuses or i.components.finiteuses:GetUses()>=TUNING.ROCKS_MINE)
end
function M.Plan(a,v)
    v=v or findSite(a)
    if not valid(v) or v.prefab~="moon_device_construction2" or not a:IsNear(v,16) then return nil,"no final device" end
    local site=v.components.constructionsite
    local inv=a.components.inventory
    if not site or not site:IsEnabled() or site:HasBuilder() or not a.components.constructionbuilder then return nil,"unavailable site" end
    if inv:GetActiveItem() then return nil,"clear cursor" end
    for _,m in ipairs(CONSTRUCTION_PLANS[v.prefab]) do
        local need=m.amount-site:GetMaterialCount(m.type)
        if need>0 and not inv:Has(m.type,need) then return nil,"need "..m.type end
    end
    if not inv:FindItem(mineTool) then return nil,"need mining tool" end
    if not inv:FindItem(function(i) return Gear.ChaseLamp(a,i) or Gear.DarkHelm(a,i) end) then return nil,"need hands-free light" end
    local spec=require("wicker_combat_profiles").Get({prefab="alterguardian_phase1"}).commit
    return {key=spec.key,chain=spec.chain,heal=spec.heal,floor=spec.floor,armor=true,moon=true},v
end
function M.Start(c,a,v)
    c.moonRoute=true
    c.moonStep="construction"
    c.moonCount=TheWorld.components.moonstormmanager:GetCelestialChampionsKilled()
    runs[c]={a=a,c=c,site=v,p=v:GetPosition(),at=GetTime()}
    Live.Bind(c,v)
end
local function track(c,source,f)
    Live.Hook(c,source,"loot_prefab_spawned",function(_,data)
        local i=data and data.loot
        if i then
            local key=name(i)
            if key=="alterguardianhatshard" or key=="chesspiece_guardianphase3_sketch" or key=="alterguardianhat" then
                f[key]=i
            end
        end
    end)
end
function M.Died(c,a,v)
    c.moonStep="loot"
    local f={a=a,c=c,p=v:GetPosition(),at=GetTime(),old={}}
    runs[c]=f
    for _,e in ipairs(around(f.p,12)) do
        if e.prefab=="moonrockseed" or e.prefab=="alterguardian_phase3dead"
            or e.prefab=="alterguardian_phase3deadorb" then f.old[e]=true end
    end
    track(c,v,f)
end
local prizes={"alterguardianhatshard","chesspiece_guardianphase3_sketch","alterguardianhat","moonrockseed"}
function M.Update(c,a)
    local f=runs[c]
    if not f then return "recheck moon site" end
    -- SGwagstaff_npc waits 119 seconds for a shard offer, starting
    -- AFTER the death animation, orb delay and entrance. The offer is
    -- a separate mission (C074). Keep the shard until its own order.
    local limit=c.moonStep=="loot" and 210 or 120
    if GetTime()-f.at>limit then return "moon timeout "..c.moonStep end
    if c.moonStep=="construction" then
        if not valid(f.site) then
            for _,e in ipairs(around(f.p,3)) do
                if e.prefab=="moon_device" then f.device=e Live.Bind(c,e) end
                if e.prefab=="alterguardian_phase1" and e.components.health and not e.components.health:IsDead() then
                    c.moonStep=nil
                    runs[c]=nil
                    return nil,e
                end
            end
        end
        return
    end
    for _,e in ipairs(around(f.p,10)) do
        if not f.old[e] then
            if e.prefab=="alterguardian_phase3deadorb" then
                f.orb=e
            elseif e.prefab=="alterguardian_phase3dead" and not f.shell then
                f.shell=e
                track(c,e,f)
            elseif e.prefab=="moonrockseed" and e._upgraded and f.shell and not valid(f.shell) then
                f.moonrockseed=e
            end
        end
    end
    if valid(f.shell) then Live.Bind(c,f.shell)
    elseif valid(f.orb) then Live.Bind(c,f.orb) end
    for _,key in ipairs(prizes) do
        if not owned(f[key],a) then
            if valid(f[key]) and not valid(f.shell) then Live.Bind(c,f[key]) end
            return
        end
    end
    if TheWorld.components.moonstormmanager:GetCelestialChampionsKilled()>c.moonCount then return "victory" end
end
-- Summons are cast on every living player still inside the circle.
-- A staff can break a stagger chain when the walking exit is too long.
local pinned=setmetatable({},{__mode="k"})
local function slowOrSliding(a)
    local feet=a.components.slipperyfeet
    return a.components.locomotor:GetRunSpeed()<5.8 or feet and feet.started and feet.slippiness>0 or false
end
-- Check the actual ice tile or slippery entity footprint. Only prefer
-- another direction when there is a walkable alternative.
function M.SlickLeg(a,p,q)
    if not a.components.slipperyfeet then return false end
    local steps=math.max(1,math.ceil(p:Dist(q)))
    local patches=TheSim:FindEntities(p.x,0,p.z,steps+12,{"slipperyfeettarget"},{"INLIMBO"})
    for n=1,steps do
        local x,z=p.x+(q.x-p.x)*n/steps,p.z+(q.z-p.z)*n/steps
        if TheWorld.Map:IsOceanIceAtPoint(x,0,z) then return true end
        for _,o in ipairs(patches) do
            local ice=o.components.slipperyfeettarget
            if ice and ice:IsSlipperyAtPosition(x,0,z) then return true end
        end
    end
    return false
end
local function escapeRadius(a,v)
    local name=v.sg.currentstate.name
    if v.prefab=="alterguardian_phase3" then
        -- A second blast in the same cast can cross the retreat floor.
        -- Only cross behind a locked point, never bait the beam there.
        if (name=="atk_beam" or name=="atk_sweep") and v.sg.statemem.target_pos and a:IsNear(v,11) then
            local body=a.components.inventory:GetEquippedItem(EQUIPSLOTS.BODY)
            local armor=body and body.components.armor
            if not armor or armor.condition<=300 or a.components.health:GetPercent()<.75 then return 9 end
        end
        if (name=="atk_summon_pre" or name=="atk_summon_loop") and a:IsNear(v,18) then return 22 end
    elseif v.prefab=="alterguardian_phase2" then
        -- A storm or grogginess can cut even cane speed to 3. The native
        -- spin has a speed floor of 7.6 minus 0.25. Leave while there is
        -- still time for the staff cast, before the next contact.
        local spin=name=="spin_loop" or name=="spin_pre" and v.sg:GetTimeInState()>.8
        if spin and a:IsNear(v,15) and slowOrSliding(a) then return 29 end
        if name=="atk_summon" and pinned[a] and pinned[a].target==v
            and GetTime()<pinned[a].untilTime then return 16 end
        if not a:IsNear(v,9) then return end
        -- Do not spend charges when the cane has kept a lead. A pinned
        -- player can also be off the path grid after knockback.
        if spin then return 23 end
        local from,to=a:GetPosition(),v:GetPosition()
        if not TheWorld.Pathfinder:IsClear(from.x,0,from.z,to.x,0,to.z,a.components.locomotor.pathcaps or {}) then
            return 12
        end
    end
end
-- Recheck a 14-unit dodge as the gap closes, even when the locomotor
-- still reports full speed. Do not keep cancelling a fresh escape inside
-- the same radius when the staff is missing or on cooldown.
function M.WatchWalk(a,v)
    local state=v.sg.currentstate.name
    if state=="atk_summon" then
        local from,at=a:GetPosition(),GetTime()
        return function()
            if v.sg.currentstate.name~="atk_summon" or not a:IsNear(v,24) or GetTime()-at<.35 then return false end
            local now=a:GetPosition()
            if now:DistSq(from)<.45^2 then
                pinned[a]={target=v,untilTime=GetTime()+.85}
                return true
            end
            from,at=now,GetTime()
            return false
        end
    end
    if state~="spin_pre" and state~="spin_loop" then return end
    local inside=a:IsNear(v,9)
    local slow=a:IsNear(v,15) and slowOrSliding(a)
    local winding=state=="spin_pre" and v.sg:GetTimeInState()<=.8
    return function()
        local name=v.sg.currentstate.name
        if name~="spin_loop" and name~="spin_pre" then return false end
        if name=="spin_pre" and v.sg:GetTimeInState()<=.8 then return false end
        return (winding or not inside) and a:IsNear(v,9)
            or (winding or not slow) and a:IsNear(v,15) and slowOrSliding(a)
    end
end
-- A clear landing can still be a dead end when the spin catches up
-- before the next cast. Check for a full cane leg beyond the landing.
function M.SpinExit(a,goal,angle)
    for _,turn in ipairs({0,.4,-.4,.8,-.8}) do
        local q=goal+Vector3(math.cos(angle+turn),0,math.sin(angle+turn))*14
        if Duel.ClearLeg(a,goal,q) and not M.SlickLeg(a,goal,q) then return true end
    end
    return false
end
function M.Blink(h,v)
    local a=h.actor
    local radius=Live.Bound(v) and escapeRadius(a,v)
    if not radius
        or GetTime()<(h.blinkAfter or 0) or a.sg:HasStateTag("busy") or a.components.sanity.current<35 then return end
    local staff=Cave.find(h,function(i)
        return i.prefab=="orangestaff" and i.components.blinkstaff and i.components.finiteuses:GetUses()>0
    end)
    if not staff then return end
    local here,there=a:GetPosition(),v:GetPosition()
    local fixed=radius==9 and v.sg.statemem.target_pos
    local aim=fixed or here
    local angle=math.atan2(aim.z-there.z,aim.x-there.x)
    local turns=fixed and {math.pi,2.6,-2.6,2.1,-2.1}
        or radius==16 and {1.57,-1.57,1.2,-1.2,2,-2,2.5,-2.5,math.pi}
        or {0,.5,-.5,1,-1,1.5,-1.5,2,-2,2.5,-2.5,math.pi}
    local map=TheWorld.Map
    local landing
    for _,turn in ipairs(turns) do
        local goal=there+Vector3(math.cos(angle+turn),0,math.sin(angle+turn))*radius
        if here:DistSq(goal)<35^2 and map:IsPassableAtPoint(goal:Get()) and not map:IsGroundTargetBlocked(goal)
            and not require("wicker_keepout").Contains(goal) and not M.SlickLeg(a,goal,goal)
            and Duel.ClearLeg(a,goal,there+(goal-there)*.82) then
            landing=landing or goal
            if (radius~=23 and radius~=29) or M.SpinExit(a,goal,angle+turn) then
                landing=goal
                break
            end
        end
    end
    local goal=landing
    if not goal then return end
    if not Cave.equip(h,staff) then return end
    local act=h.findAction(a.components.playeractionpicker:GetPointActions(goal,staff,true),ACTIONS.BLINK)
    if act then
        act.wickerStep,act.wickerDuelTarget,act.wickerLanding="DUEL_MOON_BLINK",v,goal
        local native=act.validfn
        act.validfn=function(action)
            return Live.Bound(v) and valid(v) and escapeRadius(a,v)==radius and (not native or native(action))
                and a.components.inventory:GetEquippedItem(EQUIPSLOTS.HANDS)==staff and Gear.CanSpend(h,staff)
                and not map:IsGroundTargetBlocked(goal)
        end
        h.blinkAfter=GetTime()+.6
        act:AddSuccessAction(function() h.blinkAfter=GetTime()+1.5 end)
        h.submit(act)
        return true
    end
end

-- Optional post-rift kit. Reuse the forge action and its inventory
-- confirmation, but judge the opening against this fight's hazards.
local function patchWindow(a,v)
    if not Live.Bound(v) or not valid(v) or v.components.health:IsDead() or v.sg:HasStateTag("attack")
        or a:IsNear(v,13) and v.components.combat:GetCooldown()<.95 then return false end
    for _,o in ipairs(around(a:GetPosition(),9)) do
        if o.prefab=="alterguardian_phase3trap" or o.prefab=="smallguard_alterguardian_projectile"
            or o.prefab=="largeguard_alterguardian_projectile" or o.prefab=="gestalt_alterguardian_projectile"
            or o.prefab=="alterguardian_phase3circle" then return false end
    end
    return true
end
local function repair(h,v)
    local a=h.actor
    if a.sg:HasStateTag("busy") or not a.components.inventory:Has("voidcloth_kit",1) then return end
    -- A kit restores the whole robe. With a clear retreat below 300,
    -- leave room for one more 90-point pulse before that threshold.
    local best,low=nil,.50
    for _,item in ipairs(a.components.inventory:FindItems(function(i)
        return (i.prefab=="armor_voidcloth" or i.prefab=="voidclothhat") and i.components.armor
            and i.components.forgerepairable and i.components.forgerepairable.repairable and Gear.CanSpend(h,i)
    end)) do
        local n=item.components.armor:GetPercent()
        if n<low then best,low=item,n end
    end
    if best then
        local kit=Cave.find(h,function(i) return i.prefab=="voidcloth_kit" end)
        if not kit then return end
        if a.components.health:GetPercent()>=.7 and patchWindow(a,v)
            and require("wicker_combat_forge").Repair(h,v,best,kit,Gear.CanSpend,patchWindow) then
            return true
        end
        -- A failed repair leaves the actual durability unchanged. A sweep
        -- can land multiple times before a second repair action is possible.
        if best.components.armor.condition<=300 and a:IsNear(v,14) then
            Cave.equip(h,Gear.Cane(h))
            return Duel.KeepOff(h,v,Duel.Profile(v),14)
        end
    end
end

-- A long volley can carry her beyond the weapon selector's 40 units.
-- Stop widening the gap. Check each short leg before walking back, and
-- yield as soon as a new attack starts. Never chase an unbound target.
function M.Recover(h,v)
    local a=h.actor
    if not Live.Bound(v) then return end
    -- A hat or a cane does not clear a trap's grogginess. Shroomcake
    -- resets it immediately. The immunity lasts only 30 s, much less
    -- than the separate resistance buff. Check both the symptom and cast.
    if (v.prefab=="alterguardian_phase3" or v.prefab=="alterguardian_phase2")
        and a.components.grogginess and a.components.grogginess:IsGroggy()
        and not a:HasDebuff("shroomsleepimmunity") and not a.sg:HasStateTag("busy")
        and a.components.health:GetPercent()>=.7 and not v.sg:HasStateTag("attack")
        and (not a:IsNear(v,11) or v.components.combat:GetCooldown()>1)
        and Cave.eat(h,{c=TheWorld.components.wicker_survivor.commitment},"shroomcake","DUEL_AWAKE") then
        return true
    end
    if a.components.health:GetPercent()<.95 and not a:HasDebuff("healthregenbuff")
        and Cave.eat(h,{c=TheWorld.components.wicker_survivor.commitment},"jellybean") then return true end
    if repair(h,v) then return true end
    return M.Rejoin(h,v)
end

function M.Rejoin(h,v)
    if not Live.Bound(v) then return end
    local a=h.actor
    local pos,target=a:GetPosition(),v:GetPosition()
    local function sight(q)
        return TheWorld.Pathfinder:IsClear(q.x,0,q.z,target.x,0,target.z,a.components.locomotor.pathcaps or {})
    end
    local visible=sight(pos)
    if visible and a:IsNear(v,28) then return end
    local function follow(dest)
        local diff=dest-pos
        if diff:LengthSq()<.25 then return end
        local q=diff:LengthSq()>36 and pos+diff:GetNormalized()*6 or dest
        if not Duel.ClearLeg(a,pos,q) then return end
        Cave.equip(h,Gear.Cane(h))
        local step=BufferedAction(a,nil,ACTIONS.WALKTO,nil,q)
        step.wickerStep,step.wickerDuelTarget="DUEL_REJOIN",v
        local stop=GetTime()+1
        step.validfn=function()
            return Live.Bound(v) and valid(v) and GetTime()<stop
                and (not v.sg:HasStateTag("attack") or v.prefab=="alterguardian_phase2" and not a:IsNear(v,40))
        end
        h.submit(step)
        return true
    end
    if visible and follow(target) then return true end
    -- Repeated radial unblock steps only reverse the last approach at
    -- an inlet. Let land navigation choose a side and recheck each leg.
    local nav=require("wicker_land_navigation")
    local angle=math.atan2(pos.z-target.z,pos.x-target.x)
    local candidates={}
    -- Reaching the near bank is useless if the strike still crosses water.
    -- Try every walkable flank before using the bounded path search.
    for _,turn in ipairs({0,.75,-.75,1.57,-1.57,2.35,-2.35,3.14}) do
        local goal=target+Vector3(math.cos(angle+turn),0,math.sin(angle+turn))*3.5
        if sight(goal) and TheWorld.Map:IsPassableAtPoint(goal:Get()) and not require("wicker_keepout").Contains(goal) then
            if Duel.ClearLeg(a,pos,goal) and follow(goal) then return true end
            candidates[#candidates+1]=goal
        end
    end
    for _,goal in ipairs(candidates) do
        local path=nav.Itinerary(a,pos,goal,true,nil,"champion")
        if path and path[1] and follow(path[1]) then return true end
    end
end
-- Last resort after Rejoin cannot find a complete route. A radial
-- retreat repeated after every blocked swing can abandon an idle boss.
function M.UnblockGoal(a,here,there)
    local heading=math.atan2(here.z-there.z,here.x-there.x)
    local current=here:DistSq(there)
    local best,score
    for _,distance in ipairs({3,1.5,6}) do
        for _,turn in ipairs({2.1,-2.1,1.57,-1.57,2.6,-2.6,1,-1,math.pi,0}) do
            local q=here+Vector3(math.cos(heading+turn),0,math.sin(heading+turn))*distance
            local d=q:DistSq(there)
            if d>=2.5^2 and (d<=12^2 or d<current) and Duel.ClearLeg(a,here,q) then
                local sight=TheWorld.Pathfinder:IsClear(q.x,0,q.z,there.x,0,there.z,a.components.locomotor.pathcaps or {})
                local cost=(sight and 0 or 1000)+math.abs(math.sqrt(d)-5)+distance*.1
                if not score or cost<score then best,score=q,cost end
            end
        end
    end
    return best
end
local function construct(h,f)
    local a,v=f.a,f.site
    local builder=a.components.constructionbuilder
    if builder:IsConstructingAny() then
        local box=builder.constructioninst
        if builder.constructionsite~=v then return wait("other construction") end
        local action=box.components.container:IsEmpty() and ACTIONS.STOPCONSTRUCTION or ACTIONS.APPLYCONSTRUCTION
        return Cave.submit(h,f,BufferedAction(a,box,action),"MOON_APPLY")
    end
    if not valid(v) then
        -- The falling device clears a 5.5 unit damage circle.
        local exit=f.c.exit
        if exit and f.p:Dist(a:GetPosition())<9 then
            local q=Vector3(exit.x,0,exit.z)
            if Duel.ClearLeg(a,a:GetPosition(),q) then
                return Cave.submit(h,f,BufferedAction(a,nil,ACTIONS.WALKTO,nil,q),"MOON_LEAVE")
            end
        end
        return wait("awaiting Champion")
    end
    local site=v.components.constructionsite
    for _,m in ipairs(CONSTRUCTION_PLANS[v.prefab]) do
        if site:GetMaterialCount(m.type)<m.amount then
            local item=Cave.find(h,function(i) return i.prefab==m.type end)
            if not item then return wait("rechecking "..m.type) end
            local act=BufferedAction(a,v,ACTIONS.CONSTRUCT,item)
            act.validfn=function()
                return Live.Bound(v) and valid(v) and owned(item,a) and site:IsEnabled() and Gear.CanSpend(h,item)
            end
            return Cave.submit(h,f,act,"MOON_SUPPLY")
        end
    end
    return wait("checking construction")
end
-- While fighting we dispatch only a checked straight leg. Once the boss is
-- dead, plan a short detour before submitting that leg. A trap can leave
-- the actor on a tile where even a zero-length walk is rejected (#55).
local function recoverBlink(h,f,act,nav)
    local a,i=f.a,act.target
    local p=i:GetPosition()
    local here=a:GetPosition()
    if here:DistSq(p)>32^2 or a.components.sanity.current<35 or a.sg:HasStateTag("busy")
        or GetTime()<(h.blinkAfter or 0) or f.blinked==i or require("wicker_keepout").Contains(p) then return end
    local staff=Cave.find(h,function(item)
        return item.prefab=="orangestaff" and item.components.blinkstaff and item.components.finiteuses:GetUses()>0
    end)
    if not staff then return end
    local function safe(q)
        return not TheWorld.Map:IsGroundTargetBlocked(q) and nav.Leg(a,q,q) and nav.Clearance(a,q)
            and not M.SlickLeg(a,q,q) and not require("wicker_route_hazards").At(q.x,q.z)
    end
    for n=0,7 do
        local t=n*math.pi/4
        local q=p+Vector3(math.cos(t),0,math.sin(t))*1.4
        if here:DistSq(q)>1 and safe(q) and Duel.ClearLeg(a,q,p) and Cave.equip(h,staff) then
            local jump=h.findAction(a.components.playeractionpicker:GetPointActions(q,staff,true),ACTIONS.BLINK)
            if jump then
                local native=jump.validfn
                jump.wickerLanding=q
                jump.validfn=function(action)
                    return Live.Get(f.c)~=nil and valid(i) and (act.action==ACTIONS.MINE and Live.Bound(i)
                        and i.components.workable:CanBeWorked() or act.action==ACTIONS.PICKUP and act.validfn())
                        and i:GetPosition():DistSq(p)<.25 and safe(q)
                        and a.components.inventory:GetEquippedItem(EQUIPSLOTS.HANDS)==staff
                        and Gear.CanSpend(h,staff) and (not native or native(action))
                end
                h.blinkAfter=GetTime()+1.5
                jump:AddSuccessAction(function() f.blinked=i end)
                return Cave.submit(h,f,jump,"DUEL_MOON_BLINK")
            end
        end
    end
end
function M.RecoverLoot(h,f,act,step)
    local a=f.a
    local nav=require("wicker_land_navigation")
    f.routes=f.routes or {}
    local r=f.routes[act.target] or {at=GetTime(),from=a:GetPosition()}
    f.routes[act.target]=r
    if r.from:DistSq(a:GetPosition())>.5 then r.at,r.from,r.next=GetTime(),a:GetPosition(),nil end
    if r.next and GetTime()<r.next then return false end
    act.wickerStep=step
    local q,why=nav.Plan(a,act,r,true)
    if not why and not q and GetTime()-r.at<3 then
        act:AddSuccessAction(function() r.at=GetTime() end)
        return Cave.submit(h,f,act,step)
    end
    if q and GetTime()-r.at<3 then
        local walk=BufferedAction(a,nil,ACTIONS.WALKTO,nil,q)
        local stop=GetTime()+2
        walk.validfn=function() return GetTime()<stop and act.validfn() end
        return Cave.submit(h,f,walk,"MOON_DETOUR")
    end
    r.next=GetTime()+2
    if (not why or why==nav.NoRoute) and recoverBlink(h,f,act,nav) then return true end
    r.at=GetTime()+2
    return false
end
function M.Work(h,c)
    local f=runs[c]
    if not f then return wait("rechecking moon route") end
    local a=f.a
    if TheWorld.state.isnight and not require("wicker_dark").Moonlit(a) then
        local light=Cave.find(h,function(i) return Gear.ChaseLamp(a,i) or Gear.DarkHelm(a,i) end)
        if light then Cave.equip(h,light) end
    elseif not M.WeatherHat(h) then Cave.armor(h,EQUIPSLOTS.HEAD) end
    if c.moonStep=="construction" then return construct(h,f) end
    if a.components.health:GetPercent()<.72 and (Cave.eat(h,f,"dragonpie","MOON_HEAL")
        or Cave.eat(h,f,"frozenbananadaiquiri","MOON_HEAL")) then return true end
    if a.components.health:GetPercent()<.93 and not a:HasDebuff("healthregenbuff")
        and Cave.eat(h,f,"jellybean") then return true end
    local food=M.WarmingFood(h) or Duel.ClimateDish(h)
    if food and h:inventoryAction(food,ACTIONS.EAT,function()
        return Live.Get(c)~=nil and (food.prefab~="firenettles_dried" or M.WarmingFood(h)==food)
    end,"DUEL_TEMP") then return true end
    for _,key in ipairs(prizes) do
        local i=f[key]
        if valid(i) and not owned(i,a) and not i.components.inventoryitem.owner
            and a.components.inventory:CanAcceptCount(i,1)>0 then
            local act=BufferedAction(a,i,ACTIONS.PICKUP)
            act.validfn=function()
                return Live.Get(c)~=nil and valid(i) and not i.components.inventoryitem.owner
                    and a.components.inventory:CanAcceptCount(i,1)>0
            end
            if M.RecoverLoot(h,f,act,"MOON_RECOVER") then return true end
        end
    end
    local shell=f.shell
    if valid(shell) and shell.components.workable:CanBeWorked() then
        local pick=Cave.find(h,function(i)
            return i.components.tool and i.components.tool:CanDoAction(ACTIONS.MINE)
        end)
        if pick and Cave.equip(h,pick) then
            local act=BufferedAction(a,shell,ACTIONS.MINE,pick)
            act.validfn=function() return Live.Bound(shell) and valid(shell) and Gear.CanSpend(h,pick) end
            if M.RecoverLoot(h,f,act,"MOON_MINE") then return true end
        end
    end
    return wait("awaiting remains")
end
return M
