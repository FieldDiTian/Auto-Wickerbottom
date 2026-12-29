local Spend=require("robot/resource_spend")
local Nav=require("wicker_land_navigation")
local EquippedLight=require("wicker_equipped_light")
local Pond=require("wicker_pond_threat")
local Reasons=require("robot/reasons")
local Water={}
local Hazard=require("wicker_route_hazards")
local EXCLUDE={"INLIMBO","FX","NOCLICK"}
local HAZARDS={"frog","mosquito","pond","hostile","tentacle","fire"}
local RADIUS=48

-- Rank irrigation by spendable water. Native fill and pour receipts still
-- compare the physical levels, including any water reserved for fire.
local function farmUses(h,item,automatic)
    local n=item.components.finiteuses:GetUses()
    if automatic and item==h.fireCan and TheWorld.state.issummer then
        return math.max(0,n-require("wicker_flingomatic").POURS)
    end
    return n
end

local function cans(h,automatic)
    local groups,options,seen={},{},{}
    local function rating(v)
        if not v:HasTag("wateringcan") then return end
        local c=v.components
        if v:IsValid() and c.finiteuses and c.wateryprotection and c.fillable and h:available(v)
            and not (c.inventoryitem and c.inventoryitem.islockedinslot) then return farmUses(h,v,automatic)+1 end
    end
    local function add(v,held,ground)
        local value=rating(v)
        if not value or seen[v] then return end
        local owner=v.components.inventoryitem and v.components.inventoryitem.owner
        if owner and not held and not h:available(owner) then return end
        seen[v]=true
        groups[v.prefab]=(groups[v.prefab] or 0)+1
        options[#options+1]={item=v,held=held,ground=ground,rank=held and 1 or ground and 2 or 3,uses=value-1,level=v.components.finiteuses:GetUses()}
    end
    h:eachStock(add)
    local inv=h.actor.components.inventory
    local hand=inv:GetEquippedItem(EQUIPSLOTS.HANDS)
    if hand then add(hand,true) end
    require("wicker_spare_gear").Each(h,rating,function(v) add(v,false,true) end)
    table.sort(options,function(a,b)
        if (a.uses>0)~=(b.uses>0) then return a.uses>0 end
        if a.rank~=b.rank then return a.rank<b.rank end
        if a.uses~=b.uses then return a.uses>b.uses end
        return a.item.GUID<b.item.GUID
    end)
    local selected,blocked,total=nil,nil,0
    for _,entry in ipairs(options) do
        local v=entry.item
        if groups[v.prefab]>h:reserved(v.prefab) then
            if entry.held or inv:CanAcceptCount(v,1)>0 then selected=selected or entry else blocked=blocked or entry end
            total=total+entry.uses*v.components.wateryprotection.addwetness
            groups[v.prefab]=groups[v.prefab]-1
        end
    end
    return selected,total,blocked
end

-- Forest ponds normally use worldsettingstimer. The ChildSpawner getters
-- draw the NEXT random period: reading them would advance the world RNG
-- and say nothing about when the current timer will expire.
local function timerLeft(pond,c,regen)
    if c.useexternaltimer then
        local timer=pond.components.worldsettingstimer
        local key=regen and "ChildSpawner_RegenPeriod" or "ChildSpawner_SpawnPeriod"
        if not timer then return end
        if timer.TimerEnabled and not timer:TimerEnabled(key) then return math.huge end
        return timer:GetTimeLeft(key)
    end
    local t=regen and c.timetonextregen or c.timetonextspawn
    -- Internal spawners update in chunks of five to ten seconds.
    return t and math.max(0,t-(c.task and 10 or 0))
end

local function spawnWindow(pond)
    local c=pond.components.childspawner
    if not c or c.maxchildren==0 or pond.frozen or pond.acidinfused or
        c.childname~="frog" and c.childname~="mosquito" then return math.huge,false end
    if c.spawning and c.queued_spawn and c.childreninside>0 then return 0,true end
    local day=c.childname=="frog"
    local peak=day==TheWorld.state.isday
    local clock=TheWorld.net and TheWorld.net.components.clock
    local spawn=timerLeft(pond,c,false)
    if spawn==math.huge then return math.huge,false end
    local n=c.childreninside or 0
    local outside=c.numchildrenoutside or 0
    local regen=0
    if n==0 then
        regen=(c.regening==false or outside>=(c.maxchildren or math.huge)) and math.huge or timerLeft(pond,c,true) or 0
    end
    local start=clock and clock:GetTimeUntilPhase(day and "day" or "dusk") or 0
    if c.spawning then
        local release=n>0 and (spawn or 0) or regen
        local stop=clock and clock:GetTimeUntilPhase(day and "dusk" or "day")
        if peak and stop and stop>0 and stop<release then
            -- OnIsDay stops the timer; returning children may be ready when
            -- StartSpawning resets it to zero at the next active phase.
            local nextActive=start
            if day and TheWorld.state.time then nextActive=TUNING.TOTAL_DAY_TIME*(1-TheWorld.state.time) end
            if nextActive and nextActive>stop then release=math.max(nextActive,outside>0 and 0 or regen) end
        end
        return release,true
    end
    if TheWorld.state.iswinter then return math.huge,false end
    if not peak then return math.max(start,outside>0 and 0 or regen),false end
    -- A nonstandard spawner without a ticking/reliable timer provides no
    -- positive safe window just because the scene happens to look empty.
    return math.max(n>0 and (spawn or 0) or regen,0),true
end

local function separation(a,b,p)
    local dx,dz=b.x-a.x,b.z-a.z
    local lengthSq=dx*dx+dz*dz
    local t=lengthSq>0 and math.max(0,math.min(1,((p.x-a.x)*dx+(p.z-a.z)*dz)/lengthSq)) or 0
    return (p.x-a.x-t*dx)^2+(p.z-a.z-t*dz)^2
end

-- One scene covers all candidate banks and the short detours. A submitted
-- action obtains a fresh scene, so a frog entering the corridor cancels it.
local function hazards(from,via,to)
    local x=(math.min(from.x,via.x,to.x)+math.max(from.x,via.x,to.x))*.5
    local z=(math.min(from.z,via.z,to.z)+math.max(from.z,via.z,to.z))*.5
    local p=Vector3(x,0,z)
    local radius=math.max(from:Dist(p),via:Dist(p),to:Dist(p))+17+Pond.MaxRange()
    local scene=TheSim:FindEntities(x,0,z,radius,nil,EXCLUDE,HAZARDS)
    scene.reach={}
    return scene
end

local function safeLeg(actor,a,b,elapsed,nearby,pond,atBank,exitRim)
    local dx,dz=b.x-a.x,b.z-a.z
    local length=a:Dist(b)
    if pond and pond:IsValid() then
        -- A clear terrain ray can still cut across the pond's physics body.
        -- Allow an actor already against the edge to move away from it.
        local q=pond:GetPosition()
        local clearance=math.min(a:Dist(q),pond:GetPhysicsRadius(0)+actor:GetPhysicsRadius(0))-.05
        if clearance>0 and separation(a,b,q)<clearance^2 then return false end
    end
    if not Nav.Leg(actor,a,b,true,atBank) then return false end
    local samples=math.max(1,math.ceil(length/3))
    -- Nav.Leg permits a short step out of a ground hole. After FILL the
    -- origin alone can be just inside the spring's collision boundary.
    local exiting=exitRim and a:DistSq(exitRim)<=.55^2 and pond and pond:IsValid()
        and b:DistSq(pond:GetPosition())>a:DistSq(pond:GetPosition())
    for i=exiting and 1 or 0,samples do
        local t=i/samples
        if not Nav.Ground(Vector3(a.x+dx*t,0,a.z+dz*t)) then return false end
    end
    local speed=math.max(.1,actor.components.locomotor:GetRunSpeed())
    for _,v in ipairs(nearby) do
        if Pond.Kind(v) then
            if v~=nearby.ignore and not (nearby.returning and nearby.returning[v]) and Pond.SegmentThreat(v,a,b,elapsed,speed,nearby.reach) then
                if nearby.blockers then nearby.blockers[v]=true end
                nearby.blocker=v
                return false
            end
        elseif v~=actor and v:IsValid() then
            local c=v.components
            local child=c.childspawner
            local range=Pond.Range(v) or 9
            local q=v:GetPosition()
            if separation(a,b,q)<=range^2 then
                if v:HasTag("fire") and not v:HasTag("campfire") or
                    (not c.health or not c.health:IsDead()) and (v:HasTag("tentacle") or
                    v:HasTag("hostile") and c.combat and not require("wicker_brightshade").Frozen(v)
                    and not actor.components.combat:IsAlly(v)) then nearby.blocker=v;return false end
                if child and v~=nearby.waitFor then
                    local release=spawnWindow(v)
                    -- Only count time until we leave this creature's reach;
                    -- later safe walking on the way home is outside this pond.
                    local exit=0
                    if length>.01 then
                        local along=((q.x-a.x)*dx+(q.z-a.z)*dz)/length
                        local perp=(q.x-a.x)^2+(q.z-a.z)^2-along^2
                        exit=math.max(0,math.min(length,along+math.sqrt(math.max(0,range^2-perp))))
                    end
                    if release<=elapsed+exit/speed+1 then nearby.blocker=v;return false end
                end
            end
        end
    end
    return true
end

local function lampLife(v)
    local f=v.components.fueled
    if not f or f:IsEmpty() then return 0 end
    local rate=f.rate*f.rate_modifiers:Get()
    return rate>0 and f.currentfuel/rate or math.huge
end

-- busySlot: the slot the watering can occupies while pouring. A lamp in
-- that slot goes dark the moment the can is equipped, so it cannot light a pour.
local function waterLight(h,seconds,from,outward,back,allowEquip,window,busySlot)
    local actor,state=h.actor,TheWorld.state
    if window and window.daylight>seconds then return true end
    local clock=TheWorld.net and TheWorld.net.components.clock
    local daylight=not window and not TheWorld:HasTag("cave") and not state.isnight
    local untilNight=daylight and clock and clock:GetTimeUntilPhase("night")
    if daylight and (not untilNight or untilNight>seconds) then return true end
    local dark=require("wicker_dark")
    if not window and state.isfullmoon and dark.Moonlit(actor) then return true end
    local inv=actor.components.inventory
    local nightGear=false
    for _,v in pairs(inv.equipslots) do
        if v:HasTag("nightvision") then nightGear=true end
        if dark.Portable[v.prefab] and lampLife(v)>seconds+2 and EquippedLight.Active(actor,v)
            and not (busySlot and v.components.equippable and v.components.equippable.equipslot==busySlot) then return true end
    end
    local vision=actor.components.playervision
    if vision and vision:HasNightVision() and not nightGear then return true end
    local life=seconds+2+(window and window.wait or 0)
    local emitter=dark.FixedLightAt(actor,from,life)
    local function corridor(points,p)
        for _,q in ipairs(points) do
            local n=math.max(1,math.ceil(p:Dist(q)/1.5))
            for i=1,n do
                local t=i/n
                emitter=dark.FixedLightAt(actor,Vector3(p.x+(q.x-p.x)*t,0,p.z+(q.z-p.z)*t),life,emitter)
                if not emitter then return false end
            end
            p=q
        end
        return true
    end
    if emitter and corridor(outward,from) and corridor(back,outward[#outward]) then return true end
    -- Carry the lamp while there is still safe daylight. The live buffered
    -- action will yield for EQUIP before darkness, including on a detour.
    local carry=untilNight and untilNight>8 and dark.Daylight(actor,function() return untilNight end)
    if not allowEquip and not carry then return false end
    local best,score
    h:eachStock(function(v,held)
        local c=v.components
        if not held or not dark.Portable[v.prefab] or not v:IsValid() or not h:available(v) or not c.inventoryitem
            or c.inventoryitem.islockedinslot or not c.equippable or c.equippable:IsRestricted(actor)
            or busySlot and c.equippable.equipslot==busySlot then return end
        local left=lampLife(v)
        if left<=seconds+3 then return end
        local worn=inv:GetEquippedItem(c.equippable.equipslot)
        if worn then
            if worn==v or worn.components.container or worn.components.equippable.preventunequipping or
                worn.components.inventoryitem and (worn.components.inventoryitem.islockedinslot or worn.components.inventoryitem.cangoincontainer==false) then return end
            if state.israining and worn.components.waterproofer and
                worn.components.waterproofer:GetEffectiveness()>(c.waterproofer and c.waterproofer:GetEffectiveness() or 0) then return end
        end
        local keep=h:reserved(v.prefab)
        if keep>0 and (h:counts()[v.prefab] or 0)<=keep then return end
        local priority=(worn and 1 or 0)+(c.equippable.equipslot==EQUIPSLOTS.HANDS and .5 or 0)
        if not best or priority<score or priority==score and v.GUID<best.GUID then best,score=v,priority end
    end)
    if carry and best then return true end
    return best~=nil,best
end

local function length(p,points)
    local d=0
    for _,q in ipairs(points) do d=d+p:Dist(q);p=q end
    return d
end

local function clearPath(actor,p,points,elapsed,scene,pond)
    for _,q in ipairs(points) do
        if not safeLeg(actor,p,q,elapsed,scene,pond) then return false end
        elapsed=elapsed+p:Dist(q)/math.max(.1,actor.components.locomotor:GetRunSpeed())
        p=q
    end
    return true
end

-- Bound each detour to two turns, at most twelve units off the direct line.
-- Try a single corner first, then parallel legs around a wider fence.
local function path(actor,p,q,seconds,scene,pond,detours)
    if safeLeg(actor,p,q,seconds,scene,pond) then return {q} end
    local d=p:Dist(q)
    if not detours or d<1 then return end
    local dx,dz=(q.x-p.x)/d,(q.z-p.z)/d
    local function offset(along,side)
        return Vector3(p.x+dx*along-dz*side,0,p.z+dz*along+dx*side)
    end
    local lead=math.min(3,d*.15)
    for _,side in ipairs({4,-4,8,-8,12,-12}) do
        local one={offset(d*.5,side),q}
        if clearPath(actor,p,one,seconds,scene,pond) then return one end
        local two={offset(lead,side),offset(d-lead,side),q}
        if clearPath(actor,p,two,seconds,scene,pond) then return two end
    end
    local coastal=Nav.Itinerary(actor,p,q)
    if coastal and clearPath(actor,p,coastal,seconds,scene,pond) then return coastal end
end

local function sourceReady(h,v)
    local c=v:IsValid() and v.components
    return c and c.watersource and c.watersource.available and v:HasTag("watersource") and h:available(v)
        and not c.inventoryitem and not v.frozen and not v.acidinfused
end

local function banks(actor,v,tile)
    local p,q=actor:GetPosition(),v:GetPosition()
    local radius=v:GetPhysicsRadius(0)+actor:GetPhysicsRadius(0)+.25
    local direct=p:Dist(q)<=radius and p or nil
    local angle=math.atan2(p.z-q.z,p.x-q.x)
    local points={}
    local function add(a)
        local bank=Vector3(q.x+radius*math.cos(a),0,q.z+radius*math.sin(a))
        for _,old in ipairs(points) do if old:Dist(bank)<.3 then return end end
        points[#points+1]=bank
    end
    if direct then points[1]=direct end
    add(angle)
    add(math.atan2(tile.z-q.z,tile.x-q.x))
    for _,turn in ipairs({1,-1,2,-2,3,-3,4}) do add(angle+turn*math.pi/4) end
    return points
end

local function duration(actor,d,work)
    return d/math.max(.1,actor.components.locomotor:GetRunSpeed())+work
end

-- A spring in a distant work plot is beyond the bank-by-bank planner. Its
-- trip uses walking lengths from her long-range A*; the walk itself follows
-- that route through her normal navigation. Animal ponds stay local, where
-- every bank and leg is checked against their frogs and mosquitoes.
local FAR=56 -- beyond the 48-unit home scan, where the bank planner works
local function routeLength(h,from,to,slot)
    local Route=require("wicker_long_route")
    -- Routes are reused for two minutes, then searched again (terrain,
    -- walls and the field may have changed).
    if not h.waterRoutes or GetTime()-(h.waterRoutesAt or 0)>120 or GetTime()<(h.waterRoutesAt or 0) then
        h.waterRoutes,h.waterRoutesAt={},GetTime()
    end
    local key=slot..":"..math.floor(from.x/16)..":"..math.floor(from.z/16)..">"..math.floor(to.x)..":"..math.floor(to.z)
    local holder=h.waterRoutes[key]
    if not holder then
        holder={}
        h.waterRoutes[key]=holder
    end
    local origin={GetPosition=function() return from end,components=h.actor.components}
    local status=Route.Status(origin,holder,to,Nav.Leg)
    if status=="found" then return Route.Length(holder) end
end
-- A spring's centre can be inside a Brightshade patch even when the
-- opposite bank is usable. Approach a point outside the running margin
-- first. Project the final native FILL onto the actual collision radius.
local function contact(actor,v,from)
    local q=v:GetPosition()
    local d=from:Dist(q)
    -- Locomotor stops .15 outside contact. A projection exactly on
    -- contact can round inside a groundhole after the walk to the bank.
    local radius=v:GetPhysicsRadius(0)+actor:GetPhysicsRadius(0)+.10
    if d<radius-.1 or d>radius+3.5 or d<.01 then return end
    local rim=Vector3(q.x+(from.x-q.x)*radius/d,0,q.z+(from.z-q.z)*radius/d)
    if Hazard.At(rim.x,rim.z,true) or Hazard.At(from.x,from.z,true) then return end
    if safeLeg(actor,from,rim,0,hazards(from,rim,q),v,true) then return rim end
end

local function springBank(h,v)
    local actor=h.actor
    local missed=h.guardedApproaches and h.guardedApproaches[v]
    local avoid=missed and missed.revision==Hazard.Revision() and GetTime()-missed.at<60 and missed.bank
    local q=v:GetPosition()
    local shade=require("wicker_brightshade").Near(q)
    if not shade then return end
    local p=shade:GetPosition()
    local angle=math.atan2(q.z-p.z,q.x-p.x)
    local d=v:GetPhysicsRadius(0)+actor:GetPhysicsRadius(0)+2.5
    for i=0,15 do
        local a=angle+math.ceil(i/2)*(i%2==1 and -1 or 1)*math.pi/8
        local bank=Vector3(q.x+d*math.cos(a),0,q.z+d*math.sin(a))
        if (not avoid or bank:DistSq(avoid)>1) and not Hazard.At(bank.x,bank.z)
            and Nav.Ground(bank) and Nav.Clearance(actor,bank,v)
            and contact(actor,v,bank) then return bank end
    end
end

local function farTrip(h,v,tile,window,bank)
    if v.components.childspawner or window then return end
    local actor=h.actor
    local p,q=actor:GetPosition(),bank or v:GetPosition()
    local out=p:Dist(q)<=FAR and Nav.Leg(actor,p,q,true) and p:Dist(q) or routeLength(h,p,q,"out")
    local back=tile:Dist(q)<=FAR and Nav.Leg(actor,q,tile,true) and tile:Dist(q) or routeLength(h,q,tile,"back")
    if not out or not back then return end
    local seconds=duration(actor,out+back,5)
    local lit,lamp=waterLight(h,seconds,p,{q},{tile},true)
    if not lit then return end
    return {length=out+back,score=seconds,seconds=seconds,lamp=lamp,bank=q,outward={q},back={tile},source=v,far=true,guarded=bank~=nil}
end
Water._FAR=FAR

local function trip(h,v,tile,window,blockers,ignore)
    if not sourceReady(h,v) then return end
    local actor=h.actor
    local p,q=actor:GetPosition(),v:GetPosition()
    if Hazard.At(q.x,q.z) then
        if v.prefab~="hermithotspring" and v.prefab~="hotspring" then return end
        local bank=springBank(h,v)
        if bank then return farTrip(h,v,tile,window,bank) end
        return
    end
    if p:Dist(q)>FAR or tile:Dist(q)>FAR then return farTrip(h,v,tile,window) end
    local shores=banks(actor,v,tile)
    local release,peak=spawnWindow(v)
    local earliest=duration(actor,math.max(0,p:Dist(q)-actor:GetPhysicsRadius(0)-v:GetPhysicsRadius(0)-.25),2)
    local wait=window and window.wait
    local fight=ignore and 8 or 0
    if not wait and release<=earliest+fight then return end
    if wait and not waterLight(h,wait,p,{p},{},true) then return end
    if not waterLight(h,earliest,p,{p},{},true,window) then return end
    local scene=hazards(p,q,tile)
    scene.blockers,scene.ignore=blockers,ignore
    if ignore and (not safeLeg(actor,p,ignore:GetPosition(),0,scene)
        or not waterLight(h,duration(actor,p:Dist(ignore:GetPosition()),fight),p,{ignore:GetPosition()},{},false)) then return end
    if window then
        -- A future plan may park the farm but can never dispatch FILL. Only
        -- forecast returns for this pond's own unengaged children sent home
        -- by pond.OnIsDay. A living stray remains a route hazard.
        if not safeLeg(actor,p,p,0,scene) then return end
        scene.returning={}
        for _,animal in pairs(v.components.childspawner.childrenoutside or {}) do
            local c=animal.components
            if animal:IsValid() and c.homeseeker and c.homeseeker.home==v and not animal.override_stay_out
                and not (c.combat and c.combat.target or c.follower and c.follower.leader) then scene.returning[animal]=true end
        end
    end
    scene.waitFor=wait and v or nil
    local start=wait or fight
    if not safeLeg(actor,p,p,start,scene) or not safeLeg(actor,tile,tile,start,scene) then return end
    for pass=1,2 do
        local best
        for i,bank in ipairs(shores) do
            if safeLeg(actor,bank,bank,start,scene) then
                local outward=path(actor,p,bank,start,scene,v,pass==2)
                local filledAt=outward and start+duration(actor,length(p,outward),4)
                local back=outward and path(actor,bank,tile,filledAt,scene,v,pass==2)
                if back then
                    local d=length(p,outward)+length(bank,back)
                    local travel=duration(actor,d,5)
                    local seconds=start+travel
                    local lit,lamp=waterLight(h,travel+fight,p,outward,back,true,window)
                    if (not window or travel<window.quiet) and (not best or d<best.length) and lit
                        and clearPath(actor,p,outward,start,scene,v) and clearPath(actor,bank,back,filledAt,scene,v) then
                        -- A known safe active pond remains competitive. Give a
                        -- quieter shore a modest preference at comparable ETA.
                        local risk=not wait and peak and (2+math.max(0,8-(release-filledAt))) or 0
                        best={length=d,score=seconds+risk,seconds=seconds,wait=wait,lamp=lamp,bank=bank,outward=outward,back=back,source=v,alternate=i~=1}
                        if i==1 and pass==1 then return best end
                    end
                end
            end
        end
        if best then return best end
    end
end

local function springInRange(home,v)
    return (v.prefab=="hotspring" or v.prefab=="hermithotspring")
        and require("wicker_home_range").Contains(home,v:GetPosition(),RADIUS)
end

local function sources(h)
    if not h.materialHome then return h.nearby or {} end
    -- House:observe replaces the scene on each scan. Only cache discovery,
    -- never the safety, child-spawn state or reachability of an individual pond.
    if h.waterScene~=h.nearby or h.waterHome~=h.materialHome or not h.waterSources then
        local p=h.materialHome
        -- Work plots the player added count as home: a spring inside one
        -- is a water source however far it lies.
        h.waterSources=require("wicker_home_range").Entities(p,RADIUS,EXCLUDE,{"watersource"})
        h.waterScene,h.waterHome=h.nearby,p
    end
    return h.waterSources
end

-- Use the home scan, never the actor's distance from a distant spring.
-- Both springs expose the native watersource component when filled. A
-- spring within reach of home, or inside a work plot the player added,
-- keeps winter watering on; otherwise she skips watering in winter.
function Water.NearbySpring(h)
    local home=h.materialHome
    if not home then return false end
    for _,v in ipairs(sources(h)) do
        if sourceReady(h,v) and springInRange(home,v) then return true end
    end
    return false
end

local function quietWindow(clock,child)
    local state=TheWorld.state
    local frog=child=="frog"
    if not (frog and state.isday or child=="mosquito" and not state.isday) then return end
    local phase=frog and "dusk" or "day"
    local wait=clock:GetTimeUntilPhase(phase)
    if wait<=0 then return end
    -- OnSave is a read-only snapshot of the native clock's current segment
    -- configuration, including permanent night and zero-length dusk.
    local segs=clock.OnSave and clock:OnSave().segs
    local quiet,light
    if segs then
        quiet=(frog and segs.dusk+segs.night or segs.day)*TUNING.SEG_TIME
        light=(frog and segs.dusk or segs.day+segs.dusk)*TUNING.SEG_TIME
        if quiet<=1 then return end
    else
        quiet=math.huge
        light=math.max(0,clock:GetTimeUntilPhase("night")-wait)
    end
    return {wait=wait+1,quiet=quiet-1,daylight=not TheWorld:HasTag("cave") and light-1 or 0}
end

local function computeSource(h,tile,deadline)
    local best,course,later
    local blocked,alternatives={},{}
    local limit=deadline or math.huge
    local goal=tile
    for _,v in ipairs(sources(h)) do
        if v.components.watersource then
            goal=goal or h.actor:GetPosition()
            local walls=h.actor.components.combat and {} or nil
            local plan=trip(h,v,goal,nil,walls)
            if plan then
                alternatives[#alternatives+1]=plan
                local onTime,previous=plan.seconds<=limit,course and course.seconds<=limit
                if not course or onTime and not previous or onTime==previous and
                    (plan.score<course.score or plan.score==course.score and v.GUID<best.GUID) then best,course=v,plan end
            elseif sourceReady(h,v) then
                if walls and next(walls) then blocked[#blocked+1]={source=v,animals=walls} end
                local c=v.components.childspawner
                local clock=TheWorld.net and TheWorld.net.components.clock
                local window=c and clock and quietWindow(clock,c.childname)
                if window and (not later or window.wait<later.seconds) then
                    local future=trip(h,v,goal,window)
                    if future and (not later or future.seconds<later.seconds) then later=future end
                end
            end
        end
    end
    return best,course,later,blocked,alternatives
end

-- Trip planning walks every bank of every pond. Callers in one frame (the
-- farm ranker, the can fetch and the pour) ask for the same goal repeatedly;
-- within a frame and stock version the answer cannot change. Hand out copies
-- of the plans because the pour step annotates its own.
local Perception=require("robot/perception")
local sourceFrame
local function copyPlan(t)
    if type(t)~="table" then return t end
    local c={}
    for k,v in pairs(t) do c[k]=v end
    return c
end
local function goalKey(tile,deadline)
    local where=tile and (math.floor(tile.x*16+.5)..":"..math.floor(tile.z*16+.5)) or "here"
    return where..":"..tostring(deadline)
end
function Water.Source(h,tile,deadline)
    local now,version=GetTime(),Perception.Version()
    local f=sourceFrame
    if not f or f.time~=now or f.version~=version or f.house~=h then
        f={time=now,version=version,house=h,rows={}}
        sourceFrame=f
    end
    local key=goalKey(tile,deadline)
    local row=f.rows[key]
    if not row then
        row={computeSource(h,tile,deadline)}
        f.rows[key]=row
    end
    return row[1],copyPlan(row[2]),copyPlan(row[3]),row[4],row[5]
end

-- Ice is a winter-only stock water source, for when the ponds are frozen or
-- their banks are unsafe. Only spend units above the team's reserve.
local function spareIce(h)
    if not TheWorld.state.iswinter then return end
    local units,chosen,carried=0,nil,false
    h:eachStock(function(v,held)
        local source=v.components.watersource
        if v.prefab=="ice" and v:IsValid() and source and source.available and v:HasTag("watersource") and h:available(v) then
            units=units+(v.components.stackable and v.components.stackable:StackSize() or 1)
            if not chosen or held and not carried then chosen,carried=v,held end
        end
    end)
    local free=units-Spend.Hold(h,"ice")
    if chosen and free>0 then return chosen,carried,free end
end

local function gearIntent(v,target,left,seconds)
    local available=left and left<math.huge and math.max(0,left-seconds) or nil
    return {kind="pond",source=v,threat=target,seconds=available,releaseIn=v and spawnWindow(v),tripSeconds=seconds}
end

local function clearChoice(h,tile,blocked,left,only,allowGear,geometryOnly)
    if not blocked or #blocked==0 then return end
    local best
    local attempts=0
    for _,row in ipairs(blocked) do
        for animal in pairs(row.animals) do
            if (not only or only==animal) and Pond.Solo(h.actor,animal) then
                attempts=attempts+1
                if attempts>4 then return best end
                -- Try the same trip with only this actual animal removed. Every
                -- other creature, incoming spawn, fire, fence and light still counts.
                local candidate=row.pour and row.pour(animal) or not row.pour and trip(h,row.source,tile,nil,nil,animal)
                if candidate and (not best or candidate.score<best.score) then
                    local intent={kind="clear_pond",allowed=function()return Pond.Solo(h.actor,animal) end}
                    local kit=gearIntent(row.source,animal,left,candidate.seconds)
                    local fight=geometryOnly or require("wicker_combat").Assess(h,animal,intent)
                    if fight or allowGear and require("wicker_village_gear").Anticipate(h,kit) then
                        candidate.target,candidate.gear=animal,kit
                        best=candidate
                    end
                end
            end
        end
    end
    return best
end

function Water.Supplies(h)
    local can,water,blocked=cans(h,true)
    local filled=water>0
    local ice,_,units=spareIce(h)
    local tool=can or blocked
    if ice and tool then
        water=water+units*(ice.components.watersource.override_fill_uses or 1)*tool.item.components.wateryprotection.addwetness
    end
    local source,_,later,blocked=Water.Source(h)
    local possible=not filled and not source and not later and not ice and can and #blocked>0
        and clearChoice(h,h.actor:GetPosition(),blocked,nil,nil,true)
    return {can=tool~=nil,filled=filled,water=water,refill=source~=nil or possible~=nil and possible~=false,pondSoon=later~=nil,ice=ice~=nil}
end

local function growthRemaining(tile)
    local left=math.huge
    local map=TheWorld.Map
    if map.GetEntitiesOnTileAtPoint then
        for _,v in ipairs(map:GetEntitiesOnTileAtPoint(tile:Get())) do
            local grow=v:IsValid() and v.plant_def and v.components.growable
            if grow and grow.targettime and not v:HasTag("pickable") and not v:HasTag("farm_plant_killjoy") then
                left=math.min(left,grow.targettime-GetTime())
            end
        end
    end
    return left
end

-- A pond she can reach now always wins: it fills the whole can in one trip,
-- while each piece of ice adds a single use. Ice covers a frozen or unsafe
-- pond, or a growth stage due before the next safe window opens.
local function chooseWater(h,tile,course,later,left)
    if course then return end
    local ice,held=spareIce(h)
    if not later then return ice end
    local eta=later.seconds+2
    if ice and eta>left then
        local actor=h.actor
        local p=actor:GetPosition()
        local owner=ice.components.inventoryitem and ice.components.inventoryitem.owner
        local pickup=held and p or owner and owner:GetPosition() or ice:GetPosition()
        local seconds=duration(actor,p:Dist(pickup)+pickup:Dist(tile),held and 2 or 4)
        if seconds<left then return ice end
    end
    return nil,later
end

local function clearance(h,tile,course,ice,wait,blocked,left,only,geometryOnly)
    if course or ice or wait and wait.wait<=15 and wait.seconds<=left then return end
    local plan=clearChoice(h,tile,blocked,left,only,true,geometryOnly)
    if plan and (not wait or plan.seconds+3<wait.seconds) then return plan end
end

function Water.RefillWindow(h,tile,deadline)
    local _,course,later,blocked=Water.Source(h,tile,deadline)
    local left=deadline or math.huge
    local ice,wait=chooseWater(h,tile,course,later,left)
    if clearance(h,tile,course,ice,wait,blocked,left) then return true end
    return (ice or course)~=nil and not wait,wait
end

-- The farm ranker only needs to know whether a refill is plausible in time.
-- Reuse that answer for two seconds per tile and absolute deadline. Every
-- trip the actor takes is planned and checked again with Water.Source.
local HINT_TTL=2
function Water.RefillHint(h,tile,deadline)
    local now=GetTime()
    local due=deadline and deadline<math.huge and math.floor(now+deadline+.5) or "none"
    local key=math.floor(tile.x+.5)..":"..math.floor(tile.z+.5)..":"..tostring(due)
    local hints=h.refillHints
    if not hints or hints.time>now or now-hints.time>=HINT_TTL then
        hints={time=now,rows={}}
        h.refillHints=hints
    end
    local row=hints.rows[key]
    if not row then
        local ready,wait=Water.RefillWindow(h,tile,deadline)
        row={ready=ready,wait=wait,time=now}
        hints.rows[key]=row
    end
    local wait=row.wait
    if wait and now>row.time then
        wait=copyPlan(wait)
        local age=now-row.time
        wait.wait=wait.wait and math.max(0,wait.wait-age)
        wait.seconds=wait.seconds and math.max(0,wait.seconds-age)
    end
    return row.ready,wait
end

local function remaining(pos,points)
    local i=1
    while i<#points and pos:Dist(points[i])<.75 do i=i+1 end
    local rest={}
    for j=i,#points do rest[#rest+1]=points[j] end
    return rest
end

local function stillSafe(h,source,tile,outward,back,allowEquip,far)
    local actor=h.actor
    local p=actor:GetPosition()
    local bank=outward[#outward]
    local seconds=duration(actor,length(p,outward)+length(bank,back),5)
    if not sourceReady(h,source) then return Reasons.Say("water_source_unavailable",{source=source}) end
    -- A far trip walks her long route; only the light is checked here.
    if far then
        local lit,lamp=waterLight(h,seconds,p,outward,back,allowEquip)
        if not lit then Reasons.Say("trip_light",{seconds=seconds,source=source}) end
        return lit,lamp
    end
    local scene=hazards(p,source:GetPosition(),tile)
    if not clearPath(actor,p,outward,0,scene,source) then return Reasons.Else("way_to_bank_blocked",{blocker=scene.blocker,source=source,x=bank.x,z=bank.z}) end
    if not clearPath(actor,bank,back,duration(actor,length(p,outward),4),scene,source) then
        return Reasons.Else("way_back_blocked",{blocker=scene.blocker,source=source,x=tile.x,z=tile.z})
    end
    local lit,lamp=waterLight(h,seconds,p,outward,back,allowEquip)
    if not lit then Reasons.Say("trip_light",{seconds=seconds,source=source,lamp=lamp or nil}) end
    return lit,lamp
end

local function walk(h,label,point,valid,source)
    if not valid() then return false end
    local act=BufferedAction(h.actor,nil,ACTIONS.WALKTO,nil,point)
    -- WALKTO has no native target. Keep the source through detours so
    -- that a definitive refusal releases this trip for a fresh survey.
    act.wickerStep,act.validfn,act.wickerRouteSource=label,valid,source
    h.submit(act)
    return true
end

local function pourPath(h,tile,can,blockers,ignore)
    local actor=h.actor
    local busy=can and can.components.equippable and can.components.equippable.equipslot
    local p=actor:GetPosition()
    local scene=hazards(p,tile,tile)
    scene.blockers,scene.ignore=blockers,ignore
    local delay=ignore and 8 or 0
    if ignore and (not safeLeg(actor,p,ignore:GetPosition(),0,scene)
        or not waterLight(h,duration(actor,p:Dist(ignore:GetPosition()),delay),p,{ignore:GetPosition()},{},false,nil,busy)) then return end
    local memo=h.waterReturn
    if p:Dist(tile)>FAR then
        -- Back from a far spring: her long route leads to the field.
        local seconds=duration(actor,p:Dist(tile)*1.5,2)
        local lit,lamp=waterLight(h,seconds,p,{tile},{},true,nil,busy)
        if lit then return {tile},memo and memo.pond,lamp end
        return
    end
    if memo and memo.item==can and memo.tile:Dist(tile)<.1 then
        local rest=remaining(p,memo.points)
        local seconds=duration(actor,length(p,rest),2)+delay
        local lit,lamp=waterLight(h,seconds,p,rest,{},true,nil,busy)
        if lit and clearPath(actor,p,rest,delay,scene,memo.pond) then return rest,memo.pond,lamp end
    end
    local seconds=duration(actor,p:Dist(tile),2)
    local points=path(actor,p,tile,delay,scene,nil,true)
    if points then
        seconds=duration(actor,length(p,points),2)+delay
        local lit,lamp=waterLight(h,seconds,p,points,{},true,nil,busy)
        if lit and clearPath(actor,p,points,delay,scene) then return points,nil,lamp end
    end
end

local function pourClear(h,tile,item,only,geometryOnly)
    if not h.actor.components.combat then return end
    local blocked={}
    if pourPath(h,tile,item,blocked) or not next(blocked) then return end
    local row={source=h.waterReturn and h.waterReturn.pond,animals=blocked}
    row.pour=function(ignore)
        local points,pond= pourPath(h,tile,item,nil,ignore)
        if points then
            local seconds=duration(h.actor,length(h.actor:GetPosition(),points),10)
            return {source=pond,score=seconds,seconds=seconds}
        end
    end
    return clearChoice(h,tile,{row},growthRemaining(tile),only,false,geometryOnly)
end

-- A living target is authorization only while the original, observed plant
-- still needs water and no safe immediate alternative has opened.
function Water.Intent(h,animal)
    local goal=h.waterGoal
    if not goal or not animal then return end
    local function allowed()
        if h.waterGoal~=goal or not goal.needed() or not Pond.Solo(h.actor,animal) then return false end
        if goal.home and (not h.materialHome or h.materialHome:DistSq(goal.home)>1) then return false end
        local can=cans(h,goal.autonomous)
        if not can then return false end
        -- The brain's approach guard and Combat's attack guard may validate
        -- the same buffered action more than once during one simulation tick.
        local tick=GetTick and GetTick()
        local prior=goal.validation
        if tick and prior and prior.tick==tick and prior.target==animal and prior.can==can.item and prior.uses==can.uses then
            return prior.ok
        end
        local plan
        if can.uses>0 then plan=pourClear(h,goal.tile,can.item,animal,true)
        else
            local left=growthRemaining(goal.tile)
            local _,course,later,blocked=Water.Source(h,goal.tile,left)
            local ice,wait=chooseWater(h,goal.tile,course,later,left)
            plan=clearance(h,goal.tile,course,ice,wait,blocked,left,animal,true)
        end
        if tick then goal.validation={tick=tick,target=animal,can=can.item,uses=can.uses,ok=plan~=nil} end
        return plan~=nil
    end
    if allowed() then return {kind="clear_pond",allowed=allowed} end
end

local function engage(h,plan,needed)
    local function stillBlocked() return needed() and Water.Intent(h,plan.target)~=nil end
    local gear=require("wicker_village_gear")
    if plan.gear.source and gear.Prepare(h,plan.gear,stillBlocked) then return true end
    local intent=Water.Intent(h,plan.target)
    if intent then return require("wicker_combat").Encounter(h,plan.target,intent) end
    return false
end

local function trace(goal,phase,detail)
    if goal and goal.spring then
        print(string.format("[Wickerbot] SPRING_TRIP %s source=%s tile=%.0f,%.0f %s",
            phase,goal.spring.prefab,goal.tile.x,goal.tile.z,detail or ""))
    end
end

function Water.CancelSpring(h,reason)
    if not (h.waterGoal and h.waterGoal.spring) then return end
    trace(h.waterGoal,"cancelled","reason="..reason)
    h.waterGoal,h.waterOutbound,h.waterReturn,h.waterRim=nil,nil,nil,nil
end

-- FOLLOW_COAST and FIND_ROUTE finish a walk, not the FILL they replaced.
-- Validate the existing trip without asking the route finder to plan a
-- second round trip from the actor's new position on the bank.
function Water.SpringTrip(h,home)
    local goal=h.waterGoal
    if not goal or not goal.spring then return end
    local out,back=h.waterOutbound,h.waterReturn
    local leg=out or back
    local can=cans(h,true)
    if not home or not goal.home or home:DistSq(goal.home)>1 then
        Water.CancelSpring(h,"home changed")
    elseif not leg or leg.tile:DistSq(goal.tile)>.01 then
        Water.CancelSpring(h,"watering target changed")
    elseif not can or not can.held or (out and (out.can~=can.item or can.uses>0))
        or (not out and (back.item~=can.item or can.uses<=0)) then
        Water.CancelSpring(h,"watering can changed")
    elseif out and (out.source~=goal.spring or not sourceReady(h,out.source) or not springInRange(home,out.source)) then
        Water.CancelSpring(h,"spring unavailable or outside home")
    elseif not goal.needed() then
        Water.CancelSpring(h,"irrigation no longer needed")
    else
        return goal.tile
    end
end

local function work(h,tile,needed,onWatered,autonomous)
    local can,_,blocked=cans(h,autonomous)
    if not can and blocked then h:needRoom(blocked.item); return false end
    local source,course,later,ice,heldIce,animals,clear
    -- Filling from ice keeps going until the can is full or the spare ice
    -- runs out, so one fetch serves many tiles.
    if can and can.held and h.iceTopUp==can.item and can.uses>0 then
        local f=can.item.components.finiteuses
        if f:GetUses()<f.total then ice,heldIce=spareIce(h) end
    end
    if not ice then h.iceTopUp=nil end
    if not ice and (not can or can.uses<=0) then
        local deadline=growthRemaining(tile)
        local memo=h.waterOutbound
        if can and memo and memo.can==can.item and memo.tile:Dist(tile)<.1 then
            local rest=remaining(h.actor:GetPosition(),memo.outward)
            local safe,lamp=stillSafe(h,memo.source,tile,rest,memo.back,true,memo.far)
            if safe then
                memo.outward,memo.lamp=rest,lamp
                memo.seconds=duration(h.actor,length(h.actor:GetPosition(),rest)+length(memo.bank,memo.back),5)
                source,course=memo.source,memo
            end
        end
        if h.waterGoal.spring then
            if not source then return false,"spring route no longer safe" end
        elseif not source or course.seconds>deadline then
            local alternatives
            source,course,later,animals,alternatives=Water.Source(h,tile,deadline)
            if can and course and h.context and h.context.world and alternatives then
                local chosen,status=require("robot/field").Refill(h,h.context,can,tile,alternatives,deadline)
                if not chosen then return status=="budget" and "continue" or false,"rechecking irrigation route" end
                source,course=chosen.source,copyPlan(chosen)
            end
        end
        local wait
        ice,wait=chooseWater(h,tile,course,later,deadline)
        if can then clear=clearance(h,tile,course,ice,wait,animals,deadline) end
        if clear and can.held then return engage(h,clear,needed) end
        if wait and not clear then
            return false,"recheck pond after the "..(wait.source.components.childspawner.childname=="frog" and "day" or "night")
                .." spawning period",math.min(15,wait.wait),"farm_water"
        end
        if ice then
            source=nil
            local _,held=spareIce(h)
            heldIce=held
        end
        if not source and not ice and not clear then return false end
    end
    if not can then
        return h:craft("wateringcan",function()
            if not needed() then return false end
            local owned,_,needsSpace=cans(h,autonomous)
            return not owned and not needsSpace and (Water.Source(h,tile)~=nil or spareIce(h)~=nil)
        end)
    end
    local item=can.item
    local function stillChosen()
        if not needed() then return Reasons.Else("water_not_needed",{x=tile.x,z=tile.z}) end
        if not item:IsValid() then return Reasons.Say("item_gone") end
        local best=cans(h,autonomous)
        if not best or best.item~=item then Reasons.Say("other_can_chosen",{can=item,other=best and best.item}) end
        return best and best.item==item
    end
    if not can.held then
        -- This runs as a validfn every frame while fetching an empty can.
        -- Re-plan the pond trip at most once a second; the trip is planned
        -- and checked again in full before the actor leaves for the pond.
        local refillAt,refillOK=-1,false
        local function needCan()
            if not stillChosen() then return false end
            if farmUses(h,item,autonomous)>0 then return true end
            local now=GetTime()
            if now-refillAt>=1 or now<refillAt then
                refillAt,refillOK=now,Water.RefillWindow(h,tile,growthRemaining(tile)) and true or false
            end
            if not refillOK then return Reasons.Say("no_safe_refill_trip",{time_left=growthRemaining(tile)}) end
            return refillOK
        end
        if can.ground then return require("wicker_spare_gear").Work(h,item,needCan,"PICK_UP_WATERING_CAN") end
        local _,owned=h.actor.components.inventory:Has(item.prefab,1)
        return h:fetch(item.prefab,owned+1,needCan,function(v) return v==item end)
    end
    if source then
        local actor=h.actor
        if actor.components.combat and source.components.childspawner then
            local kit=gearIntent(source,nil,growthRemaining(tile),course.seconds)
            local gear=require("wicker_village_gear")
            if gear.Anticipate(h,kit) and gear.Prepare(h,kit,function()
                if not stillChosen() or farmUses(h,item,autonomous)~=0 then return false end
                local _,_,_,_,alternatives=Water.Source(h,tile)
                for _,plan in ipairs(alternatives or {}) do if plan.source==source then return true end end
                return false
            end) then return true end
        end
        course.tile,course.can=tile,item
        h.waterOutbound,h.waterReturn=course,nil
        if autonomous and not h.waterGoal.spring and springInRange(h.materialHome,source) then
            h.waterGoal.spring=source
            trace(h.waterGoal,"depart")
        end
        local outward=course.outward
        if course.lamp then
            local lamp=course.lamp
            return require("wicker_light_control").Equip(h,lamp,source,tile,function()
                if not stillChosen() or farmUses(h,item,autonomous)>0 then return false end
                local safe,selected=stillSafe(h,source,tile,outward,course.back,true,course.far)
                return safe and selected==lamp
            end,"EQUIP_POND_LIGHT")
        end
        local function safeFill()
            if not stillChosen() then return false end
            if can.level~=item.components.finiteuses:GetUses() then
                return Reasons.Say("can_level_changed",{before=can.level,now=item.components.finiteuses:GetUses()})
            end
            return stillSafe(h,source,tile,outward,course.back,nil,course.far)
        end
        if #outward>1 or (course.alternate or course.guarded) and actor:GetPosition():Dist(course.bank)>.75 then
            return walk(h,"WATER_TO_BANK",outward[1],safeFill,source)
        end
        local rim
        if course.guarded then
            rim=contact(actor,source,actor:GetPosition())
            if not rim then h.waterOutbound=nil;return false end
        end
        local acted=h:action(source,ACTIONS.FILL,item,function()
            if not sourceReady(h,source) or not stillChosen() or can.level~=item.components.finiteuses:GetUses() then return false end
            -- FILL approaches the target from the actor's current position.
            -- A later detour on paper cannot validate this direct approach.
            local p,q=actor:GetPosition(),source:GetPosition()
            if rim then
                -- While the native long action settles the body may have
                -- crossed the projected contact point by a fraction of a
                -- unit. Validate the actual stop, not a second approach.
                if p:DistSq(rim)<=.55^2 and p:DistSq(q)<=rim:DistSq(q) then
                    if Hazard.At(rim.x,rim.z,true) or Hazard.At(p.x,p.z,"contact") then return false end
                elseif not contact(actor,source,p) then return false end
            end
            local d=p:Dist(q)
            local r=source:GetPhysicsRadius(0)+actor:GetPhysicsRadius(0)+.25
            local near=d<=r and p or Vector3(q.x+(p.x-q.x)*r/d,0,q.z+(p.z-q.z)*r/d)
            return stillSafe(h,source,tile,{near},course.back,nil,course.far)
        end,function()
            if not item:IsValid() or item.components.finiteuses:GetUses()<=can.level then return false end
            h.waterOutbound=nil
            h.waterReturn={tile=tile,item=item,pond=source,points=course.back,far=course.far,bank=course.guarded and course.bank,rim=rim}
            trace(h.waterGoal,"filled","uses="..item.components.finiteuses:GetUses())
            return true
        end,"FILL_WATERING_CAN",rim)
        if acted and rim then h.waterRim={point=rim,untilTime=GetTime()+6} end
        return acted
    end
    if ice then
        local uses=item.components.finiteuses
        local fill=ice.components.watersource.override_fill_uses or 1
        local function iceNeeded()
            if not stillChosen() or uses:GetUses()>=uses.total or spareIce(h)~=ice then return false end
            if uses:GetUses()>0 then return h.iceTopUp==item end
            local left=growthRemaining(tile)
            local _,current,soon=Water.Source(h,tile,left)
            return chooseWater(h,tile,current,soon,left)==ice
        end
        if not heldIce then
            local _,owned=h.actor.components.inventory:Has("ice",1)
            local _,_,free=spareIce(h)
            local want=math.max(1,math.min(free or 1,math.ceil((uses.total-uses:GetUses())/fill)))
            return h:fetch("ice",owned+want,iceNeeded,function(v) return v==ice end)
        end
        local _,before=h.actor.components.inventory:Has("ice",1)
        return h:action(item,ACTIONS.FILL,ice,iceNeeded,function()
            local _,after=h.actor.components.inventory:Has("ice",1)
            if not (item:IsValid() and uses:GetUses()>0 and after<before) then return false end
            h.iceTopUp=uses:GetUses()<uses.total and spareIce(h)~=nil and item or nil
            return true
        end,"FILL_CAN_FROM_ICE")
    end
    local uses=item.components.finiteuses:GetUses()
    local actor=h.actor
    local filled=h.waterReturn
    if filled and filled.item==item and filled.bank and actor:GetPosition():DistSq(filled.bank)>.75^2
        and actor:GetPosition():DistSq(filled.bank)<4^2 then
        return walk(h,"WATER_TO_FIELD",filled.bank,function()
            local p=actor:GetPosition()
            return stillChosen() and farmUses(h,item,autonomous)>0
                and safeLeg(actor,p,filled.bank,0,hazards(p,filled.bank,filled.bank),filled.pond,nil,filled.rim)
                and waterLight(h,3,p,{filled.bank},{},false)
        end)
    end
    local back,pond,lamp=pourPath(h,tile,item)
    if not back then
        local plan=pourClear(h,tile,item)
        return plan and engage(h,plan,needed) or false
    end
    h.waterReturn={tile=tile,item=item,pond=pond,points=back}
    if lamp then
        return require("wicker_light_control").Equip(h,lamp,nil,tile,function()
            if not stillChosen() or farmUses(h,item,autonomous)<=0 then return false end
            local _,_,selected=pourPath(h,tile,item)
            return selected==lamp
        end,"EQUIP_FIELD_LIGHT")
    end
    -- Keep the route chosen for this leg until the next waypoint. Crossing
    -- FAR during a detour doesn't turn the direct line into the walked path.
    -- The actuator still checks the actual leg and hazards while moving.
    local longLeg=actor:GetPosition():Dist(tile)>FAR
    local function safePour()
        if not stillChosen() then return false end
        if farmUses(h,item,autonomous)<=0 then return Reasons.Say("can_empty",{can=item}) end
        local p=actor:GetPosition()
        local seconds=duration(actor,length(p,back),2)
        if not waterLight(h,seconds,p,back,{},false,nil,item.components.equippable and item.components.equippable.equipslot) then
            return Reasons.Say("trip_light",{seconds=seconds,x=tile.x,z=tile.z})
        end
        if longLeg then return true end
        local scene=hazards(p,tile,tile)
        return clearPath(actor,p,back,0,scene,pond)
            or Reasons.Else("way_to_field_blocked",{blocker=scene.blocker,x=tile.x,z=tile.z})
    end
    if #back>1 or longLeg and not Nav.Leg(actor,actor:GetPosition(),tile,true) then
        return walk(h,"WATER_TO_FIELD",back[1],safePour)
    end
    return h:point(tile,item,ACTIONS.POUR_WATER_GROUNDTILE,safePour,function()
        if not item:IsValid() then return false end
        local spent=uses-item.components.finiteuses:GetUses()
        if spent<=0 or not TheWorld.components.farming_manager:IsSoilMoistAtPoint(tile:Get()) then return false end
        trace(h.waterGoal,"watered","spent="..spent)
        h.waterReturn,h.waterGoal=nil,nil
        if onWatered then onWatered(spent) end
        return true
    end,"WATER_TILE")
end

function Water.Work(h,tile,needed,onWatered,autonomous)
    if not needed() then
        Water.CancelSpring(h,"irrigation no longer needed")
        h.waterGoal=nil
        return false
    end
    local prior=h.waterGoal
    if prior and prior.spring and (prior.tile:DistSq(tile)>.01 or not autonomous) then
        Water.CancelSpring(h,"watering target changed")
    end
    if not h.waterGoal or h.waterGoal.tile:DistSq(tile)>.01 then h.waterGoal={tile=tile,home=h.materialHome} end
    h.waterGoal.needed=needed
    h.waterGoal.autonomous=autonomous
    local acted,reason,delay,key=work(h,tile,needed,onWatered,autonomous)
    if not acted then Water.CancelSpring(h,reason or "no safe native action") end
    return acted,reason,delay,key
end

return Water
