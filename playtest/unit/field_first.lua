-- Plentiful twigs wait for the field; scarce ones and food do not.
package.path="./autonomous_wickerbottom/scripts/?.lua;"..package.path
local Tasks=require("robot/tasks")
local function s(action,twigs,need) return {home={},field={action=action},counts={twigs=twigs},need=need} end
local function o(t) return {id="harvest",target=t} end
local twig={product="twigs"}
assert(Tasks.Precedence(s("sow",600),o(twig))==0,"sowing goes before twigs there are plenty of")
assert(Tasks.Precedence(s("harvest",600),o(twig))==0,"so does a ripe crop in the field")
assert(Tasks.Precedence(s("sow",12),o(twig))==3,"twigs she is short of are picked between field steps")
assert(Tasks.Precedence(s("water",600),o(twig))==0,"so does the care that brings seed back")
assert(Tasks.Precedence(s("sow",600),o({product="twigs",food=true}))==3,"food is picked when ripe")
print("field first ok")
