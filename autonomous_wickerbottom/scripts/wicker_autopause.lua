-- A bot has no network client. Keep native menu counters balanced, but
-- never request automatic pause from a client with this mod loaded.
-- Manual admin pauses and empty-server pauses use separate mechanisms.
local Autopause={}
local installed=false

function Autopause.Install(G)
    if installed or G.TheNet:IsDedicated() then return end
    installed=true
    -- SetAutopaused, SetCraftingAutopaused, SetConsoleAutopaused and the
    -- frontend fade all call the global DoAutopause by name.
    G.DoAutopause=function() G.TheNet:SetAutopaused(false) end
    G.TheNet:SetAutopaused(false)
end

-- The Esc menu decides from the client count alone that a solo host is
-- auto-paused: it titles itself "auto-paused" and hides "Pause server".
-- Rebuild it the way a two-player server shows it, with auto-pause off.
function Autopause.PauseMenu(screen,G)
    if not installed then return end
    local build=screen.BuildMenu
    local function rebuild(self,...)
        local profile=G.Profile
        local own=rawget(profile,"GetAutopauseEnabled")
        profile.GetAutopauseEnabled=function() return false end
        self.will_autopause=nil
        local ok,err=pcall(build,self,...)
        profile.GetAutopauseEnabled=own
        if not ok then error(err,0) end
    end
    screen.BuildMenu=rebuild
    screen:BuildMenu()
end

return Autopause
