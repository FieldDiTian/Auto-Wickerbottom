local Forage=require("wicker_foraging")
local Cold={}
local lights={minerhat=true,molehat=true,torch=true,lantern=true,yellowamulet=true}
local heatSources={campfire=true,firepit=true,stafflight=true,dragonflyfurnace=true}
local PATH={ignorewalls=false,ignorecreep=true,allowocean=false}

-- Temperature.rate is the native degrees/second after insulation and wetness.
-- Temperature.delta is the equilibrium offset, including local heaters.
function Cold.Risk(actor)
    local temp=actor.components.temperature
    local current=temp:GetCurrent()
    if current<=0 or current>9 or not temp.rate or temp.rate>=-.01 then return false end
    local wet=actor.components.moisture
    if not wet or wet:GetMoisturePercent()<.30 then return false end
    if temp.delta and current+temp.delta>2 then return false end
    return (current-1)/-temp.rate<=20
end

local function insulation(item,actor)
    local c=item and item.components
    local eq=c and c.equippable
    if not eq or eq:IsRestricted(actor) or not c.insulator or not c.insulator:IsType(SEASONS.WINTER) then return 0 end
    return c.insulator:GetInsulation()
end

local function clothing(h)
    local a=h.actor
    local inv=a.components.inventory
    local best,gain=nil,0
    for _,v in ipairs(inv:FindItems(function(item) return insulation(item,a)>0 end)) do
        local worn=inv:GetEquippedItem(v.components.equippable.equipslot)
        if v~=worn and not v.components.inventoryitem.islockedinslot and not (worn and
            (worn.components.container or worn.components.equippable.preventunequipping or
            lights[worn.prefab] and not TheWorld.state.isday and not require("wicker_dark").Moonlit(a))) then
            local benefit=insulation(v,a)-insulation(worn,a)
            if benefit>gain then best,gain=v,benefit end
        end
    end
    return best
end
local function warm(v,actor)
    local heater=v:IsValid() and heatSources[v.prefab] and v.components.heater
    if not heater then return false end
    local heat=heater:GetHeat(actor)
    return heat and heater:IsExothermic() and heat>actor.components.temperature:GetCurrent()+3
end
-- Walk to an accessible point beside the heat or hearth. Short legs also let
-- the brain react to new hazards and newly observed temperature rates.
local function coldSources(a)
    local origin=a:GetPosition()
    local found={}
    for _,v in ipairs(TheSim:FindEntities(origin.x,0,origin.z,20,{"HASHEATER"},{"INLIMBO","burnt"})) do
        local c=v.components.heater
        if c then
            local heat=c:GetHeat(a)
            if heat and heat<0 and c:IsEndothermic() then
                found[#found+1]={p=v:GetPosition(),radius=math.min(10,c:GetHeatRadiusCutoff() or 10)}
            end
        end
    end
    return found
end
local function exposure(p,sources)
    local n=0
    for _,v in ipairs(sources) do n=n+math.max(0,v.radius-p:Dist(v.p)) end
    return n
end
local function clear(actor,p,mid,dest)
    return Forage.SafePoint(actor,mid) and Forage.SafePoint(actor,dest) and
        TheWorld.Pathfinder:IsClear(p.x,0,p.z,dest.x,0,dest.z,PATH)
end
local function escapeCold(a,sources,home)
    local p=a:GetPosition()
    local initial=exposure(p,sources)
    if initial<=0 then return end
    local best,bestScore
    for i=1,16 do
        local angle=2*math.pi*i/16
        local dx,dz=math.cos(angle),math.sin(angle)
        local mid=Vector3(p.x+4*dx,0,p.z+4*dz)
        local goal=Vector3(p.x+8*dx,0,p.z+8*dz)
        local half,last=exposure(mid,sources),exposure(goal,sources)
        if half<initial and (last<half or last==0) and clear(a,p,mid,goal) then
            local score=initial-last+(initial-half)*.4+(home and (p:Dist(home)-goal:Dist(home))*.02 or 0)
            if not bestScore or score>bestScore then best,bestScore=goal,score end
        end
    end
    return best
end
local function approach(actor,target,stop,sources)
    local p=actor:GetPosition()
    local distance=p:Dist(target)
    if distance<=stop+.5 then return end
    local dx,dz=(target.x-p.x)/distance,(target.z-p.z)/distance
    local stride=math.min(8,distance-stop)
    for _,angle in ipairs({0,.52,-.52,1,-1}) do
        local c,s=math.cos(angle),math.sin(angle)
        local x,z=dx*c-dz*s,dz*c+dx*s
        local pt=Vector3(p.x+x*stride,0,p.z+z*stride)
        local mid=Vector3(p.x+x*stride*.5,0,p.z+z*stride*.5)
        if pt:DistSq(target)<distance*distance and exposure(mid,sources)==0 and exposure(pt,sources)==0
            and clear(actor,p,mid,pt) then return pt end
    end
end
local function reason(h)
    if h.rewarming then
        if h.actor.components.temperature:GetCurrent()<16 then return "recover body heat before leaving the fire" end
        h.rewarming=nil
    end
    if Cold.Risk(h.actor) then return "wet and cooling toward freezing" end
end
local function work(h,home,refuel)
    local a=h.actor
    local function warmUp()
        h.rewarming=true
        local t=a.components.temperature
        if t:GetCurrent()<16 and (t.rate or 0)>.05 and (t.delta or 0)>1 then
            if a.components.hunger:GetPercent()<.26 and require("wicker_meals").EatCarriedInDanger(h) then return true end
            return "continue"
        end
        return false,"warming at the heat source",1,"temperature"
    end
    local coat=clothing(h)
    if coat then return h:inventoryAction(coat,ACTIONS.EQUIP) end
    if TheWorld.state.israining and a.components.moisture:GetWaterproofness()<1 then
        local hand=a.components.inventory:GetEquippedItem(EQUIPSLOTS.HANDS)
        local umbrella=h:held("umbrella") or h:held("grass_umbrella")
        if umbrella and hand~=umbrella and not (hand and (hand.components.equippable.preventunequipping
            or lights[hand.prefab] and not TheWorld.state.isday)) and not umbrella.components.equippable:IsRestricted(a) then
            return h:inventoryAction(umbrella,ACTIONS.EQUIP)
        end
    end
    local origin=a:GetPosition()
    local sources=coldSources(a)
    local destination=escapeCold(a,sources,home)
    local label,heater
    if destination then label="WET_COLD_ESCAPE" end
    local fires=TheSim:FindEntities(origin.x,0,origin.z,45,{"HASHEATER"},{"INLIMBO","burnt"})
    table.sort(fires,function(x,y) return a:GetDistanceSqToInst(x)<a:GetDistanceSqToInst(y) end)
    for _,v in ipairs(fires) do
        if destination then break end
        if warm(v,a) then
            if a:IsNear(v,3.5) then return warmUp() end
            destination=approach(a,v:GetPosition(),2.8,sources)
            if destination then label,heater="WET_COLD_SEEK_HEAT",v; break end
        end
    end
    if not destination and home and refuel then
        local function needsHeat() return a.components.temperature:GetCurrent()<16 end
        local action,resting=require("wicker_climate").SeekSource(h,home,"cold",needsHeat,refuel)
        if action then return true end
        if resting then
            return warmUp()
        end
    end
    if not destination and home then destination=approach(a,home,2.8,sources); label="WET_COLD_RETURN" end
    if not destination then return false,"waiting for a safe route to warmth",1,"temperature" end
    local action=BufferedAction(a,nil,ACTIONS.WALKTO,nil,destination)
    action.wickerStep=label
    action.validfn=function()
        local t=a.components.temperature:GetCurrent()
        return t<12 and (not heater or warm(heater,a)) and Forage.SafePoint(a,destination)
    end
    h.submit(action)
    return true
end
function Cold.Install(survival)
    local base=survival._wickerBeforeWetCold or {reason=survival.PreparationReason,work=survival.Prepare}
    base.emergency=base.emergency or survival.Emergency
    survival._wickerBeforeWetCold=base
    survival.PreparationReason=function(h,home)
        local cold=reason(h)
        if cold then return cold,true end
        return base.reason(h,home)
    end
    survival.Prepare=function(h,home,light,climate)
        if reason(h) and (not light or h.rewarming and h.actor:IsInLight()) then return work(h,home,survival.UseFuel) end
        return base.work(h,home,light,climate)
    end
    survival.Emergency=function(h,why,threat,home)
        if why=="cold" then
            if survival.UseFuel then h.rewarming=true end
            local acted,reason,delay,signal=work(h,home,survival.UseFuel)
            if acted or reason=="warming at the heat source" then return acted,reason,delay,signal end
        end
        return base.emergency(h,why,threat,home)
    end
end
return Cold
