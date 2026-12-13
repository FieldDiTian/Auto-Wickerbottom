-- Resolve command authority once per tick. Orders stay owned by the queue
-- even when suppressed. The fast path and full planner use the same verdict.
local Homeostasis=require("robot/homeostasis")
local Hunger,Health=Homeostasis.Hunger,Homeostasis.Health
local Arbitration={}

local function addRemedies(set,drive)
    for _,skill in ipairs(drive and drive.remedies or {}) do set[skill]=true end
end

function Arbitration.Resolve(v,drives,context)
    local danger,held=context.danger,context.held
    if v.ghost or not context.alive then return {} end
    if context.move then return {directed=true} end
    if not (context.order or context.standby) then return {} end

    local t=v.temperature
    local lingering=held=="cold" and t.value<t.freeze+5
        or held=="hot" and t.value>t.overheat-5
    local override,reason=Homeostasis.Hold(held,drives,danger,lingering)
    local hungry=v.hunger.pct<Hunger.REMEDY
    local injured=v.health.pct<Health.INJURED
    local verdict={
        directed=context.order and not override or false,
        hold=override and reason or nil,
        danger=lingering and held or nil,
        veto=override or false,
        admit=override or drives.commandSurvival or hungry or injured,
    }
    -- Critical needs may take a ready remedy before an ordinary assignment.
    -- An unavailable remedy never blocks the queue unless safety vetoed it.
    if hungry or injured or override then
        local remedies={}
        if hungry then addRemedies(remedies,drives.drives.hunger) end
        if injured or override then addRemedies(remedies,drives.drives.health) end
        verdict.remedies=remedies
    end
    return verdict
end

return Arbitration
