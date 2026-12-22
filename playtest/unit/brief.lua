-- Adviser interface, read half: the situation brief is bounded, JSON-safe
-- and deterministic, and its attention list is derived from it alone
-- (robot/brief).
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local B=require("robot/brief")

local function walk(v,visit,depth)
    visit(v,depth)
    if type(v)=="table" then for k,x in pairs(v) do visit(k,depth);walk(x,visit,depth+1) end end
end
local function safe(t)
    walk(t,function(v,depth)
        local kind=type(v)
        assert(kind=="number" or kind=="string" or kind=="boolean" or kind=="table",kind)
        if kind=="number" then assert(v==v and v~=math.huge and v~=-math.huge,"finite") end
        if kind=="string" then assert(#v<=B.STRING and not v:find("%c"),"bounded text") end
        assert(depth<=B.DEPTH+1,"bounded depth")
    end,0)
end

-- Nothing known yet: still a valid brief.
local empty=B.Build()
assert(empty.schema==1 and empty.self.present==false and #empty.attention==0 and empty.stock.more==0)
safe(empty)

local counts={log=40,cutgrass=12,petals=1}
for i=1,60 do counts["thing"..i]=2 end
local points={}
for i=1,300 do points[#points+1]={kind="terrain",name="6",x=i*4,z=0,day=i/100} end
for i=1,50 do points[#points+1]={kind="resource",name="evergreen",x=i,z=9,day=1} end
points[#points+1]={kind="mission",name="moonbase",x=300,z=400,day=2}
points[#points+1]={kind="trade",name="pigking",x=-120,z=40,day=5}
points[#points+1]={kind="portal",name="cave_entrance",x=10,z=10,day=3}
for i=1,40 do points[#points+1]={kind="store",name="treasurechest",x=i,z=1,day=4} end
local entity={prefab="spider",components={},Transform={}}
entity.self=entity
-- Live game objects are class instances: tables with a metatable.
local held=setmetatable({prefab="spear",GUID=7,components={weapon={damage=34}},replica={}},{__index={}})
held.inst=held
local vector=setmetatable({x=1,y=0,z=2},{__index={}})
local src={
    version="0.4.1",shard="Master",
    clock={day=12,time=.25,phase="day",season="autumn",seasonLeft=3,cave=false},
    position={x=1.23456,z=-7},home={x=0,z=0},
    vitals={ghost=false,health={value=120,max=150,pct=.8,rate=-.5},hunger={value=30,max=150,pct=.2,rate=-.16},
        sanity={value=200,max=250,pct=.8,rate=0},wetness={value=0,max=100,pct=0,rate=0},
        temperature={value=22.126,max=90,freezing=false,overheating=false},ambient=18,inDark=false,
        speed={run=6,mult=1},damage=34,weapon=held,gear={entity},state=entity},
    drives={drives={hunger={var="hunger",urgency=.6,ttc=300,reason="hungry",remedies={function() end}},
        cold={var="cold",urgency=0,reason="fine"}},ranked={entity},rules={function() end}},
    status={state="working",phase="act",task="resources",goal="stock log",reason="the agenda needs log",
        confirmed=true,lastStep="CHOP",waiting={reason="tool is on loan",fn=function() end},action="CHOP",target=entity},
    order={id=7,kind="chop",user="KU_one",remaining=12,x=40,z=8,worker=function() end},
    queue={{id=8,kind="cook",user="KU_one"},{id=9,kind="mine",user="KU_two"}},
    lastOrder="砍树完成 / Chop done",
    mission={line="celestial",node="celestial_C014",status="active",targets={moonrocknugget=6},skill="unassigned"},
    forecast={buffer={food=4,warmth=9},forecast={food=40},early={food=13.5,warmth=30}},
    agenda={pantry=225,targets={log=12},craft={heatrock=true},goals={"heatrock"},hunt=false,
        items={{id="fuel",account="warmth",due=20,gain=3}}},
    craftGoal={name="heatrock",needs={rocks=10,flint=3}},
    counts=counts,equipment={hands="axe",body="armorwood"},points=points,
    explored={cells=140,cellSize=32,unreachable=2,owner=held,at=vector},
    commitment={key="eyeofterror",stage=2,waiting={{},{}}},exploreWant={reason="adviser: look west",until_=99},
    advice={{id="a1",tool="set_stock_target",args={item="log",count=20},reason="winter",author="test",expires=13}},
    notes={plan=string.rep("x",500)},
    events={{type="utterance",seq=41,user="KU_one",name="Ann",text="奶奶，帮我砍点木头\n好吗",day=11.9},
        {type="order_ended",seq=42,order=6,kind="mine",result="done",day=11.95},{type="mission",seq=43,node="celestial_C014"}},
    handled={["order/6"]=11.96},
}
local b=B.Build(src)
safe(b)
-- She is described, not exposed.
assert(b.self.present and b.self.position.x==1.23 and b.self.vitals.hunger.percent==.2 and b.self.vitals.weapon=="spear")
assert(b.self.vitals.temperature==22.13 and b.self.vitals.gear==nil and b.self.vitals.state==nil)
-- Found on a live server: the equipped weapon is an entity, and a brief
-- that walked into it wrote the whole object out. Game objects never
-- pass: an entity is named by its prefab, anything else is dropped.
assert(b.explored.cells==140 and b.explored.owner=="spear" and b.explored.at==nil)
assert(B.Clean({a=held,b={vector,held}}).a=="spear" and #B.Clean({a=held,b={vector,held}}).b==1)
assert(b.self.drives.hunger.urgency==.6 and b.self.drives.hunger.remedies==nil and b.self.drives.cold==nil,"only live drives")
assert(b.activity.task=="resources" and b.activity.waiting=="tool is on loan" and b.activity.target==nil)
assert(b.orders.current.kind=="chop" and b.orders.current.worker==nil and #b.orders.queue==2 and b.orders.follow==false)
assert(b.mission.node=="celestial_C014" and b.mission.targets.moonrocknugget==6)
assert(b.strategy.early.food==13.5 and b.strategy.targets.log==12 and b.strategy.craftGoal.needs.rocks==10)
assert(b.strategy.items[1].account=="warmth" and b.commitment.waiting==2 and b.exploring=="adviser: look west")
assert(#b.notes.plan==B.STRING and b.advice[1].args.count==20)
assert(not b.events[1].text:find("\n"),"control characters are flattened")
-- The stock is cut to the largest stacks and says how much it left out.
local shown=0
for _ in pairs(b.stock.counts) do shown=shown+1 end
assert(shown==B.STOCK and b.stock.more==63-B.STOCK and b.stock.counts.log==40 and b.stock.counts.petals==nil)
-- Named places come before walked ground, which is only counted.
assert(b.map.counts.terrain==300 and b.map.counts.store==40 and #b.map.named==B.POINTS)
assert(b.map.named[1].name=="moonbase" and b.map.named[1].fromHome==500)
assert(b.map.named[2].name=="pigking" and b.map.named[3].name=="cave_entrance" and b.map.named[4].kind=="store")
-- Attention: stable ids, derived from the brief; handled ids stay quiet.
local seen={}
for _,a in ipairs(b.attention) do seen[a.id]=a end
assert(seen["mission/celestial_C014/unassigned"].kind=="mission_unassigned")
assert(seen["shortfall/food/13"].data.account=="food" and seen["shortfall/warmth/30"]==nil,"only near shortfalls")
assert(seen["waiting/resources/tool is on loan"] and seen["utterance/41"].data.user=="KU_one")
assert(seen["order/6"]==nil,"a handled item is not raised again")
assert(#b.attention==4,#b.attention)
-- Deterministic: the same source gives the same brief.
local function flat(v,out,prefix)
    if type(v)~="table" then out[#out+1]=prefix.."="..tostring(v) return end
    for k,x in pairs(v) do flat(x,out,prefix.."."..tostring(k)) end
end
local one,two={},{}
flat(b,one,"");flat(B.Build(src),two,"")
table.sort(one);table.sort(two)
assert(table.concat(one,"\n")==table.concat(two,"\n"))
-- The source is left as it was.
assert(src.vitals.gear[1]==entity and src.notes.plan==string.rep("x",500) and src.status.waiting.fn)

-- A ghost, and a mission the world cannot judge.
local g=B.Build({clock={day=20},vitals={ghost=true},mission={line="shadow",node="shadow_S050",status="unverified"}})
local ids={}
for _,a in ipairs(g.attention) do ids[a.id]=a.kind end
assert(ids["ghost/20"]=="death" and ids["mission/shadow_S050/unverified"]=="mission_blocked")
-- A boss node with a skill and a healthy forecast raise nothing.
local quiet=B.Build({clock={day=5},vitals={ghost=false},mission={line="shadow",node="shadow_S094",status="active",skill="boss_fight"},
    forecast={early={food=40}},agenda={targets={}}})
assert(#quiet.attention==0)
-- Bad numbers never reach the encoder.
local odd=B.Build({position={x=0/0,z=math.huge},counts={log=1/0}})
assert(odd.self.position.x==nil and odd.self.position.z==nil and odd.stock.counts.log==nil)
print("brief ok")
