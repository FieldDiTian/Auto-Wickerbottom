local Group={}
local omit={"INLIMBO","weed","farm_plant_killjoy","rotten","burnt"}
local tags={"farm_plant"}

local defenders={"farm_plant_defender"}
-- Native PICK and DIG call defenders around the plant, even across the
-- field boundary. A weed drops its own defender tag before making the call.
-- Several bindweeds guard one another, so waiting for an unguarded one leaves
-- the whole field unharvested for good. Only one defender answers each time, for
-- a single small hit. A healthy resident digs the guards out, and a
-- starving one takes the crop.
local STURDY=60
local function worthIt(actor,plant)
    local c=actor.components or {}
    local health,hunger=c.health,c.hunger
    if not health or not health.currenthealth or health.currenthealth<=STURDY then return false end
    if c.combat and c.combat.target or TheWorld.state.isnight then return false end
    return plant:HasTag("farm_plant_defender") or hunger and hunger:GetPercent()<.25 or false
end

function Group.SafeToDisturb(actor,plant)
    if not (plant.plant_def or plant:HasTag("farm_plant")) or actor:HasTag("plantkin") then return true end
    if worthIt(actor,plant) then return true end
    local p=plant:GetPosition()
    for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,TUNING.FARM_PLANT_DEFENDER_SEARCH_DIST,defenders)) do
        local burn=v.components.burnable
        if v~=plant and not (burn and burn.burning) then return false end
    end
    return true
end

-- Two bindweeds kept a whole field shut for seventy days while she tended,
-- watered and dug other weeds: the crops ripened and rotted beside them, and
-- neither the ripe nor the rotten ones could be touched (SV1). A grown one is
-- dug before anything else in the field.
function Group.Guards(v)
    return v:HasTag("farm_plant_defender") and v:HasTag("weed")
end

-- The answering bindweed rings her with spikes that never expire. Breaking
-- one drops the whole ring, so do that before any walk or chore.
function Group.BreakSnare(actor)
    if not actor.GetPosition or not TheSim.FindEntities then return end
    local p=actor:GetPosition()
    for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,2.5,{"groundspike"},{"INLIMBO","NOCLICK"})) do
        local health=v.components.health
        if v.prefab=="ivy_snare" and v.target==actor and health and not health:IsDead() then
            local action=BufferedAction(actor,v,ACTIONS.ATTACK)
            action.wickerStep="BREAK_SNARE"
            return action
        end
    end
end

function Group.Growing(v)
    return v.plant_def and not v:HasTag("pickable") and not v:HasTag("weed")
        and not v:HasTag("farm_plant_killjoy") and not v:HasTag("rotten")
end


-- Seconds until a growing crop turns ripe, or nil when that is not soon:
-- only a crop in its last growing stage that is actively growing counts.
-- Crops pause in the dark and while burning; a paused crop is not soon.
local WAIT=90
local function ripensIn(crop)
    local g=crop.components.growable
    local data=g and g.stages and g.stages[g.stage]
    if not (data and data.name=="med" and g.targettime) then return nil end
    return math.max(0,g.targettime-GetTime())
end

-- A marked area is worth waiting for only while some crop in it ripens
-- soon. Paused crops (dark, a fruit fly's leftovers) and later sowings are
-- not, so an order never sits on them.
function Group.WaitAt(center,radius)
    for _,plant in ipairs(TheSim:FindEntities(center.x,0,center.z,radius,tags,omit)) do
        if Group.Growing(plant) then
            local left=ripensIn(plant)
            if left and left<=WAIT then return true end
        end
    end
    return false
end

-- A ripe crop waits for adjoining plantings (including crops across a turf
-- boundary) only when all of them ripen within WAIT seconds and before this
-- crop would rot. Otherwise she picks it now: a neighbour sown later, or one
-- a Friendly Fruit Fly or the dark left behind, never holds a ripe crop.
-- Each connected group's wait is cached for this observation only.
function Group.Ready(plant,cache,actor)
    if not plant.plant_def then return true end
    if actor and not Group.SafeToDisturb(actor,plant) then return false end
    local wait=cache and cache[plant]
    if wait==nil then
        local queue,seen={plant},{[plant]=true}
        local i=1
        wait=0
        while queue[i] do
            local crop=queue[i]
            if wait and Group.Growing(crop) then
                local left=ripensIn(crop)
                wait=left and left<=WAIT and math.max(wait,left) or false
            end
            local p=crop:GetPosition()
            for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,TILE_SCALE*1.5,tags,omit)) do
                if v.plant_def and not seen[v] then queue[#queue+1]=v; seen[v]=true end
            end
            i=i+1
        end
        if cache then for _,v in ipairs(queue) do cache[v]=wait end end
    end
    if not wait or wait==0 then return true end
    local g=plant.components.growable
    local rots=g and g.targettime and g.targettime-GetTime()
    return rots~=nil and rots<=wait+30
end

function Group.NearRipe(point)
    for _,v in ipairs(TheSim:FindEntities(point.x,0,point.z,TILE_SCALE*1.5,{"farm_plant","pickable"},omit)) do
        if v.plant_def then return true end
    end
    return false
end
return Group
