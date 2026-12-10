package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
function Class(init)
    local c={}; c.__index=c
    return setmetatable(c,{__call=function(_,...) local v=setmetatable({},c); init(v,...); return v end})
end
local Model=require("components/wicker_experience")
local Travel=require("wicker_work_travel")
local Decision=require("wicker_decision")
local model=Model()
local t=0
GetTime=function() return t end
local function entity(x,z)
    return {x=x,z=z,IsValid=function()return true end,GetPosition=function(self)return {x=self.x,z=self.z} end}
end
local actor,plant,grass=entity(0,0),entity(0,0),entity(16,0)
local home={x=0,z=0}
local field={id="farm",tier=2,target={tile=home,entity=plant,action="tend",continuing=true,urgent=true}}
local watered={id="farm",tier=2,target={tile=home,action="water",continuing=true,urgent=true}}
local gather={id="resources",tier=1,target={kind="pick",entity=grass,urgency=70,distance=16}}
local function begin(o,native,ent,detour)
    Travel.Begin(model,actor,home,o,{action={id=native},target=ent},detour)
end
local function walk(x,z,dt)
    actor.x,actor.z,t=x,z,t+(dt or 1)
    Travel.Sample(model,actor)
end
local function arrive(ok) Travel.Finish(model,actor,ok~=false) end
local function recorded()
    local r={}
    for _,row in pairs(model.workRoutes) do r[#r+1]=row end
    return r
end
local function atField() begin(field,"INTERACT_WITH",plant); arrive() end
atField()
-- Depart an actual continuing farm round to pick grass, detour round an
-- obstacle, wait idly, then pour water from the can at the original plot.
begin(gather,"PICK",grass,true)
walk(0,8,2); arrive()
begin(gather,"PICK",grass)
walk(0,8,4); walk(16,8,2); walk(16,0,2); arrive()
assert(#recorded()==1)
local route=recorded()[1]
assert(route.walkingDistance.mean==32 and route.walkingSeconds.mean==6 and not route.returnRate)
begin(watered,"POUR_WATER_GROUNDTILE")
walk(8,0,3); walk(0,0,3); arrive()
assert(route.returnRate.mean==1 and route.returnSeconds.mean==6 and route.returnDistance.mean==16)
assert(Travel.Cost(model,actor,home,gather,6)==0,"disabled still records but must not rank")
local observation={home=home,homeDistance=0,speed=6,foodSeconds=1000,resources=gather.target,
    ripe={entity=plant,distance=0}}
local function rank()
    return Decision.Rank(observation,nil,nil,function(o) return Travel.Cost(model,actor,home,o,6) end)
end
assert(rank()[1].id=="resources")
model:SetLearning(true)
assert(Travel.Cost(model,actor,home,gather,6)>2 and rank()[1].id=="harvest")
assert(Travel.Cost(model,actor,home,field,6)==0 and Travel.Cost(model,actor,home,watered,6)==0)
for _,id in ipairs({"player_order","pack_rations","survive_dark","return_home","feed_beefalo"}) do
    assert(Travel.Cost(model,actor,home,{id=id,tier=1,target=gather.target},6)==0)
end
local saved=model:OnSave()
model=Model(); model:OnLoad(saved); Travel.Reset(actor)
assert(rank()[1].id=="harvest","first post-restart ranking must use the saved world model")
assert(Travel.Cost(model,actor,{x=32,z=0},gather,6)==0,"new base")
-- A failed destination, pond refill, urgent deadline, changed target or
-- teleport cannot train an artificial backtrack.
atField(); begin(gather,"PICK",grass); walk(8,0); arrive(false)
assert(route.walkingDistance.n==1)
walk(0,0); atField(); begin(gather,"PICK",grass); walk(16,0,3); arrive()
local samples=route.returnRate.n
begin(watered,"WALKTO",entity(18,0)); walk(18,0); arrive()
begin(watered,"FILL",entity(18,0)); arrive()
begin(watered,"POUR_WATER_GROUNDTILE"); walk(0,0,3); arrive()
assert(route.returnRate.n==samples)
begin(gather,"PICK",grass); walk(16,0,3); arrive()
field.target.deadlineDue=true
begin(field,"INTERACT_WITH",plant); walk(0,0,3); arrive()
field.target.deadlineDue=false
assert(route.returnRate.n==samples)
begin(gather,"PICK",grass); walk(100,0,.1); arrive()
assert(route.walkingDistance.n==3,"teleport is not an approach")
-- Route sampling uses a bounded budget independent of legacy model rows.
for i=1,160 do model:RecordWorkMetric("test-"..i,"walkingSeconds",1) end
assert(#recorded()==128)
local old=Model(); old:OnLoad({models={},serial=0}); assert(not next(old.workRoutes))
print("PASS learned local work travel, actual detour and return, restored ranking, protected water/supplies/deadlines")
