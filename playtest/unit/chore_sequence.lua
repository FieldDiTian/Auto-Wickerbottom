package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local D=require("wicker_decision")
local Machine=require("wicker_task_state")
local function tick()return 1 end
local function log()end
local now={homeX=0,homeZ=0}
local m=Machine.new(tick,log)
local function job(id,tier,site)
    return {id=id,tier=tier,subject=site,binding=site and {site=site},reason=id}
end
local function choose(s,options)
    D.Sequence(s,options,m:Chore())
    return options[1]
end
local crop=job("farm",2,"field-1")
m:Consider(choose({},{crop}),now)
m:BeginStep("TILL",nil,4)
local run=m:Chore().run
-- Even the normally highest ranked housework cannot preempt a native action.
local urgent=job("flingomatic",3)
local book=job("read_book",4)
assert(choose({},{book,urgent,crop})==crop and not D.Preempt(m.current,book))
m:Confirm(true,"tilled",now)
m:Park("waiting for a usable can",2,"farm_inputs",0,now)
assert(not m:Chore() and choose({},{book,urgent,crop})==book)
assert(m.paused.farm.run==run and m.paused.farm.confirmed==1)
-- Once the can is ready the same record can start a step. An interruption
-- during that step preserves the commitment through the Guide and reload.
m:Consider(choose({},{crop}),now)
m:BeginStep("WATER",nil,2)
m:Finish("interrupted","following the Guide assignment",now)
assert(choose({},{book,urgent,crop})==crop)
local order=job("player_order",3.5,"quill/1")
assert(choose({},{book,crop,order})==order)
m:Consider(order,now)
m:BeginStep("WALK_TO_ORDER",nil,8)
local danger=job("survive_dark",5)
assert(choose({},{order,crop,danger})==order and not D.Preempt(m.current,danger))
assert(D.Preempt(m.current,job("force_move",4.5)))
m:Finish("interrupted","dark",now)
m:Begin(danger,now)
m:BeginStep("EQUIP_LIGHT",nil,0)
assert(m:Chore().run==run)
local saved=m:Save()
m=Machine.new(tick,log,saved)
assert(m:Chore().run==run and m:Chore().confirmed==1)
m:Reconcile({farm=crop,player_order=order},now)
assert(choose({},{book,crop,order})==order)
m:Consider(order,now)
m:Finish("completed","reached target",now)
assert(choose({},{book,urgent,crop})==crop)
m:Consider(crop,now)
assert(m.current.confirmed==1 and m.current.run==run)
m:BeginStep("WATER",nil,0)
m:Confirm(true,"water consumed",now)
m:Finish("completed","field watered",now)
assert(not m:Chore() and choose({},{book,urgent})==book)
print("PASS ordinary jobs wait across native steps, blocked inputs, a Guide order, survival, reload and resumption")
