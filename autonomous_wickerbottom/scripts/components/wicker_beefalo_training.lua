local Training=require("wicker_beefalo_training")
local Preference=Class(function(self,inst)
    inst:ListenForEvent("domesticated",function() self.goal=nil end)
    inst:ListenForEvent("death",function() self.goal=nil end)
end)

function Preference:OnSave()
    if self.goal then return {goal=self.goal} end
end

function Preference:OnLoad(data)
    self.goal=data and Training.Valid(data.goal) and data.goal or nil
end

return Preference
