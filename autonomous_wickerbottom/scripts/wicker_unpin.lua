-- Pressed against a fence her feet can end up inside its path cell. The
-- game's path search then finds no way out in any direction: no walk, dodge
-- or chest visit starts, and a crawling horror killed her on the spot (E05).
-- A player steps off with the direction keys, and so does she.
local Nav=require("wicker_land_navigation")
local Unpin={}
local TRY=1

local function walled(p)
    local pf=TheWorld.Pathfinder
    return pf~=nil and pf.HasWall~=nil and pf:HasWall(p.x,0,p.z)
end

local function free(actor,p)
    return not walled(p) and Nav.Ground(p) and Nav.Clearance(actor,p)
end

-- The side she came from first, then the nearest open ground around her.
local function exits(actor,here,last)
    local list={}
    if last and here:DistSq(last)<3^2 and free(actor,last) then list[1]=last end
    for _,d in ipairs({1,1.5,2}) do
        for i=0,11 do
            local angle=i*math.pi/6
            local p=here+Vector3(d*math.cos(angle),0,-d*math.sin(angle))
            if free(actor,p) then list[#list+1]=p end
        end
    end
    return list
end

local function stop(actor,st)
    if st.task then st.task:Cancel();st.task=nil end
    actor.components.locomotor:Stop()
end

-- True while she is stepping off. Called between two native actions.
function Unpin.Work(actor)
    local st=actor._wickerUnpin
    if not st then st={};actor._wickerUnpin=st end
    if st.task then return true end
    local here=actor:GetPosition()
    local caps=actor.components.locomotor.pathcaps
    if not walled(here) or caps and caps.ignorewalls then
        st.last,st.tried=here,nil
        return false
    end
    local list=exits(actor,here,st.last)
    if #list==0 then return false end
    st.tried=(st.tried or 0)+1
    local goal=list[(st.tried-1)%#list+1]
    local ends=GetTime()+TRY
    print(string.format("[Wickerbot] UNPIN from=%.1f,%.1f to=%.1f,%.1f try=%d",here.x,here.z,goal.x,goal.z,st.tried))
    st.task=actor:DoPeriodicTask(0,function()
        local p=actor:GetPosition()
        if actor.components.health:IsDead() or GetTime()>=ends or p:DistSq(goal)<.2^2 then
            stop(actor,st)
            local brain=actor._wickerBrain
            if brain then brain:WakeForDecision() end
            return
        end
        actor.components.locomotor:RunInDirection(actor:GetAngleToPoint(goal:Get()))
    end)
    return true
end

return Unpin
