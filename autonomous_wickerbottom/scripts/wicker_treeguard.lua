-- Felling wakes a treeguard one time in seventy-five. She met it with a spear,
-- two minutes for a tenth of its three thousand health, and died the next
-- morning (SV1). A pinecone planted within five of it sends it to sleep one
-- time in three, within sixteen one in seven, and it sleeps two days. Axe
-- strokes within twenty wake it again.
local Guard={}
Guard.CONES,Guard.SEE,Guard.WAKES=6,20,22
local KIND={leif=true,leif_sparse=true}

function Guard.Is(v) return v~=nil and KIND[v.prefab]==true end
function Guard.Asleep(v)
    local s=Guard.Is(v) and v.components and v.components.sleeper
    return s and s:IsAsleep() or false
end
local function living(v) return KIND[v.prefab] and v:IsValid() and v.components.health and not v.components.health:IsDead() end

-- No felling here: one of them would hear it.
function Guard.Hears(p)
    for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,Guard.WAKES,{"leif"},{"INLIMBO"})) do
        if living(v) then return true end
    end
    return false
end

local function cone(h)
    return h.actor.components.inventory:FindItem(function(v) return v.prefab=="pinecone" end)
end
-- Cones to take along before the axe comes out.
function Guard.Pack(h)
    local held=0
    for _,v in ipairs(h.actor.components.inventory:FindItems(function(v) return v.prefab=="pinecone" end)) do
        held=held+(v.components.stackable and v.components.stackable:StackSize() or 1)
    end
    if held>=3 then return false end
    local stored=(h:counts().pinecone or 0)-held
    if stored<=0 then return false end
    return h:fetch("pinecone",math.min(Guard.CONES,held+stored),function() return TheWorld.state.isday end)
end

local function nearest(actor)
    local p=actor:GetPosition()
    local best,near
    for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,Guard.SEE,{"leif"},{"INLIMBO"})) do
        if living(v) and not Guard.Asleep(v) then
            local d=p:DistSq(v:GetPosition())
            if not near or d<near then best,near=v,d end
        end
    end
    return best,near and math.sqrt(near)
end

-- Plant one beside it, between two of its blows. False leaves it to the fight.
function Guard.Calm(h)
    local item=cone(h)
    if not item then return false end
    local actor=h.actor
    local v,d=nearest(actor)
    if not v or v.sg and v.sg:HasStateTag("attack") and d<6 then return false end
    local map=TheWorld.Map
    if not (map and map.CanDeployPlantAtPoint) then return false end
    local there,here=v:GetPosition(),actor:GetPosition()
    local base=math.atan2(here.z-there.z,here.x-there.x)
    for i=0,8 do
        local a=base+(i%2==0 and 1 or -1)*math.floor((i+1)/2)*math.pi/8
        local q=Vector3(there.x+4.4*math.cos(a),0,there.z+4.4*math.sin(a))
        if map:CanDeployPlantAtPoint(q,item) and h:point(q,item,ACTIONS.DEPLOY,function()
            return item:IsValid() and v:IsValid() and not Guard.Asleep(v) and map:CanDeployPlantAtPoint(q,item)
                and v:GetPosition():DistSq(q)<7^2 and not (v.sg and v.sg:HasStateTag("attack") and actor:IsNear(v,5))
        end,function()
            print(string.format("[Wickerbot] TREEGUARD cone planted asleep=%s",tostring(Guard.Asleep(v))))
            return true
        end,"CALM_TREEGUARD") then return true end
    end
    return false
end
return Guard
