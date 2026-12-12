local Shade={}
local tags={"lunarthrall_plant","lunarthrall_plant_end","lunarthrall_plant_segment"}
local live=setmetatable({}, {__mode="k"})

function Shade.Register(post)
    for _,prefab in ipairs({"lunarthrall_plant","lunarthrall_plant_vine","lunarthrall_plant_vine_end"}) do
        post(prefab,function(v)
            if TheWorld.ismastersim then
                live[v]=true
                v:ListenForEvent("onremove",function() live[v]=nil end)
            end
        end)
    end
end

-- A frozen Brightshade (an Ice Staff, an Ice Crystaleyezer's cold) grows no
-- vines and its vines stop; it is a threat again once it starts thawing.
local function frozen(v)
    local f=v.components.freezable
    if f then return f:IsFrozen() and not (f.IsThawing and f:IsThawing()) end
    return v.sg~=nil and v.sg:HasStateTag("frozen")
end
Shade.Frozen=frozen

function Shade.Radius(v)
    if v.components.health and v.components.health:IsDead() then return end
    local plant=v.parentplant
    if frozen(v) or plant and plant:IsValid() and frozen(plant) then return end
    if v:HasTag(tags[1]) then return TUNING.LUNARTHRALL_PLANT_RANGE+2 end
    if v:HasTag(tags[2]) or v:HasTag(tags[3]) then return TUNING.LUNARTHRALL_PLANT_VINE_ATTACK_RANGE+2 end
end

local function scan(point,range,visit)
    for v in pairs(live) do
        local r=v:IsValid() and not v:IsInLimbo() and Shade.Radius(v)
        if r then
            local distance=point:DistSq(v:GetPosition())
            if visit then
                if distance<=range*range then visit(v,r) end
            elseif distance<=r*r then return v end
        end
    end
end

function Shade.Near(point) return scan(point) end
function Shade.VisitNearby(point,range,visit) scan(point,range,visit) end

function Shade.ClearLeg(actor,endpoint)
    if not endpoint or not next(live) then return true end
    local p=actor:GetPosition()
    local dx,dz=endpoint.x-p.x,endpoint.z-p.z
    local length=dx*dx+dz*dz
    for v in pairs(live) do
        local r=v:IsValid() and not v:IsInLimbo() and Shade.Radius(v)
        if r then
            local q=v:GetPosition()
            local t=math.max(0,math.min(1,((q.x-p.x)*dx+(q.z-p.z)*dz)/math.max(.001,length)))
            if (p.x+t*dx-q.x)^2+(p.z+t*dz-q.z)^2<=r*r then return false end
        end
    end
    return true
end
return Shade
