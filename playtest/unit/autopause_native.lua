-- Run the installed game's pause functions with a recording network endpoint.
local f=assert(io.open(assert(os.getenv("DST_SCRIPTS")).."/mainfunctions.lua"))
local src=f:read("*a"):gsub("\r","")
f:close()
local code=assert(src:match("(function SetServerPaused%(pause%).-\nfunction DoAutopause%(%).-\nend)"))
local sent={}
local G=setmetatable({DEBUG_MODE=true},{__index=_G})
local function yes() return true end
G.Profile={GetAutopauseEnabled=yes,GetCraftingAutopauseEnabled=yes,GetConsoleAutopauseEnabled=yes}
G.TheFrontEnd={IsControlsDisabled=function() return false end}
G.TheNet={
    IsDedicated=function() return false end,
    SetAutopaused=function(_,v) sent[#sent+1]=v end,
    SetServerPaused=function(_,v) G.manual=v end,
}
setfenv(assert(loadstring(code)),G)()
G.SetAutopaused(true)
assert(sent[1]==true)
local patch=dofile("autonomous_wickerbottom/scripts/wicker_autopause.lua")
patch.Install(G)
G.SetServerPaused(true)
G.SetCraftingAutopaused(true)
G.SetConsoleAutopaused(true)
G.DoAutopause()
G.SetAutopaused(false)
G.SetConsoleAutopaused(false)
G.SetCraftingAutopaused(false)
assert(#sent>=8)
for i=2,#sent do assert(sent[i]==false) end
assert(G.manual==true)
G.SetServerPaused(false)
assert(G.manual==false)
