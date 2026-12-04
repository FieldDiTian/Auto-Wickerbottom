-- The home is a fixture in the isolated world. Keep its frame even when a
-- player moves a chest or dismantles a facility before a server restart.
local Site = Class(function(self) self.frame = nil end)

function Site:OnSave()
    return self.frame
end

function Site:OnLoad(data)
    self.frame = data
end

return Site
