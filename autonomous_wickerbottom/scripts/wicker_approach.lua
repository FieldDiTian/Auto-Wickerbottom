-- Failed approaches are local to a moving actor and target. Each new attempt
-- starts from a freshly offered native action and its current destination.
local Approach={}
Approach.__index=Approach
local function point(a)
    if a.target and a.target:IsValid() then return a.target:GetPosition() end
    return a:GetActionPoint()
end

function Approach.new()
    return setmetatable({entities=setmetatable({},{__mode="k"}),positions={}},Approach)
end

function Approach:Entry(task,a,create)
    local p=point(a)
    if not p then return end
    local entries=a.target and self.entities or self.positions
    -- Each task needs at most one point destination between decisions.
    local id=a.target or task
    local name=a.wickerStep or a.action.id
    local e=entries[id]
    if e and (e.task~=task or e.name~=name or e.point:DistSq(p)>6*6 or GetTime()>e.expiry) then
        entries[id],e=nil,nil
    end
    if create and not e then
        e={task=task,name=name,point=p,tries=0,expiry=GetTime()+45}
        entries[id]=e
    end
    return e
end

-- IsPassableAtPoint also accepts visual ground overhangs. A native
-- interaction retry is a short walk on real tiles, or on the same boat.
local function footing(x,z,platform)
    local map=TheWorld.Map
    return map:IsAboveGroundAtPoint(x,0,z) or platform and map:GetPlatformAtPoint(x,0,z)==platform
end

local function clearLeg(actor,goal)
    local start=actor:GetPosition()
    if require("wicker_route_hazards").Crossing(start.x,start.z,goal.x,goal.z) then return false end
    local distance=math.sqrt(start:DistSq(goal))
    if distance>24 then return false end
    local platform=actor:GetCurrentPlatform()
    local map=TheWorld.Map
    local pathcaps=actor.components.locomotor.pathcaps or {}
    if not TheWorld.Pathfinder:IsClear(start.x,0,start.z,goal.x,0,goal.z,pathcaps) then return false end
    local steps=math.max(1,math.ceil(distance))
    local radius=math.min(.5,actor:GetPhysicsRadius(.5))
    for i=0,steps do
        local t=i/steps
        local x,z=start.x+(goal.x-start.x)*t,start.z+(goal.z-start.z)*t
        if not footing(x,z,platform) or not footing(x-radius,z,platform) or not footing(x+radius,z,platform)
            or not footing(x,z-radius,platform) or not footing(x,z+radius,platform)
            or not map:IsPassableAtPoint(x,0,z) or require("wicker_land_navigation").NearHole(map,Vector3(x,0,z)) then return false end
    end
    return true
end

local function standingPoint(actor,p,radius,attempt)
    local here=actor:GetPosition()
    local dx,dz=here.x-p.x,here.z-p.z
    local length=math.sqrt(dx*dx+dz*dz)
    if length<.5 then return end
    dx,dz=dx/length,dz/length
    local side=attempt==1 and 1 or -1
    -- Try the other side in the same decision if this side borders a cliff.
    for _,angle in ipairs({math.pi/2,math.pi/3,2*math.pi/3,-math.pi/2,-math.pi/3,-2*math.pi/3,0}) do
        local c,s=math.cos(angle),math.sin(angle)*side
        local q=Vector3(p.x+radius*(dx*c-dz*s),0,p.z+radius*(dz*c+dx*s))
        if here:DistSq(q)>2.25 and clearLeg(actor,q) and require("wicker_land_navigation").Clearance(actor,q) then return q end
    end
end

function Approach:Detour(actor,task,action)
    local entry=self:Entry(task,action,false)
    if not entry or not entry.retry then return end
    entry.retry=false
    entry.tries=entry.tries+1
    local dest=point(action)
    local radius=action.target and 2+action.target:GetPhysicsRadius(0) or 3
    local pos=standingPoint(actor,dest,radius,entry.tries)
    if not pos then return end
    local walk=BufferedAction(actor,nil,ACTIONS.WALKTO,nil,pos)
    walk.wickerStep="CHANGE_APPROACH"
    -- A teammate may finish or remove the original target during this short walk.
    local lastCheck,origin=GetTime(),actor:GetPosition()
    walk.validfn=function()
        local Reasons=require("robot/reasons")
        if not action:IsValid() then return Reasons.Else("intended_action_invalid",{intended=action.wickerStep}) end
        local current=actor:GetPosition()
        if GetTime()-lastCheck>=.25 or origin:DistSq(current)>=.5^2 then
            if not clearLeg(actor,pos) then return Reasons.Say("route_leg_blocked",{x=pos.x,z=pos.z}) end
            lastCheck,origin=GetTime(),current
        end
        return true
    end
    return walk,entry
end

function Approach:Blocked(task,flight,why,dist)
    local a=flight.action
    if flight.startedPhase~="travel" or dist<2.5 or
        not (why=="timeout" or why=="native action failed" or why=="NO_PATH" or why=="NO_PATH_FOUND") then return end
    if a.target and not a.target:IsValid() then return end
    local route=flight.detour or self:Entry(task,a,true)
    if not route then return end
    route.expiry=GetTime()+45
    route.retry=route.tries<2
    return route
end

function Approach:Arrived(task,action,detour)
    if detour then return end
    if action.target then self.entities[action.target]=nil else self.positions[task]=nil end
end

return Approach
