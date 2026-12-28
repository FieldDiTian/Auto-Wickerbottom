package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local Guard=require("wicker_corpse_guard")
local begun=0
local corpse={StartLunarRiftMutation=function(inst) begun=begun+1;inst._flash=21 end}
Guard.Install(corpse)
corpse:StartLunarRiftMutation()
corpse:StartLunarRiftMutation()
assert(begun==1,"a second gestalt restarts nothing while the first still flashes")
corpse._flash=nil
corpse:StartLunarRiftMutation()
assert(begun==2)
Guard.Install({})
print("PASS two gestalts on one corpse do not bring the server down")
