-- Lua 5.1. Drive the world component's actual save, reference postpass and
-- scheduler restart. Old numeric IDs and coordinates alone prove nothing.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
function Class(init)
    local cls={}; cls.__index=cls
    return setmetatable(cls,{__call=function(_,...) local v=setmetatable({},cls); init(v,...); return v end})
end
package.loaded.wicker_meals={Refs=function() return {} end,Restore=function() end}
local Machine=require("wicker_task_state")
local Survivor=require("components/wicker_survivor")
local function clock() return 0 end
local function yes() return true end
local function entity(id,prefab,parent)
    return {GUID=id,prefab=prefab,IsValid=yes,persists=true,entity={GetParent=function() return parent end}}
end
local function copy(value)
    if type(value)~="table" then assert(type(value)~="function"); return value end
    local t={}
    for k,v in pairs(value) do t[k]=copy(v) end
    return t
end
local log={}
local function record(event,task,reason)
    log[#log+1]={event,task.id,reason,task.confirmed,task.estimateKey}
end
local function option(id,v,group,site)
    local key=site or (group and group.."/"..v.GUID or v.GUID)
    local b=site and {site=site} or {guid=v.GUID,prefab=v.prefab,group=group}
    return {id=id,subject=key,binding=b,tier=2,estimateKey=id.."/"..key}
end
local function step(m)
    m:BeginStep("RUMMAGE","treasurechest",0,{item="twigs",guid=18})
    m:Confirm(true,"stock transferred",{})
end
local function save(m)
    local owner=Survivor({})
    owner.machine=m
    local data,refs=owner:OnSave()
    return copy(data),refs
end
local function load(data,map)
    local owner=Survivor({})
    owner:OnLoad(copy(data)); owner:LoadPostPass(map)
    return Machine.new(clock,record,owner.taskState,owner.subjectsResolved)
end
local cow,pig=entity(12,"beefalo"),entity(14,"pigman")
Ents={[12]=cow,[14]=pig}
local m=Machine.new(clock,record)
m:Begin(option("resources",pig,"werepig"),{}); step(m)
m:Park("waiting for pig to eat",1,"trade","offered",{})
m:Begin(option("feed_beefalo",cow),{}); step(m)
local unconfirmed=m:BeginStep("GIVE","beefalo",2,{item="beefalofeed",guid=12})
local data,refs=save(m)
table.sort(refs)
assert(#refs==2 and refs[1]==12 and refs[2]==14)

local newCow,newPig=entity(170,"beefalo"),entity(174,"pigman")
Ents={[12]=entity(12,"beefalo"),[170]=newCow,[174]=newPig}
local restored=load(data,{[12]={entity=newCow},[14]={entity=newPig}})
assert(not restored.pending and not restored.paused.feed_beefalo.inProgress and not next(restored.retries))
restored:Result(unconfirmed,true,"stale native callback")
assert(not restored.pending and restored.subjects.resources=="werepig/174" and restored.subjects.feed_beefalo==170)
restored:Begin(option("feed_beefalo",newCow),{})
assert(restored.current.confirmed==1 and restored.current.estimateKey=="feed_beefalo/12")
restored:Finish("interrupted","pursuit",{})
-- Before running another action, the ranking already found a different pig.
local replacement=option("resources",entity(233,"pigman"),"werepig")
restored:Reconcile({resources=replacement,feed_beefalo=option("feed_beefalo",newCow)},{})
assert(not restored.paused.resources and log[#log][1]=="retired" and log[#log][4]==1)
restored:Begin(replacement,{})
assert(restored.current.confirmed==0 and restored.current.estimateKey=="resources/werepig/233")
-- The save immediately following a successful remap must request fresh refs.
Ents[233]=entity(233,"pigman")
local again,freshRefs=save(restored); table.sort(freshRefs)
assert(freshRefs[1]==170 and freshRefs[2]==233 and not freshRefs[3])
local lost=load(again,{[170]={entity=entity(299,"evergreen")}})
assert(not next(lost.paused) and not next(lost.subjects))
-- A different cow with the old number is present; no world reference binds
-- it to the old task. A genuinely unbound task still resumes and reobserves.
data.taskState.paused.collect_dishes={id="collect_dishes",confirmed=2,wait={reason="pot cooking",signal="meal_pot"}}
local ambiguous=load(data,{})
assert(not ambiguous.paused.feed_beefalo and not ambiguous.paused.resources and ambiguous.paused.collect_dishes.confirmed==2)
local moved=load(data,{[14]={entity=entity(191,"pigman","carrier")}})
assert(not moved.paused.resources)
local legacy=copy(data)
legacy.taskState.current.binding=nil
legacy.taskState.paused.resources.binding=nil
local migrated=load(legacy,{[12]={entity=Ents[12]},[14]={entity=newPig}})
assert(not migrated.paused.resources and not migrated.paused.feed_beefalo and migrated.paused.collect_dishes)
-- A mapped entity may vanish or be replaced after load. A fresh task has
-- its own result counter and learning key, even for the same crop prefab.
for _,id in ipairs({"tend","harvest","gather"}) do
    local crop=entity(300,"farm_plant_potato"); Ents[300]=crop
    m=Machine.new(clock,record); m:Begin(option(id,crop),{}); step(m)
    local saved=save(m)
    restored=load(saved,{[300]={entity=entity(402,crop.prefab)}})
    restored:Begin(option(id,entity(403,crop.prefab)),{})
    assert(restored.current.confirmed==0 and restored.current.estimateKey==id.."/403")
end
m=Machine.new(clock,record); m:Begin(option("resources",nil,nil,"pasture/22,16"),{}); step(m)
local site,siteRefs=save(m); assert(#siteRefs==0)
restored=load(site,{})
restored:Begin(option("resources",nil,nil,"pasture/22,16"),{}); assert(restored.current.confirmed==1)
restored:Begin(option("resources",nil,nil,"pasture/26,16"),{}); assert(restored.current.confirmed==0)
print("PASS saved native task targets, entity remap, lost and switched targets, legacy records, pasture identity and no action replay")
