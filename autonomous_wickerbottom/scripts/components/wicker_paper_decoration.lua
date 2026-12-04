-- Old saves attached a permanent sheet to the decorated building. New rites
-- burn the sheet on use. Retire the saved marker when that building restores.
return Class(function(self,inst)
    inst:DoTaskInTime(0,function()
        inst:RemoveTag("wicker_paper_adorned")
        inst:RemoveComponent("wicker_paper_decoration")
    end)
end)
