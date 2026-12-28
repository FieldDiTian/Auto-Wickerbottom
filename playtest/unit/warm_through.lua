-- SV1 spring day 252: frozen at home, she warms through whichever step answers.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local function stub() return setmetatable({},{__index=function() return function() end end}) end
local survival=setmetatable({UseFuel=function() end,FieldWarmth=function() return "continue" end},{__index=function() return function() end end})
table.insert(package.loaders,2,function(name)
    if name=="wicker_worker_dispatch" then return end
    return function()
        if name=="wicker_survival" then return survival end
        if name=="robot/homeostasis" then return {Hunger={LOW=.3,CRITICAL=.1},Health={}} end
        return stub()
    end
end)
ACTIONS=setmetatable({},{__index=function(_,k) return k end})
local Dispatch=require("wicker_worker_dispatch")
local function frozen(s) local h={};assert(Dispatch.Get("survive_cold").run(h,{id="survive_cold"},s)=="continue");return h.rewarming end
assert(frozen({danger="cold",home={}}),"the fire step answers first and she still warms through")
assert(not frozen({danger="cold",home={},raid={}}),"a raid keeps its own rule")
print("PASS a frozen resident warms through before the next errand")
