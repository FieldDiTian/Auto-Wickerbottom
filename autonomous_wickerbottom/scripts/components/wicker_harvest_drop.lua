-- Juicy berries and some other pickables fling their produce onto the ground.
-- Keep the quill order on this loose stack across a world save, until someone
-- takes it or auto-stacking mixes in items whose owner we cannot establish.
local Drop=Class(function(self,inst)
    self.inst=inst
    inst:AddTag("wicker_harvest_drop")
    self.release=function()
        if inst.components.wicker_harvest_drop==self then inst:RemoveComponent("wicker_harvest_drop") end
    end
    self.changed=function(_,data)
        if data and data.stacksize>data.oldstacksize then self.release() end
    end
    inst:ListenForEvent("onputininventory",self.release)
    inst:ListenForEvent("stacksizechange",self.changed)
end)
function Drop:OnRemoveFromEntity()
    self.inst:RemoveTag("wicker_harvest_drop")
    self.inst:RemoveEventCallback("onputininventory",self.release)
    self.inst:RemoveEventCallback("stacksizechange",self.changed)
end
function Drop:OnSave()
    if self.order then return {order=self.order,add_component_if_missing=true} end
end
function Drop:OnLoad(data) self.order=data and data.order end
return Drop
