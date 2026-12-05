local GuideInventory = {}

function GuideInventory.HeldBy(book,player)
    return player~=nil and type(book)=="table" and book.IsValid and book:IsValid() and book.prefab=="wicker_command_quill"
        and book._wickerGuideActive==true and book.components.inventoryitem
        and book.components.inventoryitem:GetGrandOwner()==player
end

-- Inventory:OnLoad calls Equip on every saved equipment record. A Guide from
-- an earlier version is now an ordinary item. Load everything else first so
-- its owner's backpack and cursor slot are restored before placing the Guide.
function GuideInventory.RestoreLegacySlot(inventory)
    local load = inventory.OnLoad
    inventory.OnLoad = function(self, data, newents, ...)
        local hand = data and data.equip and data.equip[EQUIPSLOTS.HANDS]
        if not hand or hand.prefab ~= "wicker_command_quill" then
            return load(self, data, newents, ...)
        end
        local migrated = shallowcopy(data)
        migrated.equip = shallowcopy(data.equip)
        migrated.equip[EQUIPSLOTS.HANDS] = nil
        load(self, migrated, newents, ...)
        local book = SpawnSaveRecord(hand, newents)
        if book then self:GiveItem(book, nil, self.inst:GetPosition()) end
    end
end

return GuideInventory
