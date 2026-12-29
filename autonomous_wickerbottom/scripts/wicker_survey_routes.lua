-- Passive queries shared by expeditions. Reading a route never starts or
-- resumes the Pig King survey that recorded its waypoints.
local Routes={}
local Shade=require("wicker_brightshade")
local Hazard=require("wicker_route_hazards")
local PigField=require("wicker_pig_field")
local STEP=16
local function key(i,j) return i..","..j end
local function clock() return (TheWorld.state.cycles+TheWorld.state.time)*TUNING.TOTAL_DAY_TIME end
local function position(base,i,j) return Vector3(base.x+i*STEP,0,base.z+j*STEP) end
local function localRoute(h,goal,sight)
    local actor=h.actor
    local from=actor:GetPosition()
    sight=sight or 24
    if from:DistSq(goal)>sight^2 then return false,"outside local sight" end
    if not TheWorld.Pathfinder:IsClear(from.x,0,from.z,goal.x,0,goal.z,actor.components.locomotor.pathcaps or {}) then
        return false,"obstructed path"
    end
    local crossing=Hazard.Crossing(from.x,from.z,goal.x,goal.z)
    if crossing then return false,crossing.." on approach" end
    local delta=goal-from
    local hazards=TheSim:FindEntities(from.x,0,from.z,sight,nil,{"INLIMBO","FX","playerghost"},{"hostile","tentacle","fire","werepig","_combat"})
    for _,v in ipairs(hazards) do
        local c=v.components.combat
        local enemy=v:HasTag("hostile") or v:HasTag("werepig") or v:HasTag("tentacle") or c and c.target==actor
        local fire=v:HasTag("fire") and not v:HasTag("campfire")
        if v~=actor and (fire or enemy and not Shade.Frozen(v) and not (v.components.health and v.components.health:IsDead())
            and not (require("wicker_pursuit").Bird(v) and (not c or c.target~=actor))
            and not actor.components.combat:IsAlly(v)) then
            local q=v:GetPosition()-from
            local u=math.max(0,math.min(1,(q.x*delta.x+q.z*delta.z)/math.max(.01,delta:LengthSq())))
            local gap=(from+delta*u):DistSq(v:GetPosition())
            if v:HasTag("werepig") then
                -- Saved paths must respect the same range as withdrawal.
                -- From inside it, keep the outward escape available.
                if gap<=PigField.WithdrawRange()^2 and (u>0 or goal:DistSq(v:GetPosition())<=q:LengthSq()) then
                    return false,"hazard on approach"
                end
            else
                local radius=require("wicker_pursuit").Knight(v) and TUNING.YOTH_KNIGHT_TARGET_DIST+1 or 9
                if gap<math.min(radius^2,q:LengthSq()) or gap<9^2 then return false,"hazard on approach" end
            end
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

function Routes.TradePaths(owner,home,king)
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

Routes.LocalRoute=localRoute
Routes.Step,Routes.Key,Routes.Position,Routes.Clock=STEP,key,position,clock
return Routes
