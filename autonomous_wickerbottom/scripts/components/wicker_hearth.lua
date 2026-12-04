-- Keep the player's first surviving firepit as the normal-world home anchor.
local Giants=require("wicker_giant_harvest")
local Hearth = Class(function(self)
    self.reserves, self.targets, self.farmPlans = {}, {}, {}
    self.firepits = {}
end)

function Hearth:Claim(firepit)
    if not firepit or firepit.prefab ~= "firepit" or not firepit:IsValid() then return end
    for i = #self.firepits, 1, -1 do
        local known = self.firepits[i]
        if known == firepit then return end
        if not known:IsValid() then table.remove(self.firepits, i) end
    end
    self.firepits[#self.firepits + 1] = firepit
    self:GetHome()
end

function Hearth:GetHome()
    while self.firepits[1] and not self.firepits[1]:IsValid() do
        table.remove(self.firepits, 1)
    end
    self.firepit = self.firepits[1]
    if self.firepit then
        self.lastHome=self.firepit:GetPosition()
        return self.lastHome
    end
end

function Hearth:WatchStructure(ent)
    if ent._wickerWatchStructure or not ent:HasTag("structure") then return end
    ent._wickerWatchStructure=true
    local function record(cause,worker)
        local home=self:GetHome() or self.lastHome
        if home and ent:GetPosition():DistSq(home)<=require("wicker_storage").RADIUS^2 then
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
    local id = self:GetHome() and self.firepit.GUID or nil
    local gate=self.openGate and self.openGate:IsValid() and self.openGate.GUID or nil
    local refs={}
    local owned,extra=Giants.Save(self)
    for _,guid in ipairs(extra or {}) do refs[#refs+1]=guid end
    local firepits={}
    for _,pit in ipairs(self.firepits) do
        if pit:IsValid() then
            firepits[#firepits+1]=pit.GUID
            refs[#refs+1]=pit.GUID
        end
    end
    if gate then refs[#refs+1]=gate end
    return {id=id,firepits=firepits,lastX=self.lastHome and self.lastHome.x,lastZ=self.lastHome and self.lastHome.z,
        reserves=self.reserves,targets=self.targets,farmPlans=self.farmPlans,giantHarvest=owned,
        pen=gate,exitX=gate and self.exitPoint.x,exitZ=gate and self.exitPoint.z},refs
end

function Hearth:OnLoad(data)
    self.reserves, self.targets = data.reserves or {}, data.targets or {}
    self.farmPlans = data.farmPlans or {}
    if data.lastX and data.lastZ then self.lastHome=Vector3(data.lastX,0,data.lastZ) end
end

function Hearth:LoadPostPass(entities, data)
    Giants.Restore(self,data and data.giantHarvest,entities)
    if data and data.pen and entities[data.pen] and data.exitX and data.exitZ then
        self:SetPen(entities[data.pen].entity,Vector3(data.exitX,0,data.exitZ))
    end
    for _,id in ipairs(data and (data.firepits or {data.id}) or {}) do
        if entities[id] then self:Claim(entities[id].entity) end
    end
end

return Hearth
