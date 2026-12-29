-- Placement is decided by the fire's eventual position, including at DoBuild.
local fixture=assert(loadfile("playtest/unit/brain_meal_recovery.lua"))("fixture")
local actor=fixture.actor
local owner=TheWorld.components.wicker_survivor
local fire=require("wicker_flingomatic")
local permission=require("wicker_craft_permission")
local function at(x) return Vector3(x,0,0) end
local machines={}
TUNING.FIRE_DETECTOR_RANGE=15
function TheSim:FindEntities(x,y,z,r,tags,exclude)
    assert(tags[1]=="hasemergencymode" and exclude[1]=="INLIMBO" and exclude[2]=="burnt")
    local found={}
    for _,m in ipairs(machines) do
        if m:GetPosition():DistSq(Vector3(x,y,z))<=r*r then found[#found+1]=m end
    end
    return found
end
local function machine(x,range,on,empty)
    local v={prefab="firesuppressor",GetPosition=function() return at(x) end,
        components={machine={IsOn=function() return on end},fueled={IsEmpty=function() return empty end},
            firedetector={range=range}}}
    machines[#machines+1]=v
end
local paid,placed={},0
local builder={IsBuildBuffered=function(_,name) return paid[name] end}
function builder:DoBuild(name,pt)
    assert(paid[name])
    placed=placed+1
    paid[name]=nil
    return true
end
actor.components.builder=builder
permission.Attach(owner,actor)
machine(0,nil,false,true)
assert(not fire.Covers(at(1)),"an empty machine is not actively suppressing existing fires")
assert(fire.AllowsBuild("cookpot",at(1)))
for _,name in ipairs({"campfire","coldfire","firepit","coldfirepit"}) do
    assert(not fire.AllowsBuild(name,at(0)))
    assert(not fire.AllowsBuild(name,at(15)))
    assert(fire.AllowsBuild(name,at(15.01)))
    paid[name]=true
    assert(not builder:DoBuild(name,at(14.48)) and paid[name],"the live placement entered the circle")
    assert(builder:DoBuild(name,at(16.74)) and not paid[name])
end
assert(placed==4)
local site=at(19)
local area=fire.BuildArea("firepit",at(0),22)
assert(fire.AllowsBuild("firepit",site,area))
machine(37,18,false,false)
paid.firepit=true
assert(not builder:DoBuild("firepit",site) and paid.firepit,"new detector after site selection")
machine(14,3,true,false)
assert(not fire.AllowsBuild("coldfire",at(16)) and fire.AllowsBuild("coldfire",at(17.1)))
assert(not fire.AllowsBuild("campfire",at(12)) and not fire.AllowsBuild("campfire",at(19)))
assert(builder:DoBuild("firepit",at(17.1)) and placed==5,"replan between the two circles")
print("PASS all four hearths avoid stopped, empty, overlapping and newly placed machines")
