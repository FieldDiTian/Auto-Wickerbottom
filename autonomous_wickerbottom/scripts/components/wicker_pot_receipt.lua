-- A pot saves its slotted ingredients as nested entities without world GUIDs.
-- This token follows only the inserted unit through native save/load.
local Receipt=Class(function(self,inst) self.inst=inst end)

function Receipt:Bind(pot,slot,token)
    self.pot,self.slot,self.token=pot,slot,token
    self.lost=function(_,data)
        if data and data.prev_item==self.inst and (not self.returning or pot.components.container.currentuser~=self.returning) then self:Clear() end
    end
    self.mixed=function(_,data)
        if data and data.stacksize~=data.oldstacksize then self:Clear() end
    end
    self.moved=function(_,holder)
        if holder==pot then return end
        local ii=holder and holder.components.inventoryitem
        if not self.returning or (holder~=self.returning and (not ii or ii:GetGrandOwner()~=self.returning)) then self:Clear() end
    end
    self.inst:ListenForEvent("onputininventory",self.moved)
    self.inst:ListenForEvent("itemlose",self.lost,pot)
    self.inst:ListenForEvent("stacksizechange",self.mixed)
end

function Receipt:Clear()
    if self.inst.components.wicker_pot_receipt==self then self.inst:RemoveComponent("wicker_pot_receipt") end
end

function Receipt:OnRemoveFromEntity()
    if self.moved then self.inst:RemoveEventCallback("onputininventory",self.moved) end
    if self.lost then self.inst:RemoveEventCallback("itemlose",self.lost,self.pot) end
    if self.mixed then self.inst:RemoveEventCallback("stacksizechange",self.mixed) end
end

function Receipt:OnSave()
    if self.token and self.pot and self.pot:IsValid() and self.pot.components.container:GetItemInSlot(self.slot)==self.inst then
        return {add_component_if_missing=true,token=self.token}
    end
end
function Receipt:OnLoad(data) self.token=data and data.token end

return Receipt
