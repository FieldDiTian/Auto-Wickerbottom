-- Run from the repository root with Lua 5.1. Vanilla auto-pause requests
-- never pause the server while the mod is enabled.
package.path = "autonomous_wickerbottom/scripts/?.lua;" .. package.path
local sent={}
local net={dedicated=false}
function net:IsDedicated() return self.dedicated end
function net:SetAutopaused(v) sent[#sent+1]=v end
-- The vanilla shape: request counters call the global DoAutopause by name.
local G={TheNet=net}
local count=0
function G.DoAutopause() net:SetAutopaused(count>0) end
function G.SetAutopaused(v) count=count+(v and 1 or -1); G.DoAutopause() end

G.SetAutopaused(true)
assert(sent[#sent]==true, "fixture reproduces vanilla auto-pause")
G.SetAutopaused(false)

local Autopause=require("wicker_autopause")
Autopause.Install(G)
assert(sent[#sent]==false, "install clears a pending auto-pause")
for _=1,3 do G.SetAutopaused(true) end -- map, cookbook, crafting menu
assert(sent[#sent]==false and count==3, "open menus never pause the server")
for _=1,3 do G.SetAutopaused(false) end
assert(sent[#sent]==false and count==0)

-- A dedicated server has no screens and keeps its own functions.
local Fresh=dofile("autonomous_wickerbottom/scripts/wicker_autopause.lua")
local original=function() end
local D={TheNet={IsDedicated=function() return true end},DoAutopause=original}
Fresh.Install(D)
assert(D.DoAutopause==original)
print("autopause ok")

-- The Esc menu: a solo host sees "Pause server" and no auto-paused title.
local Profile={}
function Profile:GetAutopauseEnabled() return true end
G.Profile=setmetatable({},{__index=Profile})
local Screen={}
Screen.__index=Screen
function Screen:BuildMenu()
    self.builds=(self.builds or 0)+1
    self.pauseButton=G.Profile:GetAutopauseEnabled()==false
    self.autopausedTitle=self.will_autopause==true
end
local menu=setmetatable({will_autopause=true},Screen)
menu:BuildMenu()
assert(not menu.pauseButton and menu.autopausedTitle, "fixture reproduces the solo menu")
Autopause.PauseMenu(menu,G)
assert(menu.pauseButton and not menu.autopausedTitle and menu.builds==2)
assert(G.Profile:GetAutopauseEnabled()==true and rawget(G.Profile,"GetAutopauseEnabled")==nil,
    "the player's own auto-pause setting is untouched")
menu:BuildMenu()
assert(menu.pauseButton and menu.builds==3, "later rebuilds keep the button")
print("pause menu ok")
