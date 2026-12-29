-- Compare the decision and its bound target with the task unchanged.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
GetTime=function()return 1 end
TUNING={TOTAL_DAY_TIME=480,BOAT={MAX_FORCE_VELOCITY=5}}
TheWorld={components={},state={cycles=1,time=0,season="autumn"}}
local logs={}
package.loaded.wicker_recorder={Note=function(kind,row)
    if kind=="search" then logs[#logs+1]=row end
end}
local function pt(x)
    return {x=x,z=0,Dist=function(a,b)return math.abs(a.x-b.x)end,DistSq=function(a,b)return (a.x-b.x)^2 end}
end
local function yes()return true end
local function ent(id,x,name)
    return {GUID=id,prefab=name,components={},IsValid=yes,GetPosition=function()return pt(x)end}
end
local w=require("robot/world").New("local",1,{season="autumn",x=0,z=0})
w.closed.bag,w.closed.store,w.closed.ground=true,true,true
w.free=12
local s={world=w,home=pt(0),speed=5}
local h={context=s,actor=ent(1,0,"wickerbottom"),available=yes}
function h.actor:GetDistanceSqToInst(v)return self:GetPosition():DistSq(v:GetPosition())end
h.actor.components.inventory={Has=function()return false,0 end}
local a,b=ent(2,10,"icebox"),ent(3,-20,"icebox")
-- Observe the actual expanded rules, costs and returned path independently
-- of Proposal's owner label. Do not replace the search or its scoring.
local search=require("robot/goap")
local resume,trace=search.Resume
function search.Resume(frontier,...)
    local ids,prices={},{}
    for i,r in ipairs(frontier.rules) do
        ids[i]=r.id
        prices[r.id]=frontier.costs[i]
    end
    table.sort(ids)
    local result=resume(frontier,...)
    trace={rules=table.concat(ids,";"),prices=prices,path=table.concat(result.path,">")}
    return result
end
local function price(frame,path)
    local total=0
    for id in path:gmatch("[^>]+") do
        if not frame.prices[id] then return nil end
        total=total+frame.prices[id]
    end
    return total
end
local function change(task,field,decide,alter,left,right)
    local l=decide()
    local first=assert(trace)
    local before=assert(logs[#logs])
    trace=nil
    alter()
    local r=decide()
    local second=assert(trace)
    local after=assert(logs[#logs])
    assert(l==left and r==right,task.." "..tostring(l).." -> "..tostring(r))
    assert(before.owner=="robot/goap" and after.owner==before.owner and before.method==after.method)
    assert(before.status=="found" and after.status=="found" and before.search~=after.search)
    assert(before.path~=after.path,task.." must change path")
    assert(first.path==before.path and second.path==after.path)
    local ll,lr=price(first,first.path),price(first,second.path)
    local rl,rr=price(second,first.path),price(second,second.path)
    assert(math.abs(ll-before.cost)<1e-6 and math.abs(rr-after.cost)<1e-6)
    local cause=first.rules==second.rules and "cost" or "methods"
    local changedSet=task=="plant" or task=="cook" or task=="move"
    assert(cause==(changedSet and "methods" or "cost"),task.." unexpected decision layer")
    if cause=="cost" then
        assert(ll<=lr and rr<=rl and (ll<lr or rr<rl),task.." must change relative costs")
    end
    print("PASS",task,field,before.owner,before.method,before.methods,before.path,after.methods,after.path,
        cause,ll,lr or "-",rl or "-",rr)
end
local function risk() w.encounter={x=9,z=0,radius=6,active=true} end
local function reset() w.encounter=nil;s.routes=nil;TheWorld.components.wicker_experience=nil end
local function route() s.routes={terrain={{x=9,z=0,cost=16,confidence=1}},danger={}} end
local function learn()
    TheWorld.components.wicker_experience={enabled=true,Predict=function(_,key,metric,default)
        if metric=="failure" and key:match("/0,0$") then return 1 end
        return default
    end}
end
local prep=require("robot/preparation")
local supplies={{kind="storm",verb="FETCH",name="raincoat",entity=a},{kind="spare",verb="FETCH",name="umbrella",entity=b}}
change("prepare_survival","learned_failure",function()return prep.Select(h,s,supplies).kind end,learn,"storm","spare")
reset()
local function ice()
    local choices={}
    for _,v in ipairs({a,b}) do
        choices[#choices+1]={id="pickup/"..v.GUID,seconds=1+math.sqrt(h.actor:GetDistanceSqToInst(v))/5,
            target={kind="crystal_ice",stage="pickup",entity=v,item="ice",reason="collect ice"}}
    end
    local p=require("robot/production").Select(h,s,{source="local",reason="ice",exit="confirmed"},choices)
    return p.entity.GUID
end
change("resources.crystal_ice","terrain",ice,route,2,3)
reset()
local item=ent(9,0,"ice")
local function put()
    local rows={}
    for _,v in ipairs({a,b}) do rows[#rows+1]={entity=v,item=item,priority=3,count=2,distance=math.sqrt(h.actor:GetDistanceSqToInst(v))} end
    return require("robot/haul").Store(h,s,rows).entity.GUID
end
change("deposit","encounter",put,risk,2,3)
reset()
local T=require("robot/transition")
local goal={source="survival",reason="health",exit="healed"}
local function egg()
    local list={}
    for _,v in ipairs({a,b}) do list[#list+1]={entity=v,item={prefab="monstermeat"},eta=v==a and 3 or 5} end
    local state=T.Start({["bag:monstermeat"]=1,["facility:pot"]=1,["flag:ordinary_bird"]=1,["flag:accepts_meat"]=1})
    state.night,state.untilDark=s.nightSeconds,400
    local tree=require("robot/nutrition").Tree(goal,state,{}, {variants=list},
        {{product="pierogi",need={bird_egg=1},seconds=4}})
    local step=require("robot/proposal").Solve(h,s,"meal",tree)
    return step and step.entity.GUID
end
change("self_meal.exchange","terrain",egg,route,2,3)
reset()
package.loaded.wicker_craft_permission={Waiting=function()return false end}
local function book()
    local shelves={base={{kind="shelf",entity=a,book={GUID=41},uses=1},{kind="shelf",entity=b,book={GUID=42},uses=2}}}
    local bill={{recipe={name="upgraded",product="upgraded"},runs=1,cost={base=1},tools={},output=1}}
    local p=require("robot/fabrication").Choose(h,s,"upgraded",{bill},{base=1},{},shelves)
    return p.book.GUID
end
change("read.craft","encounter",book,risk,41,42)
reset()
local function pig()
    local p=require("robot/manure").Trip(h,s,{{stage="collect",entity=a},{stage="collect",entity=b},
        {stage="return",goal=s.home}},{})
    return p.entity.GUID
end
change("manure","terrain",pig,route,2,3)
reset()
local function crop(name)
    return {count=5,score=1,time=60,def={seed=name}}
end
local x,y=crop("x"),crop("y")
local function farm()
    local layout=require("robot/cultivation").Layout(h,pt(0),"ratio",{x,y},9,{},{},0,yes)
    local n=0
    for _,name in ipairs(layout) do if name=="x" then n=n+1 end end
    return n
end
local old=farm()
assert(logs[#logs].methods==2)
change("plant","seed_stock",farm,function()if old==5 then x.count=4 else y.count=4 end end,old,9-old)
local solver={Copy=function(t)local r={} for k,v in pairs(t)do r[k]=v end return r end}
function solver.Options(rows,left,style,request)
    local list={}
    for _,name in ipairs({"x","y"}) do
        if (request.dish=="first" or name=="x") and left[name]>=4 then
            list[#list+1]={names={name,name,name,name},price=name=="x" and 1 or 3,need={[name]=4}}
        end
    end
    return list
end
w.bag.x,w.bag.y=4,4
local function cook()
    local job=require("robot/menu").Round(solver,{x={carried=8},y={carried=4}},{x=8,y=4},
        {a,b},{{dish="first"},{dish="second"}},h,{source="guide",reason="cook",exit="served",quantity=2},2)
    assert(#job.pots==2 and job.pots[2].request.dish=="second")
    return job.pots[1].batch[1]
end
change("cook","scarce_ingredient",cook,function()w.bag.x=8 end,"y","x")
local function meal()
    local alternatives={{item=ent(31,0,"berries"),held=false,gain=8,fresh=.3},
        {item=ent(32,0,"carrot"),held=false,gain=8,fresh=.5}}
    for i,v in ipairs(alternatives) do v.item.components.inventoryitem={owner=i==1 and a or b} end
    local _,v=require("robot/nutrition").Plan(h,s,"hunger",{},{},{},{},80,nil,nil,alternatives,8)
    return v.item.GUID
end
change("self_meal","terrain",meal,route,31,32)
reset()
local function pack()
    local r=require("robot/provisions").Pack(h,s,{{item=item,prefab="ice",stock=1,quantity=1,gain=10,
        fresh=0,source=a}},10,{batch={need={berries=1}},pot=b,seconds=4,gain=10})
    return r.kind or "fetch"
end
change("pack_rations","encounter",pack,risk,"fetch","cook")
reset()
local function stone()
    local p=require("robot/stone").Strategy(h,s,{{stage="mine",entity=a,urgency=78,limit=1,hits=1},
        {stage="pickup",entity=b,urgency=74}})
    return p.stage
end
change("stone_fruit","terrain",stone,route,"mine","pickup")
reset()
local legs={{id="deck",shore=pt(5),landing=pt(20),boat=a}}
local function sail()
    local row=require("robot/expedition").Journey(h,s,pt(21),70,legs,{{id="held",held=true,name="oar"}})
    return row.kind
end
change("move","boat_removed",sail,function()legs={} end,"cross","land")
-- Use the actual worker here, including its open-chest validity callback.
do
    package.loaded.cooking={}
    for _,name in ipairs({"kitchen","recipe_oracle","ingredients","rations","food_transfer"}) do
        package.loaded["wicker_"..name]={}
    end
    package.loaded.wicker_food_policy={Unlocked=yes,EmergencyFood=yes,
        SafeFood=function(_,food) return not food.harmful end}
    package.loaded.wicker_dark={WorkAccess=yes}
    local meals=require("wicker_meals")
    local boxes={ent(110,8,"treasurechest"),ent(111,-11,"treasurechest")}
    local inv={count=0,FindItems=function()return {} end,CanAcceptCount=function()return 1 end}
    function inv:Has()return self.count>0,self.count end
    local worker={context=s,actor=ent(109,0,"wickerbottom"),available=yes,foodSearchSince=1,
        reserved=function()return 0 end,nightHearth=ent(108,0,"firepit")}
    worker.actor.IsNear=yes
    worker.actor.components.inventory=inv
    worker.actor.components.hunger={GetPercent=function()return .45 end}
    TheWorld.state.isday=true
    TheSim={FindEntities=function()return boxes end}
    for i,box in ipairs(boxes) do
        local food=ent(120+i,0,"berries")
        food.components.edible={GetHunger=function()return 20 end,
            GetSanity=function()return 0 end,GetHealth=function()return 0 end}
        local c={food=food,IsOpenedByOthers=function()return false end,GetNumSlots=function()return 1 end}
        function c:GetItemInSlot()return self.food end
        function c:GetItemSlot(item)return item==self.food and 1 or nil end
        function c:MoveItemFromCountOfSlot(slot,actor,n)
            assert(actor==worker.actor and slot==1 and n==1)
            self.food=nil
            inv.count=inv.count+1
        end
        box.components.container=c
    end
    function worker:atContainer(box,operate,valid,label)
        assert(valid() and label=="WITHDRAW_berries")
        self.operate,self.valid,self.target=operate,valid,box
        return true
    end
    local function resupply()
        assert(meals.PackCampRation(worker))
        return worker.target.GUID
    end
    change("camp_provisions","encounter",resupply,risk,110,111)
    local c=worker.target.components.container
    local food=c.food
    c.food=nil
    assert(not worker.valid() and not worker.operate() and inv.count==0)
    c.food=food
    assert(worker.operate() and inv.count==1 and not worker.valid())
    reset()
    local box=worker.target
    boxes={box}
    box.prefab,c.food,inv.count="saltbox",food,0
    worker.nightHearth=nil
    worker.actor.components.hunger.GetPercent=function() return .17 end
    worker.actor.components.locomotor={GetRunSpeed=function() return 6 end}
    local raid={home=pt(0),warning=true,leaveBy=500}
    local prior=package.loaded.wicker_storage
    local canDrop
    package.loaded.wicker_storage={ShedGear=function(_,needed) canDrop=needed; return needed() end}
    inv.CanAcceptCount=function() return 0 end
    food.harmful=true
    assert(not meals.BeforeRaid(worker,raid) and not canDrop,"no slot for harmful emergency food during normal preparation")
    food.harmful=nil
    assert(meals.BeforeRaid(worker,raid) and canDrop())
    raid.leaveBy=482
    assert(not canDrop() and not meals.BeforeRaid(worker,raid),"leave before the warning ends")
    raid.leaveBy=500
    inv.CanAcceptCount=function() return 1 end
    assert(not canDrop() and meals.BeforeRaid(worker,raid) and worker.valid())
    raid.home=pt(30)
    assert(not worker.valid() and not meals.BeforeRaid(worker,raid),"no recall from a post")
    raid.home=pt(0)
    assert(worker.operate() and inv.count==1)
    package.loaded.wicker_storage=prior
    reset()
end
search.Resume=resume
local field=require("robot/field")
local plot={season="autumn",slots={{status="planned",seed="carrot_seeds"},{status="sown",seed="carrot_seeds"}}}
local ledger={active={plot}}
assert(field.SeedDemand(ledger,"autumn").carrot_seeds==1)
assert(field.SeedDemand(ledger,"winter").carrot_seeds==nil)
plot.slots[1].status="sown"
assert(not next(field.SeedDemand(ledger,"autumn")))
print("PASS interrupted planting reserves only unsown seed in season")
local checks=search.checks
search.checks=1
local v,status=prep.Select(h,s,supplies)
assert(not v and status=="budget")
learn()
search.checks=checks
assert(prep.Select(h,s,supplies).kind=="spare","changed cost invalidates an unfinished frontier")
print("PASS budget invalidation")
reset()
TheWorld.components.wicker_experience={enabled=true,Predict=function(_,_,_,fallback)return fallback end}
require("robot/learning").MarkHazard(10,0,.2,"injury")
search.checks=4
local picked
for frame=1,100 do
    TheWorld.state.time=frame/14400
    s.nightSeconds=frame%2==0 and 59.9999 or 60.0001
    picked=egg()
    if picked then break end
end
search.checks=checks
assert(picked==2,"unrelated clock jitter must not starve a resumed meal search")
print("PASS meal progress across clock boundary and hazard decay")
reset()
local pantry={["facility:pot"]=1}
local batches={}
for i=1,90 do
    local item="fruit"..i
    pantry["store:"..item]=4
    batches[i]={product="dinner",need={[item]=4},seconds=120-i}
end
local kitchen=require("robot/nutrition").Tree(goal,T.Start(pantry),{},nil,batches)
local _,result=require("robot/proposal").Solve(h,s,"meal",kitchen)
assert(result.status=="found" and result.path:find("cook/dinner/90",1,true) and result.expanded<10)
print("PASS full pantry",result.methods,result.expanded,result.path)

local encounter=require("robot/encounter")
local tracked,listener,reflexes,wakes={},nil,0,0
local other=ent(100,10,"visitor")
other.components={health={IsDead=function()return false end},combat={}}
other.sg={HasStateTag=function(_,tag)return tag=="attack" end}
local observer={components={health=other.components.health}}
function observer:IsNear(subject,r)return subject:GetPosition().x<=r end
function observer:ListenForEvent(event,fn,v)assert(event=="newstate" and v==other);listener=fn end
function observer:RemoveEventCallback(event,fn,v)assert(fn==listener and v==other);listener=nil end
local brain={actor=observer,house={},ReflexTick=function()reflexes=reflexes+1 end,
    WakeForDecision=function()wakes=wakes+1 end}
encounter.Track(brain,tracked,{other})
listener(other)
other.components.combat.target=observer
encounter.Track(brain,tracked,{other})
assert(reflexes==0 and wakes==1)
other.GetPosition=function()return pt(2)end
listener(other)
assert(reflexes==1)
brain.house.duel={v=other}
listener(other)
assert(reflexes==1)
encounter.Track(brain,tracked,{})
assert(not listener and not next(tracked))
print("PASS first contact during unrelated work and observer cleanup")
