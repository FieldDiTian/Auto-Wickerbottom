local Flinger={}
local Craft=require("wicker_knowledge")
local function machines(home)
    local found={}
    for _,v in ipairs(TheSim:FindEntities(home.x,0,home.z,TUNING.FIRE_DETECTOR_RANGE,{"hasemergencymode"},{"INLIMBO","burnt"})) do
        if v.prefab=="firesuppressor" and v.components.fueled and v.components.machine then found[#found+1]=v end
    end
    return found
end

-- An active flinger empties a burning endothermic pit with one snowball.
-- Standby retains the native emergency response to a fire in the settlement.
local function coolingAtPit(h,machine,pit)
    local detector=machine.components.firedetector
    if not detector or detector:IsEmergency() or not pit or not pit:IsValid()
        or not machine:IsNear(pit,detector.range) or not h.actor:IsNear(pit,28) then return false end
    local t=h.actor.components.temperature
    if not t or not (t:GetCurrent()>45 or pit.components.burnable:IsBurning() and h.summerCooling) then return false end
    local p=machine:GetPosition()
    for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,detector.range,nil,{"INLIMBO","FX","burnt"},{"fire","smolder"})) do
        if v~=pit and v.components.burnable and (v.components.burnable:IsBurning() or v.components.burnable:IsSmoldering()) then return false end
    end
    return true
end

function Flinger.PauseForPit(h,pit,inspect)
    if not TheWorld.state.issummer or not TUNING.FIRE_DETECTOR_RANGE or pit.prefab~="coldfirepit" then return false end
    for _,v in ipairs(machines(pit:GetPosition())) do
        local m=v.components.machine
        local function needed() return v:IsValid() and m:IsOn() and m:CanInteract() and coolingAtPit(h,v,pit) end
        if h:available(v) and needed() and (inspect or h:action(v,ACTIONS.TURNOFF,nil,needed,function() return not m:IsOn() end,"FLINGER_STANDBY_FOR_COOLING")) then
            return true
        end
    end
    return false
end

function Flinger.Plan(h,home,refuel)
    if not home or not TheWorld.state.issummer or TheWorld:HasTag("cave") then return end
    local existing=machines(home)
    for _,v in ipairs(existing) do
        local fuel,machine=v.components.fueled,v.components.machine
        if h:available(v) then
            if not fuel:IsEmpty() and not machine:IsOn() and machine:CanInteract() and not coolingAtPit(h,v,h.summerPit) then return {kind="on",target=v} end
            if fuel:GetPercent()<.35 and refuel(h,v,true,false,nil,true) then return {kind="fuel",target=v} end
        end
    end
    if #existing>0 then return end
    local recipe=GetValidRecipe("firesuppressor")
    if not recipe or not Craft.PlanPlacement(h,recipe) then return end
    for _,r in ipairs({4,7,10}) do
        for i=0,7 do
            local angle=i*math.pi/4
            local pt=Vector3(home.x+r*math.cos(angle),0,home.z+r*math.sin(angle))
            if TheWorld.Map:CanDeployRecipeAtPoint(pt,recipe,0,h.actor) and not require("wicker_land_navigation").NearHole(TheWorld.Map,pt)
                and require("wicker_foraging").SafePoint(h.actor,pt) then
                return {kind="build",point=pt,recipe=recipe}
            end
        end
    end
end

function Flinger.Work(h,home,plan,refuel)
    local function summer()
        local current=home
        if h.currentHome then current=h.currentHome() end
        return TheWorld.state.issummer and current and current:DistSq(home)<1
    end
    if plan.kind=="build" then
        return Craft.Place(h,plan.recipe,plan.point,function() return summer() and #machines(home)==0 end)
    end
    local v=plan.target
    local function needed()
        if not summer() or not v:IsValid() or v:HasOneOfTags("burnt","INLIMBO") then return false end
        if plan.kind=="fuel" then return v.components.fueled:GetPercent()<.35 end
        return not v.components.fueled:IsEmpty() and not v.components.machine:IsOn() and v.components.machine:CanInteract()
            and not coolingAtPit(h,v,h.summerPit)
    end
    if plan.kind=="fuel" then return refuel(h,v,true,false,needed) end
    return h:action(v,ACTIONS.TURNON,nil,needed,function() return v:IsValid() and v.components.machine:IsOn() end)
end
return Flinger
