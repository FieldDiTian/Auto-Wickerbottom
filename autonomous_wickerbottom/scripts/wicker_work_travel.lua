-- Attribute movement to confirmed, optional work at a second area of the
-- same home. A third confirmed area resolves whether the previous departure
-- led straight back. An interrupted leg is never a completed route sample.
local Work = {}
local AREA = 8
local MIN_SWITCH = 6
local MAX_IDLE = 60
local fieldWork = {tend=true,water=true,clean=true,sow=true,hoe=true,harvest=true,open_giant=true,collect_giant=true,fertilize=true}
local resourceWork = {pick=true,pickup=true,CHOP=true,DIG=true,MINE=true,feed_transplant=true}
local simpleWork = {gather=true,harvest=true,harvest_book=true,timber_cleanup=true,tend=true,store=true,collect_dishes=true}
local nativeWork = {PICK=true,PICKUP=true,HARVEST=true,CHOP=true,DIG=true,MINE=true,INTERACT_WITH=true,
    PLANTSOIL=true,PLANT=true,TILL=true,FERTILIZE=true,STORE=true,RUMMAGE=true,BRUSH=true,COOK=true,
    HAMMER=true,TRANSFER=true,WALKTO=true,POUR_WATER_GROUNDTILE=true}

local function position(entity)
    return entity and entity.GetPosition and entity:IsValid() and entity:GetPosition() or nil
end

local function destination(option)
    if not option or not option.tier or option.tier>2 then return end
    local id,p=option.id,option.target
    if type(p)~="table" or p.supply or p.roundTrip or p.following
        or p.penTransit or p.observeHere or p.makesRoom or p.orderId then return end
    if id=="farm" then
        if not fieldWork[p.action] then return end
    elseif id=="resources" then
        if not resourceWork[p.kind] and not (p.kind=="drying_rack" and p.stage=="collect") then return end
    elseif id=="food_storage" then
        if p.stage~="put" then return end
    elseif id=="care_beefalo" then
        if p.kind~="brush" or p.method~="use" then return end
    elseif id=="dragonpie" then
        if p.kind~="harvest" and p.kind~="cook" then return end
    elseif not simpleWork[id] then return end
    return position(p.entity) or p.tile or p.point
end

local function baseKey(home)
    return string.format("%.2f,%.2f",home.x,home.z)
end

local function area(home,p)
    return math.floor((p.x-home.x)/AREA+.5)..","..math.floor((p.z-home.z)/AREA+.5)
end

local function distance(a,b)
    return math.sqrt((a.x-b.x)^2+(a.z-b.z)^2)
end

local function key(base,from,to,id)
    return base.."/"..from..">"..to.."/"..id
end

function Work.Reset(actor)
    actor._wickerWorkTravel=nil
end

function Work.Sample(model,actor)
    local state=actor._wickerWorkTravel
    local leg=state and state.leg
    if not model or not leg then return end
    local now=GetTime()
    local here=actor:GetPosition()
    local dt=now-leg.sampleAt
    local d=distance(here,leg.sample)
    -- Long tick gaps, teleports and world restores break attribution.
    if dt<0 or dt>5 or d>math.max(3,dt*30) then Work.Reset(actor); return end
    if dt>0 and d>.001 then
        leg.seconds=leg.seconds+dt
        leg.distance=leg.distance+d
    end
    leg.sample,leg.sampleAt=here,now
end

function Work.Begin(model,actor,home,option,action,detour)
    local goal=destination(option)
    local native=action and action.action and action.action.id
    local target=action and (position(action.target) or (action.GetActionPoint and action:GetActionPoint()))
    if not model or not home or not goal or not nativeWork[native] or action.wickerRetreat or action.wickerCombat
        or (option.id=="farm" and option.target.action=="water" and native~="POUR_WATER_GROUNDTILE")
        or (native=="RUMMAGE" and option.id~="store" and option.id~="food_storage" and option.id~="resources")
        or (target and distance(goal,target)>MIN_SWITCH) then
        Work.Reset(actor)
        return
    end
    local base=baseKey(home)
    local dest=area(home,goal)
    local now=GetTime()
    local here=actor:GetPosition()
    local state=actor._wickerWorkTravel
    -- A true deadline changes what was feasible. Keep the farm as the
    -- next confirmed origin without counting this emergency return as waste.
    if option.target.deadlineDue then state=nil end
    if not state or state.base~=base or (state.leg and (state.leg.area~=dest or state.leg.id~=option.id)) or
        (not state.leg and state.last and (now-state.last.at>MAX_IDLE or distance(here,state.last)>4)) then
        state={base=base}
        actor._wickerWorkTravel=state
    end
    local leg=state.leg or {area=dest,id=option.id,distance=0,seconds=0}
    leg.x,leg.z=goal.x,goal.z
    leg.sample,leg.sampleAt=here,now
    leg.waypoint=detour or native=="WALKTO"
    state.leg=leg
end

function Work.Finish(model,actor,confirmed)
    if not confirmed then Work.Reset(actor); return end
    Work.Sample(model,actor)
    local state=actor._wickerWorkTravel
    local leg=state and state.leg
    if not leg or leg.waypoint then return end
    local here=actor:GetPosition()
    if distance(here,leg)>MIN_SWITCH then Work.Reset(actor); return end
    local last=state.last
    if last and last.area~=leg.area and distance(last,here)>=MIN_SWITCH and leg.distance>0 then
        local prior=state.departure
        if prior then
            local returned=prior.from==leg.area
            model:RecordWorkMetric(prior.key,"returnRate",returned and 1 or 0)
            if returned then
                model:RecordWorkMetric(prior.key,"returnSeconds",leg.seconds)
                model:RecordWorkMetric(prior.key,"returnDistance",leg.distance)
            end
        end
        local route=key(state.base,last.area,leg.area,leg.id)
        model:RecordWorkMetric(route,"walkingSeconds",leg.seconds)
        model:RecordWorkMetric(route,"walkingDistance",leg.distance)
        state.departure={key=route,from=last.area}
    elseif last and last.area~=leg.area then
        -- Two adjacent plants can straddle a cell edge. That is still one
        -- visit; don't replace its area until a substantial walk occurs.
        leg.area=last.area
    end
    state.last={area=leg.area,x=here.x,z=here.z,at=GetTime()}
    state.leg=nil
end

function Work.Instant(model,actor,home,option)
    Work.Begin(model,actor,home,option,{action={id="TRANSFER"}})
    Work.Finish(model,actor,true)
end

function Work.Cost(model,actor,home,option,speed)
    if not model or not model.enabled or not home then return 0 end
    local goal=destination(option)
    if not goal then return 0 end
    local plan=option.target
    if plan.urgent or plan.deadlineDue or plan.continuing or
        (option.id=="farm" and plan.action=="water") then return 0 end
    local here=actor:GetPosition()
    local base=baseKey(home)
    local state=actor._wickerWorkTravel
    local last=state and state.base==base and state.last
    if not last or GetTime()-last.at>MAX_IDLE then
        -- A restored world has learned routes but no in-flight attribution.
        -- Start this estimate from where the resident actually stands.
        last={x=here.x,z=here.z,area=area(home,here)}
    end
    local dest=area(home,goal)
    if last.area==dest then return 0 end
    local remaining=distance(here,goal)
    if remaining<MIN_SWITCH then return 0 end
    local route=model:WorkRoute(key(base,last.area,dest,option.id))
    if not route or not route.walkingSeconds or not route.walkingDistance then return 0 end
    -- Scale the measured walk down once part of this approach is complete.
    -- The ordinary ETA already charges the straight-line trip.
    local fraction=math.min(1,remaining/math.max(1,distance(last,goal)))
    local extra=math.max(0,route.walkingSeconds.mean*fraction-remaining/math.max(1,speed or 1))
    local back=route.returnRate and route.returnSeconds and route.returnRate.mean*route.returnSeconds.mean or 0
    -- One point per three seconds of avoidable walking, capped so deadlines
    -- and strongly preferred work within the same scheduling tier still win.
    return math.min(8,(extra+back)/3)
end

return Work
