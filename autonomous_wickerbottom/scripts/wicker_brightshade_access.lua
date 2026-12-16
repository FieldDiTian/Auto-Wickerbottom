-- A vine can reach across a boundary that its plant cannot cross. Resolve
-- ownership before deciding whether even a defensive cut is allowed.
local Shade=require("wicker_brightshade")
local Keep=require("wicker_keepout")
local Nav=require("wicker_land_navigation")
local Pen=require("wicker_beefalo_pen")
local Gear=require("wicker_combat_gear")
local Access={}
local PLANT="lunarthrall_plant"
local walls={"wall"}
local omit={"INLIMBO","FX"}

function Access.IsShade(v)
    return v and (v.prefab==PLANT or v.prefab=="lunarthrall_plant_vine_end" or v.prefab=="lunarthrall_plant_vine")
end

function Access.Root(v)
    if not v or not v:IsValid() then return end
    v=v.headplant or v
    if not v:IsValid() then return end
    v=v.parentplant or v
    if v:IsValid() and v.prefab==PLANT and v.components.health and not v.components.health:IsDead() then return v end
end

local function primed(actor,root)
    local f=root.components.freezable
    if not f or (f.coldness or 0)<=0 then return false end
    local left=f:ResolveResistance()-f.coldness
    -- Reserve the player's last shot even when she carries no staff herself.
    if left<=1 then return true end
    local _,cold=Gear.IceStaff({actor=actor})
    return cold and left<=cold
end

-- Use the same path check as the combat leg, including land, marked
-- areas, live electric fences and walls. Only the plant radius is waived.
function Access.Blocked(actor,v)
    if not Access.IsShade(v) then return false end
    local root=Access.Root(v)
    if not root or Shade.Frozen(v) or Shade.Frozen(root) or primed(actor,root) then return true end
    local p,from=root:GetPosition(),actor:GetPosition()
    if Keep.ProtectsPlant(p) or not Nav.Leg(actor,from,p,true,nil,true) then return true end
    -- A solid prop can occupy the melee stop even on a clear map leg.
    -- Test the approach used by the native action before luring any vines.
    local reach=actor.components.combat.attackrange+root:GetPhysicsRadius(0)
    if from:DistSq(p)>reach*reach and not Nav.Clearance(actor,p+(from-p):GetNormalized()*reach,root) then
        return true
    end
    local nearby=TheSim:FindEntities(p.x,0,p.z,2*TUNING.LUNARTHRALL_PLANT_RANGE,walls,omit)
    if #nearby>0 and Pen.Enclosed(root,nearby) then return true end
    if v~=root then
        local q=v:GetPosition()
        return Keep.ProtectsPlant(q) or not Nav.Leg(actor,from,q,true,nil,true)
    end
    return false
end

return Access
