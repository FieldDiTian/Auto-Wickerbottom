-- E01 boss commitment window: pre-fight check, candidates during the fight
-- (insert, danger, recall), stage chain, release and reload, through the
-- real Guide admission and arbitration.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local now=0
GetTime=function() return now end
FOODTYPE={VEGGIE="VEGGIE",MEAT="MEAT"}
STRINGS={NAMES={}}
function Vector3(x,y,z) return {x=x,y=y,z=z} end
local state={}
TheWorld={components={wicker_survivor=state},state={phase="day"},Map={CanCastAtPoint=function(_,p) return p.x>=0 end,GetTileCenterPoint=function(_,x,y,z) return x,y,z end}}
local world={}
TheSim={FindEntities=function() return world end}

local function events(v)
    v.events={}
    v.ListenForEvent=function(t,e,fn) t.events[e]=fn end
    v.RemoveEventCallback=function(t,e,fn) if t.events[e]==fn then t.events[e]=nil end end
    v.PushEvent=function(t,e) if t.events[e] then t.events[e](t) end end
    return v
end
local function entity(prefab)
    return events({prefab=prefab,components={},IsValid=function() return true end,HasTag=function() return false end})
end
local function item(name)
    local v=entity(name)
    v.components.inventoryitem={GetGrandOwner=function(ii) return ii.owner end}
    v.components.stackable={n=1,StackSize=function(t) return t.n end}
    return v
end
local function player(name)
    local p=entity(name)
    p.userid=name
    p.IsNear=function() return true end
    local slots={}
    p.components.inventory={GetNumSlots=function() return 6 end,GetItemInSlot=function(_,i) return slots[i] end,
        GetOverflowContainer=function() end,GetActiveItem=function() end,IsItemEquipped=function() return false end,
        GiveItem=function(_,v) slots[#slots+1]=v;v.components.inventoryitem.owner=p;return true end,
        RemoveItem=function(_,v) for i,row in pairs(slots) do if row==v then slots[i]=nil;v.components.inventoryitem.owner=nil;return v end end end}
    p.components.health={currenthealth=100,maxhealth=100,IsDead=function() return false end}
    return p
end
local function boss(prefab)
    local b=entity(prefab)
    b.dead=false
    b.GetPosition=function() return {x=4,z=0} end
    b.components.health={IsDead=function() return b.dead end}
    return b
end

package.loaded.wicker_command_hunt={Scan=function() end,Status=function() return "" end,
    Work=function() return "done","observed" end}
package.loaded.wicker_command_landwork={Work=function() return "done","observed" end}
local scripts={}
package.loaded.wicker_combat_profiles={Get=function(v) return {commit=scripts[v.prefab]} end}

local wilson,willow=player("Wilson"),player("Willow")
local quill=item("wicker_command_quill")
quill._wickerGuideActive=true
wilson.components.inventory:GiveItem(quill)
state.actor=player("Wickerbottom")
local her=state.actor

local Orders=require("wicker_player_orders")
local Commitment=require("robot/commitment")
local Runtime=require("wicker_boss_commitment")
local Arbitration=require("robot/arbitration")
local ready={heal=200,weapon=true,armor=true,phase="day",lit=false,exit=true}
Runtime.Facts=function() return ready end

local function issue(who,kind,args)
    if quill.components.inventoryitem.owner~=who then
        quill.components.inventoryitem.owner.components.inventory:RemoveItem(quill)
        who.components.inventory:GiveItem(quill)
    end
    return Orders.Issue(who,quill,kind,args or {})
end
local function reset()
    state.playerOrder,state.orderQueue,state.standby,state.follow,state.commitment=nil,{},nil,nil,nil
    state.moveOrder=nil
    her.components.health.currenthealth=100
    her.events={}
    world={}
end
local CHAIN={"alterguardian_phase1","alterguardian_phase2","alterguardian_phase3"}
local function engage(spec)
    local b=boss(spec.boss or CHAIN[1])
    world={b}
    local ok,c=Runtime.Engage(her,b,spec)
    assert(ok,"engage refused: "..table.concat(type(c)=="table" and c[1] and c or {},", "))
    assert(state.commitment==c and Runtime.Bound(b))
    return b,c
end

-- Pre-fight: every unmet item refuses the fight, and all are reported.
reset()
local spec={boss=CHAIN[1],chain=CHAIN,heal=120,armor=true,phases={day=true,dusk=true}}
assert(Commitment.Check(state,spec,ready))
local function refused(facts,want,setup)
    local f={}
    for k,v in pairs(ready) do f[k]=v end
    for k,v in pairs(facts) do f[k]=v end
    if setup then setup() end
    local ok,failed=Commitment.Check(state,spec,f)
    assert(not ok and table.concat(failed,",")==want,"expected "..want..", got "..table.concat(failed,","))
    reset()
end
refused({},"pending orders",function() state.standby={x=0,z=0} end)
refused({},"pending orders",function() state.playerOrder={id=9,kind="till"} end)
refused({},"pending orders",function() state.moveOrder={x=1,z=1} end)
refused({heal=60},"supplies")
refused({armor=false},"equipment")
refused({weapon=false},"equipment")
refused({phase="night",lit=true},"time")
refused({exit=false},"retreat route")
refused({heal=0,weapon=false,exit=false},"supplies,equipment,retreat route")
assert(Commitment.Check(state,{chain=CHAIN},{heal=0,weapon=true,phase="night",lit=true,exit=true}),"night with a light")
assert(not Commitment.Check(state,{chain=CHAIN},{heal=0,weapon=true,phase="night",lit=false,exit=true}),"night unlit")
assert(not Commitment.Check(state,{chain=CHAIN},{heal=0,weapon=true,phase="day",cave=true,lit=false,exit=true}))
assert(Commitment.Check(state,{chain=CHAIN},{heal=0,weapon=true,phase="night",darkHelm=true,exit=true}))
assert(not Commitment.Check(state,{chain=CHAIN},{heal=0,weapon=true,phase="night",darkHelm=true,exit=false}))
-- The live entry refuses too and opens nothing.
ready.heal=0
do
    local b=boss(CHAIN[1])
    local ok,failed=Runtime.Engage(her,b,spec)
    assert(not ok and failed[1]=="supplies" and state.commitment==nil)
end
ready.heal=200

-- Case 1, insert: new orders and stand-by wait as candidates.
reset()
local b1,c=engage({boss=CHAIN[1],chain=CHAIN})
local ok,msg=issue(wilson,"till",{x=8,z=0})
assert(ok and msg:find("候补",1,true) and state.playerOrder==nil and #c.waiting==1,"a candidate, not the current order")
ok,msg=issue(wilson,"standby",{x=3,z=0})
assert(ok and state.standby==nil and c.control.standby.x==3,"stand-by deferred")
assert(not issue(wilson,"swap"),"no control swap mid-fight")
local _,report=issue(wilson,"status")
assert(report:find("Boss",1,true) and report:find("#1",1,true),report)
for i=2,6 do assert(issue(wilson,"till",{x=8+i,z=0})) end
assert(#c.waiting==6 and not issue(wilson,"till",{x=20,z=0}),"the sixth candidate fills the queue")
local v={temperature={value=20,freeze=0,overheat=70},hunger={pct=1},health={pct=1}}
local verdict=Arbitration.Resolve(v,{drives={}},{alive=true,order={id=99,kind="till"},commitment=c})
assert(verdict.directed==false and verdict.committed,"a stray order cannot pre-empt")
assert(Arbitration.Resolve(v,{drives={}},{alive=true,order={id=7,kind="hunt"},commitment={order=7}}).directed,
    "the order that opened the fight still directs her")
assert(Arbitration.Resolve(v,{drives={}},{alive=true,move={x=1},commitment=c}).directed,"a forced move acts at once")
-- Stage chain: an earlier stage's death is not a victory.
b1.dead=true
b1:PushEvent("death")
assert(state.commitment==c and c.awaiting,"waiting for the next stage")
local b2=boss(CHAIN[2])
world={b2}
Runtime.Update(her)
assert(state.commitment==c and c.stage==2 and Runtime.Bound(b2),"bound the second stage")
b2.dead=true
b2:PushEvent("death")
local b3=boss(CHAIN[3])
world={b3}
now=now+5
Runtime.Update(her)
assert(c.stage==3 and Runtime.Bound(b3))
assert(state.playerOrder==nil,"still no pre-emption in the last stage")
b3.dead=true
b3:PushEvent("death")
assert(state.commitment==nil and state.lastCommitment.reason=="victory","final stage death is the victory")
assert(state.playerOrder and state.playerOrder.id==1 and #state.orderQueue==5,"candidates follow in arrival order")
assert(state.standby and state.standby.x==3,"deferred stand-by applies after the fight")

-- Another holder mid-fight: no handoff until the fight ends.
reset()
assert(issue(wilson,"hunt",{x=8,z=0}))
local hunt=state.playerOrder
local _,c2=engage({boss=CHAIN[1],chain=CHAIN,order=hunt.id})
assert(issue(willow,"till",{x=9,z=0}))
assert(not hunt.cancel and #state.orderQueue==0 and #c2.waiting==1,"another holder's order waits too")
Runtime.Release(state,"victory")
assert(hunt.cancel and state.orderQueue[1].user=="Willow","the handoff happens after the fight")

-- Case 2, danger: the script's floor withdraws her; 20% by default.
reset()
local _,c3=engage({boss=CHAIN[1],chain=CHAIN,floor=.3})
assert(issue(wilson,"till",{x=8,z=0}))
her.components.health.currenthealth=31
Runtime.Update(her)
assert(state.commitment==c3,"above the script floor")
her.components.health.currenthealth=30
Runtime.Update(her)
assert(state.commitment==nil and state.lastCommitment.reason=="withdraw" and state.playerOrder.kind=="till")
reset()
local _,c4=engage({boss=CHAIN[1],chain=CHAIN})
assert(c4.floor==Commitment.FLOOR and Commitment.FLOOR==.20)
her.components.health.currenthealth=21
Runtime.Update(her)
assert(state.commitment==c4)
her.components.health.currenthealth=20
Runtime.Update(her)
assert(state.lastCommitment.reason=="withdraw")
reset()
scripts[CHAIN[1]]={withdraw=function() return "lunar hail" end}
engage({boss=CHAIN[1],chain=CHAIN})
Runtime.Update(her)
assert(state.lastCommitment.reason=="withdraw: lunar hail","the script may call the retreat")
scripts[CHAIN[1]]=nil
reset()
engage({boss=CHAIN[1],chain=CHAIN})
assert(issue(wilson,"move",{x=5,z=0}) and state.moveOrder,"a forced move is accepted at once")
Runtime.Update(her)
assert(state.commitment==nil and state.lastCommitment.reason=="forced move")
reset()
engage({boss=CHAIN[1],chain=CHAIN})
her:PushEvent("death")
assert(state.commitment==nil and state.lastCommitment.reason=="death")

-- Case 3, recall: the first recall ends the fight, the second withdraws
-- the newest candidate, and a withdrawn order never comes back.
reset()
assert(issue(wilson,"hunt",{x=8,z=0}))
hunt=state.playerOrder
engage({boss=CHAIN[1],chain=CHAIN,order=hunt.id})
assert(issue(wilson,"till",{x=9,z=0}))
assert(issue(wilson,"till",{x=10,z=0}))
ok,msg=issue(wilson,"cancel")
assert(ok and state.commitment==nil and state.lastCommitment.reason=="recalled" and hunt.cancel,msg)
assert(#state.orderQueue==2)
ok,msg=issue(wilson,"cancel")
assert(ok and #state.orderQueue==1 and state.orderQueue[1].x==9,"second recall withdrew the newest candidate")
assert(Orders.Work({actor=her},{},state.playerOrder)=="completed")
assert(state.playerOrder.x==9 and #state.orderQueue==0,"the withdrawn order is gone")
-- Autonomous fight: the recall hands the candidates to the queue.
reset()
engage({boss=CHAIN[1],chain=CHAIN})
assert(issue(wilson,"till",{x=9,z=0}))
assert(issue(wilson,"cancel") and state.commitment==nil and state.playerOrder.x==9)

-- Reload: the saved stage is re-observed, no action replayed; a missing
-- boss releases the candidates.
reset()
state.commitment=Commitment.Load({boss=CHAIN[2],chain=CHAIN,stage=2,x=4,z=0,floor=.2,key=CHAIN[1],
    waiting={{kind="till",user="Wilson",id=40,x=8,z=0}},seen=99999})
assert(state.commitment.reobserve)
local back=boss(CHAIN[2])
world={back}
Runtime.Update(her)
assert(Runtime.Bound(back) and not state.commitment.reobserve and state.commitment.stage==2)
reset()
state.commitment=Commitment.Load({boss=CHAIN[3],chain=CHAIN,stage=3,x=4,z=0,key=CHAIN[1],
    waiting={{kind="till",user="Wilson",id=41,x=8,z=0}},seen=99999})
Runtime.Update(her)
assert(state.commitment,"still observing")
now=now+Commitment.LOST+1
Runtime.Update(her)
assert(state.commitment==nil and state.lastCommitment.reason=="lost" and state.playerOrder.id==41)
assert(Commitment.Load(nil)==nil and Commitment.Load({})==nil)
-- Removal alone cannot distinguish a finished eye from a reset.
scripts.shrouden={finale="stomp"}
do
    reset()
    local queen,chain=engage({boss="charlie_boss",chain={"charlie_boss","shrouden"}})
    assert(issue(wilson,"till",{x=7,z=0}))
    local queued=chain.waiting[1]
    queen.dead=true
    queen:PushEvent("death")
    assert(chain.awaiting and not state.playerOrder and not chain.finale)
    local successor=boss("shrouden")
    world={successor}
    now=now+12
    Runtime.Update(her)
    assert(state.commitment==chain and chain.stage==2 and Runtime.Bound(successor))
    successor.dead=true
    successor:PushEvent("death")
    assert(chain.finale and not state.playerOrder and chain.waiting[1]==queued)
    successor.events.newstate(successor,{statename="death_final"})
    successor:PushEvent("onremove")
    assert(not state.commitment and state.lastCommitment.reason=="victory")
    assert(state.playerOrder==queued,"the same Guide order survives both fights and the eye")
end
do
    local inside=true
    her.GetPosition=function() return Vector3(0,0,0) end
    her.Transform={GetWorldPosition=function() return 0,0,0 end}
    TheWorld.Map.IsPointInCharlieBossArena=function() return inside end
    local Live=require("wicker_commitment_live")
    for _,ending in ipairs({"exit","move","death","cancel"}) do
        reset()
        inside=true
        local body,c=engage({boss="shrouden"})
        body.IsInArena=function() return true end
        body.sg={HasStateTag=function() return false end}
        assert(issue(wilson,"till",{x=8,z=0}))
        her.components.health.currenthealth=20
        Runtime.Update(her)
        assert(Live.SeekingCover(body) and #c.waiting==1 and not state.playerOrder)
        her.components.health.currenthealth=59
        Runtime.Update(her)
        assert(Live.SeekingCover(body),"one meal does not always make a safe opening")
        her.components.health.currenthealth=60
        Runtime.Update(her)
        assert(not Live.SeekingCover(body) and state.commitment==c and #c.waiting==1)
        her.components.health.currenthealth=12
        Runtime.Update(her)
        if ending=="exit" then inside=false
        elseif ending=="move" then state.moveOrder={x=1,z=1}
        elseif ending=="death" then her:PushEvent("death")
        else assert(issue(wilson,"cancel")) end
        Runtime.Update(her)
        local reasons={exit="withdraw",move="forced move",death="death",cancel="recalled"}
        assert(not state.commitment and state.lastCommitment.reason==reasons[ending],ending)
        assert(not Live.SeekingCover(body))
    end
    her.GetPosition=nil
    her.Transform=nil
    TheWorld.Map.IsPointInCharlieBossArena=nil
end
for _,finished in ipairs({false,true}) do
    reset()
    local body,c=engage({boss="shrouden"})
    body:PushEvent("death")
    assert(c.finale and state.commitment==c)
    body.events.newstate(body,{statename=finished and "death_final" or "death_loop"})
    body:PushEvent("onremove")
    assert(not state.commitment and state.lastCommitment.reason==(finished and "victory" or "finale unfinished"))
end
print("boss_commitment ok")
