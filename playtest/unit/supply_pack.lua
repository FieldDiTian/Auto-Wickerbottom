-- A home with no storage at all (a new base before its first chest) keeps
-- its stock in her pack: the log supply plan ends when the log is carried,
-- not with a deposit into a chest that does not exist. Fresh trial
-- 2026-12-17: every log plan was "unavailable" and the first fire pit
-- waited five days.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local Supply=require("robot/supply")
local function tree(packOnly)
    local state={q={},unknown={},expires={}}
    local sites={{action="PICKUP",target={},id="1",seconds=2,slots=1,prefab="log"}}
    return Supply.Tree({source="local",exit="base materials met"},state,{},sites,"log",0,packOnly)
end
local stored=tree(false)
assert(stored.steps["deposit/log"],"with storage the log is deposited")
local packed=tree(true)
assert(not packed.steps["deposit/log"] and not packed.steps["return/log"],"no chest: no deposit step")
assert(packed.steps["take/1"],"the pickup still delivers")
print("PASS a home without storage keeps gathered logs in her pack")
