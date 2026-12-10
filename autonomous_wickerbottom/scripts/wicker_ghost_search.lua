-- Ghost passage to the paired cave exit.
local function open(actor,from,to)
    return TheWorld.Map:IsAboveGroundAtPoint(to:Get()) and TheWorld.Map:IsPassableAtPoint(to:Get())
        and not require("wicker_land_navigation").NearHole(TheWorld.Map,to)
        and TheWorld.Pathfinder:IsClear(from.x,0,from.z,to.x,0,to.z,actor.components.locomotor.pathcaps or {})
end
return {Open=open}
