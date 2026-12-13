local Search={}
local STEP=16
local ID="scout_pig_king"
local dirs={{1,0},{0,1},{-1,0},{0,-1}}
local villageHints={pighouse=6,sanityrock=4,insanityrock=4,deciduoustree=1}
local function key(i,j) return i..","..j end
local function clock() return (TheWorld.state.cycles+TheWorld.state.time)*TUNING.TOTAL_DAY_TIME end
local function position(base,i,j) return Vector3(base.x+i*STEP,0,base.z+j*STEP) end
local function warning()
    local w=TheWorld.components.hounded
    return w and (w:GetWarning() or w:GetAttacking())
end
local function localRoute(h,goal,sight)
    local actor=h.actor
    local from=actor:GetPosition()
    sight=sight or 24
    if from:DistSq(goal)>sight^2 then return false,"outside local sight" end
    if not TheWorld.Pathfinder:IsClear(from.x,0,from.z,goal.x,0,goal.z,actor.components.locomotor.pathcaps or {}) then
        return false,"obstructed path"
    end
    local delta=goal-from
    local hazards=TheSim:FindEntities(from.x,0,from.z,sight,nil,{"INLIMBO","FX","playerghost"},{"hostile","tentacle","fire","werepig","_combat"})
    for _,v in ipairs(hazards) do
        local c=v.components.combat
        local enemy=v:HasTag("hostile") or v:HasTag("werepig") or v:HasTag("tentacle") or c and c.target==actor
        local fire=v:HasTag("fire") and not v:HasTag("campfire")
        if v~=actor and (fire or enemy and not (v.components.health and v.components.health:IsDead())
            and not actor.components.combat:IsAlly(v)) then
            local q=v:GetPosition()-from
            local u=math.max(0,math.min(1,(q.x*delta.x+q.z*delta.z)/math.max(.01,delta:LengthSq())))
            if (from+delta*u):DistSq(v:GetPosition())<9^2 then return false,"hazard on approach" end
        end
    end
    local steps=math.max(4,math.ceil(math.sqrt(from:DistSq(goal))/6))
    for n=1,steps do
        local p=from+delta*(n/steps)
        if not TheWorld.Map:IsAboveGroundAtPoint(p:Get()) or not TheWorld.Map:IsPassableAtPoint(p:Get())
            or require("wicker_land_navigation").NearHole(TheWorld.Map,p) then return false,"impassable terrain" end
    end
    return true
end

-- The survey records a parent only after WALKTO actually reaches a node.
-- Register entrances while the King and the link to the node are both local.
function Search.SawTrader(h,home,king)
    local survey=TheWorld.components.wicker_survivor.kingSurvey
    local base=survey and home and survey.bases[key(home.x,home.z)]
    if not base then return end
    local at=h.actor:GetPosition()
    local village=key(king.x,king.z)
    base.traders=base.traders or {}
    local ends=base.traders[village] or {}
    base.traders[village]=ends
    local i,j=math.floor((at.x-base.x)/STEP+.5),math.floor((at.z-base.z)/STEP+.5)
    for di=-1,1 do
        for dj=-1,1 do
            local id=key(i+di,j+dj)
            local node=base.nodes[id]
            if node and node.parent then
                local p=position(base,node.i,node.j)
                local d=at:DistSq(p)
                local old=ends[id]
                if d<=STEP^2 and (not old or d+1<old.gap) and (d<=4 or localRoute(h,p)) then
                    ends[id]={x=at.x,z=at.z,gap=d}
                end
            end
        end
    end
end

function Search.TradePaths(owner,home,king)
    local b=owner.kingSurvey and owner.kingSurvey.bases[key(home.x,home.z)]
    local paths={}
    if not b then return paths end
    local ends={}
    for id,entry in pairs(b.traders and b.traders[key(king.x,king.z)] or {}) do ends[id]=entry end
    -- Older saves have visited nodes but no recorded village entrances.
    -- A reached node within King sight can end the surveyed section. Only
    -- its parent chain is promised; acquiring the King is still actor-local.
    local i,j=math.floor((king.x-b.x)/STEP+.5),math.floor((king.z-b.z)/STEP+.5)
    for di=-2,2 do
        for dj=-2,2 do
            local id=key(i+di,j+dj)
            local n=b.nodes[id]
            if n and n.parent and not ends[id] and position(b,n.i,n.j):DistSq(king)<=22^2 then
                ends[id]={gap=0}
            end
        end
    end
    for id,entry in pairs(ends) do
        local reverse={}
        local node=b.nodes[id]
        while node and node.parent and (not node.blocked or node.blocked<=clock()) do
            reverse[#reverse+1]={x=b.x+node.i*STEP,z=b.z+node.j*STEP}
            local parent=b.nodes[node.parent]
            if not parent or parent.depth>=node.depth then node=nil;break end
            node=parent
        end
        if node and not node.parent and #reverse>0 then
            local points={{x=b.x,z=b.z}}
            for n=#reverse,1,-1 do points[#points+1]=reverse[n] end
            if entry.gap>4 then points[#points+1]={x=entry.x,z=entry.z} end
            paths[#paths+1]={name="survey/"..id,points=points}
        end
    end
    return paths
end

Search.LocalRoute=localRoute

-- Every edge is observed from a point already reached. Persist only plain
-- coordinates and observations. The parent links are confirmed walk routes.
local function inspect(h,base,node)
    local center=position(base,node.i,node.j)
    if h.actor:GetPosition():DistSq(center)>4 then return end
    local now=clock()
    if node.checked and now-node.checked<TUNING.TOTAL_DAY_TIME/4 then return end
    node.checked=now
    local at=h.actor:GetPosition()
    local hints=TheSim:FindEntities(at.x,0,at.z,24,nil,{"INLIMBO","burnt"},{"pig_house","tree","sanityrock","insanityrock"})
    node.edges=node.edges or {}
    for dir,delta in ipairs(dirs) do
        local i,j=node.i+delta[1],node.j+delta[2]
        local id=key(i,j)
        if not base.nodes[id] then
            local p=position(base,i,j)
            local open,why=localRoute(h,p)
            local hint=RoadManager and RoadManager:IsOnRoad(p:Get()) and 3 or 0
            for _,v in ipairs(hints) do
                local weight=villageHints[v.prefab]
                if weight and p:DistSq(v:GetPosition())<center:DistSq(v:GetPosition()) then
                    hint=math.max(hint,weight)
                end
            end
            node.edges[dir]={i=i,j=j,hint=hint,reason=why,blocked=not open and now+TUNING.TOTAL_DAY_TIME/4 or nil}
        end
    end
end

local function budget(s,legs)
    return legs*STEP*1.5/math.max(s.speed,1)+14
end
local function eligible(h,s,seconds,mayPack)
    local c=TheWorld.net and TheWorld.net.components.clock
    local daylight=c and c:GetTimeUntilPhase("dusk") or s.untilDark
    if not TheWorld.state.isday or not daylight or daylight<=seconds or warning() then return false,"insufficient safe daylight" end
    if s.need or s.retreat or s.cow or s.pen or s.plant or s.field and s.field.urgent then return false,"more urgent work" end
    if h.actor.components.health:GetPercent()<.75 then return false,"low health" end
    local light,kind=s.lightSeconds,nil
    if light==nil then light,kind=require("wicker_light_budget").LightSupply(h.actor) end
    if kind~="unlimited" and (light or 0)<seconds then return false,"insufficient backup light for the trip" end
    local provision=s.rationPlan and s.rationPlan(seconds,{id=ID,home=s.home})
    if provision and (provision.kind=="ready" or mayPack and provision.kind=="fetch") then return true end
    return false,"insufficient carried food"
end
local function frontier(h,base,only,s)
    local best,score
    local affordable={}
    for id,n in pairs(only and {[only]=base.nodes[only]} or base.nodes) do
        local reachable=true
        local ancestor=n
        while ancestor and reachable do
            reachable=not ancestor.blocked or ancestor.blocked<=clock()
            ancestor=base.nodes[ancestor.parent]
        end
        for dir,e in pairs(reachable and n.edges or {}) do
            local nextID=key(e.i,e.j)
            if not base.nodes[nextID] and (not e.blocked or clock()>=e.blocked) then
                local reserve=only and n.depth+2 or 2*(n.depth+1)
                if affordable[reserve]==nil then affordable[reserve]=eligible(h,s,budget(s,reserve),not only) end
                local value=e.hint*10+(dir==base.heading and 5 or 0)+math.min(n.depth,100)*.02
                if affordable[reserve] and (not best or value>score or value==score and (id.."/"..dir)<(best.from.."/"..best.dir)) then
                    best,score={from=id,dir=dir,i=e.i,j=e.j},value
                end
            end
        end
    end
    return best
end
local function log(base,trip,reason)
    base.history=base.history or {}
    if #base.history>=24 then table.remove(base.history,1) end
    base.history[#base.history+1]={at=clock(),cell=trip.causeAt or trip.lastSurveyed or trip.at,reason=reason,discovered=trip.count}
end
function Search.Interrupt(owner,reason)
    local book=owner.kingSurvey
    local trip=book and book.trip
    if trip then
        if trip.back then
            trip.failedLeg=nil
            if reason~="world_reload" then trip.direct=true end
        else
            reason=trip.failedLeg or reason
            trip.back,trip.causeAt,trip.failedLeg=reason,trip.at,nil
            local b=book.bases[trip.base]
            local n=b.nodes[trip.from]
            local nextID=trip.route[trip.index]
            local edge=nextID and (b.nodes[nextID] or trip.at==trip.from and n.edges[trip.dir])
            if edge and (reason=="hazard on approach" or reason=="impassable terrain" or reason=="obstructed path"
                or reason=="native action failed" or reason=="timeout") then
                edge.reason,edge.blocked=reason,clock()+TUNING.TOTAL_DAY_TIME/4
            end
        end
    end
end

local function path(base,target)
    local route={}
    local nextID=target.from
    while nextID~="0,0" do
        table.insert(route,1,nextID)
        nextID=base.nodes[nextID].parent
    end
    route[#route+1]=key(target.i,target.j)
    return route
end
local function plan(stage,p,at,seconds)
    return {id=ID,stage=stage,tile=p,distance=at:Dist(p),roundTrip=seconds,eta=2,
        tier=stage=="return" and 2 or 1,urgency=stage=="start" and 35 or stage=="return" and 66 or 62,
        reason=stage=="return" and "return from village search" or "survey a locally observed route for the Pig King"}
end
local function returnWaypoint(h,goal)
    local at=h.actor:GetPosition()
    local delta=goal-at
    local length=math.sqrt(delta:LengthSq())
    if length<.25 then return end
    local step=math.min(STEP,length)
    local angle=math.atan2(delta.z,delta.x)
    for _,turn in ipairs({0,math.pi/4,-math.pi/4,math.pi/2.4,-math.pi/2.4}) do
        local p=at+Vector3(math.cos(angle+turn)*step,0,math.sin(angle+turn)*step)
        if p:DistSq(goal)<at:DistSq(goal) and localRoute(h,p) then return p end
    end
end
function Search.Observe(h,s,needsGold,needsVillage)
    local owner=TheWorld.components.wicker_survivor
    local book=owner.kingSurvey
    local trip=book and book.trip
    if not s.home then
        if trip then log(book.bases[trip.base],trip,"hearth lost");book.trip=nil end
        return
    end
    local at=h.actor:GetPosition()
    local homeID=key(s.home.x,s.home.z)
    if not trip and (not (needsGold or needsVillage) or owner.pigKing or not s.untilDark or at:DistSq(s.home)>8^2
        or TheWorld:HasTag("cave") or not eligible(h,s,budget(s,2),true)) then return end
    if not book then book={bases={}};owner.kingSurvey=book end
    local base=book.bases[trip and trip.base or homeID]
    if not base then
        base={x=at.x,z=at.z,nodes={["0,0"]={i=0,j=0,depth=0}},heading=1}
        book.bases[homeID]=base
    end
    if trip then
        local node=base.nodes[trip.at]
        if homeID~=trip.base then trip.back,trip.direct="hearth moved",true
        elseif owner.pigKing then trip.back="Pig King observed"
        elseif not needsGold and not needsVillage then trip.back=trip.forManure and "village survey no longer needed" or "gold target met" end
        if not trip.back then
            local seconds=budget(s,#trip.route-trip.index+1+base.nodes[trip.from].depth+1)
            local ok,why=eligible(h,s,seconds)
            if not ok then trip.back=why end
        end
        if not trip.back and not trip.route[trip.index] then
            inspect(h,base,node)
            local target=trip.count<4 and frontier(h,base,trip.at,s)
            if target then
                trip.from,trip.dir,trip.route,trip.index=target.from,target.dir,{key(target.i,target.j)},1
            else trip.back="survey leg complete" end
        end
        if trip.back then
            local goalID=trip.at
            if at:DistSq(position(base,node.i,node.j))<=4 then goalID=node.parent or "0,0" end
            local goal=base.nodes[goalID]
            local p=trip.direct and s.home or position(base,goal.i,goal.j)
            local out=plan("return",p,at,0);out.goalID=goalID
            return out
        end
        local id=trip.route[trip.index]
        local edge=base.nodes[trip.from].edges[trip.dir]
        local n=base.nodes[id] or edge
        local out=plan("travel",position(base,n.i,n.j),at,budget(s,#trip.route-trip.index+1+base.nodes[trip.from].depth+1))
        out.goalID=id
        return out
    end
    if base.retry and clock()<base.retry then return end
    inspect(h,base,base.nodes["0,0"])
    local target=frontier(h,base,nil,s)
    if not target then return end
    local route=path(base,target)
    if at:DistSq(position(base,0,0))>4 then table.insert(route,1,"0,0") end
    local seconds=budget(s,2*#route)
    if not eligible(h,s,seconds,true) then return end
    local first=base.nodes[route[1]] or target
    local out=plan("start",position(base,first.i,first.j),at,seconds)
    out.forManure=needsVillage and not needsGold or nil
    if out.forManure then out.reason="find a pig village to supply manure" end
    out.target,out.base,out.goalID,out.route=target,homeID,route[1],route
    return out
end

function Search.Work(h,s,p)
    local book=TheWorld.components.wicker_survivor.kingSurvey
    local trip=book and book.trip
    if p.stage~="return" and not eligible(h,s,p.roundTrip) then return false end
    if p.stage=="start" then
        if trip then return false end
        local t=p.target
        trip={forManure=p.forManure,base=p.base,at="0,0",from=t.from,dir=t.dir,route=p.route,index=1,count=0}
        book.trip=trip
    end
    if not trip then return false end
    local base=book.bases[trip.base]
    local dest=p.tile
    if p.stage=="return" then
        if h.actor:GetPosition():DistSq(s.home)<=8^2 then
            log(base,trip,trip.back)
            base.retry,base.heading=clock()+20,base.heading%4+1
            book.trip=nil
            local finished=trip.back=="Pig King observed" or trip.back=="survey leg complete" or trip.back=="gold target met" or trip.back=="village survey no longer needed"
            return finished and "completed" or "failed",trip.back
        end
        if not localRoute(h,dest) then
            dest=returnWaypoint(h,dest)
            if not dest then return false,"waiting for a safe local return route",3,"survey_return" end
        end
    else
        local ok,why=localRoute(h,p.tile)
        if not ok then Search.Interrupt(TheWorld.components.wicker_survivor,why);return false,why,1 end
    end
    local action=BufferedAction(h.actor,nil,ACTIONS.WALKTO,nil,dest)
    action.wickerStep=p.stage=="return" and "RETURN_VILLAGE_SURVEY" or "SURVEY_VILLAGE_ROUTE"
    local recheck=GetTime()+1
    action.validfn=function()
        if book.trip~=trip or p.stage~="return" and (trip.back or not TheWorld.state.isday or warning()) then return false end
        if GetTime()>=recheck then
            recheck=GetTime()+1
            local safe,why=localRoute(h,dest)
            if not safe then trip.failedLeg=why;return false end
        end
        return not trip.failedLeg
    end
    action:AddSuccessAction(function()
        if book.trip~=trip or h.actor:GetPosition():DistSq(dest)>4 then action.wickerEffect=false;return end
        if p.stage=="return" and (trip.direct or h.actor:GetPosition():DistSq(p.tile)>4) then return end
        if not base.nodes[p.goalID] then
            local parent=base.nodes[trip.from]
            local e=parent.edges[trip.dir]
            base.nodes[p.goalID]={i=e.i,j=e.j,parent=trip.from,depth=parent.depth+1}
            trip.count=trip.count+1
            trip.lastSurveyed=p.goalID
        end
        trip.at=p.goalID
        if p.stage~="return" then trip.index=trip.index+1 end
        inspect(h,base,base.nodes[p.goalID])
    end)
    h.submit(action)
    return true
end
return Search
