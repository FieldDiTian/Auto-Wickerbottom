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
    -- A hunt order is a fight: once something is on her, the danger task's
    -- duel and group directors run it, as in any other fight. Suppressing
    -- the danger let each bite's health-drop override flip the fight
    -- between the order and the danger task and cut her dodges short (a
    -- tallbird hunt cost 90 health; the same tallbird met as a pursuer, 0).
    local order=context.order
    local fighting=danger=="pursuit" and type(order)=="table" and order.kind=="hunt" and not order.cancel
    -- A committed boss fight (E01): orders arriving now are candidates.
    -- Only the order that opened the fight may direct her; a forced move
    -- returned above. Anything else left in the queue cannot pre-empt.
    local commit=context.commitment
    local candidate=commit and not (type(order)=="table" and commit.order==order.id)
    local verdict={
        committed=commit and true or nil,
        directed=order and not override and not fighting and not candidate or false,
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
