-- The engine's repeating out-of-date banner is muted for this mod only.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local shown={}
local G=setmetatable({Networking_ModOutOfDateAnnouncement=function(mod) shown[#shown+1]=mod end},
    {__index=function(_,k) error("variable '"..k.."' is not declared") end}) -- like scripts/strict.lua
local Notice=require("wicker_update_notice")
local printed={}
local realPrint=print
print=function(...) printed[#printed+1]=table.concat({...}," ") end
Notice.Install(G,"Autonomous Wickerbottom")
Notice.Install(G,"Autonomous Wickerbottom") -- a second load does not wrap twice
for _=1,3 do G.Networking_ModOutOfDateAnnouncement("Autonomous Wickerbottom") end
G.Networking_ModOutOfDateAnnouncement("Other Mod")
print=realPrint
assert(#shown==1 and shown[1]=="Other Mod","only other mods reach the stock banner")
assert(#printed==1 and printed[1]:find("MOD_OUT_OF_DATE",1,true),"logged once per session")
print("PASS update notice: this mod's out-of-date banner is muted, other mods keep theirs")
