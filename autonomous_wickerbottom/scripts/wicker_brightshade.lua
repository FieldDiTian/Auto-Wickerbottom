local Shade={}
local tags={"lunarthrall_plant","lunarthrall_plant_end","lunarthrall_plant_segment"}
local live=setmetatable({}, {__mode="k"})
local revision,freezeRevision=0,0
local function changed()
    revision=revision+1
    require("robot/perception").Bump()
end
function Shade.Present() return next(live)~=nil end
function Shade.Revision() return revision end
function Shade.FreezeRevision() return freezeRevision end
local function freezeChanged()
    freezeRevision=freezeRevision+1
    changed()
end

function Shade.Register(post)
    for _,prefab in ipairs({"lunarthrall_plant","lunarthrall_plant_vine","lunarthrall_plant_vine_end"}) do
        post(prefab,function(v)
            if TheWorld.ismastersim then
                live[v]=true
                v:ListenForEvent("freeze",freezeChanged)
                v:ListenForEvent("unfreeze",freezeChanged)
                v:ListenForEvent("onremove",function() live[v]=nil;changed() end)
                changed()
            end
        end)
    end
end

-- The native plant cannot attack during either FROZEN or THAWING.
-- A vine body points to its head, and the head points to the plant.
local function frozen(v)
    local f=v.components.freezable
    if f then return f:IsFrozen() end
    return v.sg~=nil and v.sg:HasStateTag("frozen")
end
function Shade.Frozen(v)
    if not live[v] and v.prefab~="lunarthrall_plant" and v.prefab~="lunarthrall_plant_vine"
        and v.prefab~="lunarthrall_plant_vine_end" then return false end
    if frozen(v) then return true end
    local head=v.headplant
    if head and head:IsValid() then
        if frozen(head) then return true end
        v=head
    end
    local plant=v.parentplant
    return plant~=nil and plant:IsValid() and frozen(plant)
end

-- For the few seconds of the freezing shot its reach does not close the ground.
-- The body itself and its vines still do.
local waived=setmetatable({}, {__mode="k"})
function Shade.Waive(v,seconds) waived[v]=GetTime()+seconds; changed() end
function Shade.Waived(v) return waived[v]~=nil and GetTime()<waived[v] end

function Shade.Radius(v,atBank)
    if v.components.health and v.components.health:IsDead() then return end
    -- Only the approach to staff range is waived. Counting the chest
    -- as reachable here cancels the very cast that would unlock it.
    if atBank~="box" and waived[v] and Shade.Waived(v) then return 4+(atBank and 1 or 2) end
    if Shade.Frozen(v) then
        -- The body strikes everything within 4 for 130 on the fourth frame
        -- after it thaws, sooner than she can step out. She walked past a
        -- frozen one at full health and died at once (E05).
        return v.prefab=="lunarthrall_plant" and 4+(atBank and 1 or 2) or nil
    end
    -- Use the extra running clearance on ordinary paths. On the last
    -- measured step at a spring she stops against the solid rim.
    if v:HasTag(tags[1]) then
        -- Even after the locomotor stops, the body can settle half a unit
        -- inward against a spring. Never plan a route with this tolerance.
        return TUNING.LUNARTHRALL_PLANT_RANGE+(atBank=="contact" and .65 or atBank=="box" and 0 or atBank and 1 or 2)
    end
    if v:HasTag(tags[2]) or v:HasTag(tags[3]) then return TUNING.LUNARTHRALL_PLANT_VINE_ATTACK_RANGE+2 end
end

local function scan(point,range,visit,atBank)
    for v in pairs(live) do
        local r=v:IsValid() and not v:IsInLimbo() and Shade.Radius(v,atBank)
        if r then
            local distance=point and point:DistSq(v:GetPosition())
            if visit then
                if not point or distance<=range*range then visit(v,r) end
            elseif distance<=r*r then return v end
        end
    end
end

function Shade.Near(point,atBank) return scan(point,nil,nil,atBank) end
function Shade.VisitNearby(point,range,visit) scan(point,range,visit) end
function Shade.VisitActive(visit) scan(nil,nil,visit) end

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
