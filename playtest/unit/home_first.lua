-- Stone fruit at home and a dry flingomatic get their turn, and a resource
-- search that runs out of time still hands over a candidate.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local now=0
function GetTime() return now end
package.loaded["robot/goals"]={Stock=function() end,For=function() return {source="local",reason="x",exit="y"} end}
local status,calls="budget",0
package.loaded["robot/production"]={Select=function(_,_,_,choices)
    calls=calls+1
    return status=="found" and choices[#choices].target or nil,{status=status}
end}
local Executive=require("robot/executive")
local function thing(id) return {GUID=id,prefab="p"..id,IsValid=function() return true end} end
local far={kind="pick",entity=thing(1),urgency=50,seconds=4,distance=40}
local near={kind="mine",entity=thing(2),urgency=70,seconds=4,distance=4}
local function scene(...) return {resourceOptions={...},world={},speed=6,stockVersion=1} end
local h={}
local s=scene(far,near)
Executive.Resources(h,s)
assert(s.resources==near,"an unfinished search keeps the best candidate")
for _=1,10 do s=scene(far,near);Executive.Resources(h,s);assert(s.resources==near) end
assert(calls==4,"and is not repeated every frame: "..calls)
now=4
s=scene(far,near);Executive.Resources(h,s)
assert(calls==5,"it is tried again later")
status,h="found",{}
s=scene(near,far);Executive.Resources(h,s)
assert(s.resources==far,"a finished search decides")
status,h="unavailable",{}
s=scene(near,far);Executive.Resources(h,s)
assert(s.resources==nil,"nothing feasible stays nothing")
local fruit={kind="stone_fruit",entity=thing(3),urgency=74,distance=20,starving=true}
s=scene(near,fruit);Executive.Resources(h,s)
assert(s.resources==fruit,"starving, she opens stone fruit first")
print("home_first ok")

do
    local runs=0
    package.loaded["robot/goals"].Stock=function()return {quantity=3} end
    package.loaded["robot/goap"]={expansions=32}
    package.loaded["robot/supply"]={Wood=function()
        runs=runs+1
        return nil,{status="unavailable",expanded=881}
    end}
    h={};s=scene()
    Executive.Resources(h,s);Executive.Resources(h,s)
    assert(runs==1,"do not restart the same exhausted supply plan")
    s.stockVersion=2;Executive.Resources(h,s)
    assert(runs==2,"a change of stock can restore a route")
    now=now+3;Executive.Resources(h,s)
    assert(runs==3,"retry even if the stock did not change")
end

do
    local Decision=require("wicker_decision")
    local state={home=true,field={},foodAtRisk={berries=9},cookAhead=true}
    local function first(task)
        local ranked={{id=task,tier=2},{id="harvest",tier=2,target={product="cutgrass"}}}
        Decision.Sequence(state,ranked)
        return ranked[1].id
    end
    assert(first("cook_ahead")=="cook_ahead","a field break respects the higher preservation score")
    assert(first("collect_dishes")=="harvest","no need to clear a pot if one is free")
    state.cookAhead=false
    assert(first("collect_dishes")=="collect_dishes","the last pot must be emptied first")
    state.field.deadlineDue=true
    assert(Decision.Precedence(state,{id="collect_dishes"})==0,"leave the farm deadline alone")
    state.field.deadlineDue,state.foodAtRisk=false,nil
    assert(first("cook_ahead")=="harvest","no surplus in danger")
end
