GetTime=GetTime or function() return 0 end
-- Run from the project root, using the real ranking and household action chain.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
TUNING={}
package.loaded.cooking={}
package.loaded["prefabs/farm_plant_defs"]={PLANT_DEFS={}}
local House=require("wicker_housework")
local Knowledge=require("wicker_knowledge")
local function yes() return true end
local function no() return false end
ACTIONS={CHOP={id="CHOP"},EQUIP={id="EQUIP"}}
EQUIPSLOTS={HANDS="hands"}
TheWorld={components={wicker_survivor={}}}
local chop=ACTIONS.CHOP
local hand,stock,counter=nil,{},0
local actor={components={},HasTag=no,GetDistanceSqToInst=function() return 16 end}
local inv={equipslots={},GetEquippedItem=function() return hand end,CanAcceptCount=function() return 1 end}
actor.components.inventory=inv
function inv:Has(name)
    local n=0
    for _,row in ipairs(stock) do if row.held and row.item.prefab==name then n=n+1 end end
    return n>0,n
end
local target={HasTag=no,IsValid=function(v) return not v.removed end,components={}}
local work={left=5,GetWorkLeft=function(w) return w.left end,GetWorkAction=function() return chop end,
    CanBeWorked=function(w) return w.left>0 end}
target.components.workable=work
local pending,nativeAllowed,failed,reserves=nil,true,0,0
local h={actor=actor,available=yes,failed=function() failed=failed+1 end,
    eachStock=function(_,fn) for _,row in ipairs(stock) do fn(row.item,row.held) end end,
    reserved=function() return reserves end,
    findAction=function(actions) return actions[1] end, submit=function(a) pending=a end}
function actor.components.inventory:GetActiveItem() return nil end
actor.components.playeractionpicker={GetEquippedItemActions=function()
    return {{validfn=function() return nativeAllowed end,
        AddSuccessAction=function(a,fn) a.success=fn end,AddFailAction=function(a,fn)a.fail=fn end}}
end}
local function axe(name,current,total,power,cost)
    counter=counter+1
    local f={current=current,total=total,consumption={[chop]=cost},GetUses=function(v)return v.current end,
        GetPercent=function(v)return v.current/v.total end}
    return {prefab=name,GUID=counter,IsValid=function(v)return not v.removed end,HasTag=no,components={
        inventoryitem={owner=actor}, equippable={IsRestricted=no},finiteuses=f,
        tool={CanDoAction=yes,GetEffectiveness=function()return power end,CanDoToughWork=no}}}
end
local plain=axe("axe",100,100,1,1)
local used=axe("axe",5,100,1,1)
local weak=axe("fragile",1,1,1,1)
local efficient=axe("fast",40,80,2,1)
local function choose() return Knowledge.FindTool(h,chop,target) end
local function doWork() return House.work(h,target,chop,"axe") end
local function bag(...)
    stock={}
    for _,v in ipairs({...}) do stock[#stock+1]={item=v,held=true} end
end
hand=plain
bag(weak,used,efficient)
assert(choose()==efficient,"three efficient swings cost less lifespan than five plain ones")
efficient.components.finiteuses.modifyuseconsumption=function() error("no world-mutating forecast callbacks") end
assert(choose()==used,"use a worn ordinary tool which has exactly enough life")
work.tough=true
assert(not choose(),"a normal axe cannot do tough work")
efficient.components.tool.CanDoToughWork=yes
assert(choose()==efficient)
work.tough=false
bag(weak,used)
used.components.finiteuses.current=4.1
assert(choose()==used,"the fractional final use still delivers a hit")
used.components.finiteuses.current=4
assert(choose()==plain,"prefer finishing without a mid-job tool change")
used.components.finiteuses.current=5
stock[2].held=false
used.components.inventoryitem.owner={}
assert(choose()==plain,"finish with the carried axe before fetching one with lower wear")
hand=nil
inv.equipslots.hands=nil
function h:fetch(name,n,valid,exact)
    assert(name=="axe" and exact(used) and not exact(plain) and valid())
    pending={validfn=valid,n=n}
    return true
end
assert(doWork() and pending.n==1,"fetch actual worn axe, without manufacturing a duplicate")
target.removed=true
assert(not pending.validfn(),"skip withdrawal when a teammate removed the target")
target.removed=false
hand=used
inv.equipslots.hands=used
bag(plain)
reserves=2
assert(not choose(),"leave the team's reserved tools")
reserves=0
assert(doWork() and pending.validfn())
nativeAllowed=false
assert(not pending.validfn(),"preserve existing native validation")
nativeAllowed=true
work.lastworker={}
work.left=4
pending.success()
assert(not pending.wickerEffect and failed==1,"teammate progress is not our work")
work.left=3
used.components.finiteuses.current=1
bag()
assert(doWork() and pending.validfn())
work.lastworker=actor
work.left=2
used.components.finiteuses.current=0
used.removed=true
pending.success()
assert(pending.wickerEffect and not pending.wickerWorkFinished,"last use really advanced work")
hand=nil
inv.equipslots.hands=nil
function h:craft(name,valid) assert(name=="axe" and valid()); pending={validfn=valid}; return true end
assert(doWork())
bag(plain)
assert(not pending.validfn(),"cancel pending craft when another tool becomes available")
function h:inventoryAction(v,act,valid)
    assert(v==plain and act==ACTIONS.EQUIP); pending={validfn=valid}; return true
end
assert(doWork() and pending.validfn())
work.left=0
assert(not pending.validfn() and not doWork(),"no stale equip or extra swing at a completed target")
work.left=2
hand=plain
inv.equipslots.hands=plain
bag()
assert(doWork() and pending.validfn())
work.left=0
work.lastworker=actor
pending.success()
assert(pending.wickerWorkFinished and pending.wickerEffect and hand==plain)
hand=nil
work.left=2
stock={{item=plain,held=false}}
inv.CanAcceptCount=function() return 0 end
h.needRoom=function(_,item) assert(item==plain); pending="room" end
assert(not doWork() and pending=="room","make room for the stored tool before crafting")
print("PASS work-tool wear, partial jobs, reserve, target and inventory changes")
-- SV1 winter day 314: the wood search looked for an axe again for every tree.
do
    local Work=require("robot/worksite")
    local find,calls=Knowledge.FindTool,0
    Knowledge.FindTool=function(...) calls=calls+1;return find(...) end
    hand=plain;bag();work.left=5
    local found={}
    for _=1,40 do assert(Work.Observe(h,"CHOP",target,{q={}},nil,nil,found).item==plain) end
    assert(calls==1,"forty equal trees need one tool lookup, not "..calls)
    work.left=3
    assert(Work.Observe(h,"CHOP",target,{q={}},nil,nil,found).hits==3 and calls==2,"a half-cut tree is judged on its own")
    Knowledge.FindTool=find
end
print("PASS equal trees share one tool lookup per decision")
