-- Long walks to a map mark use the game's own pathfinder, the way the Auto
-- Walking mod (workshop 2849308125) does: on land she searches with
-- allowocean=false, so a river or bay is walked around whenever the land
-- connects. Only a finished search that finds no land path lets the move
-- order take a boat.
--
-- The engine search is asynchronous: SubmitSearch returns a handle that is
-- polled each tick until it reports a path, no path, or loses the search.
local Route={}
local CALCULATING,FOUND,NOPATH=0,1,2
local LOOKAHEAD=28

local function pathcaps(actor)
    local loco=actor.components.locomotor
    local caps={}
    for k,v in pairs(loco and loco.pathcaps or {}) do caps[k]=v end
    caps.player,caps.ignorecreep,caps.allowocean,caps.ignoreLand=true,true,false,false
    return caps
end

local function kill(route)
    if route and route.handle and TheWorld.Pathfinder then
        TheWorld.Pathfinder:KillSearch(route.handle)
    end
    if route then route.handle=nil end
end
Route.Kill=kill

-- Returns "found", "none" or "searching". The route lives on the move order,
-- so a new mark or a cancelled order starts over.
function Route.Status(actor,move,dest)
    local pf=TheWorld.Pathfinder
    if not (pf and pf.SubmitSearch and pf.GetSearchStatus and pf.GetSearchResult) then return "none" end
    local r=move.longRoute
    if r and (r.x~=dest.x or r.z~=dest.z) then kill(r);r=nil end
    if r and r.status~="searching" then return r.status end
    if not r then
        local p=actor:GetPosition()
        local handle=pf:SubmitSearch(p.x,0,p.z,dest.x,0,dest.z,pathcaps(actor))
        if not handle then return "none" end
        r={handle=handle,x=dest.x,z=dest.z,status="searching",started=GetTime()}
        move.longRoute=r
        return "searching"
    end
    local status=pf:GetSearchStatus(r.handle)
    if status==CALCULATING then return "searching" end
    if status==FOUND then
        local result=pf:GetSearchResult(r.handle)
        local steps={}
        for _,s in ipairs(result and result.steps or {}) do steps[#steps+1]=Vector3(s.x,0,s.z) end
        steps[#steps+1]=Vector3(dest.x,0,dest.z)
        r.steps,r.index,r.status=steps,1,"found"
    else
        -- NOPATH, or nil when the engine dropped a search that ran too long.
        r.status="none"
        r.lost=status~=NOPATH or nil
    end
    kill(r)
    print(string.format("[Wickerbot] LONG_ROUTE %s steps=%d to=%.0f,%.0f",r.status,r.steps and #r.steps or 0,dest.x,dest.z))
    return r.status
end

-- The next waypoint: the farthest step within sight and reach, so the walk
-- skips the tile-by-tile corners of the engine path.
function Route.Next(actor,move)
    local r=move.longRoute
    if not r or r.status~="found" then return end
    local Nav=require("wicker_land_navigation")
    local here=actor:GetPosition()
    while r.index<#r.steps and here:DistSq(r.steps[r.index])<=2.25 do r.index=r.index+1 end
    local pick=r.steps[r.index]
    for i=#r.steps,r.index,-1 do
        local p=r.steps[i]
        if here:DistSq(p)<=LOOKAHEAD^2 and Nav.Leg(actor,here,p,true) then pick=p;r.index=i;break end
    end
    return pick
end

return Route
