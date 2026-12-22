package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local O=require("robot/resource_outcome")
local now,notes,refresh=10,{},0
function GetTime() return now end
package.loaded.wicker_recorder={Note=function(kind,row)
    assert(kind=="resource_refusal")
    notes[#notes+1]=row
end}
package.loaded.wicker_observe_spread={Forget=function(_,kind)
    assert(kind=="resources")
    refresh=refresh+1
end}
local h={resourcePlanFacts={available={ore=1},due={ore=2}},actor={
    GetPosition=function() return {x=1,z=2} end,
    components={inventory={Has=function() return true,1 end}}}}
for reason,code in pairs({["target removed"]="gone",["surveyed source exhausted"]="depleted",
    ["reserved:ore"]="reserved",["missing:ore"]="materials",["native picker has no PICKUP"]="selector",
    ["insufficient durability"]="wear",["missing independent tool supply (missing:flint)"]="tool",
    ["unsafe site"]="danger",["no capacity"]="full",["insufficient light"]="night",
    ["no walkable land route"]="path"}) do
    assert(O.Classify(reason)==code,reason)
end
for i=1,3 do O.Note(h,"resources","trip","no capacity",nil,"ore") end
assert(#notes==1 and notes[1].available==1 and notes[1].due==2)
local step={worker="resources",token=17,verb="PICKUP",product="ore",guid=5,stockBefore=1,x=4,z=2}
assert(O.Result(h,step,false,"target removed")=="intervention")
assert(refresh==1)
step.noGain=true
assert(O.Result(h,step,false,"expected change missing")=="failed")
assert(refresh==2 and notes[3].token==17 and notes[3].before==1 and notes[3].after==1)
assert(not O.Result(h,{worker="resources",verb="MINE"},true))
assert(#notes==3,"a swing is not a failed pickup")
assert(notes[3].stage=="PICKUP","the recorder owns phase for daylight")
local trace={guid=93,x=7,z=4}
local task={id="resources",run=8,inProgress={trace=trace}}
O.Refused(h,task,trace,18,"navigate","no walkable land route","ore")
assert(not O.Measured("failed",task) and notes[4].token==18)
assert(notes[4].before==notes[4].after and notes[4].guid==93)
local _,skip=O.Result(h,{worker="resources",verb="MINE"},true,nil,{lots={}})
task.last,task.inProgress={trace={awaitingGain=skip}},nil
assert(O.Measured("step",task) and not O.Measured("completed",task))
task.last={trace={}}
assert(O.Measured("completed",task))
local pick={worker="resources",verb="PICK",lots={},expected={ore=1},before={ore=1}}
assert(O.Result(h,pick,true)=="failed" and notes[5].code=="no_gain")
assert(not O.Result(h,pick,true,nil,{gains={ore=1}}))
local held,short=O.Split(4,1,3)
assert(held==2 and short==2)
local plan={requests={{id="job",name="axe",source="tool"}},available={ore=2},claims={byID={
    job={units={ore=1},short={ore=4}},other={units={ore=1}}}}}
h.reserved=function() return 1 end
local rows
package.loaded.wicker_recorder={Enabled=function() return true end,Note=function(kind,entry)
    if kind=="resource_deficit" then rows=entry.rows end
end}
O.Deficits(h,plan,{ore=3},{ore=1})
assert(#rows==1 and rows[1].withheld==2 and rows[1].missing==2 and rows[1].owners[1].id=="other")
local d,s=O.Dispatch(h,"resources","insufficient durability (reserved:ore)",{})
assert(d==8 and s=="resource_pickup")
assert(select(2,O.Dispatch(h,"resources","no capacity",{},3,"rations"))=="rations")
local Tasks=require("robot/tasks")
assert(not Tasks.Goal("settle_base",task,{s={}}))
assert(not Tasks.Goal("craft_goal",task,{s={}}))
assert(not Tasks.Goal("plow_field",task,{s={}}))
local soil=false
WORLD_TILES={FARMING_SOIL=10}
TheWorld={Map={GetTileAtPoint=function(_,x,y,z) assert(x==7 and z==4);return soil and 10 or 9 end}}
task.last={action="PLOW_FIELD",trace=trace}
assert(not Tasks.Goal("plow_field",task,{s={}}))
soil=true
assert(Tasks.Goal("plow_field",task,{s={}}))
print("PASS resource refusal, attribution, blocked work, receipts and actual soil")
