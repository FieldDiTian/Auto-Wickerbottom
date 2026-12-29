local Reasons=require("robot/reasons")
local Forage=require("wicker_field_safety")
local Knowledge=require("wicker_knowledge")
local Hunger=require("robot/homeostasis").Hunger
local Climate={}
local heaters={hot={coldfire=true,coldfirepit=true,staffcoldlight=true},cold={campfire=true,firepit=true,stafflight=true,dragonflyfurnace=true}}
local lamps=setmetatable({},{__index=function(_,prefab) return require("wicker_light_gear").IsPrefab(prefab) end})
local reserveDegrees=3
local localHorizon=24
Climate.SUMMER_GEAR_SIGHT=60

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

-- The parasol and the tool of the moment took turns in her hand twenty times
-- a second until the server all but stood still, and the pickaxe stayed out
-- of it all summer (E05). While she is cool at home the work comes first;
-- the parasol comes back at a fixed heat, and stays until she is cool again.
function Climate.BareHands(h)
    local a=h.actor
    local t,home=a.components.temperature,h.materialHome
    if not t or not t.overheattemp or not home or a:GetPosition():DistSq(home)>28^2 then return false end
    local now=t:GetCurrent()
    local urgent=h.coverWaived and GetTime()<h.coverWaived
    if now>=t.overheattemp-(urgent and 12 or 20) then h.bareHands=nil
    elseif urgent or now<t.overheattemp-28 then h.bareHands=true end
    return h.bareHands==true
end

-- The same live forecast must admit the alarm, the trip to storage and
-- the charge. At 58.7 C a mismatched threshold sent her to a distant tree.
function Climate.Hot(actor,pursuer)
    local t=actor.components.temperature
    if t:IsOverheating() then return true end
    if pursuer and not Climate.Barking(actor,pursuer) then return false end
    return t.rate and t.delta and TheWorld.state.issummer and require("wicker_summer").Risk(actor)
end

function Climate.FitsBeforeHeat(t,seconds)
    local rate=math.max(t.rate or 0,TUNING.WARM_DEGREES_PER_SEC)
    return not t:IsOverheating() and t:GetCurrent()+rate*(seconds+2)<t.overheattemp
end

-- Only bounded work with an actual destination and a live return source.
-- Re-evaluate from the actor's current position as the path and fire change.
function Climate.CanFinishBeforeHeat(h,action,daylight)
    if not action or not action.target or not action.target:IsValid()
        or not (TheWorld.state.issummer and TheWorld.state.isday) then return false end
    local verb=action.action.id
    local lid=verb=="RUMMAGE" or verb=="STORE"
    if not (lid or verb=="ADDFUEL" or verb=="HARVEST" or verb=="PICK" or verb=="PICKUP") then return false end
    local a=h.actor
    local t=a.components.temperature
    local speed=a.components.locomotor:GetRunSpeed()
    if speed<=0 or Climate.Hot(a) then return false end
    local dest=action.target:GetPosition()
    local walk=a:GetPosition():Dist(dest)
    local rate=math.max(TUNING.WARM_DEGREES_PER_SEC,t.rate or 0)
    local function fits(v)
        if not v or not v:IsValid() or not v.components.burnable or not v.components.burnable:IsBurning() then return false end
        local eta=1.4*(walk+dest:Dist(v:GetPosition()))/speed+(lid and 5 or 2)
        return (not daylight or daylight>eta) and t:GetCurrent()+rate*eta<reference(t,true)
            and life(a,v)>eta
    end
    return fits(h.summerFire) or fits(h.summerPit)
end

function Climate.Barking(actor,v)
    return v.sg and v.sg.currentstate and v.sg.currentstate.name=="taunt" and v:HasTag("hound")
        and (actor._wickerLastAttacker~=v or GetTime()-(actor._wickerHitTime or -math.huge)>=2)
end

-- Overheating beside a creature that outruns her, she fetched fuel one second
-- and fled it the next until both had killed her, armed and armored (E05).
-- With no cold fire burning in reach she fights it first; refused the duel,
-- she sees to the heat.
function Climate.HeatFight(actor,v)
    local c=v and v.components
    local legs=c and c.locomotor
    if not legs or not c.combat or v:HasTag("epic") or GetTime()<(actor._wickerHeatRefused or 0) or not actor:IsNear(v,14) then return false end
    -- A stationary barking hound may hold aggro across the entire
    -- withdrawal. Walking into its range is not evidence it pursued her.
    if Climate.Barking(actor,v) then return false end
    if math.max(legs.runspeed or 0,legs.walkspeed or 0)<=actor.components.locomotor:GetRunSpeed() then return false end
    local x,_,z=actor.Transform:GetWorldPosition()
    for _,fire in ipairs(TheSim:FindEntities(x,0,z,24,{"HASHEATER"},{"INLIMBO"})) do
        local h,f=fire.components.heater,fire.components.fueled
        if h and h:IsEndothermic() and f and not f:IsEmpty() then return false end
    end
    return true
end

function Climate.NeedsCover(h,item)
    local a=h.actor
    local t=a.components.temperature
    if not t or not t.overheattemp or not GetTemperatureAtXZ or not item.components.insulator
        or not item.components.insulator:IsType(SEASONS.SUMMER) then return false end
    local eq=item.components.equippable
    if eq and eq.equipslot==EQUIPSLOTS.HANDS and Climate.BareHands(h) then return false end
    local p=a:GetPosition()
    local outside=GetTemperatureAtXZ(p.x,p.z)
    if outside>=reference(t,true) or TheWorld.state.issummer and TheWorld.state.isday
        and (item.prefab=="eyebrellahat" and outside>reference(t,false)
            or outside>t:GetCurrent() and t:GetCurrent()>=t.overheattemp-20) then return true end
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

function Climate.Trip(h,home,seconds,target,skipCold,removed)
    local a=h.actor
    local t=a.components.temperature
    if not t or not t.GetInsulation or not TUNING.SEG_TIME or type(TheWorld.state.temperature)~="number" then return end
    local pos=a:GetPosition()
    -- A job longer than any fire can warm her for kept her at the hearth
    -- whole autumn days, and she starved beside 492 stone fruit (E05). As warm
    -- as she needs to be, she only has to get there, start, and walk back.
    local out=target and location(target)
    local brief=seconds
    if out and seconds and not TheWorld.state.issummer and t.overheattemp and t:GetCurrent()>=Climate.WarmTarget(t) then
        local speed=math.max(1,a.components.locomotor and a.components.locomotor:GetRunSpeed() or 6)
        local back=home or pos
        local far=math.sqrt((out.x-pos.x)^2+(out.z-pos.z)^2)+math.sqrt((out.x-back.x)^2+(out.z-back.z)^2)
        brief=math.min(seconds,far/speed+12)
    end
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
    coldTime=math.min(coldTime,brief)
    for _,direction in ipairs({"cold","hot"}) do
        local hot=direction=="hot"
        local env=hot and upper or lower
        local limit=reference(t,hot)
        if hot and env+offset>=limit or not hot and not skipCold and env+offset<=limit then
            local endTemp=projected(a,env,hot,hot and seconds or brief,hot and hotTime or coldTime,removed)
            if hot and endTemp>=limit or not hot and endTemp<=limit then
                return {direction=direction,seconds=seconds,destination=dest,entity=target and target.entity,
                    deferGear=(home or target) and departing(h,direction) or nil,
                    opposite=mixed and {ambient=hot and lower or upper,exposure=hot and coldTime or hotTime} or nil,
                    projected=endTemp,reason=hot and "cool down before heat exposure" or "warm up before cold exposure"}
            end
        end
    end
end

-- A route approved with an umbrella can become unsafe the moment the
-- tool comes out. Recheck the actual return budget without crediting
-- the umbrella at all, including when the queued equip is committed.
function Climate.ToolWindow(h,shade,tool,machine)
    local work=h.workTool
    local target=work and work.target
    if not target or work.item~=tool or not work.roundTrip or not target:IsValid()
        or not machine or not machine:OwnsTool(work.task) then return false end
    local a,home=h.actor,h.materialHome
    local t=a.components.temperature
    if not home or not t or not t.GetInsulation or not TUNING.SEG_TIME
        or type(TheWorld.state.temperature)~="number" or not TheWorld.state.issummer
        or not TheWorld.state.isday or t:GetCurrent()>=t.overheattemp-28 then return false end
    return not Climate.Trip(h,home,math.max(work.roundTrip,localHorizon),{entity=target},false,shade)
end

-- Warm up at the fire to a high body temperature, then go to work: away
-- from the heat she cools, so leaving at the bare minimum would bring her
-- straight back. Keep warming until the target unless she has left the spot.
Climate.WarmTarget=function(t) return t.overheattemp-25 end
-- Forecasting a long stay by a cooling device can predict freezing in
-- midsummer. Keep the raw forecast, but dress for cold only when the
-- resident herself is cold. Native freezing and wet-cold rescue still run.
function Climate.AboveColdFloor(t,loss)
    return t and t:GetCurrent()-(loss or 0)>9
end
local function summerComfort(t)
    return TheWorld.state.issummer and Climate.AboveColdFloor(t)
end
function Climate.UnneededWinterHat(actor,v)
    local c=v.components
    return summerComfort(actor.components.temperature) and c.equippable and c.equippable.equipslot==EQUIPSLOTS.HEAD
        and c.insulator and c.insulator:IsType(SEASONS.WINTER)
end
local function atHeatSpot(p,spot)
    return p:DistSq(spot)<=.25
end

-- In a locally chilled yard a heater can be enough for the current
-- spot but not for a trip. Reject the trip without immediately starting
-- the same failed warm-up again. Recheck on movement or heat loss.
local function atPlateau(h,t)
    if not h.chargeSpot then return false end
    local p=h.actor:GetPosition()
    if not atHeatSpot(p,h.chargeSpot) then h.chargeSpot=nil;return false end
    return Climate.AboveColdFloor(t) and t.delta and t:GetCurrent()+t.delta>reference(t,false)
        and GetTemperatureAtXZ(p.x,p.z)<TheWorld.state.temperature
end

function Climate.WorkTrip(h,home,seconds,target)
    local t=h.actor.components.temperature
    local risk=Climate.Trip(h,home,seconds,target,summerComfort(t))
    if risk and risk.direction=="cold" and atPlateau(h,t) then
        if not home and not target then return end
        risk.deferGear=true
    end
    return risk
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
        if stalled then h.chargeStalled,h.chargeSpot=GetTime(),c.spot end
        h.winterCharge=nil
        return
    end
    return {direction="cold",seconds=localHorizon,reason="warm up at the fire before going back to work"}
end

-- She stood two minutes at the chests on a winter night, eight paces from a
-- burning pit, and farmed on at 5 degrees by day. The Deerclops came at dusk,
-- and with 12 degrees to spend she froze running from it (E05). While a fire
-- burns at home she keeps enough heat to be driven from it.
Climate.RESERVE_DAY,Climate.RESERVE_NIGHT,Climate.RESERVE_FUEL=18,30,2400
-- She met the growl at 24 degrees and warmed herself at home until it landed (SV1).
Climate.RESERVE_EVE=45
local function winterReserve(h)
    local a=h.actor
    local t,home=a.components.temperature,h.materialHome
    if h.winterCharge or not TheWorld.state.iswinter or not home or not t or not t.overheattemp
        or (t.rate or 0)>=0 or t:GetCurrent()>=(require("wicker_raid_response").Eve() and Climate.RESERVE_EVE
            or TheWorld.state.isday and Climate.RESERVE_DAY or Climate.RESERVE_NIGHT)
        or h.chargeStalled and GetTime()-h.chargeStalled<60 or a:GetPosition():DistSq(home)>28^2 then return end
    for _,v in ipairs(TheSim:FindEntities(home.x,0,home.z,24,{"HASHEATER"},{"INLIMBO","burnt"})) do
        local heater=v:IsValid() and Climate.StationaryHeater(v)
        local heat=heater and heater:IsExothermic() and heater:GetHeat(a)
        if heat and heat>Climate.WarmTarget(t) and h:available(v) then
            return {direction="cold",seconds=localHorizon,reason="keep warm in winter while the fire burns"}
        end
    end
    -- By day the pit is out, and she farmed at 5 to 10 degrees beside fuel for
    -- thirty nights. With enough laid by she lights it for this too.
    if (h.strategyFuel or 0)<Climate.RESERVE_FUEL then return end
    for _,v in ipairs(h.nearby or {}) do
        if v:IsValid() and v.prefab=="firepit" and v.components.fueled and h:available(v)
            and v:GetPosition():DistSq(home)<=20^2 then
            return {direction="cold",seconds=localHorizon,reason="light the fire to keep warm in winter"}
        end
    end
end

function Climate.Local(h)
    local charge=warmCharge(h) or winterReserve(h)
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
        if request.coverOnly and v.prefab~="eyebrellahat"
            and (request.keepHands or v.prefab~="umbrella" and v.prefab~="grass_umbrella") then return end
        local c=v.components
        local ii,eq=c.inventoryitem,c.equippable
        if not ii or ii.islockedinslot or not h:available(v) or (counts[v.prefab] or 0)+(loose and 1 or 0)<=h:reserved(v.prefab) then return end
        local gain,stone=0,false
        -- She is letting the rain cool her: nothing that keeps it off.
        if hot and c.waterproofer and a._wickerSoak and GetTime()<a._wickerSoak then return end
        if eq and (c.insulator or c.heater) and not eq:IsRestricted(a) then
            local worn=inv:GetEquippedItem(eq.equipslot)
            if worn==v or worn and (worn.components.container and worn.prefab~="alterguardianhat" or worn.components.equippable.preventunequipping
                or lamps[worn.prefab] and require("wicker_dark").NeedsEquippedLight(a,worn,v)
                or require("wicker_rain").KeepCover(a,worn,v)
                or require("wicker_rain").StormHead(a,eq.equipslot,v)) then return end
            -- A work tool took the hand back from the shade: finish that piece
            -- of work. They traded places 924 times in one day of sowing (E05).
            local shaded,taken=v._wickerEquippedAt,worn and worn._wickerEquippedAt
            if hot and shaded and taken and taken>=shaded and taken-shaded<60 and GetTime()-taken<40
                and eq.equipslot==EQUIPSLOTS.HANDS and not a.components.temperature:IsOverheating() then return end
            if worn and TheWorld.state.israining and worn.components.waterproofer and
                worn.components.waterproofer:GetEffectiveness()>(c.waterproofer and c.waterproofer:GetEffectiveness() or 0) then return end
            gain=value(v)-value(worn)
            if life(a,v)<5 or gain>0 and losesProtection(a,request,worn) then return end
        elseif not held and v.prefab=="heatrock" and c.heater and c.temperature then
            -- Summer.Plan owns fridge exchanges, including a completely
            -- full pack. Taking a second stone here defeats the rotation.
            if hot and TheWorld.state.issummer and ii.owner and ii.owner:HasTag("fridge") then return end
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
            hot and Climate.SUMMER_GEAR_SIGHT or nil)
    elseif not carriedOnly and (not best or best.source>1) then
        local loose=Spare.Find(h,function(v) return benefit(v,false,true) end,hot and Climate.SUMMER_GEAR_SIGHT or nil)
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
-- Torch in hand she still stood two paces from a furnace at 68 degrees, night
-- after night, until she burned to death (E05). With light of her own, or while
-- there is daylight, she waits out of the furnaces' heat.
Climate.FURNACE_HOT=56
-- unlit: ask even though she has no light in hand to walk away by.
-- A furnace can stand inside a working cooling field. Only trust the
-- field while the native body update actually carries her out of danger.
function Climate.CoolingGround(a)
    local t=a.components.temperature
    if not GetTemperatureAtXZ or not t.overheattemp or (t.rate or 0)>=-.05
        or t:GetCurrent()+(t.delta or 0)>=t.overheattemp-2 then return false end
    local p=a:GetPosition()
    return GetTemperatureAtXZ(p.x,p.z)<t:GetCurrent()
end

function Climate.FurnaceHeat(h,unlit)
    local a=h.actor
    local t=a.components.temperature
    if not t or t:GetCurrent()<Climate.FURNACE_HOT or TheWorld.state.iswinter or TheWorld:HasTag("cave")
        or Climate.CoolingGround(a) then return false end
    if not unlit and TheWorld.state.isnight and require("wicker_dark").WornLightSeconds(a)<10 then return false end
    -- A furnace alarm at the open chest used to restart its full delay
    -- after each step away. Budget only this transfer and the exit leg
    -- used by LeaveExposure. A trip to a closed chest has no such grant.
    local lid=not unlit and a._wickerLid
    if lid and lid.step and lid.step:match("^WITHDRAW_") then
        local wait=lid.untilTime-GetTime()
        local speed=a.components.locomotor:GetRunSpeed()
        if wait>0 and speed>0 and Climate.FitsBeforeHeat(t,wait+11/speed) then return false end
    end
    local p=a:GetPosition()
    for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,10,{"HASHEATER"},{"INLIMBO","burnt"})) do
        if v.prefab=="dragonflyfurnace" then return true end
    end
    return false
end

local function heatSources(a,t,hot,radius)
    local p=a:GetPosition()
    local hazards,closest,nearest={},nil,math.huge
    for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,radius or 22,{"HASHEATER"},{"INLIMBO","burnt"})) do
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
    return hazards,closest
end

local function outsideHeat(hazards,q,reach)
    for _,v in ipairs(hazards) do
        if q:DistSq(v.point)<=(v.radius+reach)^2 then return false end
    end
    return true
end

-- Crossing a furnace on the way to a plot can already be the way out.
-- Keep only the current point interaction, with its native stopping range.
-- Never restart the progress timer or grant a second leg to the job.
function Climate.ExitingHeat(h,action,daylight,pending)
    if not pending or pending.ok~=nil or not pending.best or not action or action.target
        or action.action~=ACTIONS.TILL or not (TheWorld.state.issummer and TheWorld.state.isday)
        or not daylight or GetTime()-pending.progressTime>=1 then return false end
    local a=h.actor
    local t=a.components.temperature
    local q=action:GetActionPoint()
    local speed=a.components.locomotor:GetRunSpeed()
    if not q or speed<=0 or not t.overheattemp or (t.rate or 0)<=0 then return false end
    local walk=a:GetPosition():Dist(q)
    local eta=1.4*walk/speed+2
    if walk>20 or walk>pending.best+.5 or daylight<=eta or GetTime()+eta>=pending.deadline
        or not Climate.FitsBeforeHeat(t,eta) or not Climate.FurnaceHeat(h) then return false end
    local reach=require("wicker_land_navigation").NativeReach(a,action)
    local hazards,nearest=heatSources(a,t,true,walk+reach+10)
    return nearest and nearest.prefab=="dragonflyfurnace" and outsideHeat(hazards,q,reach) and safeLeg(a,q)
end

function Climate.LeaveExposure(h,hot,always)
    local a=h.actor
    local t=a.components.temperature
    local function exposed()
        if hot and Climate.CoolingGround(a) then return false end
        if always then return t:GetCurrent()>=Climate.FURNACE_HOT-6 end
        if not t.rate then return false end
        if hot then return t.rate>0 or t.overheattemp and t:GetCurrent()>=t.overheattemp end
        return t.rate<0 or t:GetCurrent()<=0
    end
    if not exposed() then return end
    local p=a:GetPosition()
    local hazards,closest=heatSources(a,t,hot)
    if not closest then return end
    local source=closest:GetPosition()
    local heading=math.atan2(p.z-source.z,p.x-source.x)
    local best,air
    for _,offset in ipairs({0,1,-1,2,-2,3,-3,4}) do
        local angle=heading+offset*math.pi/4
        local q=Vector3(p.x+11*math.cos(angle),0,p.z+11*math.sin(angle))
        if outsideHeat(hazards,q,.5) then
            local value=hot and GetTemperatureAtXZ and GetTemperatureAtXZ(q.x,q.z) or 0
            if (not best or value<air) and safeLeg(a,q) then
                best,air=q,value
                if not hot or air<t:GetCurrent() then break end
            end
        end
    end
    if best then return h:walkOut(closest,best,function() return exposed() and safeLeg(a,best) end) end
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
    local temporary
    for _,v in ipairs(fires) do
        if v.prefab=="coldfirepit" and (not h.summerPit or p:DistSq(v:GetPosition())<p:DistSq(h.summerPit:GetPosition())) then
            h.summerPit=v
        elseif v.prefab=="coldfire" and (not temporary or p:DistSq(v:GetPosition())<p:DistSq(temporary:GetPosition())) then
            temporary=v
        end
    end
    h.summerFire=temporary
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
    -- The home scan can outlive a building. Native distance already
    -- reads the transform during sort, before the heater checks below.
    if home then
        for _,v in ipairs(h.nearby or {}) do
            if v:IsValid() and heaters[direction][v.prefab] then sources[#sources+1]=v end
        end
    end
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
        -- An active machine defending the yard extinguishes every new
        -- flame. Keep using residual cold, but do not spend fuel on it.
        local flinger=pit and require("wicker_flingomatic")
        local suppressed=flinger and not flinger.CanFuel(h,v)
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
            if f and not hot and a.components.temperature:GetCurrent()<(TheWorld.state.iswinter and Climate.RESERVE_DAY or 8) then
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
            if point and useful() and (suppressed or not f or f.currentfuel>=fuelNeeded) then
                if options then
                    options[#options+1]={kind="heat",entity=v,action="WALKTO",resting=atHeatSpot(p,point)}
                else
                if hot and require("wicker_flingomatic").PauseForPit(h,v,inspect,TheWorld.state.isnight) then return true end
                if inspect then return true end
                if not atHeatSpot(p,point) then
                    return h:walkOut(v,point,function()return active() and useful() and safeLeg(a,point) end)
                end
                return false,true,v
                end
            -- An unlit pit in reach is fed even when no walk to its rim is
            -- clear from here: the way opens as she moves between the chest
            -- and the pit. Dropping the need mid-walk left a pit cold beside
            -- 110 charcoal all day (E05).
            elseif not suppressed and (point or p:DistSq(v:GetPosition())<=(hot and 30 or 2.2)^2) and f and heaters[direction][v.prefab]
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
        local function demand(fetching)
            -- Walking to the chest changes the route back to the pit. Replan
            -- that leg with fuel in hand, not halfway through a withdrawal.
            if active() and v:IsValid()
                and (fetching or hot or a:GetPosition():DistSq(v:GetPosition())<=2.2^2
                or fireApproach(a,v,coldPit.radius,hot)) then
                local missing=coldPit.needed-coldPit.fuel.currentfuel
                if missing>0 then return missing end
            end
        end
        if hot and refuel(h,v,home~=nil,true,demand,true) and require("wicker_flingomatic").PauseForPit(h,v,inspect,TheWorld.state.isnight) then return true end
        if not inspect and coldPit.point and p:DistSq(v:GetPosition())>3.5^2 and refuel(h,v,false,true,demand,true) then
            return h:walkOut(v,coldPit.point,function()
                return v:IsValid() and active() and require("wicker_flingomatic").CanFuel(h,v) and safeLeg(a,coldPit.point,true)
            end)
        end
        local fed=refuel(h,v,home~=nil,true,demand,inspect)
        if fed then return fed end
        if not hot and not inspect and not options and home and v:GetPosition():Dist(home)<=20
            and require("wicker_fire_fuel").Nearby(h,v,demand) then return true end
        if hot and coldPit.point and v.components.burnable and v.components.burnable:IsBurning() then
            if not atHeatSpot(p,coldPit.point) then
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

-- One winter night in a fire pit, in fuel worth a log each.
local NIGHT_LOAD=8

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
        -- Daytime firewood is also a heat reserve. Plan substitute fuel
        -- against the actual night once the light budget calls for it.
        local counts=h:counts()
        local count=math.min(Climate.WoodGoal(),(counts.log or 0)-h:reserved("log"))
        h.nightHearth,h.campFuel=fire,nil
        -- Five logs left in the house and 160 other lumps of fuel: she took
        -- none, hounds used up her dusk, and the pit went out on her (E05).
        -- Each of these burns as long as a log.
        if count<math.min(Climate.WoodGoal(),NIGHT_LOAD) then
            local name,most
            for _,id in ipairs({"driftwood_log","charcoal"}) do
                local n=(counts[id] or 0)-h:reserved(id)
                if n>=NIGHT_LOAD and (not most or n>most) then name,most=id,n end
            end
            -- Both burn for SMALL_FUEL. Pack the surplus the fire will
            -- actually accept, without spending the emergency torch reserve.
            local load=NIGHT_LOAD
            if not name then
                load=load*math.ceil((TUNING.MED_FUEL or 90)/(TUNING.SMALL_FUEL or 45))
                name=require("wicker_fire_fuel").KindlingLoad(h,counts,load)
            end
            if name then
                h.campFuel={name=name,count=load}
                if not h.actor.components.inventory:Has(name,load) then return load,name end
                return
            end
        end
        if count>0 and not h.actor.components.inventory:Has("log",count) then return count,"log" end
    else
        local count=math.min(require("wicker_camp_stock").WinterCampLogs(h.actor),(h:counts().log or 0)-h:reserved("log"))
        if count>0 and not h.actor.components.inventory:Has("log",count) then return count,"log" end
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
            -- A pit at the edge of cover may still be used from the safe
            -- side. Revalidate the service point as well as the fuel box.
            local function accessible()
                return not h.stormGuard or require("wicker_lightning").Allows(h,point)
            end
            if point and accessible() then
                local function demand(pack)
                    if not fire:IsValid() or not accessible() or not survival.NeedsNightSupplies(h,home)
                        or require("wicker_flingomatic").Suppresses(fire) then return end
                    local dusk,night=survival.NightWindow()
                    local rate=math.max(.01,f.rate*f.rate_modifiers:Get())
                    -- The last embers still burn after their light has shrunk inside the pit collider.
                    local fuel=require("wicker_fire_fuel")
                    if f.currentfuel<=0 and not fire.components.rainimmunity and (fire.prefab=="firepit" or fire.prefab=="coldfirepit") then
                        rate=fuel.RainRate(fire.prefab)*f.rate_modifiers:Get()
                    end
                    local goal=fuel.NightGoal(f.maxfuel,rate,night)
                    local missing=pack and goal-math.max(0,f.currentfuel-dusk*rate)
                        or math.min(f.maxfuel,dusk*rate+goal)-f.currentfuel
                    if missing>rate*2 then return missing end
                end
                local function burning()
                    return fire:IsValid() and fire.components.burnable and fire.components.burnable:IsBurning() and not f:IsEmpty()
                end
                local dist=a:GetPosition():Dist(fire:GetPosition())
                local speed=math.max(1,a.components.locomotor:GetRunSpeed())
                local eta=dist/speed
                local untilDark=survival.NightWindow()
                local seconds=f.currentfuel/math.max(.01,f.rate*f.rate_modifiers:Get())
                -- As night falls, approach the flame before shopping for more
                -- fuel. Distant or sleeping FX may not illuminate the kitchen.
                -- Camp stores can be on the far side of the hearth marker.
                -- Count the journey to storage and back to this particular fire.
                local storeRadius=require("wicker_home_range").StorageRadius
                -- A wayside fire drew her away from the return route. Five
                -- twigs kept it lit until 58 seconds before dawn. Only give
                -- up a safe walk home for a fire she can sustain herself.
                if untilDark>p:Dist(home)/speed+12 and p:DistSq(home)>storeRadius^2
                    and fire:GetPosition():DistSq(home)>storeRadius^2 and temp>=10 then
                    local fuel=require("wicker_fire_fuel")
                    local rate=math.max(.01,f.rate*f.rate_modifiers:Get())
                    local missing=fuel.NightGoal(f.maxfuel,rate,night)-math.max(0,f.currentfuel-untilDark*rate)
                    if not fuel.CarriesNight(h,fire,missing) then
                        local edge=home+(p-home)*(3.5/p:Dist(home))
                        local route=require("wicker_field_trip").Distance(a,p,edge,false)
                        if route and untilDark>route/speed+12 and not Climate.Trip(h,home,route/speed+4)
                            and h:homeward(home) then
                            h.nightHearth=nil
                            return true
                        end
                    end
                end
                h.nightHearth=fire
                local supplyTrip=(p:Dist(home)+2*storeRadius+home:Dist(fire:GetPosition()))/speed
                local canFetch=not TheWorld.state.isnight and untilDark>supplyTrip+20
                if canFetch and p:DistSq(home)<=storeRadius^2 then
                    -- A full pit can still run out before dawn. Allocate
                    -- fuel for later top-ups as well as the initial fill.
                    local function load()
                        if not TheWorld.state.isnight and fire:IsValid()
                            and survival.NightWindow()>a:GetPosition():Dist(fire:GetPosition())/speed+12 then
                            return demand(true)
                        end
                    end
                    local acted,ready=require("wicker_fire_fuel").PackNight(h,fire,load,untilDark+night)
                    if acted then return true end
                    -- Keep this load while waiting to light the pit. Packing
                    -- a second hearth would release the first load to tidy.
                    if ready and not burning() and temp>=10 and untilDark>eta+18 then return end
                end
                local getThere=dist>2.8 and burning() and seconds>eta+5 and untilDark<=eta+25
                -- Bring fuel back before dusk, but don't spend a night's
                -- supply lighting an empty pit in daylight. When a torch
                -- cannot be made, ordinary unreserved twigs can save her.
                local imminent=untilDark<=eta+6
                if not getThere and demand() then
                    if imminent or burning() or temp<10 then
                        if survival.UseFuel(h,fire,canFetch,not imminent,demand,true)
                            and require("wicker_flingomatic").PauseForPit(h,fire,false,true) then return true end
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
        return Spare.Work(h,v,same,"PICK_UP_CLIMATE_GEAR",request.direction=="hot" and Climate.SUMMER_GEAR_SIGHT or nil)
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
    -- A cold stone frees the hand for tools. The eyebrella occupies the
    -- head, so crossing into the work area must not cancel its pickup.
    if not walkingToCool and h.bladeOut and GetTime()<h.bladeOut then return end
    local request={direction="hot",seconds=TUNING.SEG_TIME*2,coverOnly=true,
        keepHands=not walkingToCool and Climate.BareHands(h)}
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
        if ice and (ice.kind=="swap" or ice.kind=="chill" or ice.kind=="eat" or ice.kind=="take" or ice.kind=="stage") then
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
        if hot and summer and summer.NeedsStone then
            charge=summer.NeedsStone(h,counts,resting)
        end
        if charge then recipes[#recipes+1]="heatrock" end
        local function usefulRecipe(name,stock)
            if name=="heatrock" and hot and summer and summer.NeedsStone then
                return summer.NeedsStone(h,stock,resting)
            end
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
        local acted,why,delay,signal=fallback(h,hot,home,active)
        if acted or why then return acted,why,delay,signal end
    end
    -- Sources are looked for within 45. Shaken off by the giant 82 from home,
    -- she stood there from 17 degrees down to 8 with the hearth unvisited (SV1).
    if not hot and home and not (h.context and h.context.raid) and a:GetPosition():DistSq(home)>40^2
        and a.components.temperature:GetCurrent()<20 and h.homeward then
        local acted=h:homeward(home)
        if acted then return acted end
    end
    return false,"waiting for safe temperature or usable climate supplies",3,"temperature"
end

return Climate
