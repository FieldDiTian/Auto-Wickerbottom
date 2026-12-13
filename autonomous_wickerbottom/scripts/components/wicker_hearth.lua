-- Home belongs to the shard on which the Singularity was released.
local Giants=require("wicker_giant_harvest")
local Hearth = Class(function(self)
    self.reserves, self.targets, self.farmPlans = {}, {}, {}
end)

-- Spots the Guide holder marked as home stay marked while she is offline
-- or away, and come back when her home is set again nearby. Only the
-- automatic destinations reset with the home.
Hearth.MARK_KEEP=200

function Hearth:SetHome(point)
    if not point or not self.origin or self.origin.x~=point.x or self.origin.z~=point.z then
        local marked={}
        for _,a in ipairs(self.areas or {}) do if a.marked then marked[#marked+1]=a end end
        for _,a in ipairs(self.parkedAreas or {}) do marked[#marked+1]=a end
        self.areas,self.parkedAreas={},{}
        for _,a in ipairs(marked) do
            if point and (a.x-point.x)^2+(a.z-point.z)^2<=Hearth.MARK_KEEP^2 then self.areas[#self.areas+1]=a
            else self.parkedAreas[#self.parkedAreas+1]=a end
        end
    end
    self.origin=point and Vector3(point.x,0,point.z) or nil
end

function Hearth:IncludeDestination(p)
    if not self.origin then return end
    self.areas=self.areas or {}
    for _,a in ipairs(self.areas) do
        if a.x==p.x and a.z==p.z then return end
    end
    self.areas[#self.areas+1]={x=p.x,z=p.z}
end

-- A spot the Guide holder marked as part of home: one turf around it.
-- Marking inside a marked spot again clears it.
function Hearth:ToggleArea(p,r)
    if not self.origin then return nil end
    self.areas=self.areas or {}
    for i,a in ipairs(self.areas) do
        if a.marked and (p.x-a.x)^2+(p.z-a.z)^2<=a.r*a.r then
            table.remove(self.areas,i)
            return false
        end
    end
    self.areas[#self.areas+1]={x=p.x,z=p.z,r=r,marked=true}
    return true
end

function Hearth:GetHome()
    return self.origin
end

function Hearth:WatchStructure(ent)
    if ent._wickerWatchStructure or not ent:HasTag("structure") then return end
    ent._wickerWatchStructure=true
    local function record(cause,worker)
        local home=self:GetHome()
        if require("wicker_home_range").Contains(home,ent:GetPosition(),require("wicker_home_range").StorageRadius) then
            TheWorld.components.wicker_survivor:RecordIncident("building_lost",ent,cause,worker)
        end
    end
    -- Workable sends worked before its finish function can remove the prefab.
    ent:ListenForEvent("worked",function(_,data)
        if data and data.workleft and data.workleft<=0 then record("worked",data.worker) end
    end)
    ent:ListenForEvent("onburnt",function() record("burnt") end)
end

-- Counts apply across the bot's pack and the shared stores around the hearth.
function Hearth:SetReserve(prefab, amount)
    assert(type(prefab) == "string" and type(amount) == "number" and amount >= 0)
    self.reserves[prefab] = math.floor(amount)
end

function Hearth:SetTarget(prefab, amount)
    assert(type(prefab) == "string" and type(amount) == "number" and amount >= 0)
    self.targets[prefab] = math.floor(amount)
end

function Hearth:SetPen(gate,point)
    self.openGate,self.exitPoint=gate,point
end

function Hearth:OnSave()
    local gate=self.openGate and self.openGate:IsValid() and self.openGate.GUID or nil
    local refs={}
    local owned,extra=Giants.Save(self)
    for _,guid in ipairs(extra or {}) do refs[#refs+1]=guid end
    if gate then refs[#refs+1]=gate end
    return {origin=self.origin and {x=self.origin.x,z=self.origin.z},
        areas=self.areas,parkedAreas=self.parkedAreas,avoid=self.avoid,reserves=self.reserves,targets=self.targets,farmPlans=self.farmPlans,giantHarvest=owned,
        pen=gate,exitX=gate and self.exitPoint.x,exitZ=gate and self.exitPoint.z},refs
end

function Hearth:OnLoad(data)
    self.reserves, self.targets = data.reserves or {}, data.targets or {}
    self.farmPlans = data.farmPlans or {}
    self:SetHome(data.origin)
    self.areas=data.areas or {}
    self.parkedAreas=data.parkedAreas or {}
    self.avoid=data.avoid or {}
end

function Hearth:LoadPostPass(entities, data)
    Giants.Restore(self,data and data.giantHarvest,entities)
    if data and data.pen and entities[data.pen] and data.exitX and data.exitZ then
        self:SetPen(entities[data.pen].entity,Vector3(data.exitX,0,data.exitZ))
    end
end

return Hearth
