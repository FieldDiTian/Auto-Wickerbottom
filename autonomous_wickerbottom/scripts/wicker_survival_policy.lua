-- Explicit dispatch. Importing a weather skill never replaces another
-- skill's entry points. Cold escape precedes provisioning and base fallback.
local Cold=require("wicker_wetcold")
local Summer=require("wicker_summer")
local Supplies=require("wicker_provisions")
local Policy={}

function Policy.Reason(survival,h,home)
    local cold=Cold.Reason(h)
    if cold then return cold,true,"exposure" end
    return Supplies.Reason(survival,h,home)
end

function Policy.Prepare(survival,h,home,light,climate)
    if Cold.Reason(h) and (not light or h.rewarming and h.actor:IsInLight()) then
        return Cold.Work(h,home,survival.UseFuel)
    end
    return Supplies.Work(survival,h,home,light,climate)
end

function Policy.Emergency(survival,h,why,threat,home)
    if why=="cold" then
        if survival.UseFuel then h.rewarming=true end
        local acted,reason,delay,signal,phase=Cold.Work(h,home,survival.UseFuel)
        if acted or phase=="warming" then return acted,reason,delay,signal end
    end
    if why=="hot" and home and TheWorld.state.issummer then h.summerCooling=true end
    if why=="dark" then
        -- A burning pit can leave the actor in the dark at its edge.
        -- Try actual light, gear and carried fuel before a camp approach.
        local acted,reason,delay,signal=survival.BaseEmergency(h,why,threat,home)
        if acted or signal~="dark_light" then return acted,reason,delay,signal end
        if survival.NeedsNightSupplies(h,home) then
            local sheltered=require("wicker_climate").CampNightFire(h,home,survival)
            if sheltered then return sheltered end
        end
        return false,reason,delay,signal
    end
    if why=="hot" then
        local plan=Summer.Plan(h,home)
        if plan then
            local acted,reason,delay,signal=Summer.Work(h,home,plan)
            if acted or signal then return acted,reason,delay,signal end
        end
    end
    return survival.BaseEmergency(h,why,threat,home)
end

return Policy
