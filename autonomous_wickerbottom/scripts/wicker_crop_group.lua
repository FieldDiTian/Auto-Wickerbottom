local Group={}
local omit={"INLIMBO","weed","farm_plant_killjoy","rotten","burnt"}
local tags={"farm_plant"}

function Group.Growing(v)
    return v.plant_def and not v:HasTag("pickable") and not v:HasTag("weed")
        and not v:HasTag("farm_plant_killjoy") and not v:HasTag("rotten")
end

function Group.WaitAt(center,radius)
    for _,plant in ipairs(TheSim:FindEntities(center.x,0,center.z,radius,tags,omit)) do
        if Group.Growing(plant) then return true end
    end
    return false
end

-- Walk adjoining plantings, including crops across a turf boundary. Cache
-- each connected group's verdict for this observation only.
function Group.Ready(plant,cache)
    if not plant.plant_def then return true end
    if cache and cache[plant]~=nil then return cache[plant] end
    local queue,seen={plant},{[plant]=true}
    local ready,i=true,1
    while queue[i] do
        local crop=queue[i]
        if Group.Growing(crop) then
            if not cache then return false end
            ready=false
        end
        local p=crop:GetPosition()
        for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,TILE_SCALE*1.5,tags,omit)) do
            if v.plant_def and not seen[v] then queue[#queue+1]=v; seen[v]=true end
        end
        i=i+1
    end
    if cache then for _,v in ipairs(queue) do cache[v]=ready end end
    return ready
end

function Group.NearRipe(point)
    for _,v in ipairs(TheSim:FindEntities(point.x,0,point.z,TILE_SCALE*1.5,{"farm_plant","pickable"},omit)) do
        if v.plant_def then return true end
    end
    return false
end
return Group
