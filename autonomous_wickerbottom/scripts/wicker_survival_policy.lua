-- Explicit dispatch. Importing a weather skill never replaces another
-- skill's entry points. Cold escape precedes provisioning and base fallback.
local Cold=require("wicker_wetcold")
local Summer=require("wicker_summer")
local Supplies=require("wicker_provisions")
local Policy={}

-- The torch for the night comes before comfort: turned out of the heat each
-- time she went for the grass, she met the dark with only the furnaces (E05).
local function furnace(survival,h,home)
    return require("wicker_climate").FurnaceHeat(h) and not (h.furnaceStuck and GetTime()<h.furnaceStuck)
        and not (survival.TorchStock and survival.TorchStock(h,home))
end

function Policy.Reason(survival,h,home)
    local cold=Cold.Reason(h,home)
    if cold then return cold,true,"exposure" end
    if survival.LeaveGlow and survival.LeaveGlow(h,true) then return "light a torch to leave the furnace",true,"exposure" end
    if furnace(survival,h,home) then
        return "wait out of the furnaces' heat",true,"exposure"
    end
    return Supplies.Reason(survival,h,home)
end

function Policy.Prepare(survival,h,home,light,climate)
    if Cold.Reason(h,home) and (not light or h.rewarming and h.actor:IsInLight()) then
        local acted,reason,delay,signal,phase=Cold.Work(h,home,survival.UseFuel)
        if not acted and phase~="warming" and h.chaseHeat then h.chaseHeatFailed=GetTime() end
        -- The giant had broken the pit. She waited for a way to it from 17
        -- degrees down to 8, two logs short of a campfire (SV1).
        if phase~="hearthless" then return acted,reason,delay,signal,phase end
        if survival.FirewoodRun(h,home) then return true end
    end
    local Climate=require("wicker_climate")
    if survival.LeaveGlow and survival.LeaveGlow(h) then return true end
    if not light and furnace(survival,h,home) then
        if Climate.LeaveExposure(h,true,true) then return true end
        h.furnaceStuck=GetTime()+20
    end
    return Supplies.Work(survival,h,home,light,climate)
end

function Policy.Emergency(survival,h,why,threat,home)
    if why=="cold" then
        if survival.UseFuel then h.rewarming=true end
        -- One stroke at the tree, 27 back to the broken pit, and one more: she
        -- froze from 98 health with a single log missing (SV1).
        if h.firewood and GetTime()-h.firewood<12 and survival.FirewoodRun(h,home) then return true end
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
        -- Only the cooling off is left: wait for it before any errand.
        local t=h.actor.components.temperature
        if h.actor._wickerCoolOff and t and not t:IsOverheating() and (t.rate or 0)<-.05 then
            return false,"cooling off before the next errand",1,"temperature"
        end
        local plan=Summer.Plan(h,home)
        if plan then
            local acted,reason,delay,signal=Summer.Work(h,home,plan)
            if acted or signal then return acted,reason,delay,signal end
        end
    end
    return survival.BaseEmergency(h,why,threat,home)
end

return Policy
