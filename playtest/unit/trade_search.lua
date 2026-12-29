-- Real discovery, exploration, prioritization and save hooks. Every entity
-- query must be centred on the actor. The world exposes no global landmarks.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local Trade=require("wicker_trade")
local Decision=require("wicker_decision")
do
    local old=package.loaded.wicker_meals
    local ready=0
    package.loaded.wicker_meals={ReadyServings=function() return ready end}
    local house={reserved=function() return 0 end}
    local record={origin={source="survival"},last={action="WITHDRAW_cookedmonstermeat"}}
    local lot={carried=true,item={prefab="cookedmonstermeat"},forFood=true}
    local state={need="hunger",mealExchange={variants={{carried=false,item=lot.item},lot}}}
    local nextOffer=assert(Trade.AfterWithdrawal(house,state,record))
    assert(nextOffer.item==lot.item and #nextOffer.variants==1 and nextOffer.carried)
    ready=1
    assert(not Trade.AfterWithdrawal(house,state,record))
    ready=0
    state.hounds=true
    assert(not Trade.AfterWithdrawal(house,state,record))
    state.hounds=nil
    record.last.action="WITHDRAW_monstermeat"
    assert(not Trade.AfterWithdrawal(house,state,record))
    record.last.action="WITHDRAW_cookedmonstermeat"
    state.mealExchange=nil
    assert(not Trade.AfterWithdrawal(house,state,record),"no live offer after the bird stops accepting")
    package.loaded.wicker_meals=old
end
local function yes() return true end
local function no() return false end
local Vec={};Vec.__index=Vec
function Vector3(x,y,z) return setmetatable({x=x,y=y,z=z},Vec) end
function Vec:Get() return self.x,0,self.z end
function Vec.__add(a,b) return Vector3(a.x+b.x,0,a.z+b.z) end
function Vec.__sub(a,b) return Vector3(a.x-b.x,0,a.z-b.z) end
function Vec.__mul(a,n) return Vector3(a.x*n,0,a.z*n) end
function Vec:LengthSq() return self.x^2+self.z^2 end
function Vec:DistSq(b) return (self-b):LengthSq() end
function Vec:Dist(b) return math.sqrt(self:DistSq(b)) end
function Class(init)
    local cls={};cls.__index=cls
    return setmetatable(cls,{__call=function(_,...) local obj=setmetatable({},cls);init(obj,...);return obj end})
end
package.loaded.cooking={}
local Saver=require("components/wicker_survivor")
ACTIONS={WALKTO={}}
local t,daylight,food,light,warn=40,150,true,150,false
function GetTime() return t end
function BufferedAction(_,target,id,_,p)
    assert(id==ACTIONS.WALKTO and not target)
    return {goal=p,AddSuccessAction=function(a,cb) a.arrive=cb end}
end
TUNING={TOTAL_DAY_TIME=480}
local model={Predict=function(_,_,_,n) return n end}
TheWorld={HasTag=no,state={isday=true,time=t/480,cycles=0},components={wicker_experience=model,
    hounded={GetWarning=function() return warn end,GetAttacking=no}},net={components={clock={GetTimeUntilPhase=function() return daylight end}}},
    Map={IsPassableAtPoint=yes,IsAboveGroundAtPoint=yes,IsPointNearHole=no},Pathfinder={IsClear=yes}}
RoadManager={IsOnRoad=function(_,x,y,z) return x>=0 and z==0 end}
local home=Vector3(0,0,0)
local actor={pt=home,components={health={GetPercent=yes},combat={IsAlly=no},locomotor={GetRunSpeed=function() return 6 end}}}
actor.components.health.GetPercent=function() return 1 end
function actor:GetPosition() return self.pt end
function actor:IsNear(v,d) return self.pt:DistSq(v:GetPosition())<=d*d end
local function ent(name,x,z)
    return {prefab=name,pt=Vector3(x,0,z),IsValid=yes,GetPosition=function(e) return e.pt end,components={}}
end
local king=ent("pigking",100,0)
local spider=ent("spider",0,0)
function spider:HasTag(tag) return tag=="hostile" end
local danger
TheSim={FindEntities=function(_,x,y,z,r,tags,exclude,one)
    assert(x==actor.pt.x and z==actor.pt.z and r<=24,"no remote entity lookups")
    if tags and tags[1]=="king" then return actor:IsNear(king,r) and {king} or {} end
    if danger and one[1]=="hostile" and actor:IsNear(spider,r) then return {spider} end
    return {}
end}
local owner=Saver(TheWorld)
TheWorld.components.wicker_survivor=owner
local issued,eggs
local h={actor=actor,nearby={},available=yes,submit=function(a) issued=a end,reserved=function() return 0 end,
    target=function(_,_,fallback) return fallback end}
local egg={prefab="bird_egg",components={perishable={perishremainingtime=400,GetPercent=yes},
    tradable={goldvalue=1},inventoryitem={owner=actor,GetGrandOwner=function() return actor end}}}
egg.components.perishable.GetPercent=function() return 1 end
function h:eachStock(f) if eggs then f(egg,true) end end
require("wicker_rations").PerishRate=function() return 1 end
local function observe(more)
    TheWorld.state.time=t/480
    local s={home=home,homeDistance=actor.pt:Dist(home),counts={goldnugget=0,bird_egg=eggs and 3 or 0},speed=6,foodSeconds=400,
        lightSeconds=light,untilDark=daylight,nightSeconds=120,rationPlan=function(seconds,trip)
            return {kind=food=="chest" and "fetch" or food and "ready" or "wait",seconds=seconds,trip=trip}
        end}
    for k,v in pairs(more or {}) do s[k]=v end
    s.exchange=Trade.Observe(h,s)
    return s,s.exchange
end
local function walk(s,p)
    issued=nil
    assert(Trade.Work(h,s,p) and issued and issued.validfn())
    assert(actor.pt:Dist(issued.goal)<=24)
    actor.pt=issued.goal;t=t+3
    issued.arrive();assert(issued.wickerEffect~=false)
end
local function reload()
    local data=owner:OnSave()
    owner=Saver(TheWorld);owner:OnLoad(data);owner:LoadPostPass({})
    TheWorld.components.wicker_survivor=owner;h.kingSight=nil
end
local function finishReturn(expected)
    for leg=1,16 do
        local s,p=observe()
        assert(p and p.stage=="return")
        if actor.pt:Dist(home)<=8 then assert(Trade.Work(h,s,p)==(expected or "completed"));return end
        walk(s,p)
    end
    error("never reached the hearth")
end

-- A valid gold survey must never run through the manure order's worker.
do
    local o={kind="manure",material="petals",id=51,remaining=15}
    owner.playerOrder,h.playerOrder=o,o
    function h:held() return true end
    local scene,scout=observe({playerOrder=o})
    assert(scout and scout.id=="scout_pig_king" and not Decision.MayStart(scene,scout))
    local acted=require("wicker_player_orders").Work(h,scene,o)
    assert(not acted and not issued and not owner.kingSurvey.trip and o.remaining==15)
    scene.orderedVillage={orderId=o.id,kind="pickup"}
    assert(not require("wicker_player_orders").Work(h,scene,o) and not issued)
    scene.orderedVillage={orderId=o.id-1,kind="pig_village",stage="prepare"}
    assert(not require("wicker_player_orders").Work(h,scene,o) and not issued)
    owner.playerOrder,h.playerOrder,h.held=nil,nil,nil
end
food=false;assert(not select(2,observe()));food=true
food="chest"
local packing,outing=observe()
assert(outing and not Trade.Work(h,packing,outing) and not owner.kingSurvey.trip)
local ranked=Decision.Rank(packing)
assert(ranked[1].id=="pack_rations" and ranked[1].tier==1,"pack a reserve for exploration only when higher-priority work allows")
food=true
light=10;assert(not select(2,observe()));light=150
daylight=9;assert(not select(2,observe()));daylight=150
warn=true;assert(not select(2,observe()));warn=false
assert(not select(2,observe({need="hunger"})) and not select(2,observe({field={urgent=true}})))
local s,p=observe()
assert(p.id=="scout_pig_king" and not owner.pigKing and p.stage=="start")
s.plant={entity={},distance=1}
assert(Decision.Rank(s)[1].id=="tend")
s.plant=nil
assert(Decision.Rank(s)[1].id==p.id)
for i=1,4 do
    s,p=observe();assert(p.stage~="return");walk(s,p)
end
assert(actor.pt.x==64 and not owner.pigKing,"distant king has not been seen")
finishReturn()
local base=owner.kingSurvey.bases["0,0"]
assert(base.nodes["4,0"].depth==4 and #base.history==1)
reload();t=t+21
for i=1,6 do
    s,p=observe()
    if p.stage=="return" then break end
    walk(s,p)
end
assert(owner.pigKing and owner.pigKing.x==100 and actor:IsNear(king,24),"visually discovered on a later expedition")
finishReturn()
eggs=true
s,p=observe()
assert(p.id=="gold_trade" and p.stage=="outbound" and p.item==egg,"ordinary trade starts from remembered site")

-- A separately seeded unknown world. Revalidate a newly dangerous segment
-- before arrival; neither the target cell nor a shorter trip is credited.
owner=Saver(TheWorld);TheWorld.components.wicker_survivor=owner;h.kingSight=nil
eggs=false;king.pt=Vector3(300,0,0);t=t+1
s,p=observe();walk(s,p)
s,p=observe();assert(Trade.Work(h,s,p) and issued.validfn())
spider.pt=actor.pt+Vector3(8,0,0);danger=true;t=t+2
assert(not issued.validfn());owner:Record("failed",{id=p.id,confirmed=1},"target changed",{})
danger=false
finishReturn("failed")
base=owner.kingSurvey.bases["0,0"]
assert(not base.nodes["2,0"] and base.nodes["1,0"].edges[1].reason=="hazard on approach")
assert(base.history[#base.history].reason=="hazard on approach")
t=t+21;s,p=observe();walk(s,p)
reload();finishReturn("failed")
assert(owner.kingSurvey.bases["0,0"].history[#base.history].reason=="world_reload")
-- What a look found lacking goes with the event that ends the look, not with
-- the line that merely takes the task up again.
do
    local lines,say={},print
    local machine=owner.machine
    owner.machine={detail={run=7,text="torch: no_light_supplies twigs=0"}}
    print=function(x) lines[#lines+1]=tostring(x) end
    owner:Record("resumed",{id="prepare_survival",run=7,confirmed=0},"awaiting torch supplies",{})
    owner:Record("waiting",{id="prepare_survival",run=7,confirmed=0},"awaiting torch supplies",{})
    owner:Record("waiting",{id="prepare_survival",run=7,confirmed=0},"awaiting torch supplies",{})
    print,owner.machine=say,machine
    local tasks={}
    for _,x in ipairs(lines) do if x:find("] TASK ",1,true) then tasks[#tasks+1]=x end end
    assert(#tasks==3 and not tasks[1]:find("why=",1,true) and tasks[2]:find("why=torch: no_light_supplies twigs=0",1,true)
        and not tasks[3]:find("why=",1,true),table.concat(tasks,"\n"))
end
print("PASS provisioned daylight scouting, native local walks, multi-trip discovery and trade, interrupted route and restart")
