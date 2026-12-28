local Nav=require("wicker_land_navigation")
local Shade=require("wicker_brightshade")
local Field={}

local hearths={firepit=true,campfire=true,coldfirepit=true,coldfire=true}
-- phantoms: shadow creatures drift around her for as long as she is insane.
-- One that is not swinging does not close the ground to a starving meal; one
-- that attacks is a pursuit and is answered before any work.
local function harmless(actor,p,opponent,phantoms)
    if not TheWorld.Map:IsAboveGroundAtPoint(p:Get()) or Nav.NearHole(TheWorld.Map,p) then return false,"no ground" end
    if Shade.Near(p) or require("wicker_keepout").Contains(p) then return false,"kept-out ground" end
    for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,8,nil,{"INLIMBO","FX"},{"hostile","fire","tentacle","lava"})) do
        if v:HasTag("lava") and v.components.propagator and v.components.propagator.spreading
            and p:DistSq(v:GetPosition())<=(v.components.propagator.damagerange+.5)^2 then return false end
        -- Eyeplants are rooted. Outside their native stop-attack range they
        -- cannot chase a survivor around the neighbouring berry bushes.
        local beyondEye=false
        if v.prefab=="eyeplant" then
            local radius=require("wicker_route_hazards").EyeRadius(actor,v,true)
            beyondEye=not radius or p:DistSq(v:GetPosition())>radius^2
        end
        -- The bulb takes damage but has no attack of its own. Its individual
        -- eyeplants above determine which parts of a garden can be reached.
        if v~=actor and (v:HasTag("fire") and not hearths[v.prefab] or v~=opponent and v.prefab~="lureplant" and v.components.combat
            and not beyondEye and not Shade.Frozen(v)
            and not (phantoms and v:HasTag("shadowcreature") and not (v.sg and v.sg:HasStateTag("attack")))
            and not (require("wicker_pursuit").Bird(v) and v.components.combat.target~=actor)
            and not (v.components.health and v.components.health:IsDead())
            and not actor.components.combat:IsAlly(v)) then
            return false,v.prefab
        end
    end
    return true
end
function Field.SafePoint(actor,p,phantoms) return harmless(actor,p,nil,phantoms) end
Field.SafeAt=Field.SafePoint

-- A Singularity can be released on a solid structure. Budget and check the
-- walk back to its usable edge from the food, including hazards on that leg.
local function safeLeg(actor,from,to,night,opponent)
    if not Nav.Leg(actor,from,to,true) then return false end
    local delta=to-from
    local steps=math.max(1,math.ceil(from:Dist(to)/(night and 1.5 or 5)))
    for i=1,steps do
        local p=from+delta*(i/steps)
        if not harmless(actor,p,opponent) or night and TheSim:GetLightAtPoint(p.x,0,p.z,.09)<.09 then return false end
    end
    return true
end

local function fieldRoute(actor,from,to,night)
    return Nav.Itinerary(actor,from,to,true,function(a,p,q) return safeLeg(a,p,q,night) end,night and "lit field" or "day field")
end

function Field.SafeLeg(actor,from,to,night) return safeLeg(actor,from,to,night) end
Field.InterceptLeg=safeLeg
Field.FieldRoute=fieldRoute

function Field.CanFishInHeat(actor)
    local t=actor.components.temperature
    if not TheWorld.state.issummer or not t or not t.overheattemp then return true end
    return t:GetCurrent()<t.overheattemp-10 or (t.rate or 0)<0 and t:GetCurrent()<t.overheattemp-4
end

return Field
