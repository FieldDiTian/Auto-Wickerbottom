-- Adviser interface, pure half: the tool catalogue, call validation, the
-- bounded store and the agenda overlay (robot/advice).
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local A=require("robot/advice")

-- The catalogue is self-describing and a copy.
local tools=A.Tools()
assert(#tools==10,"ten tools")
local names={}
for _,t in ipairs(tools) do
    assert(type(t.name)=="string" and #t.description>20 and t.input_schema.type=="object",t.name)
    for _,k in ipairs(t.input_schema.required or {}) do assert(t.input_schema.properties[k],t.name.." requires "..k) end
    names[t.name]=t
end
tools[1].input_schema.properties.item=nil
assert(A.Tools()[1].input_schema.properties.item,"callers get a copy")
assert(names.set_stock_target.input_schema.properties.count.maximum==A.COUNT)

-- Shape checks.
local function check(tool,args,ctx) return A.Check({tool=tool,args=args},ctx) end
assert(check("set_stock_target",{item="log",count=20,reason="winter is close"}))
local ok,why=check("set_stock_target",{item="log",count=41,reason="winter is close"})
assert(not ok and why:find("above"),why)
ok,why=check("set_stock_target",{item="log",count=2.5,reason="winter is close"})
assert(not ok and why:find("whole"),why)
ok,why=check("set_stock_target",{item="log",count=5})
assert(not ok and why:find("reason is required"),why)
ok,why=check("set_stock_target",{item="log",count=5,reason="because",health=1})
assert(not ok and why:find("not a known field"),why)
ok,why=check("set_stock_target",{item="log",count=0/0,reason="because"})
assert(not ok,"NaN is refused")
ok,why=check("teleport",{})
assert(not ok and why:find("unknown tool"),why)
ok,why=check("say",{text="line one\nline two"})
assert(not ok and why:find("control"),why)
ok,why=check("say",{text=string.rep("a",A.SAY+1)})
assert(not ok and why:find("too long"),why)
assert(not A.Check("say") and not A.Check({args={}}),"a call is a table with a tool name")
ok,why=check("set_pantry_days",{pantry_days=9,reason="hoard"})
assert(not ok,"pantry is bounded")
ok,why=check("set_stock_target",{item="log",count=5,days=30,reason="for ever"})
assert(not ok and why:find("above"),"advice cannot be made permanent")
-- Nested order arguments are checked too.
assert(check("issue_order",{user="KU_one",kind="chop",args={x=10,z=-4,quantity=20}}))
ok,why=check("issue_order",{user="KU_one",kind="chop",args={x="here"}})
assert(not ok and why:find("args.args.x"),why)
ok,why=check("issue_order",{user="KU_one",kind="chop",args={script="c_godmode()"}})
assert(not ok and why:find("not a known field"),why)
-- What only the game knows comes through ctx.
local ctx={known=function(n) return n=="log" end,craftable=function(n) return n=="spear" end}
assert(check("set_stock_target",{item="log",count=5,reason="because"},ctx))
ok,why=check("set_stock_target",{item="unobtainium",count=5,reason="because"},ctx)
assert(not ok and why:find("not a known prefab"),why)
ok,why=check("add_craft_goal",{item="log",reason="because"},ctx)
assert(not ok and why:find("no recipe"),why)

-- The store: accept, replace, expire, retract.
local s=A.New()
local r=A.Accept(s,"set_stock_target",{item="log",count=20,reason="winter is close"},10.5,"test")
assert(r.id=="a1" and r.expires==11.5 and r.args.count==20 and r.args.reason==nil and r.reason=="winter is close")
local r2=A.Accept(s,"set_stock_target",{item="log",count=30,days=2,reason="more"},10.6)
assert(#s.advice==1 and r2.id=="a2" and s.advice[1].args.count==30,"the same thing replaces")
A.Accept(s,"set_stock_target",{item="rocks",count=10,reason="stone"},10.6)
A.Accept(s,"add_craft_goal",{item="spear",reason="spiders"},10.6)
assert(#s.advice==3)
assert(select(2,A.Accept(s,"say",{text="hi"},10))=="not an advice tool")
local live,lapsed=A.Active(s,11.7)
assert(#live==1 and lapsed==2 and live[1].args.item=="log","records lapse on their own day")
assert(A.Retract(s,"a2") and #s.advice==0)
assert(select(2,A.Retract(s,"a2")):find("no live advice"))
-- The store is bounded.
for i=1,A.LIMIT do assert(A.Accept(s,"set_stock_target",{item="item"..i,count=1,reason="fill"},1)) end
local none,full=A.Accept(s,"set_stock_target",{item="one_more",count=1,reason="fill"},1)
assert(none==nil and full:find("too much live advice"),full)
assert(A.Accept(s,"set_stock_target",{item="item3",count=2,reason="replace"},1),"replacing still works when full")

-- Notes and handled attention.
local n=A.New()
for i=1,A.NOTES do assert(A.Note(n,"k"..i,"text")) end
assert(not A.Note(n,"extra","text") and A.Note(n,"k1","changed") and n.notes.k1=="changed")
assert(A.Note(n,"k1","") and n.notes.k1==nil and A.Note(n,"extra","text"))
for i=1,A.HANDLED+10 do A.Handle(n,"id"..i,i) end
local kept=0
for _ in pairs(n.handled) do kept=kept+1 end
assert(kept==A.HANDLED and n.handled.id1==nil and n.handled["id"..(A.HANDLED+10)],"the oldest handled ids make room")

-- Save round trip; malformed and foreign data start empty.
local saved=A.New()
A.Accept(saved,"hunt_spiders",{reason="meat is short"},4)
A.Note(saved,"plan","walk west after winter")
A.Handle(saved,"utterance/3",4)
saved.lastMessage="m7"
local back=A.Load(saved)
assert(back.serial==1 and #back.advice==1 and back.advice[1].kind=="hunt_spiders" and back.notes.plan
    and back.handled["utterance/3"]==4 and back.lastMessage=="m7")
assert(#A.Load(nil).advice==0 and #A.Load({version=99,advice={{}}}).advice==0)
local dirty=A.Load({version=1,serial="x",advice={{id="a1",kind="say",args={},expires=5},{id=3},"junk",
    {id="a2",kind="set_pantry_days",args={pantry_days=3},expires=9}},notes={[1]="n",ok="yes",bad={}}})
assert(dirty.serial==0 and #dirty.advice==1 and dirty.advice[1].id=="a2" and dirty.notes.ok=="yes" and dirty.notes.bad==nil)

-- The overlay only adds, and leaves the core's agenda untouched.
local base={pantry=150,foodAlert=false,hunt=false,targets={log=12},craft={heatrock=true},goals={"heatrock"},
    items={{id="fuel",account="warmth",due=14,gain=3}}}
local store=A.New()
A.Accept(store,"set_stock_target",{item="log",count=8,reason="lower is ignored"},1)
A.Accept(store,"set_stock_target",{item="goldnugget",count=6,reason="science machine"},1)
A.Accept(store,"add_craft_goal",{item="spear",reason="spiders by the road"},1)
A.Accept(store,"add_craft_goal",{item="heatrock",reason="already there"},1)
A.Accept(store,"set_pantry_days",{pantry_days=1,reason="lower is ignored"},1)
local a=A.Overlay(base,A.Active(store,1.5),{hungerPerDay=75})
assert(a~=base and a.targets~=base.targets)
assert(a.targets.log==12 and a.targets.goldnugget==6,"targets only rise")
assert(a.pantry==150,"the pantry only rises")
assert(#a.goals==2 and a.goals[1]=="heatrock" and a.goals[2]=="spear","goals are appended once")
assert(a.craft.heatrock and a.hunt==false and a.foodAlert==false)
assert(#a.items==6 and a.items[1].id=="fuel" and a.items[2].source=="adviser" and a.items[2].id:find("^advice/a"))
assert(base.targets.goldnugget==nil and #base.goals==1 and #base.items==1 and base.pantry==150,"the base is not edited")
A.Accept(store,"set_pantry_days",{pantry_days=4,reason="a long trip"},1)
A.Accept(store,"hunt_spiders",{reason="meat"},1)
a=A.Overlay(base,A.Active(store,1.5),{hungerPerDay=75})
assert(a.pantry==300 and a.hunt==true and a.targets.monstermeat==A.MEAT)
assert(a.goals[2]=="spear" and a.goals[3]=="armorwood" and #a.goals==3)
-- No burn rate known: the pantry advice waits instead of guessing.
assert(A.Overlay(base,(A.Active(store,1.5))).pantry==150)
-- Nothing live: the same content as the base.
a=A.Overlay(base,A.Active(store,99),{hungerPerDay=75})
assert(a.pantry==150 and a.targets.log==12 and a.targets.goldnugget==nil and #a.goals==1 and #a.items==1 and not a.hunt)
-- An empty base still composes.
a=A.Overlay(nil,{{id="a9",kind="set_stock_target",args={item="log",count=3},expires=2,reason="r"}})
assert(a.targets.log==3 and #a.goals==0)
print("advice ok")
