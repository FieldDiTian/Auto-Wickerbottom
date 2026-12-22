local Routes={}
local Routes=require("wicker_survey_routes")
local History=require("wicker_history")

local function clock()
    return (TheWorld.state.cycles+TheWorld.state.time)*TUNING.TOTAL_DAY_TIME
end
local function point(p) return Vector3(p.x,0,p.z) end
local function identity(home,king)
    return table.concat({"gold-path",home.x,home.z,king.x,king.z},"/")
end
local function nearest(at,points)
    local best,distance
    for i,p in ipairs(points) do
        local d=at:DistSq(point(p))
        if not best or d<distance then best,distance=i,d end
    end
    return best
end
local geometry=setmetatable({},{__mode="k"})
local function measure(lane,home,king)
    if geometry[lane] then return geometry[lane] end
    local from=home
    local distance=0
    local g={prefix={}}
    for i,node in ipairs(lane.points) do
        local p=point(node)
        distance,from=distance+from:Dist(p),p
        g.prefix[i]=distance
    end
    g.full=distance+from:Dist(king)
    geometry[lane]=g
    return g
end

function Routes.Estimate(h,home,king,lane,returning)
    local model=TheWorld.components.wicker_experience
    local at=h.actor:GetPosition()
    local speed=math.max(1,h.actor.components.locomotor:GetRunSpeed())
    local g=measure(lane,home,king)
    local full=g.full
    local raw=full/speed*1.4
    local out=model:Predict(lane.key,"outbound",nil)
    local total=model:Predict(lane.key,"roundtrip",nil)
    -- Legacy saves measured native point-to-point travel exclusively.
    if lane.name=="direct" and (not out or not total) then
        local legacy=History.Route(home,king)
        out=out or model:Predict(legacy,"outbound",nil)
        total=total or model:Predict(legacy,"roundtrip",nil)
    end
    out=out or raw
    local back=total and math.max(full/speed,total-out) or math.max(raw,out)+6
    if returning then
        local marker=lane.back and lane.points[lane.back]
        local rem=marker and at:Dist(point(marker))+g.prefix[lane.back] or at:Dist(home)
        return math.max(rem/speed,back*rem/math.max(1,full))
    end
    local marker=lane.points[lane.next]
    local remaining=marker and at:Dist(point(marker))+full-g.prefix[lane.next] or at:Dist(king)
    out=math.max(remaining/speed,out*remaining/math.max(1,full))
    return out,out+back+8
end

local function edgeKey(base,a,b)
    return table.concat({base,"edge",a.x,a.z,b.x,b.z},"/")
end

function Routes.Options(h,home,king,trip,returning)
    local owner=TheWorld.components.wicker_survivor
    local base=identity(home,king)
    local current=trip and trip.lane
    local now=clock()
    local closed=owner.tradeRoads or {}
    local options={}
    local atlas=require("robot/atlas")
    local view=atlas.RouteMap(TheWorld)
    local speed=h.actor.components.locomotor:GetRunSpeed()
    local direction=returning and "/back" or "/out"
    local function add(lane)
        if (closed[lane.key..direction] or 0)>now then return end
        if next(closed) then
            local index=returning and (lane.back or 0) or lane.next
            local step=returning and -1 or 1
            for i=index,returning and 1 or #lane.points,step do
                local a,b=lane.points[i-step],lane.points[i]
                if a and b and (closed[edgeKey(base,a,b)] or 0)>now then return end
            end
        end
        local eta,total=Routes.Estimate(h,home,king,lane,returning)
        local risk=TheWorld.components.wicker_experience:Predict(lane.key,"blocked",0)
        local prev,extra=h.actor:GetPosition(),0
        local first=returning and (lane.back or 0) or lane.next
        for i=first,returning and 1 or #lane.points,returning and -1 or 1 do
            local to=lane.points[i]
            extra=extra+atlas.Cost(view,prev,to,speed)
            prev=to
        end
        extra=extra+atlas.Cost(view,prev,returning and home or king,speed)
        options[#options+1]={lane=lane,eta=eta,total=total,score=(total or eta)+extra+risk*TUNING.TOTAL_DAY_TIME/4}
    end
    if current and current.base==base then
        add(current)
        -- Retain the active lane as a candidate alongside other safe returns.
    end
    local paths=Routes.TradePaths(owner,home,king)
    paths[#paths+1]={name="direct",points={}}
    local at=h.actor:GetPosition()
    for _,lane in ipairs(paths) do
        lane.base,lane.key=base,base.."/"..lane.name
        local near=nearest(at,lane.points)
        lane.next=at:DistSq(home)<=8^2 and 1 or near or 1
        if returning then lane.back=near end
        if not current or current.key~=lane.key then add(lane) end
    end
    table.sort(options,function(a,b)
        if (a.lane==current)~=(b.lane==current) then return a.lane==current end
        return a.score<b.score or a.score==b.score and a.lane.key<b.lane.key
    end)
    return options
end

function Routes.Daylight(total)
    local hounds=TheWorld.components.hounded
    if not TheWorld.state.isday or hounds and (hounds:GetWarning() or hounds:GetAttacking()) then return false end
    local clockComponent=TheWorld.net and TheWorld.net.components.clock
    local remaining=clockComponent and clockComponent:GetTimeUntilPhase("dusk") or
        TUNING.DAY_SEGS_DEFAULT*TUNING.SEG_TIME*(1-TheWorld.state.timeinphase)
    return total<remaining
end

local function block(owner,trip,leg,cause,attributed)
    local lane=trip.lane
    if not lane then return end
    owner.tradeRoads=owner.tradeRoads or {}
    local now=clock()
    for key,untilTime in pairs(owner.tradeRoads) do
        if untilTime<=now then owner.tradeRoads[key]=nil end
    end
    local untilTime=now+(attributed and TUNING.TOTAL_DAY_TIME/4 or 8)
    owner.tradeRoads[lane.key..(leg.returning and "/back" or "/out")]=untilTime
    if attributed and leg.edge then owner.tradeRoads[leg.edge]=untilTime end
    if attributed then owner.inst.components.wicker_experience:RecordMetric(lane.key,"blocked",1) end
    trip.routeEvents=trip.routeEvents or {}
    if #trip.routeEvents>=8 then table.remove(trip.routeEvents,1) end
    trip.routeEvents[#trip.routeEvents+1]={route=lane.key,at=now,elapsed=now-trip.startedAt,
        reason=cause,returning=leg.returning,x=leg.x,z=leg.z}
    trip.lane,trip.leg,trip.disrupted=nil,nil,true
end

function Routes.Interrupted(owner,task,event,reason,observation)
    local trip=owner.exchange
    local leg=trip and trip.leg
    local step=task.inProgress
    if not leg or not step or step.action~=leg.label then return false end
    trip.leg=nil
    if leg.invalid or reason=="world_reload" then return false end
    if event=="interrupted" then
        if reason=="pursuit" and observation and observation.homeX and
            (observation.x-observation.homeX)^2+(observation.z-observation.homeZ)^2>8^2 then block(owner,trip,leg,reason,true) end
        return false
    end
    local stranded=observation and leg.x and (observation.x-leg.x)^2+(observation.z-leg.z)^2>4
    if leg.obstruction or reason=="NO_PATH" or reason=="NO_PATH_FOUND" or reason=="timeout" and stranded then
        -- Only the outstanding village WALKTO can close a route. GIVE, payout,
        -- hunger, spoiling eggs and global warnings cannot supply this sample.
        block(owner,trip,leg,leg.obstruction or reason,true)
        return true
    end
    -- A generic buffered-action rejection is enough to replan, but does
    -- not prove the route itself was blocked.
    if reason=="native action failed" then
        block(owner,trip,leg,reason,false)
        return true
    end
    return false
end

function Routes.TookPath(lane)
    return lane and (lane.name=="direct" or lane.next>#lane.points)
end

function Routes.StartReturn(trip)
    if trip.lane then trip.lane.back=trip.lane.reached end
    trip.leg=nil
end

-- Changes to next/reached/back are committed only at an observed waypoint.
local function advance(lane,index,returning)
    if returning then lane.back=index-1
    else lane.reached,lane.next=index,index+1 end
end
function Routes.Walk(h,trip,returning,home,finalPoint,valid)
    local lane=trip.lane
    local at=h.actor:GetPosition()
    local index=lane.next
    if returning then index=lane.back end
    while index and lane.points[index] and at:DistSq(point(lane.points[index]))<=4 do
        advance(lane,index,returning)
        if returning then index=lane.back else index=lane.next end
    end
    local marker=index and lane.points[index]
    local dest=marker and point(marker) or finalPoint
    local label=returning and "RETURN_VILLAGE_ROUTE" or "VISIT_REMEMBERED_PIG_KING"
    local owner=TheWorld.components.wicker_survivor
    local function send(action)
        local target=dest or action:GetActionPoint()
        local leg={label=label,returning=returning,x=target.x,z=target.z}
        local previous=marker and lane.points[index+(returning and 1 or -1)]
        if previous and at:DistSq(point(previous))<=4 then leg.edge=edgeKey(lane.base,previous,marker) end
        trip.leg=leg
        action.wickerStep=label
        local nextScan=0
        action.validfn=function()
            if owner.exchange~=trip or trip.leg~=leg then return false end
            leg.invalid=valid and not valid() or nil
            if leg.invalid then return false end
            if marker and GetTime()>=nextScan and h.actor:GetPosition():DistSq(dest)<=24^2 then
                nextScan=GetTime()+1
                local clear,why=Routes.LocalRoute(h,dest)
                if not clear then leg.obstruction=why end
            end
            return not leg.obstruction
        end
        if marker then
            action:AddSuccessAction(function()
                if owner.exchange==trip and trip.leg==leg and h.actor:GetPosition():DistSq(dest)<=4 then
                    advance(lane,index,returning)
                    trip.leg=nil
                else action.wickerEffect=false end
            end)
        end
        h.submit(action)
    end
    if returning and not marker then return h:homeward(home,send) end
    send(BufferedAction(h.actor,nil,ACTIONS.WALKTO,nil,dest))
    return true
end

return Routes
