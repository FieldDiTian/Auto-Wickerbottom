-- A strike lands within 10 of her and goes to a rod within 40 of where it
-- lands, else to whoever stands there (components/weather). A camp in the
-- spring save kept its rod 36 from the far chests: she was struck beside
-- them twice in eight days and six chests burned with everything needed for
-- weapons and hats. She lost her mind and her life a week later (E05).
local Lightning={NAME="lightning_rod",COVER=28,PERIOD=20}

local function stores(home)
    local list={}
    local range=require("wicker_home_range").StorageRadius
    for _,v in ipairs(TheSim:FindEntities(home.x,0,home.z,range,{"structure"},{"INLIMBO","burnt"})) do
        if v.components.burnable then list[#list+1]=v:GetPosition() end
    end
    return list
end

-- The building in the middle of those no rod covers, or nothing.
function Lightning.Exposed(home)
    if not home or TheWorld:HasTag("cave") then return end
    local rods={}
    for _,v in ipairs(TheSim:FindEntities(home.x,0,home.z,2*Lightning.COVER,{"lightningrod","structure"},{"INLIMBO","burnt"})) do
        rods[#rods+1]=v:GetPosition()
    end
    local bare,x,z={},0,0
    for _,p in ipairs(stores(home)) do
        local covered=false
        for _,r in ipairs(rods) do
            if (r.x-p.x)^2+(r.z-p.z)^2<=Lightning.COVER^2 then covered=true;break end
        end
        if not covered then bare[#bare+1]=p;x,z=x+p.x,z+p.z end
    end
    if #bare==0 then return end
    x,z=x/#bare,z/#bare
    local best,near
    for _,p in ipairs(bare) do
        local d=(p.x-x)^2+(p.z-z)^2
        if not near or d<near then best,near=p,d end
    end
    return best
end

-- It storms outside winter. Memoized: the resource plan asks every tick.
function Lightning.Site(h,home)
    if not home or TheWorld.state.iswinter then return end
    local c,now=h.lightningCache,GetTime()
    if not c or c.x~=home.x or c.z~=home.z or now-c.at>=Lightning.PERIOD or now<c.at then
        c={at=now,x=home.x,z=home.z,site=Lightning.Exposed(home)}
        h.lightningCache=c
    end
    return c.site
end

-- It strikes above a rain rate of .75. Until the far chests have a rod of
-- their own, the camp's flingomatics watch them through the storm.
function Lightning.Storm(h,home,running)
    local w=TheWorld.state
    return w.israining and (w.precipitationrate or 0)>(running and .4 or .6) and Lightning.Site(h,home)~=nil
end

-- A strike lands within 10 of her and a rod takes it from 40. Tending bushes
-- 38 from the rod she drew one onto them, and ten burned with the rod for that
-- corner still three rocks short (SV1). While it can strike she keeps to
-- ground a rod covers; out past the home there is nothing of hers to burn.
Lightning.SAFE,Lightning.STAND,Lightning.HOLD=29,27,20
Lightning.STARTS,Lightning.ENDS=.65,.6
local EDGE=13

local function rodGap(guard,p)
    local best,near
    for _,r in ipairs(guard.rods) do
        local d=math.sqrt((r.x-p.x)^2+(r.z-p.z)^2)
        if not near or d<near then best,near=r,d end
    end
    return near,best
end

-- Plans keep their place as an entity, a point or themselves.
function Lightning.Where(target)
    if type(target)~="table" then return end
    for _,v in ipairs({target.entity or false,target.point or false,target.site or false,target.pos or false,target}) do
        if type(v)=="table" then
            if type(v.GetPosition)=="function" then
                if not v.IsValid or v:IsValid() then return v:GetPosition() end
            elseif type(v.x)=="number" and type(v.z)=="number" then return v end
        end
    end
end

function Lightning.Exposes(guard,p)
    if not guard or #guard.rods==0 or not p or not p.x or not p.z then return false end
    local gap=math.sqrt((p.x-guard.home.x)^2+(p.z-guard.home.z)^2)
    return gap<=require("wicker_home_range").StorageRadius+EDGE and rodGap(guard,p)>Lightning.SAFE
end

-- Preparing the night reserve is not an immediate need for light.
-- Keep life-saving supplies available at the actual deadline.
function Lightning.Emergency(s)
    return s and (s.danger or s.thermalDeadline or s.crisisHunger
        or s.untilDark and s.untilDark<=8 and (s.lightSeconds or 0)<8)
end

-- The dispatcher clears house.context before the lid opens. Carry the
-- latest urgency on the guard through the native action's final check.
function Lightning.Allows(h,p)
    local guard=h.stormGuard
    if not Lightning.Exposes(guard,p) then return true end
    if h.context then return Lightning.Emergency(h.context) end
    return guard.urgent
end

function Lightning.Guard(h,s)
    local w,home=TheWorld.state,s.home
    local on=home and w.israining and not TheWorld:HasTag("cave")
        and (w.precipitationrate or 0)>(h.stormGuard and Lightning.ENDS or Lightning.STARTS)
    if not on then h.stormGuard=nil;return end
    local guard=h.stormGuard
    if not guard or guard.home.x~=home.x or guard.home.z~=home.z or GetTime()-guard.at>=Lightning.PERIOD then
        guard={home=home,at=GetTime(),pulled=guard and guard.pulled,rods={}}
        for _,v in ipairs(TheSim:FindEntities(home.x,0,home.z,2*Lightning.COVER,{"lightningrod","structure"},{"INLIMBO","burnt"})) do
            guard.rods[#guard.rods+1]=v:GetPosition()
        end
        h.stormGuard=guard
    end
    if #guard.rods==0 then return end
    local here=h.actor:GetPosition()
    if Lightning.Exposes(guard,here) then
        guard.pulled=GetTime()
        guard.kind="leave"
    else
        guard.kind=guard.pulled and GetTime()-guard.pulled<Lightning.HOLD and "hold" or nil
    end
    return guard
end

function Lightning.Shelter(h,guard)
    if not guard or guard.kind~="leave" then return false,"waiting under the lightning rod",2,"storm" end
    local here=h.actor:GetPosition()
    local gap,rod=rodGap(guard,here)
    if not rod then return false end
    local k=Lightning.STAND/math.max(gap,Lightning.STAND)
    local point=Vector3(rod.x+(here.x-rod.x)*k,0,rod.z+(here.z-rod.z)*k)
    local act=BufferedAction(h.actor,nil,ACTIONS.WALKTO,nil,point)
    act.wickerStep="ROD_COVER"
    -- Crossing the safe radius is progress. Only a lost destination
    -- invalidates this walk before the actuator confirms arrival.
    act.validfn=function()
        local current=h.stormGuard
        return current and #current.rods>0 and rodGap(current,point)<=Lightning.SAFE
    end
    h.submit(act)
    return true
end

function Lightning.Plan(h,s,placeNear)
    if s.playerOrder or s.moveOrder or s.danger or s.foodUrgent or not TheWorld.state.isday then return end
    local site=Lightning.Site(h,s.home)
    local recipe=site and GetValidRecipe(Lightning.NAME)
    if not recipe or not require("wicker_knowledge").PlanPlacement(h,recipe,nil,true) then return end
    local point=placeNear(h.actor,recipe,site,9)
    if point then return {kind="place",name=Lightning.NAME,recipe=recipe,point=point,site=point} end
end

return Lightning
