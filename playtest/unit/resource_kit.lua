package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local packs,boxes,ground={},{},{}
local keep,room=0,1
local function tool(uses)
    return {prefab="test_tool",uses=uses,components={tool={}},HasTag=function() return false end}
end
local inv={FindItems=function() return packs end,CanAcceptCount=function() return room end}
local h={actor={components={inventory=inv}},materialSources={},reserved=function() return keep end,
    available=function() return true end,eachStock=function(_,fn)
        for _,v in ipairs(packs) do fn(v,true) end
        for _,v in ipairs(boxes) do fn(v,false) end
    end}
package.loaded.wicker_knowledge={ToolUsable=function() return true end,ToolStats=function(_,v)
    return {remaining=v.uses,hits=6}
end}
package.loaded.wicker_material_index={EachGroundTool=function(_,_,fn)
    for _,v in ipairs(ground) do fn(v) end
end}
local K=require("robot/resource_kit")
local function step() return K.Plan(h,"work","test_tool",nil,6) end
local a,b=tool(2),tool(4)
packs,boxes={a},{b}
assert(step().kind=="fetch" and K.Carried(h,"work",nil,6)<1)
boxes,ground={},{b}
assert(step().kind=="pickup")
room=0
assert(select(2,step())=="no capacity")
room,ground,packs=1,{},{a,b}
inv.equipslots={hand=a}
assert(step().coverage==1,"equipment must be counted once")
keep=1
assert(K.Carried(h,"work",nil,6)<1)
boxes={tool(1)}
assert(step().kind=="ready","an accessible spare can cover the reserve")
keep,boxes,inv.equipslots=0,{},{}
local future={id="future",needs={test_tool=1,rocks=5}}
local P=require("robot/resource_plan")
h.resourcePlanFacts={claims=P.Allocate({future},{test_tool=1})}
packs={tool(7)}
assert(K.Carried(h,"work",nil,6)==1,"work with a future ingredient until its final use")
packs={tool(6)}
assert(K.Carried(h,"work",nil,6)<1,"do not budget the last use")
h.resourcePlanFacts={claims=P.Allocate({future},{test_tool=1,rocks=5})}
assert(K.Carried(h,"work",nil,6)==0,"ready recipes keep their claim")
h.resourcePlanFacts=nil
local changed={IsValid=function() return false end}
assert(select(2,K.Plan(h,"work","test_tool",changed,6))=="work site changed")
-- Each nearby ingredient fits by itself, but they cannot both take the
-- same final slot. No unobserved output of the requested tool is a source.
packs,boxes,ground,keep,inv.equipslots={},{},{},0,{}
local function loose(name,d)
    return {prefab=name,d=d,components={inventoryitem={}},IsValid=function() return true end,
        GetPosition=function() return {} end}
end
TheWorld={state={isnight=false}}
function RoundBiasedUp(n) return math.ceil(n) end
function GetValidRecipe()
    return {product="test_tool",ingredients={{type="ore",amount=1},{type="wood",amount=1}}}
end
package.loaded.wicker_knowledge.Plan=function() return nil,"missing:ore" end
package.loaded.wicker_craft_permission={Blocked=function() return false end}
package.loaded.wicker_material_index.Pickup=function() return "material_pickup",1 end
package.loaded.wicker_pig_claims={IsFieldStock=function() return false end}
package.loaded.wicker_field_safety={SafeLeg=function() return true end}
h.actor.components.builder={ingredientmod=1}
h.actor.GetPosition=function() return {} end
h.actor.GetDistanceSqToInst=function(_,v) return v.d end
local slots=1
h.freeSlots=function() return slots end
inv.GetNumSlots=function() return 1 end
inv.GetItemInSlot=function() end
inv.CanTakeItemInSlot=function() return true end
local bag={GetNumSlots=inv.GetNumSlots,GetItemInSlot=inv.GetItemInSlot,
    CanTakeItemInSlot=function(_,item) return item.prefab=="wood" end}
inv.GetOverflowContainer=function() return bag end
h.nearby={loose("wood",3),loose("ore",6)}
assert(select(2,step())=="no capacity")
slots=2
assert(K.Fits(inv,h.nearby),"wood can move to the bag to leave the pocket for ore")
assert(not K.Fits(inv,{h.nearby[2],h.nearby[2]}),"ore cannot go into the restricted bag")
assert(step().entity==h.nearby[2],"pick up pocket-only ore before the closer wood")
h.nearby[2]=nil
assert(not step(),"never plan to mine the missing ore with the unavailable tool")
print("PASS carried work, spare pickup, usable storage and reservation")
