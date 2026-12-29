local Forage=require("wicker_field_safety")
local EquippedLight=require("wicker_equipped_light")
local Gear=require("wicker_light_gear")
local Reasons=require("robot/reasons")
local Dark={}
-- Light gear by behaviour (wicker_light_gear); indexed by prefab name.
Dark.Portable=setmetatable({},{__index=function(_,prefab) return Gear.IsPrefab(prefab) end})
local lamps={"INLIMBO","burnt","outofreach"}
local storage={treasurechest=true,icebox=true,saltbox=true}

local workingLight=Gear.Working
-- Swapping a worn light for gear that gives none (a warm hat, a tool):
-- the work that follows may walk anywhere, so a fire where she stands is
-- not enough. Only light all around her (daylight, moonlight, a lit cave)
-- or another worn light that shines lets it go. Rain cover checks a fixed
-- refuge itself, frame by frame. Any light gear (wicker_light_gear).
local function otherShining(actor,except)
    for _,v in pairs(actor.components.inventory.equipslots or {}) do
        if v~=except and workingLight(v) and EquippedLight.Active(actor,v) then return true end
    end
    return false
end

function Dark.NeedsEquippedLight(actor,worn,replacement)
    if not workingLight(worn) or workingLight(replacement) then return false end
    if otherShining(actor,worn) then return false end
    -- The task that equipped the light already allowed for the dusk
    -- transition. Do not exchange it on the strength of a fading sky.
    return require("wicker_light_control").Walking(actor)
        or not Dark.Daylight(actor,require("wicker_light_budget").NightWindow)
end

function Dark.Unsafe(actor)
    local grue=actor.components.grue
    if grue then
        -- Native enterlight, nightvision and area immunity stop this timer,
        -- including in caves while the surface clock still says daytime.
        return grue.level~=nil and not actor:IsInLight()
    end
    return TheWorld.state.isnight and not actor:IsInLight()
end

local function lightAt(q)
    -- The player's LightWatcher uses .075 for entering light and .05 for
    -- entering darkness. Prefer a destination inside the illuminated area.
    return TheSim:GetLightAtPoint(q.x,0,q.z,.09)>=.09
end

-- Probe outside all carried emitters. The light from the item about to be
-- stowed must not count as the daylight that makes the action safe.
local function independentLight(actor)
    local extent=8 -- screen beyond a hand torch and the immediate campfire radius
    for _,v in pairs(actor.components.inventory.equipslots) do
        local fx=v._light
        if workingLight(v) then extent=math.max(extent,math.max(unpack(TUNING.TORCH_RADIUS))+3) end
        if type(fx)=="table" and fx.Light then extent=math.max(extent,fx.Light:GetCalculatedRadius()+3) end
    end
    local p=actor:GetPosition()
    local function lit(dx,dz) return TheSim:GetLightAtPoint(p.x+dx,0,p.z+dz,.075)>=.075 end
    return lit(0,0) and lit(extent,0) and lit(-extent,0) and lit(0,extent) and lit(0,-extent)
end

-- The celestial storm locks the surface clock to a full moon, including outside its nodes.
function Dark.BrightNightForecast()
    local s=TheWorld.state
    return (s.moonphase=="full" or s.isfullmoon==true) and not TheWorld:HasTag("cave")
end

function Dark.Moonlit(actor)
    local state=TheWorld.state
    return state.isnight and Dark.BrightNightForecast()
        and actor:IsInLight() and independentLight(actor)
end

-- Check the surrounding light field before spending portable fuel. A normal
-- night fades over eight seconds; do not stow a torch in that transition.
function Dark.AmbientLit(actor)
    if not actor:IsInLight() then return false end
    return independentLight(actor)
end

-- Immediate lighting decisions use the field at the resident's feet. A
-- small pool from a follower, dropped lantern, or modded light also counts.
-- When a lamp is worn, check independent light before spending/removing it.
function Dark.LitHere(actor)
    local vision=actor.components.playervision
    if vision and vision:HasNightVision() then return true end
    if not actor:IsInLight() then return false end
    local p=actor:GetPosition()
    if TheSim:GetLightAtPoint(p.x,0,p.z,.075)<.075 then return false end
    for _,item in pairs(actor.components.inventory.equipslots or {}) do
        if workingLight(item) then
            return independentLight(actor) or Dark.FixedLightAt(actor,p,3)~=nil or Dark.ExternalEmitterAt(actor,p)
        end
    end
    return true
end

function Dark.RequiresLight(actor)
    return not Dark.LitHere(actor)
end

function Dark.BeforeNight(seconds)
    return seconds>8
end

function Dark.Daylight(actor,nightWindow)
    local s=TheWorld.state
    if not Dark.AmbientLit(actor) then return false end
    if TheWorld:HasTag("cave") then return true end
    if s.isnight then
        if Dark.BrightNightForecast() then return true end
        local clock=TheWorld.net and TheWorld.net.components.clock
        local frac=s.timeinphase or 0
        local left=clock and clock:GetTimeUntilPhase("day")
        return left and frac*left>8*(1-frac) or false
    end
    return (s.isday or s.isdusk) and Dark.BeforeNight(nightWindow())
end

-- Builder's builditem event fires before it auto-equips the product. Record
-- the subsequent native transitions so a vanished torch has a traceable end.
function Dark.TrackTorch(item)
    if item.prefab~="torch" or item._wickerTorchTracked then return end
    item._wickerTorchTracked=true
    local function trace(event,owner)
        local f=item.components.fueled
        print(string.format("[Wickerbot] TORCH guid=%s event=%s owner=%s fuel=%.1f",
            tostring(item.GUID),event,owner and owner.prefab or "-",f and f.currentfuel or 0))
    end
    local function owner() return item.components.inventoryitem and item.components.inventoryitem.owner end
    trace("observed",owner())
    item:ListenForEvent("equipped",function(_,data) trace("equipped",data.owner) end)
    item:ListenForEvent("unequipped",function(_,data) trace("unequipped",data.owner) end)
    item:ListenForEvent("onputininventory",function(_,owner) trace("stored",owner) end)
    item:ListenForEvent("ondropped",function() trace("dropped") end)
    item:ListenForEvent("onremove",function()
        local f=item.components.fueled
        trace(f and f:IsEmpty() and "depleted" or "removed",owner())
    end)
end

local function reachable(actor,q,stayLit,pastDanger)
    -- Running past a threat can be worth it. A landing rejected outright
    -- by navigation just spends another second of the darkness deadline.
    if pastDanger and require("wicker_route_hazards").At(q.x,q.z) then return false end
    local p=actor:GetPosition()
    if not TheWorld.Map:IsPassableAtPoint(q:Get()) or require("wicker_land_navigation").NearHole(TheWorld.Map,q)
        or not TheWorld.Pathfinder:IsClear(p.x,0,p.z,q.x,0,q.z,actor.components.locomotor.pathcaps or {}) then return false end
    local steps=math.max(1,math.ceil(p:Dist(q)/(stayLit and 2 or 6)))
    for i=1,steps do
        local pt=p+(q-p)*(i/steps)
        if not pastDanger and not Forage.SafePoint(actor,pt) or stayLit and not lightAt(pt) then return false end
    end
    return true
end

function Dark.WalkToLight(house,within,unverifiedReach)
    local actor=house.actor
    local p=actor:GetPosition()
    local candidates,transient={},{}
    local raid=house.context and house.context.raid
    -- Night fell on a Bearger fight 30 from the fence. She ran to the lamp in
    -- the yard with a torch in the pack, it came along and broke the furnace
    -- (SV1).
    local Raid=require("wicker_raid")
    local duel=house.duel
    local foe=duel and duel.touched and GetTime()-duel.touched<5 and duel.v
    local home=foe and foe:IsValid() and Raid.Wrecks(foe) and house.currentHome and house.currentHome()
    local gap=home and Raid.BuildingGap(p,home)
    local function allowed(q)
        if gap and p:DistSq(q)>2^2 and Raid.BuildingGap(q,home)<math.min(24,gap) then return false end
        return not raid or Raid.AllowsApproach(raid,p,q)
    end
    local function walk(key,q,lit,pastDanger)
        local act=BufferedAction(actor,nil,ACTIONS.WALKTO,nil,q)
        act.wickerStep="REACH_LIGHT"
        actor._wickerLightSought=GetTime()
        act.wickerLightKey=key
        local best,last=p:Dist(q),GetTime()
        act.validfn=function()
            local dist=actor:GetPosition():Dist(q)
            if dist<best-.25 then best,last=dist,GetTime() end
            local check=not lightAt(lit) and "light_went_out" or not reachable(actor,q,false,pastDanger) and "walk_unsafe_or_blocked"
                or dist>1 and GetTime()-last>1.5 and "walk_makes_no_progress"
            if check then
                Reasons.Say(check,{left=dist,x=q.x,z=q.z,stood=GetTime()-last,
                    light_there=TheSim.GetLightAtPoint and TheSim:GetLightAtPoint(lit.x,0,lit.z) or nil})
                if not act.wickerCancelled then house:failed(key) end
                return false
            end
            return true
        end
        act:AddSuccessAction(function()
            act.wickerEffect=actor:IsInLight() or lightAt(actor:GetPosition()) or q~=lit and actor:GetPosition():DistSq(q)<=1
        end)
        local function failed() if not act.wickerCancelled then house:failed(key) end end
        act:AddFailAction(failed)
        house.submit(act,failed)
        return true
    end
    local grue=actor.components.grue
    local remaining=grue and grue.nextHitTime
    local budget=remaining and math.max(0,remaining-.5)*actor.components.locomotor:GetRunSpeed()
    local function keyAt(q)
        return string.format("night_light/%d/%d",math.floor(q.x),math.floor(q.z))
    end
    -- A shrinking fringe can cause a string of short walks followed by
    -- darkness. Prefer the inner refuge only if this is still a safe leg
    -- before the next native hit. Keep short, transient escapes available.
    local refuge=Dark.RainRefuge(house,nil,function(q,dist)
        return (not within or dist<=within) and (not budget or dist<budget)
            and allowed(q) and house:available(keyAt(q)) and reachable(actor,q,false)
    end)
    if refuge and not refuge.here then return walk(keyAt(refuge.point),refuge.point,refuge.point) end
    -- Below this point a measured glow has no guaranteed remaining fuel.
    if unverifiedReach then within=math.min(within or math.huge,unverifiedReach) end
    local function add(q)
        local d=p:DistSq(q)
        if d>0.36 and (not within or d<=within*within) and lightAt(q) and allowed(q) then
            candidates[#candidates+1]={pt=q,dist=d}
        end
    end
    -- Fireflies fade inside their native playerprox radius. Remember the
    -- area too: a field sample or the edge of another FX can land in it.
    for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,48,nil,lamps)) do
        if v.Light and v.Light:IsEnabled() then
            local q=v:GetPosition()
            local prox=v.components.playerprox
            if prox and v:HasTag("firefly") then
                transient[#transient+1]={point=q,range=prox.near*prox.near}
            else
                local toward=p-q
                if toward:LengthSq()>0 then
                    local unit=toward:GetNormalized()
                    for _,r in ipairs({4.5,2.5,1}) do add(q+unit*r) end
                end
                add(q)
            end
        end
    end
    local function dependable(q)
        for _,zone in ipairs(transient) do
            if q:DistSq(zone.point)<=zone.range then
                return Dark.RefugeAt(actor,q,p:Dist(q)/actor.components.locomotor:GetRunSpeed())
            end
        end
        return true
    end
    -- Light shafts and some attached emitters contribute to the native light
    -- field without a selectable light entity at the destination.
    for _,r in ipairs({2,4,8,14,22,32}) do
        for i=0,11 do
            local a=i*math.pi/6
            add(p+Vector3(r*math.cos(a),0,r*math.sin(a)))
        end
    end
    table.sort(candidates,function(a,b) return a.dist<b.dist end)
    local detours={}
    for _,spot in ipairs(candidates) do
        local q=spot.pt
        local key=keyAt(q)
        if house:available(key) and dependable(q) then
            if reachable(actor,q) then return walk(key,q,q) end
            if budget and spot.dist<budget*budget then detours[#detours+1]={q=q,key=key} end
        end
    end
    -- Follow one safe leg around an obstacle only if there is still enough
    -- time to reach the measured light before the next native darkness hit.
    for _,spot in ipairs(detours) do
        local route=Forage.FieldRoute(actor,p,spot.q,false)
        if route and route[1] and allowed(route[1]) and reachable(actor,route[1]) then
            local length,from=0,p
            for _,pt in ipairs(route) do length,from=length+from:Dist(pt),pt end
            if length<budget then return walk(spot.key,route[1],spot.q) end
        end
    end
    -- Frogs beside a farm made every way back "unsafe", and she stood in the
    -- dark. One hit from Charlie costs more than a run past them.
    if budget and Dark.Unsafe(actor) then
        for _,spot in ipairs(candidates) do
            local key=keyAt(spot.pt)
            if spot.dist<budget*budget and house:available(key) and dependable(spot.pt)
                and reachable(actor,spot.pt,false,true) then return walk(key,spot.pt,spot.pt,true) end
        end
    end
    if Dark.Unsafe(actor) and GetTime()-(actor._wickerLightWalkSaid or -99)>5 then
        actor._wickerLightWalkSaid=GetTime()
        local near=candidates[1]
        print(string.format("[Wickerbot] LIGHT_WALK none lit=%d nearest=%.1f free=%s clear=%s safe=%s budget=%.1f within=%s raid=%s",
            #candidates,near and math.sqrt(near.dist) or -1,tostring(near and house:available(keyAt(near.pt))),
            tostring(near and reachable(actor,near.pt,false,true)),tostring(near and reachable(actor,near.pt)),
            budget or -1,tostring(within),tostring(raid~=nil)))
        print("[Wickerbot] PITS "..Dark.PitReport(house))
    end
end

-- Diagnostic: each pit within 30 and why it does or does not count.
function Dark.PitReport(house)
    if not house or not house.actor or not TheSim.FindEntities then return "" end
    local p=house.actor:GetPosition()
    local rows={}
    for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,30,{"campfire"},{"INLIMBO"})) do
        local c,q=v.components,v:GetPosition()
        local known=false
        for _,e in ipairs(house.nearby or {}) do if e==v then known=true break end end
        rows[#rows+1]=string.format("%s@%.0f,%.0f:d=%.1f:burn=%s:fuel=%.0f:r=%.1f:light=%.2f:known=%s:retry=%.0f:hazard=%s",v.prefab,q.x,q.z,p:Dist(q),
            tostring(c.burnable and c.burnable:IsBurning()),c.fueled and c.fueled.currentfuel or -1,Dark.HearthRadius(v),
            TheSim:GetLightAtPoint(q.x+1,0,q.z),tostring(known),math.max(0,(house.retry and house.retry[v] or 0)-GetTime()),
            tostring(require("wicker_route_hazards").At(q.x,q.z)~=nil and require("wicker_route_hazards").At(q.x,q.z)~=false))
    end
    return table.concat(rows," ")
end

-- Nothing to burn, wear or reach in time: run for the camp's fire all the
-- same, round whatever stands between. Her fire went out 41 from the lit
-- hearth with a wall across the straight line, and she stood still for three
-- of Charlie's blows, 40 each, when the run takes seven seconds (E05).
Dark.LAST_RUN=90
function Dark.LastRun(house)
    local actor=house.actor
    local home=house.currentHome and house.currentHome() or house.materialHome
    if not home or not Dark.Unsafe(actor) then return false end
    local p=actor:GetPosition()
    local fire,near
    for _,v in ipairs(TheSim:FindEntities(home.x,0,home.z,24,{"campfire"},{"INLIMBO","burnt"})) do
        local d=p:Dist(v:GetPosition())
        if Dark.HearthRadius(v)>0 and d<=Dark.LAST_RUN and (not near or d<near) then fire,near=v,d end
    end
    if not fire or near<=3 then return false end
    local q=fire:GetPosition()
    local goal=q+(p-q)*(2.5/near)
    local Nav=require("wicker_land_navigation")
    local leg=goal
    if not Nav.Leg(actor,p,goal,true) then
        local path=Nav.Itinerary(actor,p,goal,true)
        leg=path and path[1]
    end
    if not leg then return false end
    local act=BufferedAction(actor,nil,ACTIONS.WALKTO,nil,leg)
    act.wickerStep="RUN_TO_CAMP_LIGHT"
    act.validfn=function() return fire:IsValid() and Dark.HearthRadius(fire)>0 end
    house.submit(act)
    return true
end

function Dark.NearbyLamp(h,seconds,stayLit,limit,needed,daylight,offer,selected)
    if needed and not needed() then return end
    local actor,inv=h.actor,h.actor.components.inventory
    local p=actor:GetPosition()
    local grue=actor.components.grue
    local time=grue and grue.level~=nil and grue.nextHitTime
        or daylight and not TheWorld.state.isnight and math.max(1,daylight-6) or 5
    local radius=math.min(limit or 24,math.max(4,(time-1)*actor.components.locomotor:GetRunSpeed()))
    local found=TheSim:FindEntities(p.x,0,p.z,radius,nil,lamps,{"_inventoryitem","structure"})
    table.sort(found,function(a,b)
        local looseA,looseB=a.components.inventoryitem~=nil,b.components.inventoryitem~=nil
        if looseA and looseB then
            if Gear.Prefer(a,b) then return true end
            if Gear.Prefer(b,a) then return false end
        end
        if looseA~=looseB then return looseA end
        return actor:GetDistanceSqToInst(a)<actor:GetDistanceSqToInst(b)
    end)
    local function usable(v)
        local ii=v:IsValid() and v.components.inventoryitem
        if not ii or ii.islockedinslot or not h:available(v) or seconds(v)<=0 or inv:CanAcceptCount(v,1)<=0
            or needed and not needed() then return false end
        local keep=h:reserved(v.prefab)
        return keep==0 or (h:counts()[v.prefab] or 0)+(not ii.owner and 1 or 0)>keep
    end
    for _,v in ipairs(found) do
        if usable(v) and not v.components.inventoryitem.owner then
            local function free()
                return usable(v) and require("wicker_gear_claims").Unclaimed(h,v) and reachable(actor,v:GetPosition(),stayLit)
            end
            if free() then
                if offer then offer(v,v,"PICKUP")
                elseif (not selected or selected==v) and h:pickup(v,free) then return true end
            end
        elseif storage[v.prefab] and h:available(v) and reachable(actor,v:GetPosition(),stayLit) then
            local c=v.components.container
            if c and not c:IsOpenedByOthers(actor) then
                for i=1,c:GetNumSlots() do
                    local item=c:GetItemInSlot(i)
                    if item and usable(item) then
                        local function valid() return v:IsValid() and usable(item) and c:GetItemInSlot(i)==item
                            and not c:IsOpenedByOthers(actor) and reachable(actor,v:GetPosition(),stayLit) end
                        if offer then offer(item,v,"FETCH")
                        elseif (not selected or selected==item) and h:atContainer(v,function()
                            if not valid() then return false end
                            c:MoveItemFromCountOfSlot(i,actor,1,actor)
                            return item:IsValid() and item.components.inventoryitem:GetGrandOwner()==actor
                        end,valid,"WITHDRAW_LIGHT") then return true end
                    end
                end
            end
        end
    end
end

local refugeTags={"structure","campfire","staffstar","daylight"}
local hearth={firepit=true,campfire=true,coldfirepit=true,coldfire=true}
local mushroomLamp={mushroom_light=true,mushroom_light2=true}
local star={stafflight=true,staffcoldlight=true}
local refugeRange,refugeReserve=24,20

local function fuelSeconds(f)
    if not f or f.currentfuel<=0 then return 0 end
    local rate=f.rate*f.rate_modifiers:Get()
    return rate>0 and f.currentfuel/rate or math.huge
end

function Dark.WornLightSeconds(actor,reservedSlot)
    local seconds=0
    for slot,item in pairs(actor.components.inventory.equipslots or {}) do
        if slot~=reservedSlot and workingLight(item) and EquippedLight.Active(actor,item) then
            seconds=math.max(seconds,Gear.Seconds(item,actor))
        end
    end
    return seconds
end

local function lampSeconds(source)
    local container=source.components.container
    if not container then return 0 end
    local seconds=math.huge
    local powered=false
    for _,item in pairs(container.slots) do
        if item:HasTag("lightbattery") or item:HasTag("spore") or item:HasTag("lightcontainer") then
            powered=true
            local p=item.components.perishable
            if p then
                local rate=require("wicker_perish").PerishRate(source,item,source)
                if rate>0 then seconds=math.min(seconds,(p.perishremainingtime or 0)/rate) end
            end
        end
    end
    -- The first battery to perish may shrink the current pool of light.
    return powered and seconds or 0
end

function Dark.HearthRadius(source)
    -- GetLargestLightRadius() also counts sleeping FX. An equipped torch
    -- can light the same spot in a dedicated world where those FX are asleep.
    local largest=0
    local burnable=source.components.burnable
    if not burnable or not burnable:IsBurning() then return 0 end
    for _,fx in ipairs(burnable.fxchildren or {}) do
        local fire=fx.components and fx.components.firefx
        local emitter=fire and fire.light or fx
        if emitter and emitter:IsValid() and not emitter:IsAsleep() and emitter.Light and emitter.Light:IsEnabled() then
            largest=math.max(largest,emitter.Light:GetCalculatedRadius())
        end
    end
    return largest
end

local function fixedLight(actor,source,minimum)
    if not source:IsValid() or source:HasTag("burnt") or source:HasTag("smolder") then return end
    local c=source.components
    local temp,heater=actor.components.temperature,c.heater
    if temp and heater then
        local body,heat=temp:GetCurrent(),heater:GetHeat(actor)
        if heat and (body<=5 and heat<body and heater:IsEndothermic()
            or body>=temp.overheattemp-5 and heat>body and heater:IsExothermic()) then return end
    end
    local radius,seconds
    if hearth[source.prefab] then
        if not (c.burnable and c.burnable:IsBurning() and c.fueled and c.fueled.consuming) then return end
        radius=Dark.HearthRadius(source)
        seconds=fuelSeconds(c.fueled) -- includes the native rain burn rate
    elseif source.Light and source.Light:IsEnabled() and not source:IsAsleep() then
        if source.prefab=="dragonflyfurnace" then
            seconds=math.huge
        elseif star[source.prefab] and not source._killed then
            seconds=c.timer and c.timer:GetTimeLeft("extinguish")
        elseif source.prefab=="booklight" and source.persists and source.kill_task then
            seconds=GetTaskRemaining(source.kill_task)
        elseif (mushroomLamp[source.prefab] or source:HasTag("lantern_post")) and not (c.burnable and c.burnable:IsBurning()) then
            seconds=lampSeconds(source)
        end
        if seconds then radius=source.Light:GetCalculatedRadius() end
    end
    if radius and radius>0 and seconds and seconds>=(minimum or refugeReserve) then
        -- Use only the inner half of this particular emitter's native radius.
        -- The aggregate field can also contain the hand torch about to be stowed.
        return math.min(refugeRange,radius*.5),seconds
    end
end

function Dark.NearestLastingLight(actor,range,minimum)
    local p=actor:GetPosition()
    local best,nearest
    for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,range,nil,lamps,refugeTags)) do
        local radius=fixedLight(actor,v,minimum)
        if radius then
            local distance=math.max(0,p:Dist(v:GetPosition())-radius)
            if not best or distance<nearest then best,nearest=v,distance end
        end
    end
    return best
end

-- Only use unknown emitters for a decision about *now*. Their lifetime is
-- unknown. Recheck both the field and the emitter before stowing a lamp.
-- A teammate's miner hat, lantern or torch counts like any other light;
-- wicker_light_control waits a few seconds before acting on it, so someone
-- walking past cannot flip her lamp, and a dark walk keeps it on.
function Dark.ExternalEmitterAt(actor,pos,except)
    for _,source in ipairs(TheSim:FindEntities(pos.x,0,pos.z,refugeRange,nil,lamps)) do
        local light=source.Light
        if light and light:IsEnabled() and not source:IsAsleep() and source.entity then
            local root=source
            while root.entity:GetParent() do root=root.entity:GetParent() end
            local ii=root.components.inventoryitem
            local excluded=root==except or source==except
            for _,fx in ipairs(except and except.components.burnable and except.components.burnable.fxchildren or {}) do
                local fire=fx.components and fx.components.firefx
                if root==fx or source==fx or fire and fire.light==source then excluded=true;break end
            end
            if not excluded and root~=actor and not (ii and ii:GetGrandOwner()==actor) then
                local radius=light:GetCalculatedRadius()*.4
                if radius>0 and pos:DistSq(source:GetPosition())<radius^2 then return true end
            end
        end
    end
    return false
end

function Dark.FixedLightAt(actor,pos,minimum,previous)
    if actor:IsInLight() then return Dark.RefugeAt(actor,pos,minimum,previous) end
end

-- Prospective shelter is checked at the destination, independently of
-- whether the actor is already standing in light.
function Dark.RefugeAt(actor,pos,minimum,previous)
    if not lightAt(pos) then return end
    if previous then
        local radius,seconds=fixedLight(actor,previous,minimum)
        if radius and pos:DistSq(previous:GetPosition())<=radius*radius then return previous,seconds end
    end
    for _,source in ipairs(TheSim:FindEntities(pos.x,0,pos.z,refugeRange,nil,lamps,refugeTags)) do
        local radius,seconds=fixedLight(actor,source,minimum)
        if radius and pos:DistSq(source:GetPosition())<=radius*radius then return source,seconds end
    end
end

local function fixedAt(actor,pos)
    if Forage.SafePoint(actor,pos) then return Dark.FixedLightAt(actor,pos) end
end

-- A lamp to come back to, whether or not she stands in its light now.
function Dark.LampAround(actor,pos,range,seconds)
    for _,source in ipairs(TheSim:FindEntities(pos.x,0,pos.z,range,nil,lamps,refugeTags)) do
        -- A furnace asleep in the distance is lit again before she reaches it.
        if fixedLight(actor,source,seconds) or source.prefab=="dragonflyfurnace" and source:IsAsleep() then return source end
    end
end

function Dark.OtherFixedLight(actor,except,seconds)
    if not actor:IsInLight() then return false end
    local pos=actor:GetPosition()
    for _,source in ipairs(TheSim:FindEntities(pos.x,0,pos.z,refugeRange,nil,lamps,refugeTags)) do
        if source~=except then
            local radius,life=fixedLight(actor,source,math.min(seconds,refugeReserve))
            -- A fire's light draws in as it burns down. One sixteen paces off
            -- reached her now and then, each time she let her own pit go
            -- hungry and turned back from the fuel chest, and both went out (E05).
            if radius and source.components.fueled and source.components.burnable then radius=math.min(radius,5) end
            if radius and life>=seconds and pos:DistSq(source:GetPosition())<=radius*radius then return true end
        end
    end
    return false
end

function Dark.AtRainRefuge(actor)
    return fixedAt(actor,actor:GetPosition())~=nil
end

local function litApproach(actor,point,time)
    if Dark.WornLightSeconds(actor)>time+2 then return reachable(actor,point,false) end
    return actor:IsInLight() and reachable(actor,point,true)
end

function Dark.SafeApproach(actor,point,seconds)
    return litApproach(actor,point,seconds)
end

-- One way on the light in her hand. A chore keeps enough for the walk back;
-- going home to the fuel does not need it. Shaken off by a Deerclops 137 from
-- home she held a torch good for 45 seconds, called the route unlit, and
-- stood there until it burned out (E05).
local function returnLight(actor,need)
    local left=Dark.WornLightSeconds(actor)
    if left<=0 or left>=need then return left end
    -- The emergency light worker already changes lamps on depletion. Several
    -- partial torches can cover the walk even when none lasts the whole way.
    -- Charge a second for each change and never count a worn light twice.
    local inv=actor.components.inventory
    for _,v in ipairs(inv:FindItems(workingLight)) do
        local eq,ii=v.components.equippable,v.components.inventoryitem
        if eq and not eq:IsEquipped() and not eq:IsRestricted(actor) and ii and not ii.islockedinslot then
            local old=inv.equipslots[eq.equipslot]
            if not old or not (old.components.container or old.components.equippable.preventunequipping) then
                left=left+math.max(0,Gear.Seconds(v,actor)-1)
            end
        end
    end
    return left
end

function Dark.OneWay(actor,point,leavingRefuge)
    if not TheWorld.state.isnight or not leavingRefuge and Dark.FixedLightAt(actor,actor:GetPosition()) then return end
    local from=actor:GetPosition()
    local cost=1.25/require("wicker_combat_movement").Speed(actor)
    local need=cost*from:Dist(point)+4
    if returnLight(actor,need)<need then return end
    if reachable(actor,point,false) then return point end
    local path=require("wicker_land_navigation").Itinerary(actor,from,point,true)
    if not path or not path[1] or not reachable(actor,path[1],false) then return end
    local distance=0
    for _,leg in ipairs(path) do
        distance=distance+from:Dist(leg)
        from=leg
    end
    need=cost*distance+4
    if returnLight(actor,need)>=need then return path[1] end
end

function Dark.CanReachWithLight(actor,point)
    local seconds=actor:GetPosition():Dist(point)/require("wicker_combat_movement").Speed(actor)
    return litApproach(actor,point,seconds)
end

-- Ambient light can still cover both endpoints just before nightfall
-- and while dusk fades. Budget for the walk back as well as the action.
local function workWindow(travel)
    return 2*travel+6
end

-- A pantry visit needs time to open the lid and get back under cover.
-- At an already open lid only the return reserve is still outstanding.
function Dark.TransferLight(actor,back)
    return back~=nil and Dark.WornLightSeconds(actor)>=back
end

local function fadingWindow(actor,distance)
    local state=TheWorld.state
    if not state or not (state.isnight or state.isdusk) then return false end
    local clock=TheWorld.net and TheWorld.net.components.clock
    if not clock or TheWorld:HasTag("cave") or Dark.BrightNightForecast() then return false end
    if state.isnight then
        local part=state.timeinphase
        return part and part*clock:GetTimeUntilPhase("day")<=8*(1-part)
    end
    return clock:GetTimeUntilPhase("night")<=workWindow(distance/require("wicker_combat_movement").Speed(actor))
end

-- The light watcher can still read daylight as night begins. Only
-- cancel a fuel run for actual cover during that transition.
function Dark.NightCover(actor)
    if not Dark.LitHere(actor) then return false end
    local vision=actor.components.playervision
    return not fadingWindow(actor,0) or vision and vision:HasNightVision()
        or Dark.FixedLightAt(actor,actor:GetPosition())~=nil
end

-- A weapon takes the hand her torch needs. A plant fight that reached
-- nightfall held its ground while every blow was refused for want of light,
-- and she stood 11 s in the dark with a full torch in her pack (E05).
Dark.FIGHT_MARGIN=15
function Dark.FightLight(actor)
    if Dark.Unsafe(actor) then return false end
    local state=TheWorld.state
    if not (state.isnight or state.isdusk) or TheWorld:HasTag("cave") then return true end
    local clock=TheWorld.net and TheWorld.net.components.clock
    if state.isdusk and (not clock or clock:GetTimeUntilPhase("night")>Dark.FIGHT_MARGIN) then return true end
    local vision=actor.components.playervision
    return vision and vision:HasNightVision() or Dark.BrightNightForecast() or Dark.Moonlit(actor)
        or Dark.FixedLightAt(actor,actor:GetPosition())~=nil
end

-- Illumination only. The caller owns collision and threat checks, which
-- differ between chores, a planned departure, and closing on an enemy.
local function fixedCoverage(actor,origin,edge,seconds)
    local source
    local steps=math.max(1,math.ceil(origin:Dist(edge)/2))
    for i=0,steps do
        source=Dark.FixedLightAt(actor,origin+(edge-origin)*(i/steps),seconds,source)
        if not source then return false end
    end
    return true
end

function Dark.CoveredLeg(actor,origin,edge,seconds,reservedSlot)
    return Dark.WornLightSeconds(actor,reservedSlot)>seconds or (EquippedLight.Glow(actor) or 0)>seconds
        or fixedCoverage(actor,origin,edge,seconds)
end

-- A hungry actor in firelight may use a nearby fridge. Check the walk to
-- its interaction side, including the dark space between two lit endpoints.
function Dark.WorkAccess(actor,target,point,reservedSlot,checkDeparture,house,needsCover)
    local vision=actor.components.playervision
    if vision and vision:HasNightVision() then return true end
    local origin=actor:GetPosition()
    point=target and target:GetPosition() or point
    if not point then return true end
    -- Sample the approach itself: a lit hearth at the far end cannot cover
    -- a dark stretch in between. Leave collision routing to the locomotor.
    local dx,dz=point.x-origin.x,point.z-origin.z
    local steps=math.max(1,math.ceil(math.sqrt(dx*dx+dz*dz)/2))
    local ambient=TheSim:GetLightAtPoint(origin.x,0,origin.z,.075)>=.075
    for i=1,steps do
        if not ambient or TheSim:GetLightAtPoint(origin.x+dx*i/steps,0,origin.z+dz*i/steps,.075)<.075 then
            ambient=false
            break
        end
    end
    local fading=fadingWindow(actor,math.sqrt(dx*dx+dz*dz))
    if TheWorld.state.isdusk and not fading then needsCover=false end
    -- Tool actions must survive removing the light from the tool slot.
    -- A bright reading while carrying that lamp cannot prove coverage.
    -- A fire's outer glow can shrink during a routine round trip. A walk
    -- starting under dependable cover needs the same proof along the way.
    -- A pantry trip can cross the dark gap between two hearths even when
    -- every sample is momentarily lit. Check coverage before leaving.
    checkDeparture=checkDeparture or house and house.cookJob and target
    local independent=reservedSlot and TheWorld:HasTag("cave") or
        (reservedSlot or checkDeparture) and TheWorld.state.isnight and not Dark.Moonlit(actor)
            and (reservedSlot or Dark.FixedLightAt(actor,origin))
    local owner=house and TheWorld.components and TheWorld.components.wicker_survivor
    local task=owner and owner.machine and owner.machine.current
    local routine=task and task.origin and task.origin.source=="local" and not (owner.playerOrder or owner.moveOrder or house.playerOrder)
        and (TheWorld.state.isnight or fading) and not Dark.BrightNightForecast()
    local pantry=house and house.pantryReturn and task and task.id=="self_meal" and target and target.components.container
    local lit=ambient and not fading and not independent
    if lit and not routine and not needsCover and not pantry then return true end
    local distance=origin:Dist(point)
    local radius=target and target:GetPhysicsRadius(0)+actor:GetPhysicsRadius(0)+.2 or .1
    if distance<=radius and not (independent or reservedSlot and fading) then return actor:IsInLight() end
    local edge=distance<=radius and origin or point+(origin-point)*(radius/distance)
    local seconds=workWindow(math.max(0,distance-radius)/require("wicker_combat_movement").Speed(actor))
    if pantry and distance>radius then
        if fixedCoverage(actor,origin,edge,seconds) and reachable(actor,edge,false) then return true end
        seconds=seconds+house.pantryReturn
        lit,independent=false,true
    end
    if needsCover or routine and require("wicker_bulb_expedition").ProtectCharge(house,seconds) then
        return fixedCoverage(actor,origin,edge,seconds) and reachable(actor,edge,false)
    end
    -- A bright sample can include temporary light along the route.
    -- Apply the reserve before trusting it for an ordinary leg.
    if lit then return true end
    if fading or independent then
        if Dark.CoveredLeg(actor,origin,edge,seconds,reservedSlot)
            and reachable(actor,edge,false) then return true end
    elseif litApproach(actor,edge,seconds-2) then return true
    -- The chest with 265 twigs stood round a corner from the dying pit. With
    -- the torch good for both ways she called it too dark, and stood nine
    -- seconds in the dark when it burned out (SV1).
    elseif target and not routine and Dark.WornLightSeconds(actor,reservedSlot)>seconds and Dark.OneWay(actor,edge) then return true end
    -- Another full torch cannot make an obstructed approach walkable.
    -- Keep the current light while its native FX wakes or a new route is chosen.
    for slot,item in pairs(actor.components.inventory.equipslots) do
        if slot~=reservedSlot and workingLight(item) and Gear.Seconds(item)>seconds
            and (EquippedLight.Active(actor,item) or EquippedLight.Settling(actor)) then return false end
    end
    -- Lasting gear (refillable or fuel-free) before gear that burns itself up.
    local best
    for _,item in ipairs(actor.components.inventory:FindItems(workingLight)) do
        local eq=item.components.equippable
        if eq and (not reservedSlot or eq.equipslot~=reservedSlot) and not eq:IsEquipped() and not eq:IsRestricted(actor) and Gear.Seconds(item)>seconds
            and (not best or Gear.PackRank(best)==1 and Gear.PackRank(item)~=1) then
            best=item
        end
    end
    return false,best
end

local function refugeKey(source) return "rain_refuge/"..tostring(source.GUID) end

-- The target's centre can be dark even when the entire attack takes
-- place in light. Use the native range and leave the weapon hand free.
-- keepsHands: the blow is struck with what she holds now, so a lamp in her
-- hand still lights it.
function Dark.StrikeAccess(actor,target,engaged,keepsHands)
    if not TheWorld.state.isnight or Dark.Moonlit(actor) then return true end
    if not target:IsValid() then return false end
    local p,q=actor:GetPosition(),target:GetPosition()
    local reach=math.sqrt(actor.components.combat:CalcAttackRangeSq(target))
    local distance=p:Dist(q)
    -- Already in the dark, a blow at what bites her leaves no light behind.
    -- Refused, she took 45 damage from four hounds in 33 s of darkness (E05).
    if distance<=reach then return engaged or actor:IsInLight()
        or Dark.Unsafe(actor) and target.components.combat~=nil and target.components.combat.target==actor end
    local edge=q+(p-q)*(reach/distance)
    local travel=(distance-reach)/require("wicker_combat_movement").Speed(actor)
    -- Engaged duel and group planners have already accounted for the
    -- other attackers. A new interception still needs a clear approach.
    return (engaged or Forage.InterceptLeg(actor,p,edge,false,target))
        and Dark.CoveredLeg(actor,p,edge,workWindow(travel),not keepsHands and EQUIPSLOTS.HANDS or nil)
end

-- One blow at a giant just past the edge of the light. Hers stopped at 745 of
-- 4000 when night fell: she held at the fire for a day while it drove her round
-- the base, and her mind went from 250 to 14 (E05). Charlie needs 5 s of
-- darkness; out, one swing and back must fit in 3.5, counted from the light.
Dark.DIP=3.5
function Dark.Dip(actor,target)
    local grue=actor.components.grue
    if not grue or grue.level~=nil or not target:IsValid() or not target:HasTag("epic")
        or not actor:IsInLight() then return false end
    local reach=math.sqrt(actor.components.combat:CalcAttackRangeSq(target))
    local out=math.max(0,actor:GetPosition():Dist(target:GetPosition())-reach)
    return 2*out/require("wicker_combat_movement").Speed(actor)+.8<=Dark.DIP
end

-- A winter night is spent beside a light that also warms. Two nights under a
-- mushroom light, 11 from a lit furnace, sent her out each morning at 5 degrees
-- to look for food, and the third day froze her (E05).
local function warms(actor,source)
    local t,heater=actor.components.temperature,source.components.heater
    if not t or not t.overheattemp or not TheWorld.state.iswinter or t:GetCurrent()>=t.overheattemp-25 then return nil end
    return heater~=nil and heater:IsExothermic() or false
end

function Dark.RainRefuge(house,minimum,escape)
    local actor=house.actor
    local p=actor:GetPosition()
    local source,seconds
    if Forage.SafePoint(actor,p) then source,seconds=Dark.FixedLightAt(actor,p,minimum) end
    local stay=source and {source=source,point=p,here=true,distance=0,seconds=seconds}
    if stay and (escape or warms(actor,source)~=false) then return stay end
    local best
    local speed=math.max(.1,actor.components.locomotor:GetRunSpeed())
    for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,refugeRange,nil,lamps,refugeTags)) do
        local radius,life=fixedLight(actor,v,minimum)
        if radius and house:available(refugeKey(v)) then
            local center=v:GetPosition()
            local towards=p-center
            if towards:LengthSq()>0 then
                local u=towards:GetNormalized()
                -- Stand off the structure, leaving room for the stock WALKTO
                -- stopping distance. Try either side if the nearest spot is blocked.
                local offset=math.max(v:GetPhysicsRadius(0)+.25,math.min(4,radius*.58))
                for _,angle in ipairs({0,math.pi/3,-math.pi/3,math.pi}) do
                    local ca,sa=math.cos(angle),math.sin(angle)
                    local q=center+Vector3(u.x*ca-u.z*sa,0,u.x*sa+u.z*ca)*offset
                    local dist=p:Dist(q)
                    local eta=dist/speed
                    local warm=warms(actor,v)
                    if offset<radius and (not stay or warm) and (not best or warm and not best.warm
                            or dist<best.distance and (warm or not best.warm)) and life>=refugeReserve+eta and lightAt(q)
                        and (escape and escape(q,dist) or not escape and litApproach(actor,q,eta)) then
                        best={source=v,point=q,here=false,distance=dist,seconds=life,warm=warm}
                    end
                end
            end
        end
    end
    return best or stay
end

function Dark.WorkRainRefuge(house,plan,label)
    if not plan or plan.here then return false end
    local actor,source,point=house.actor,plan.source,plan.point
    local key=refugeKey(source)
    local function valid()
        local radius,seconds=fixedLight(actor,source)
        if not radius or point:DistSq(source:GetPosition())>radius*radius or not lightAt(point) then
            return Reasons.Say("light_went_out",{light=source})
        end
        local eta=actor:GetPosition():Dist(point)/math.max(.1,actor.components.locomotor:GetRunSpeed())
        if seconds<refugeReserve+eta then return Reasons.Say("light_too_short",{light=source,seconds=seconds,need=refugeReserve+eta}) end
        return litApproach(actor,point,eta) or Reasons.Say("dark_route",{light=source,eta=eta})
    end
    if not house:available(key) or not valid() then return false end
    local act=BufferedAction(actor,nil,ACTIONS.WALKTO,nil,point)
    act.wickerStep=label or "REACH_RAIN_LIGHT"
    act.validfn=valid
    act:AddSuccessAction(function()
        act.wickerEffect=Dark.AtRainRefuge(actor)
        if not act.wickerEffect then house:failed(key) end
    end)
    local function failed() if not act.wickerCancelled then house:failed(key) end end
    act:AddFailAction(failed)
    house.submit(act,failed)
    return true
end

return Dark
