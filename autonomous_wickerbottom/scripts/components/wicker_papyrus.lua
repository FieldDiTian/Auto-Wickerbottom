-- Paired with the cave shard's persisted summonRequest. Reserve on the
-- floor until the master admits the ritual or awards it to another world.
local Papyrus=Class(function(self,inst)
    self.inst=inst
end)

function Papyrus:SetPending(key)
    self.key=key
    self.inst.components.inventoryitem.canbepickedup=key==nil
    if key then
        TheWorld._wickerRitualPaper=self.inst
    elseif TheWorld._wickerRitualPaper==self.inst then
        TheWorld._wickerRitualPaper=nil
    end
end

function Papyrus:OnSave()
    return self.key and {key=self.key} or nil
end

function Papyrus:OnLoad(data)
    if data and data.key then self:SetPending(data.key) end
end

return Papyrus
