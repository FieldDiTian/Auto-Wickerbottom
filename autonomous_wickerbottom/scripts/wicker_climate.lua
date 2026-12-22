local Reasons=require("robot/reasons")
local Forage=require("wicker_field_safety")
local Knowledge=require("wicker_knowledge")
local Hunger=require("robot/homeostasis").Hunger
local Climate={}
local heaters={hot={coldfire=true,coldfirepit=true,staffcoldlight=true},cold={campfire=true,firepit=true,stafflight=true,dragonflyfurnace=true}}
local lamps=setmetatable({},{__index=function(_,prefab) return require("wicker_light_gear").IsPrefab(prefab) end})
local reserveDegrees=3
local localHorizon=24
local summerGearSight=60

local function life(actor,item)
    local c=item.components
    local f=c.fueled
    local left=math.huge
    if f then
        if f:IsEmpty() then return 0 end
        local rate=f.rate*f.rate_modifiers:Get()
        if rate>0 then left=f.currentfuel/rate end
    end
    local p=c.perishable
    if p and p.perishremainingtime then
        local rate=require("wicker_perish").PerishRate(actor,item)
        if rate>0 then left=math.min(left,p.perishremainingtime/rate) end
    end
    return left
end

local function insulation(item,season)
    local ins=item and item.components.insulator
    if ins and ins:IsType(season) then return ins:GetInsulation() end
    return 0
end

local function reference(temp,hot)
    return hot and temp.overheattemp-reserveDegrees or reserveDegrees
end

function Climate.NeedsCover(h,item)
    local a=h.actor
    local t=a.components.temperature
    if not t or not t.overheattemp or not GetTemperatureAtXZ or not item.components.insulator
        or not item.components.insulator:IsType(SEASONS.SUMMER) then return false end
    local p=a:GetPosition()
    local outside=GetTemperatureAtXZ(p.x,p.z)
    if outside>=reference(t,true) or TheWorld.state.issummer and TheWorld.state.isday
        and outside>t:GetCurrent() and t:GetCurrent()>=t.overheattemp-20 then return true end
    local trip=h.climateCover
    return trip and trip.item==item and trip.untilTime>GetTime() and (not trip.entity or trip.entity:IsValid())
end

-- Forecast away from the current campfire or tree. Use the stock rate cap
-- for worn insulation, splitting the trip whenever a garment or stone expires.
-- Positive/negative carried heat represents a temporary change in equilibrium.
local function projected(a,ambient,hot,seconds,exposure,removed)
    local c=a.components
    local temperature=c.temperature
    local season=hot and SEASONS.SUMMER or SEASONS.WINTER
    local winter,summer=temperature:GetInsulation()
    local ins=(hot and summer or winter)-insulation(removed,season)
    if hot then
        if temperature.sheltered then ins=ins-temperature.shelterinsulation end
        if not TheWorld:HasTag("cave") then
            if TheWorld.state.isdusk then ins=ins-TUNING.DUSK_INSULATION_BONUS
            elseif TheWorld.state.isnight then ins=ins-TUNING.NIGHT_INSULATION_BONUS end
        end
    end
    local equipment,changes={},{}
    local function add(untilTime,insulationLoss,heat,weight)
        if untilTime<=0 then return end
        equipment[#equipment+1]={untilTime=untilTime,insulation=insulationLoss,heat=heat,weight=weight}
        if untilTime<seconds then changes[#changes+1]=untilTime end
    end
    for _,item in pairs(c.inventory.equipslots) do
        local left=item~=removed and life(a,item) or 0
        local n=item~=removed and insulation(item,season) or 0
        if n>0 and left<seconds then ins=ins-n;add(left,n) end
        local heater=item~=removed and item.components.heater
        if heater then
            local heat,mult=heater:GetEquippedHeat(a)
            if heat and mult>0 and (hot and heater:IsEndothermic() or not hot and heater:IsExothermic()) then
                add(left,0,heat,mult)
            end
        end
    end
    for _,item in ipairs(c.inventory:FindItems(function(v)return v.prefab=="heatrock" and not require("wicker_worn_out").Is(v) end)) do
        local stone,heater=item.components.temperature,item.components.heater
        if stone and heater then
            local heat,mult=heater:GetCarriedHeat(a)
            local diff=hot and ambient-stone:GetCurrent() or stone:GetCurrent()-ambient
            if diff>10 and heat and mult>0 and (hot and heater:IsEndothermic() or not hot and heater:IsExothermic()) then
                local coldIns,hotIns=stone:GetInsulation()
                local rate=TUNING.SEG_TIME/(TUNING.SEG_TIME+(hot and hotIns or coldIns))
                -- Stock thermal stones turn neutral within ten degrees of ambient.
                -- Of the two useful stages, budget only the weaker emitted heat.
                add((diff-10)/rate,0,hot and math.max(10,heat) or math.min(40,heat),mult)
            end
        end
    end
    changes[#changes+1]=seconds
    table.sort(changes)
    -- Put the adverse part last so gear that expires on the way back
    -- cannot be credited with protecting the whole crossing.
    local current,start=temperature:GetCurrent(),seconds-(exposure or seconds)
    local base=ambient+temperature.totalmodifiers+temperature:GetMoisturePenalty()
    for _,finish in ipairs(changes) do
        if finish>start then
            local clothing,power,weight=ins,0,0
            for _,e in ipairs(equipment) do
                if e.untilTime>start then
                    clothing=clothing+e.insulation
                    if e.heat and (hot and e.heat<current or not hot and e.heat>current) then
                        power,weight=power+e.heat*e.weight,weight+e.weight
                    end
                end
            end
            local equilibrium=(base+power)/(1+weight)
            local rate=TUNING.SEG_TIME/(TUNING.SEG_TIME+math.max(0,clothing))
            -- Only budget exposure in the adverse direction. A beneficial
            -- heater must actually change body temperature before departure.
            if hot and equilibrium>current then current=math.min(equilibrium,current+(finish-start)*rate)
            elseif not hot and equilibrium<current then current=math.max(equilibrium,current-(finish-start)*rate) end
            start=finish
        end
    end
    return current
end

local function location(target)
    if not target then return end
    local p=target.destination or target.point or target.tile
    if p and p.x and p.z then return p end
    return target.entity and target.entity:IsValid() and target.entity:GetPosition()
end

-- The surface worldtemperature component adds a sine wave over each native
-- clock phase (day +5, dusk 0, night -6). Use known phase boundaries only;
-- weather noise and a custom local temperature override stay observational.
local function comingPhase(seconds)
    local clock=TheWorld.net and TheWorld.net.components.clock
    local s=TheWorld.state
    if not clock or not s.timeinphase or TheWorld:HasTag("cave") then return 0,0 end
    local amplitude={day=5,dusk=0,night=-6}
    local now=(amplitude[s.phase] or 0)*math.sin(math.pi*s.timeinphase)
    local low,high=now,now
    local day=TUNING.TOTAL_DAY_TIME
    for i,phase in ipairs({"day","dusk","night"}) do
        local nextPhase=({"dusk","night","day"})[i]
        local start=clock:GetTimeUntilPhase(phase)
        local finish=clock:GetTimeUntilPhase(nextPhase)
        if phase==s.phase then
            if s.timeinphase<1 then start=-finish*s.timeinphase/(1-s.timeinphase) end
        elseif finish<start or nextPhase==s.phase then finish=finish+day end
        local span=finish-start
        if span>0 then
            for cycle=0,1 do
                local begin=start+cycle*day
                local first,last=math.max(0,-begin/span),math.min(1,(seconds-begin)/span)
                if last>=first then
                    local a,b=amplitude[phase]*math.sin(math.pi*first),amplitude[phase]*math.sin(math.pi*last)
                    low,high=math.min(low,a,b),math.max(high,a,b)
                    if first<=.5 and last>=.5 then low,high=math.min(low,amplitude[phase]),math.max(high,amplitude[phase]) end
                end
            end
        end
    end
    return low-now,high-now
end

-- An Ice Crystaleyezer can put a freezing base in the middle of summer.
-- Charge travel to the zones crossed and work time to the destination.
-- A segment straddling the boundary counts against both safety margins.
local function exposureTimes(a,pos,dest,home,seconds,bounds,coldLimit,hotLimit)
    local speed=math.max(1,a.components.locomotor:GetRunSpeed())
    local cold,hot,travel=0,0,0
    local function add(dt,lo,hi)
        if lo<=coldLimit then cold=cold+dt end
        if hi>=hotLimit then hot=hot+dt end
    end
    local function leg(p,q)
        local dx,dz=q.x-p.x,q.z-p.z
        local distance=math.sqrt(dx*dx+dz*dz)
        if distance==0 then return end
        local n=math.min(16,math.ceil(distance/6))
        local dt=distance/speed/n
        local lo,hi=bounds(p)
        for i=1,n do
            local nextLo,nextHi=bounds({x=p.x+dx*i/n,z=p.z+dz*i/n})
            add(dt,math.min(lo,nextLo),math.max(hi,nextHi))
            lo,hi=nextLo,nextHi
        end
        travel=travel+distance/speed
    end
    leg(pos,dest)
    leg(dest,home or pos)
    add(math.max(0,seconds-travel),bounds(dest))
    return math.min(seconds,cold),math.min(seconds,hot)
end

-- Two different jobs can each become eligible as soon as the other one's
-- hat comes off. Give the trip just prepared a chance to start. Only an
-- observed equip counts, and local exposure always takes precedence.
local function departing(h,direction)
    local d=h.climateDeparture
    if not d or d.direction==direction or GetTime()>=d.expires
        or d.entity and not d.entity:IsValid() then return false end
    return h.actor.components.inventory:GetEquippedItem(d.slot)==d.item
        and h.actor:GetPosition():DistSq(d.origin)<1
end

function Climate.Trip(h,home,seconds,target,skipCold)
    local a=h.actor
    local t=a.components.temperature
    if not t or not t.GetInsulation or not TUNING.SEG_TIME or type(TheWorld.state.temperature)~="number" then return end
    local pos=a:GetPosition()
    local ambient=GetTemperatureAtXZ(pos.x,pos.z)
    local lower,upper=ambient,ambient
    local globalLow,globalHigh=comingPhase(seconds)
    local function bounds(p)
        local value=GetTemperatureAtXZ(p.x,p.z)
        if math.abs(value-TheWorld.state.temperature)<.01 then return value+globalLow,value+globalHigh end
        return value,value
    end
    local function sample(p)
        if p then
            local lo,hi=bounds(p)
            lower,upper=math.min(lower,lo),math.max(upper,hi)
        end
    end
    local dest=location(target)
    sample(pos);sample(home);sample(dest)
    if dest then sample({x=(pos.x+dest.x)*.5,z=(pos.z+dest.z)*.5}) end
    local offset=t.totalmodifiers+t:GetMoisturePenalty()
    local coldLimit,hotLimit=reference(t,false)-offset,reference(t,true)-offset
    local mixed=lower<=coldLimit and upper>=hotLimit
    local coldTime,hotTime=seconds,seconds
    -- A local cooler can put just one endpoint below freezing while the
    -- rest of the route is mild. Count crossings even without a hot zone.
    if dest and (lower<=coldLimit and upper>coldLimit or upper>=hotLimit and lower<hotLimit) then
        coldTime,hotTime=exposureTimes(a,pos,dest,home,seconds,bounds,coldLimit,hotLimit)
    end
    for _,direction in ipairs({"cold","hot"}) do
        local hot=direction=="hot"
        local env=hot and upper or lower
        local limit=reference(t,hot)
        if hot and env+offset>=limit or not hot and not skipCold and env+offset<=limit then
            local endTemp=projected(a,env,hot,seconds,hot and hotTime or coldTime)
            if hot and endTemp>=limit or not hot and endTemp<=limit then
                return {direction=direction,seconds=seconds,destination=dest,entity=target and target.entity,
                    deferGear=(home or target) and departing(h,direction) or nil,
                    opposite=mixed and {ambient=hot and lower or upper,exposure=hot and coldTime or hotTime} or nil,
                    projected=endTemp,reason=hot and "cool down before heat exposure" or "warm up before cold exposure"}
            end
        end
    end
end

-- Warm up at the fire to a high body temperature, then go to work: away
-- from the heat she cools, so leaving at the bare minimum would bring her
-- straight back. Keep warming until the target unless she has left the spot.
Climate.WarmTarget=function(t) return t.overheattemp-25 end
-- Forecasting a long stay by a cooling device can predict freezing in
-- midsummer. Keep the raw forecast, but dress for cold only when the
-- resident herself is cold. Native freezing and wet-cold rescue still run.
local function summerComfort(t)
    return TheWorld.state.issummer and t and t:GetCurrent()>9
end
function Climate.UnneededWinterHat(actor,v)
    local c=v.components
    return summerComfort(actor.components.temperature) and c.equippable and c.equippable.equipslot==EQUIPSLOTS.HEAD
        and c.insulator and c.insulator:IsType(SEASONS.WINTER)
end
function Climate.WorkTrip(h,home,seconds,target)
    return Climate.Trip(h,home,seconds,target,summerComfort(h.actor.components.temperature))
end

local function warmCharge(h)
    local c=h.winterCharge
    local a=h.actor
    local t=a.components.temperature
    if not c or not t or not t.overheattemp then return end
    -- Stop at the target, when she leaves the spot, or once this fire has
    -- warmed her as far as it can (a small campfire may level off lower).
    local stalled=GetTime()-c.start>20 and (t.rate or 0)<.05
    if TheWorld.state.issummer or t:GetCurrent()>=Climate.WarmTarget(t) or GetTime()>c.expires or stalled
        or a:GetPosition():DistSq(c.spot)>12^2 then
        h.winterCharge=nil
        return
    end
    return {direction="cold",seconds=localHorizon,reason="warm up at the fire before going back to work"}
end

function Climate.Local(h)
    local charge=warmCharge(h)
    local risk=Climate.WorkTrip(h,nil,localHorizon) or charge
    local t=h.actor.components.temperature
    if not risk and t and t.rate and t.delta and t.overheattemp then
        -- Native delta already includes nearby heaters, cold flames, wetness
        -- and carried stones, even when the world temperature is mild.
        local current=t:GetCurrent()
        for _,direction in ipairs({"cold","hot"}) do
            local hot=direction=="hot"
            local limit=reference(t,hot)
            local gap=hot and limit-current or current-limit
            local rate=hot and t.rate or -t.rate
            local delta=hot and t.delta or -t.delta
            -- Heat from a winter furnace (or cold from a summer ice fire) is
            -- the point of standing there, not an exposure: the air outside
            -- reverses it as soon as she walks away. Act only close to the limit.
            local p=h.actor:GetPosition()
            local air=GetTemperatureAtXZ and GetTemperatureAtXZ(p.x,p.z)
            local charging=air and (hot and air<current or not hot and air>current) and gap>8
            if rate>0 and delta>0 and delta>=gap and rate*localHorizon>=gap and not charging then
                risk={direction=direction,seconds=localHorizon,reason=hot and "cool down before heat exposure" or "warm up before cold exposure"}
                break
            end
        end
    end
    if risk and risk.direction=="cold" and summerComfort(t) then return end
    if risk then risk.localOnly=true end
    return risk
end

local function safeLeg(a,pt,refuge)
    local p=a:GetPosition()
    if not TheWorld.Pathfinder:IsClear(p.x,0,p.z,pt.x,0,pt.z,a.components.locomotor.pathcaps or {}) then return false end
    if (TheWorld.state.isnight or TheWorld:HasTag("cave")) and not require("wicker_dark").SafeApproach(a,pt,
        p:Dist(pt)/math.max(.1,a.components.locomotor:GetRunSpeed())) then
        local g=a.components.grue
        local eta=p:Dist(pt)/math.max(.1,a.components.locomotor:GetRunSpeed())
        if not refuge or not g or not g.nextHitTime or g.nextHitTime<=eta+1 or a:IsInLight()
            or TheSim:GetLightAtPoint(pt.x,0,pt.z,.09)<.09 then return false end
    end
    local steps=math.max(1,math.ceil(p:Dist(pt)/4))
    for i=1,steps do if not Forage.SafePoint(a,p+(pt-p)*(i/steps)) then return false end end
    return true
end

local function approach(a,target,stop,limit,refuge)
    local p,q=a:GetPosition(),target:GetPosition()
    local distance=p:Dist(q)
    if distance>(limit or 45) then return end
    if distance<=stop+.3 and Forage.SafeAt(a,p) then return p end
    local angle=math.atan2(p.z-q.z,p.x-q.x)
    for _,offset in ipairs({0,.65,-.65,1.3,-1.3,2.1,-2.1,math.pi}) do
        local pt=Vector3(q.x+stop*math.cos(angle+offset),0,q.z+stop*math.sin(angle+offset))
        if safeLeg(a,pt,refuge) then return pt end
    end
end

local Spare=require("wicker_spare_gear")

-- If removing this garment would immediately bring back the opposite
-- warning, try another slot or a refuge. Check both the route and the
-- local forecast that runs before every travel decision.
local function losesProtection(a,request,worn)
    local other=request.opposite
    local hot=request.direction=="cold"
    if not other or insulation(worn,hot and SEASONS.SUMMER or SEASONS.WINTER)<=0 then return false end
    local limit=reference(a.components.temperature,hot)
    local function unsafe(temp) return hot and temp>=limit or not hot and temp<=limit end
    if unsafe(projected(a,other.ambient,hot,request.seconds,other.exposure,worn)) then return true end
    local p=a:GetPosition()
    return unsafe(projected(a,GetTemperatureAtXZ(p.x,p.z),hot,localHorizon,nil,worn))
end

local function stock(h,request,home,carriedOnly,options)
    local a=h.actor
    local inv=a.components.inventory
    local hot=request.direction=="hot"
    local season=hot and SEASONS.SUMMER or SEASONS.WINTER
    local counts=h:counts()
    local best,score
    local function value(v)
        if not v then return 0 end
        local benefit=insulation(v,season)
        local heater=v.components.heater
        if heater then
            local emitted,mult=heater:GetEquippedHeat(a)
            local current=a.components.temperature:GetCurrent()
            if emitted and mult>0 and (hot and heater:IsEndothermic() and emitted<current
                or not hot and heater:IsExothermic() and emitted>current) then
                benefit=benefit+math.abs(emitted-current)*mult
            end
        end
        return benefit*math.min(1,life(a,v)/request.seconds)
    end
    local function benefit(v,held,loose)
        if require("wicker_worn_out").Is(v) then return end
        if request.coverOnly and v.prefab~="umbrella" and v.prefab~="eyebrellahat" and v.prefab~="grass_umbrella" then return end
        local c=v.components
        local ii,eq=c.inventoryitem,c.equippable
        if not ii or ii.islockedinslot or not h:available(v) or (counts[v.prefab] or 0)+(loose and 1 or 0)<=h:reserved(v.prefab) then return end
        local gain,stone=0,false
        if eq and (c.insulator or c.heater) and not eq:IsRestricted(a) then
            local worn=inv:GetEquippedItem(eq.equipslot)
            if worn==v or worn and (worn.components.container or worn.components.equippable.preventunequipping
                or lamps[worn.prefab] and require("wicker_dark").NeedsEquippedLight(a,worn,v)
                or require("wicker_rain").KeepCover(a,worn,v)) then return end
            if worn and TheWorld.state.israining and worn.components.waterproofer and
                worn.components.waterproofer:GetEffectiveness()>(c.waterproofer and c.waterproofer:GetEffectiveness() or 0) then return end
            gain=value(v)-value(worn)
            if life(a,v)<5 or gain>0 and losesProtection(a,request,worn) then return end
        elseif not held and v.prefab=="heatrock" and c.heater and c.temperature then
            local heat,mult=c.heater:GetCarriedHeat(a)
            local temp=a.components.temperature:GetCurrent()
            if heat and mult>0 and (hot and c.heater:IsEndothermic() and heat<temp or not hot and c.heater:IsExothermic() and heat>temp) then
                stone=true;gain=math.abs(heat-temp)*mult
                for _,own in ipairs(inv:FindItems(function(i)return i.prefab=="heatrock" end)) do
                    if own.components.temperature and (hot and own.components.temperature:GetCurrent()<=c.temperature:GetCurrent()
                        or not hot and own.components.temperature:GetCurrent()>=c.temperature:GetCurrent()) then return end
                end
            end
        end
        if gain<=0 then return end
        local value=gain
        if not held and not loose then
            local box=ii.owner
            if not home or not box or not box.components.container or box.components.container:IsOpenedByOthers(a)
                or not box:IsValid() or not h:available(box) or inv:CanAcceptCount(v,1)<=0 or not approach(a,box,2) then return end
            value=value/(1+math.sqrt(a:GetDistanceSqToInst(box))/12)
        end
        return value,stone
    end
    local function consider(v,held,loose)
        if carriedOnly and not held or Climate.UnneededWinterHat(a,v) then return end
        local rating,stone=benefit(v,held,loose)
        local source=held and 1 or loose and 2 or 3
        if rating and options then
            options[#options+1]={kind=held and "equip" or loose and "pickup" or "fetch",item=v,
                stone=stone,source=source,rating=rating}
        end
        if rating and (not best or source<best.source or source==best.source and
            (rating>score or rating==score and v.GUID<best.item.GUID)) then
            best,score={kind=held and "equip" or loose and "pickup" or "fetch",item=v,stone=stone,source=source},rating
        end
    end
    h:eachStock(consider)
    if options and not carriedOnly then
        Spare.Each(h,function(v) return benefit(v,false,true) end,function(v) consider(v,false,true) end,
            hot and summerGearSight or nil)
    elseif not carriedOnly and (not best or best.source>1) then
        local loose=Spare.Find(h,function(v) return benefit(v,false,true) end,hot and summerGearSight or nil)
        if loose then consider(loose,false,true) end
    end
    return best
end

function Climate.StationaryHeater(v)
    local c=v.components
    if not c.heater or c.inventoryitem or c.locomotor or c.combat or v:HasTag("hostile") then return end
    if v:HasTag("fire") and not (heaters.hot[v.prefab] or heaters.cold[v.prefab]) then return end
    if c.propagator and c.propagator.damages and c.propagator.spreading and not (heaters.hot[v.prefab] or heaters.cold[v.prefab]) then return end
    return c.heater
end

-- In cold air vanilla applies winter insulation even when an overheated
-- player needs to cool down. The inverse applies to a freezing player in
-- warm air. Keep the clothes in inventory until the emergency has passed.
function Climate.ShedInsulation(h,hot)
    local a=h.actor
    local t=a.components.temperature
    local inv=a.components.inventory
    local function obstructsRecovery()
        local p=a:GetPosition()
        local warmAir=GetTemperatureAtXZ(p.x,p.z)>=TUNING.STARTING_TEMP
        if hot then return t:IsOverheating() and not warmAir and t.rate<0 end
        return t:IsFreezing() and warmAir and t.rate>0
    end
    if not obstructsRecovery() then return end
    local season=hot and SEASONS.WINTER or SEASONS.SUMMER
    local best,largest=nil,0
    for _,item in pairs(inv.equipslots) do
        local c=item.components
        local n=insulation(item,season)
        if n>largest and h:available(item) and not c.container and not c.heater
            and not c.equippable.preventunequipping and not c.inventoryitem.islockedinslot
            and not require("wicker_dark").NeedsEquippedLight(a,item)
            and inv:CanAcceptCount(item,1)>0 then
            best,largest=item,n
        end
    end
    if best then return h:inventoryAction(best,ACTIONS.UNEQUIP,obstructsRecovery) end
end

-- The native temperature component samples world heaters within ten units.
-- If one is making an existing temperature problem worse, step out of range.
function Climate.LeaveExposure(h,hot)
    local a=h.actor
    local t=a.components.temperature
    local function exposed()
        if not t.rate then return false end
        if hot then return t.rate>0 or t.overheattemp and t:GetCurrent()>=t.overheattemp end
        return t.rate<0 or t:GetCurrent()<=0
    end
    if not exposed() then return end
    local p=a:GetPosition()
    local hazards,closest,nearest={},nil,math.huge
    for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,22,{"HASHEATER"},{"INLIMBO","burnt"})) do
        -- A lava pond is unsafe to approach as shelter, but its heater can
        -- still kill a survivor well outside its direct fire damage radius.
        local heater=v~=a and v.components.heater
        local heat=heater and heater:GetHeat(a)
        if heat and (hot and heater:IsExothermic() and heat>t:GetCurrent()
            or not hot and heater:IsEndothermic() and heat<t:GetCurrent()) then
            local radius=math.min(10,heater:GetHeatRadiusCutoff() or 10)
            local q=v:GetPosition()
            hazards[#hazards+1]={point=q,radius=radius}
            local d=p:DistSq(q)
            if d<radius*radius and d<nearest then closest,nearest=v,d end
        end
    end
    if not closest then return end
    local source=closest:GetPosition()
    local heading=math.atan2(p.z-source.z,p.x-source.x)
    for _,offset in ipairs({0,1,-1,2,-2,3,-3,4}) do
        local angle=heading+offset*math.pi/4
        local q=Vector3(p.x+11*math.cos(angle),0,p.z+11*math.sin(angle))
        local outside=true
        for _,v in ipairs(hazards) do
            if q:DistSq(v.point)<=(v.radius+.5)^2 then outside=false;break end
        end
        if outside and safeLeg(a,q) then
            return h:walkOut(closest,q,function() return exposed() and safeLeg(a,q) end)
        end
    end
end

-- Remember only a pit actually seen on this shard. Check the route, fuel
-- and live flame again when returning from the far side of the settlement.
local function summerFires(h,p)
    local fires=TheSim:FindEntities(p.x,0,p.z,60,{"campfire"},{"INLIMBO","burnt"})
    local saved=h.summerPit
    if saved and saved:IsValid() then
        local gap=p:DistSq(saved:GetPosition())
        local reach=math.max(96,h.actor.components.locomotor:GetRunSpeed()*30)
        if gap>60^2 and gap<=reach^2 then fires[#fires+1]=saved end
    else
        h.summerPit=nil
    end
    for _,v in ipairs(fires) do
        if v.prefab=="coldfirepit" and (not h.summerPit or p:DistSq(v:GetPosition())<p:DistSq(h.summerPit:GetPosition())) then
            h.summerPit=v
        end
    end
    return fires
end

function Climate.RememberSummerPit(h,home)
    if not home or not TheWorld.state.issummer or not GetTemperatureAtXZ then return end
    if h.summerPit and h.summerPit:IsValid() then return end
    local now=GetTime()
    if h.nextSummerPit and now<h.nextSummerPit then return end
    h.nextSummerPit=now+4
    summerFires(h,h.actor:GetPosition())
end

local function fireApproach(a,v,radius,hot,tripLimit)
    local limit=tripLimit or (hot and math.max(96,a.components.locomotor:GetRunSpeed()*30) or 45)
    local direct=approach(a,v,radius,limit,true)
    if direct or not heaters[hot and "hot" or "cold"][v.prefab] or not TheWorld.Map or not TheWorld.Map.GetTileCenterPoint then return direct end
    local p,q=a:GetPosition(),v:GetPosition()
    local d=p:Dist(q)
    if d>limit or d<radius then return end
    local heading=math.atan2(p.z-q.z,p.x-q.x)
    local night=TheWorld.state.isnight and not require("wicker_equipped_light").Active(a)
    local edges={}
    for i=0,7 do
        local angle=heading+i*math.pi/4
        local edge=Vector3(q.x+radius*math.cos(angle),0,q.z+radius*math.sin(angle))
        if Forage.SafeAt(a,edge) then
            edges[#edges+1]=edge
            if Forage.SafeLeg(a,p,edge,night) and safeLeg(a,edge,true) then return edge end
            local route=Forage.FieldRoute(a,p,edge,night)
            local nextPoint=route and route[1]
            if nextPoint and safeLeg(a,nextPoint,true) then return nextPoint end
        end
    end
    -- A path through a planted garden can go between tile centres. Check both
    -- legs of a short detour before sending the resident around an obstacle.
    if hot and d<=24 and #edges>0 then
        for _,width in ipairs({4,8,12}) do
            for i=0,11 do
                local angle=heading+i*math.pi/6
                local leg=Vector3((p.x+q.x)/2+width*math.cos(angle),0,(p.z+q.z)/2+width*math.sin(angle))
                if p:DistSq(leg)>2^2 and safeLeg(a,leg,true) and Forage.SafeLeg(a,p,leg,night) then
                    for _,edge in ipairs(edges) do
                        if Forage.SafeLeg(a,leg,edge,night) then return leg end
                    end
                end
            end
        end
    end
    -- Far outside camp a complete tile route may exceed the local search.
    -- Advance a checked leg towards the observed pit, then replan from it.
    if d>16 then
        local heading=math.atan2(q.z-p.z,q.x-p.x)
        local stride=math.min(20,d*.6)
        for _,offset in ipairs({0,.45,-.45,.9,-.9}) do
            local angle=heading+offset
            local leg=Vector3(p.x+stride*math.cos(angle),0,p.z+stride*math.sin(angle))
            if Forage.SafeAt(a,leg) and safeLeg(a,leg,true) then return leg end
        end
    end
end

function Climate.ReturnToColdPit(h,inspect)
    local a,pit=h.actor,h.summerPit
    if not pit or not pit:IsValid() then return end
    local p=a:GetPosition()
    local d=p:Dist(pit:GetPosition())
    if d<12 then return end
    local point=fireApproach(a,pit,2,true,math.huge)
    if not point then return end
    local leg=p:Dist(point)
    if leg>16 then point=p+(point-p)*(16/leg) end
    if not safeLeg(a,point,true) then return end
    if inspect then return true end
    return h:walkOut(pit,point,function()
        return pit:IsValid() and safeLeg(a,point,true)
    end)
end

function Climate.SeekSource(h,home,direction,active,refuel,inspect,options,selected)
    local a=h.actor
    local hot=direction=="hot"
    local p=a:GetPosition()
    local sources=TheSim:FindEntities(p.x,0,p.z,45,{"HASHEATER"},{"INLIMBO","burnt"})
    -- Burnt-out pits drop HASHEATER but keep the native campfire tag.
    -- A cold fire can be at the edge of the settlement away from the kitchen.
    local pits=hot and summerFires(h,p) or TheSim:FindEntities(p.x,0,p.z,45,{"campfire"},{"INLIMBO","burnt"})
    for _,v in ipairs(pits) do
        if heaters[direction][v.prefab] then sources[#sources+1]=v end
    end
    -- An extinguished home pit can have its HASHEATER tag disabled.
    if home then for _,v in ipairs(h.nearby or {}) do if heaters[direction][v.prefab] then sources[#sources+1]=v end end end
    table.sort(sources,function(x,y)return a:GetDistanceSqToInst(x)<a:GetDistanceSqToInst(y) end)
    local coldPit
    for _,v in ipairs(sources) do
        -- The endothermic flame's heater belongs to the fueled structure.
        -- Evaluating its FX separately can select a weak flame immediately
        -- after the pit itself was found to need more fuel.
        local heater=v:IsValid() and v.prefab~="coldfirefire" and Climate.StationaryHeater(v)
        -- Vanilla pits hold fuel on the structure and heat on the fire FX.
        -- At zero fuel there is no heater entity to discover or query.
        local pit=v:IsValid() and heaters[direction][v.prefab] and v.components.fueled
        if (heater or pit) and h:available(v) and (not selected or selected==v) then
            local radius=math.min(2.2,(heater and heater:GetHeatRadiusCutoff() or 5)*.7)
            local point=fireApproach(a,v,radius,hot)
            local function useful()
                if not v:IsValid() then return false end
                if pit and not heater then
                    return not pit:IsEmpty() and v.components.burnable and v.components.burnable:IsBurning()
                end
                local heat=heater and heater:GetHeat(a)
                return heat and (hot and heater:IsEndothermic() and heat<a.components.temperature:GetCurrent()-1
                    or not hot and heater:IsExothermic() and heat>a.components.temperature:GetCurrent()+1)
            end
            local f=v.components.fueled
            local travel=p:Dist(v:GetPosition())/math.max(1,a.components.locomotor:GetRunSpeed())
            local fuelNeeded=f and (travel+8)*f.rate*f.rate_modifiers:Get()
            if f and not hot and a.components.temperature:GetCurrent()<8 then
                fuelNeeded=math.max(fuelNeeded,math.min(f.maxfuel*.5,55*f.rate*f.rate_modifiers:Get()))
            end
            local t=a.components.temperature
            if hot and f and f.maxfuel and t.overheattemp and t.rate and t.rate>=-.02
                and t:GetCurrent()>=t.overheattemp-18 and GetTemperatureAtXZ
                and GetTemperatureAtXZ(p.x,p.z)>=t.overheattemp then
                -- Native cold fire has four heat levels. Eight seconds of
                -- embers is insufficient when summer air is still warming her.
                local fraction=t:GetCurrent()>=t.overheattemp-5 and .76 or .51
                fuelNeeded=math.max(fuelNeeded,f.maxfuel*fraction)
            end
            if point and useful() and (not f or f.currentfuel>=fuelNeeded) then
                if options then
                    options[#options+1]={kind="heat",entity=v,action="WALKTO",resting=p:DistSq(point)<=.25}
                else
                if hot and require("wicker_flingomatic").PauseForPit(h,v,inspect) then return true end
                if inspect then return true end
                if p:DistSq(point)>.25 then
                    return h:walkOut(v,point,function()return active() and useful() and safeLeg(a,point) end)
                end
                return false,true
                end
            elseif (point or p:DistSq(v:GetPosition())<=2.2^2) and f and heaters[direction][v.prefab]
                and (f.currentfuel<fuelNeeded or f:IsEmpty()) and not coldPit then
                if options then
                    if refuel(h,v,home~=nil,true,function() return fuelNeeded-f.currentfuel end,true) then
                        options[#options+1]={kind="heat",entity=v,action="ADDFUEL",penalty=2}
                    end
                else coldPit={entity=v,radius=radius,fuel=f,needed=fuelNeeded,point=point} end
            end
        end
    end
    if coldPit then
        local v=coldPit.entity
        local function demand()
            if active() and v:IsValid() and (a:GetPosition():DistSq(v:GetPosition())<=2.2^2
                or fireApproach(a,v,coldPit.radius,hot)) then
                local missing=coldPit.needed-coldPit.fuel.currentfuel
                if missing>0 then return missing end
            end
        end
        if hot and refuel(h,v,home~=nil,true,demand,true) and require("wicker_flingomatic").PauseForPit(h,v,inspect) then return true end
        if not inspect and p:DistSq(v:GetPosition())>3.5^2 and refuel(h,v,false,true,demand,true) then
            return h:walkOut(v,coldPit.point,function()
                return v:IsValid() and active() and safeLeg(a,coldPit.point,true)
            end)
        end
        local fed=refuel(h,v,home~=nil,true,demand,inspect)
        if fed then return fed end
        if not hot and not inspect and not options and home and v:GetPosition():Dist(home)<=20
            and require("wicker_fire_fuel").Nearby(h,v,demand) then return true end
        if hot and coldPit.point and v.components.burnable and v.components.burnable:IsBurning() then
            if p:DistSq(coldPit.point)>.25 then
                if inspect then return true end
                return h:walkOut(v,coldPit.point,function()
                    return active() and v:IsValid() and v.components.burnable:IsBurning() and safeLeg(a,coldPit.point,true)
                end)
            elseif (a.components.temperature.rate or 0)<0 then
                if inspect then return true end
                return false,true
            end
        end
    end
end

-- The cold hearth doubles as light. Stay within its actual light field if
-- the resident cannot carry enough light to continue through the summer night.
Climate.WoodGoal=require("wicker_camp_stock").WoodGoal

function Climate.WinterAxe(h,home)
    local a=h.actor
    if TheWorld.state.season~="winter" or not TheWorld.state.isday or not home or a:GetPosition():DistSq(home)>28^2
        or a.components.hunger:GetPercent()<Hunger.URGENT or h:held("axe") or h:held("goldenaxe") then return end
    local counts=h:counts()
    for _,name in ipairs({"axe","goldenaxe"}) do
        if (counts[name] or 0)>h:reserved(name) then return name end
    end
    if Knowledge.Plan(h,"axe") then return "craft" end
end

function Climate.CampWood(h,home)
    if not home or not TheWorld.state.isday or not (TheWorld.state.season or TheWorld.state.issummer or TheWorld.state.isspring or TheWorld.state.iswinter)
        or h.actor:GetPosition():DistSq(home)>22^2 or h.actor.components.hunger:GetPercent()<.3 then return end
    local fire=h.nightHearth or h.summerPit
    if not fire or not fire:IsValid() then
        for _,v in ipairs(h.nearby or {}) do
            if v.prefab=="firepit" or v.prefab=="coldfirepit" then fire=v;break end
        end
    end
    if fire and fire:IsValid() then
        local stock=h:counts()
        for _,name in ipairs({"log","pinecone","twigs"}) do
            local goal=name=="log" and Climate.WoodGoal() or 8
            local count=math.min(goal,(stock[name] or 0)-h:reserved(name))
            if count>=2 then
                h.nightHearth,h.campFuel=fire,name
                local enough=name=="log" and not TheWorld.state.iswinter and 2 or count
                if not h.actor.components.inventory:Has(name,enough) then return count,name end
                return
            end
        end
    end
end

function Climate.CampNightFire(h,home,survival)
    local a=h.actor
    local p=a:GetPosition()
    if not home then return end
    local temp=a.components.temperature:GetCurrent()
    local hot=TheWorld.state.issummer and temp>=10
    local dark=require("wicker_dark")
    local dusk,night=survival.NightWindow()
    if night>0 and dusk<=20 and (survival.LightSupply(a) or math.huge)<math.min(15,night) then
        local refuge=dark.RainRefuge(h,dusk+night+2)
        if refuge then
            if refuge.here then return "continue" end
            if dark.WorkRainRefuge(h,refuge,"REACH_NIGHT_LIGHT") then return true end
        end
    end
    local fires=summerFires(h,p)
    local preferred=hot and "hot" or "cold"
    local shelter
    if TheWorld.state.isnight and temp>5 and dark.WornLightSeconds(a)<8 then
        shelter=dark.FixedLightAt(a,p,5,h.nightHearth)
    end
    table.sort(fires,function(x,y)
        if x~=y and (x==shelter or y==shelter) then return x==shelter end
        local first,second=heaters[preferred][x.prefab],heaters[preferred][y.prefab]
        -- On a mild summer night either pit supplies light. A distant
        -- endothermic pit may be beyond reach before darkness arrives.
        if first~=second and (not hot or temp>=(a.components.temperature.overheattemp or 70)-18) then
            return first==true
        end
        return a:GetDistanceSqToInst(x)<a:GetDistanceSqToInst(y)
    end)
    for _,fire in ipairs(fires) do
        local f=fire.components.fueled
        local cool=heaters.hot[fire.prefab]
        local comfortable=cool and (hot or temp>=18 or fire==shelter and TheWorld.state.issummer)
            or heaters.cold[fire.prefab] and temp<math.min(60,(a.components.temperature.overheattemp or 70)-10)
        if comfortable and f and h:available(fire) then
            local point=fireApproach(a,fire,1.6,cool)
            if point then
                h.nightHearth=fire
                local function demand()
                    if not fire:IsValid() or not survival.NeedsNightSupplies(h,home) then return end
                    local dusk,night=survival.NightWindow()
                    local rate=math.max(.01,f.rate*f.rate_modifiers:Get())
                    -- The last embers still burn after their light has shrunk inside the pit collider.
                    local emberReserve=math.max(f.maxfuel*.12,rate*8)
                    local missing=math.min(f.maxfuel,(dusk+night+3)*rate+emberReserve)-f.currentfuel
                    if missing>rate*2 then return missing end
                end
                local function burning()
                    return fire:IsValid() and fire.components.burnable and fire.components.burnable:IsBurning() and not f:IsEmpty()
                end
                local dist=a:GetPosition():Dist(fire:GetPosition())
                local eta=dist/math.max(1,a.components.locomotor:GetRunSpeed())
                local untilDark=survival.NightWindow()
                local seconds=f.currentfuel/math.max(.01,f.rate*f.rate_modifiers:Get())
                -- As night falls, approach the flame before shopping for more
                -- fuel. Distant or sleeping FX may not illuminate the kitchen.
                -- Take enough real wood out of camp for the walk and for
                -- topping up during the night. The storage is often beyond
                -- the light of the pit once dusk ends.
                local speed=math.max(1,a.components.locomotor:GetRunSpeed())
                -- Camp stores can be on the far side of the hearth marker.
                -- Count the journey to storage and back to this particular fire.
                local storeRadius=require("wicker_home_range").StorageRadius
                local supplyTrip=(p:Dist(home)+2*storeRadius+home:Dist(fire:GetPosition()))/speed
                local canFetch=not TheWorld.state.isnight and untilDark>supplyTrip+20
                if canFetch and p:DistSq(home)<=storeRadius^2 then
                    local logs=h:counts().log or 0
                    local amount=math.min(Climate.WoodGoal(),logs-h:reserved("log"))
                    if amount>0 and not a.components.inventory:Has("log",amount) and h:fetch("log",amount,function()
                        return not TheWorld.state.isnight and fire:IsValid() and survival.NeedsNightSupplies(h,home)
                            and survival.NightWindow()>a:GetPosition():Dist(fire:GetPosition())/speed+12
                    end) then return true end
                end
                local getThere=dist>2.8 and burning() and seconds>eta+5 and untilDark<=eta+25
                -- Bring fuel back before dusk, but don't spend a night's
                -- supply lighting an empty pit in daylight. When a torch
                -- cannot be made, ordinary unreserved twigs can save her.
                local imminent=untilDark<=eta+6
                if not getThere and demand() then
                    if imminent or burning() or temp<10 then
                        if survival.UseFuel(h,fire,canFetch,not imminent,demand) then return true end
                    elseif canFetch and not survival.UseFuel(h,fire,false,true,demand,true)
                        and survival.UseFuel(h,fire,true,true,demand) then return true
                    elseif untilDark<=eta+18 and survival.UseFuel(h,fire,false,false,demand,true) then
                        if dist<=2.8 then return "continue" end
                        return h:walkOut(fire,point,function()
                    if not demand() then return Reasons.Say("fire_needs_no_fuel",{fire=fire}) end
                    return safeLeg(a,point,true) or Reasons.Say("walk_unsafe_or_blocked",{x=point.x,z=point.z})
                end)
                    end
                end
                if burning() then
                    if dist<=2.8 and a:IsInLight() and (not TheWorld.state.isnight or dark.HearthRadius(fire)>0) then
                        if a.components.hunger:GetPercent()<Hunger.CRITICAL and require("wicker_meals").CampRation(h) then return true end
                        return "continue"
                    end
                    if TheWorld.state.isnight and not a:IsInLight() and p:DistSq(point)<.36 then
                        return dark.WalkToLight(h)
                    end
                    return h:walkOut(fire,point,function()
                    if not burning() then return Reasons.Say("fire_went_out",{fire=fire}) end
                    return safeLeg(a,point,true) or Reasons.Say("walk_unsafe_or_blocked",{x=point.x,z=point.z})
                end)
                end
            end
        end
    end
end

local function useGear(h,request,nextGear,same)
    local v=nextGear.item
    if nextGear.kind=="equip" then
        local submitted=h:inventoryAction(v,ACTIONS.EQUIP,same,"EQUIP_CLIMATE_GEAR")
        if submitted and not request.localOnly and not request.coverOnly then
            h.climateDeparture={item=v,slot=v.components.equippable.equipslot,direction=request.direction,
                origin=h.actor:GetPosition(),entity=request.entity,expires=GetTime()+4}
        end
        if submitted and request.direction=="hot" and not request.localOnly then
            h.climateCover={item=v,entity=request.entity,untilTime=GetTime()+request.seconds}
        end
        return submitted
    end
    if nextGear.kind=="pickup" then
        return Spare.Work(h,v,same,"PICK_UP_CLIMATE_GEAR",request.direction=="hot" and summerGearSight or nil)
    end
    local _,n=h.actor.components.inventory:Has(v.prefab,1)
    return h:fetch(v.prefab,n+1,same,function(item)return item==v end)
end

function Climate.ReturnGear(h)
    local request=Climate.Local(h)
    local gear=request and stock(h,request,nil,true)
    if not gear then return false end
    return useGear(h,request,gear,function()
        local risk=Climate.Local(h)
        local nextGear=risk and risk.direction==request.direction and stock(h,risk,nil,true)
        return nextGear and nextGear.item==gear.item
    end)
end

-- Check shade before leaving on a summer day, while there is time to
-- retrieve the gear. Keep the light slot available when dusk approaches.
function Climate.SummerCover(h,home,walkingToCool)
    local a=h.actor
    local t=a.components.temperature
    if not (TheWorld.state.issummer and TheWorld.state.isday and t and t.overheattemp) or t:IsOverheating() and not walkingToCool then return end
    local p=a:GetPosition()
    -- A cold microclimate is not a reason to put on summer gear. Let
    -- Trip select shade when there is an actual hot destination.
    if not walkingToCool and (departing(h,"hot")
        or GetTemperatureAtXZ and GetTemperatureAtXZ(p.x,p.z)<=reference(t,false)) then return end
    if not walkingToCool and t:GetCurrent()<t.overheattemp-20 and not (home and p:DistSq(home)<=32^2 and GetTemperatureAtXZ
        and GetTemperatureAtXZ(p.x,p.z)>=t.overheattemp) then return end
    local inv=a.components.inventory
    local hand,head=inv:GetEquippedItem(EQUIPSLOTS.HANDS),inv:GetEquippedItem(EQUIPSLOTS.HEAD)
    if head and head.prefab=="eyebrellahat" then return end
    local request={direction="hot",seconds=TUNING.SEG_TIME*2,coverOnly=true}
    local choice=stock(h,request,home)
    if walkingToCool and choice and choice.kind~="equip" then return end
    if not walkingToCool and choice and choice.item.components.equippable.equipslot==EQUIPSLOTS.HANDS and hand and hand.components.fishingrod
        and (hand.components.fishingrod:IsFishing() or (h.fishingHandUntil or 0)>GetTime()) and Forage.CanFishInHeat(a) then return end
    if choice and (not hand or hand.prefab~="umbrella" or choice.item.prefab=="eyebrellahat") then
        return choice,request
    end
end

function Climate.WearSummerCover(h,home,gear,request,walkingToCool)
    return useGear(h,request,gear,function()
        local chosen=Climate.SummerCover(h,home,walkingToCool)
        return chosen and chosen.item==gear.item and chosen.kind==gear.kind
    end)
end

local function gearOptions(h,request,home)
    local options,items={},{}
    stock(h,request,home,false,items)
    for _,g in ipairs(items) do
        local item=g.item
        options[#options+1]={id=g.kind.."/"..item.GUID,kind="gear",gear=g,
            action=g.kind=="equip" and "EQUIP" or g.kind=="fetch" and "FETCH" or "PICKUP",
            entity=g.kind=="fetch" and item.components.inventoryitem.owner or g.kind=="pickup" and item or nil,
            name=item.prefab,seconds=g.kind=="equip" and .5 or g.kind=="pickup" and 1 or 3.5,
            penalty=3/(1+g.rating)}
    end
    return options
end

function Climate.Work(h,home,request,refuel,fallback,summer)
    local a=h.actor
    local function active()
        if request.entity and not request.entity:IsValid() then return false end
        if home and h.currentHome then
            local current=h.currentHome()
            if not current or current:DistSq(home)>1 then return false end
        end
        local plan
        if request.localOnly then plan=Climate.Local(h)
        else plan=Climate.WorkTrip(h,home,request.seconds,{point=request.destination,entity=request.entity}) end
        if not plan or plan.deferGear or plan.direction~=request.direction then return false end
        request.opposite=plan.opposite
        return true
    end
    if not active() then return false end
    local hot=request.direction=="hot"
    local options=gearOptions(h,request,home)
    Climate.SeekSource(h,home,request.direction,active,refuel,true,options)
    local resting
    for _,r in ipairs(options) do if r.resting then resting=true end end
    if hot and home and summer then
        local ice=summer.Plan(h,home,request)
        if ice and (ice.kind=="chill" or ice.kind=="eat" or ice.kind=="take" or ice.kind=="stage") then
            options[#options+1]={kind="ice",plan=ice,action=ice.kind=="eat" and "EAT" or "RUMMAGE",
                entity=ice.box,name=ice.item.prefab}
        end
    end
    local pattern=hot and "strawhat" or "winterhat"
    if home and (hot or not TheWorld.state.issummer) then
        local counts=h:counts()
        local recipes=hot and {"eyebrellahat","umbrella",pattern} or {pattern}
        if not hot then recipes[#recipes+1]="earmuffshat" end
        local charge=resting
        if hot and not charge then
            for _,v in ipairs(h.stores or {}) do
                if v:IsValid() and v:HasTag("fridge") and not v:HasTag("nocool") and h:available(v)
                    and not v.components.container:IsFull() and approach(a,v,2) then charge=true;break end
            end
        end
        if charge then recipes[#recipes+1]="heatrock" end
        local function usefulRecipe(name,stock)
            if (stock[name] or 0)>0 then return false end
            if name=="heatrock" then return true end
            local slot=name=="umbrella" and EQUIPSLOTS.HANDS or EQUIPSLOTS.HEAD
            local worn=a.components.inventory:GetEquippedItem(slot)
            if not worn then return true end
            if worn.components.equippable.preventunequipping or
                lamps[worn.prefab] and require("wicker_dark").NeedsEquippedLight(a,worn,nil) then return false end
            local expected=name=="eyebrellahat" and TUNING.INSULATION_LARGE or (name=="winterhat" or name=="umbrella") and TUNING.INSULATION_MED or TUNING.INSULATION_SMALL
            return insulation(worn,hot and SEASONS.SUMMER or SEASONS.WINTER)*math.min(1,life(a,worn)/request.seconds)<expected
        end
        for _,name in ipairs(recipes) do
            if usefulRecipe(name,counts) and Knowledge.Plan(h,name,false,true) then
                options[#options+1]={kind="craft",action="BUILD",name=name,penalty=6,valid=usefulRecipe}
            end
        end
    end
    if #options>0 then
        local r,status=require("robot/methods").Select(h,h.context,"climate",options)
        if status=="budget" then return "continue" end
        if not r then return false,"rechecking climate options",1,"temperature" end
        if r.kind=="gear" then
            return useGear(h,request,r.gear,function()
                if not active() then return false end
                local fresh=gearOptions(h,request,home)
                local selected=require("robot/methods").Select(h,h.context,"climate_gear",fresh,nil,false)
                return selected and selected.gear.item==r.gear.item and selected.gear.kind==r.gear.kind
            end)
        elseif r.kind=="ice" then return summer.Work(h,home,r.plan,request,active)
        elseif r.kind=="craft" then
            return Knowledge.Craft(h,r.name,false,function() return active() and r.valid(r.name,h:counts()) end,true)
        end
        local acted,at=Climate.SeekSource(h,home,request.direction,active,refuel,false,nil,r.entity)
        if acted then return acted end
        resting=at
        if resting and not hot and not h.winterCharge and not TheWorld.state.issummer then
            h.winterCharge={spot=a:GetPosition(),start=GetTime(),expires=GetTime()+150}
        end
    end
    -- While charging toward the warm target, hold the task: a "waiting"
    -- result lets other chores resume and pull her away after a few degrees.
    if resting and not hot and h.winterCharge then return "continue" end
    if resting then return false,hot and "cooling beside an endothermic source" or "warming beside a heat source",2,"temperature" end
    if fallback and request.localOnly then
        local acted,why,delay,signal=fallback(h,hot)
        if acted or why then return acted,why,delay,signal end
    end
    return false,"waiting for safe temperature or usable climate supplies",3,"temperature"
end

return Climate
