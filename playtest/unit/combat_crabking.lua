package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local M=require("wicker_combat_crabking")
local v={socketed={},gemcount={pearl=0}}
assert(not M.Sockets(v,{opalpreciousgem=9}))
assert(not M.Sockets(v,{hermit_pearl=1,redgem=7}))
local gems=M.Sockets(v,{hermit_pearl=1,purplegem=8,redgem=1})
assert(#gems==9 and gems[1]=="hermit_pearl" and gems[9]=="purplegem")
assert(M.Sockets(v,{hermit_pearl=1,purplegem=8,greengem=8})[9]=="greengem")
v.socketed={{slot=5,itemprefab="hermit_pearl"}}
v.gemcount.pearl=1
gems=M.Sockets(v,{hermit_pearl=1,purplegem=3,orangegem=5})
assert(#gems==8 and gems[1]=="purplegem" and gems[8]=="orangegem")
for i=2,9 do v.socketed[i]={itemprefab="redgem"} end
assert(#M.Sockets(v,{})==0)
v.gemcount.pearl=0
assert(not M.Sockets(v,{hermit_pearl=1}))

local asleep,dead=false,false
local a={components={combat={CanTarget=function() return true end}}}
local boat={}
local e={prefab="crabking_mob_knight", IsValid=function() return true end,
    GetCurrentPlatform=function() return nil end, components={
        health={IsDead=function() return dead end},
        combat={target=a},sleeper={IsAsleep=function() return asleep end}}}
assert(M.Interrupting(e,a,boat))
asleep=true
assert(not M.Interrupting(e,a,boat))
asleep=false
e.components.combat.target=nil
assert(not M.Interrupting(e,a,boat))
e.GetCurrentPlatform=function() return boat end
assert(M.Interrupting(e,a,boat))
dead=true
assert(not M.Interrupting(e,a,boat))
