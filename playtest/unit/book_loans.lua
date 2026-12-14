package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
TUNING={BOOK_USES_SMALL=3,BOOK_USES_LARGE=5,SANITY_LARGE=33,SANITY_HUGE=50,BOOK_FIRE_RADIUS=12,
    BOOK_WEB_GROUND_RADIUS=7,BEEGUARD_GUARD_RANGE=10,BOOK_TEMPERATURE_RADIUS=15,
    TOTAL_DAY_TIME=480,SANITY_BECOME_SANE_THRESH=35/200}
TILE_SCALE=4
ACTIONS={READ={id="READ"}}
local function yes() return true end
local function no() return false end
function shallowcopy(t)local u={} for k,v in pairs(t) do u[k]=v end return u end
local point={x=0,z=0,DistSq=function(self,q)return (self.x-q.x)^2+(self.z-q.z)^2 end,
    Dist=function(self,q)return math.sqrt(self:DistSq(q)) end,Get=function(p)return p.x,0,p.z end}
function Vector3(x,y,z) return setmetatable({x=x,y=y,z=z},{__index=point}) end
local here=Vector3(0,0,0)
local demand,progress,clock=true,0,0
function GetTime()return clock end
local owner={Record=function()end}
TheWorld={components={wicker_survivor=owner},state={time=0,cycles=0},Map={IsPassableAtPoint=yes,IsPointNearHole=no}}
package.loaded.wicker_inventory={AtHome=function(h,v,p)return v:IsValid() and p and p:DistSq(v:GetPosition())<=28^2 end}
package.loaded.wicker_dark={WorkAccess=yes}
package.loaded.wicker_knowledge={Craft=function()error("unexpected book construction")end}
package.loaded.wicker_book_growth={
    IsFamily=function(f)return f=="trees" or f=="garden" or f=="crops" end,
    Context=function()return {points={here}} end, Points=function()return {here} end,CanStand=yes,
    Plan=function()if demand then return {expected={log=2},units=2,secondsSaved=50} end end,
    Capture=function()return {count=progress,targets={}} end,Advanced=no,
}
package.loaded.wicker_book_harvest={Start=function()end}
local Shelf=require("wicker_book_shelf")
local Books=require("wicker_books")
-- Each observation below is a later decision pass; the routine-choice window
-- itself is covered in silviculture_coverage.lua.
local observeNow=Books.Observe
Books.Observe=function(house,s) house.bookChoice=nil return observeNow(house,s) end
local actor={IsValid=yes,HasTag=no,GetPosition=function()return here end,GetBufferedAction=function()end,
    GetDistanceSqToInst=function(_,v)return here:DistSq(v:GetPosition())end,DoTaskInTime=function()end,components={}}
owner.actor=actor
AllPlayers={actor}
local function storage(entity,n)
    local c={slots={},inst=entity}
    c.GetItemInSlot=function(self,i) return self.slots[i] end
    c.GetNumSlots=function()return n end
    c.GetItemSlot=function(self,item)for i,v in pairs(self.slots)do if v==item then return i end end end
    c.CanAcceptCount=function(self,v,count) for i=1,n do if not self.slots[i] then return count end end return 0 end
    c.CanTakeItemInSlot=yes;c.IsOpenedByOthers=function(self)return self.busy end
    c.MoveItemFromCountOfSlot=function(self,slot,to,count)
        assert(count==1)
        local dest=to.components.inventory or to.components.container
        local v=assert(self.slots[slot]); assert(dest:CanAcceptCount(v,1)>0)
        for i=1,dest:GetNumSlots()do if not dest.slots[i] then
            self.slots[slot]=nil;dest.slots[i]=v;v.components.inventoryitem.owner=to;return
        end end
    end
    return c
end
local inv=storage(actor,3);actor.components.inventory=inv
local bag={components={}};bag.components.container=storage(bag,2)
function inv:GetOverflowContainer()return bag.components.container end
local stat={current=250,max=250,GetMaxWithPenalty=function(self)return self.max end}
actor.components.sanity=stat;actor.components.reader={GetSanityPenaltyMultiplier=function()return 1 end}
local hand,transfer
actor.components.playeractionpicker={GetInventoryActions=function(_,item)
    return {{item=item,AddSuccessAction=function(self,fn)self.success=fn end,AddFailAction=function()end}}
end}
local function shelf(x)
    local p=Vector3(x,0,0)
    local v={prefab="bookstation",IsValid=function(self)return not self.removed end,
        HasTag=no,GetPosition=function()return p end,components={}}
    v.components.container=storage(v,1)
    return v
end
local a,b=shelf(5),shelf(2)
local n=0
local function make(name,uses)
    n=n+1
    local f={current=uses,total=5,GetUses=function(self)return self.current end,GetPercent=function(self)return self.current/self.total end}
    return {prefab=name,GUID=n,IsValid=yes,HasTag=function(_,name)return name=="book" end,components={
        inventoryitem={GetGrandOwner=function(self)return self.owner==bag and actor or self.owner end},
        book={read_sanity=-33},finiteuses=f}}
end
local function put(src,slot,v) src.slots[slot]=v;v.components.inventoryitem.owner=src.inst end
local tree=make("book_silviculture",1.99)
local h={actor=actor,nearby={a,b},stores={},reserved=function()return 0 end,counts=function()return {} end,
    available=yes,findAction=function(actions)return actions[1]end,submit=function(act)hand=act end}
function h:eachStock(fn)
    for _,src in ipairs({inv,bag.components.container}) do for _,v in pairs(src.slots) do fn(v,true) end end
end
function h:atContainer(target,move,guard,label)
    transfer={target=target,go=move,valid=guard,label=label}
    return guard()
end
local s={home=here,counts={}}
package.loaded.wicker_field_safety={SafeAt=yes}
package.loaded.wicker_book_craft={ForRead=function()error("must not request a duplicate copy")end}
local ordered={kind="read",id=35,book=tree.prefab,x=0,z=0}
put(a.components.container,1,tree)
assert(Books.HasSpareUse(tree)==false and not Books.Observe(h,s),"1.99 raw uses must stay on the shelf")
assert(not Books.CanRead(tree,actor,true),"a commanded read must also keep the last charge")
local result,reason=Books.Order(h,s,ordered)
assert(not result and reason:find("recharge"),"leave the existing book on its shelf")
tree.components.finiteuses.current=2
function h:needRoom(item) return inv:CanAcceptCount(item,1)==0 end
a.components.container.busy=true
result,reason=Books.Order(h,s,ordered)
assert(not result and reason:find("access"),"wait for the other player")
a.components.container.busy=false
local slots=inv.CanAcceptCount
inv.CanAcceptCount=function()return 0 end
local tidy=false
function h:deposit(mode) tidy=mode=="tidy";return tidy end
assert(Books.Order(h,s,ordered) and tidy,"make room instead of requesting a new copy")
inv.CanAcceptCount=slots
assert(Books.RequiredSanity(tree,actor,true)==76.75)
stat.current=76.74
assert(not Books.CanRead(tree,actor,true))
result,reason=Books.Order(h,s,ordered)
assert(result=="failed" and reason:find("76.74",1,true) and reason:find("76.75",1,true) and not transfer)
stat.current=155
assert(Books.CanRead(tree,actor,true) and not Books.CanRead(tree,actor))
assert(Books.Order(h,s,ordered) and transfer.valid() and transfer.target==a)
stat.current=70
assert(not transfer.valid(),"loss of sanity while walking cancels the checkout")
stat.current=155
result,reason=Books.Order(h,s,{id=36,kind="read",book="book_horticulture",rejected="NOHORTICULTURE"})
assert(result=="failed" and reason:find("No eligible crops"))
assert(not Books.Observe(h,{home=here,counts={},playerOrder={kind="read"}}) and not h.bookSanityTarget)
assert(not Books.Observe(h,s) and h.bookSanityTarget==170.5,"obtain enough real sanity for this useful cast")
demand=false;assert(not Books.Observe(h,s) and not h.bookSanityTarget)
demand=true;stat.current=250
local plan=assert(Books.Observe(h,s));assert(plan.entity==tree and plan.owner==a and Books.Work(h,s,plan))
assert(transfer.valid() and transfer.label=="WITHDRAW_book_silviculture")
stat.current=150;assert(not transfer.valid(),"changed sanity cancels withdrawal")
stat.current=250;assert(transfer.go() and inv:GetItemSlot(tree) and owner.bookLoans[tree] and not owner.bookLoans[tree].used)
-- Interrupted before reading, with work completed by another player.
demand=false;plan=assert(Books.Observe(h,s));assert(plan.phase=="shelve_book" and plan.entity==a and plan.book==tree)
assert(Books.Work(h,s,plan) and transfer.go() and not owner.bookLoans[tree])
demand=true;plan=assert(Books.Observe(h,s));assert(Books.Work(h,s,plan) and transfer.go())
plan=assert(Books.Observe(h,s));assert(not plan.owner and Books.Work(h,s,plan) and hand.validfn(hand))
tree.components.finiteuses.current=1.8;assert(not hand.validfn(hand))
tree.components.finiteuses.current=2;assert(hand.validfn(hand))
tree.components.finiteuses.current=1;stat.current=217;hand.success();progress=1
assert(owner.reading and owner.bookLoans[tree].used)
clock=20;TheWorld.state.time=clock/480
assert(Books.Work(h,s,Books.Observe(h,s))=="completed")
-- Move to backpack slot 2 before saving. Load a second, same-title copy in
-- the main inventory to prove the correct instance is returned after reload.
inv.slots[1]=nil;put(bag.components.container,2,tree)
local twin=make("book_silviculture",5);put(inv,1,twin)
local saved=Shelf.Save(owner);assert(#saved==1 and saved[1].slot==2 and saved[1].overflow and saved[1].used)
local loaded={actor=actor,Record=function()end}
Shelf.Load(loaded,saved);Shelf.Attach(loaded,actor);TheWorld.components.wicker_survivor=loaded
assert(loaded.bookLoans[tree].used and not loaded.bookLoans[twin])
local filler=make("book_silviculture",1);put(a.components.container,1,filler)
local back=assert(Books.Observe(h,s));assert(back.phase=="shelve_book" and back.entity==b and back.book==tree)
assert(Books.Work(h,s,back));b.components.container.busy=true
assert(not transfer.valid() and not transfer.go(),"preserve the exact book after concurrent use")
b.components.container.busy=false;a.removed=true;back=assert(Books.Observe(h,s))
assert(Books.Work(h,s,back) and transfer.go() and b.components.container:GetItemSlot(tree))
assert(inv:GetItemSlot(twin)==1 and not loaded.bookLoans[tree])
-- A later harvest may use the same shelf copy again, only after the
-- original bookstation restored enough raw charges and her sanity recovered.
inv.slots[1]=nil
tree.components.finiteuses.current=1.99;assert(not Books.Observe(h,s))
tree.components.finiteuses.current=2.05;stat.current=145
assert(not Books.Observe(h,s) and h.bookSanityTarget==170.5)
stat.current=190
plan=assert(Books.Observe(h,s));assert(plan.entity==tree and plan.owner==b and Books.Work(h,s,plan) and transfer.go())
plan=assert(Books.Observe(h,s));assert(Books.Work(h,s,plan) and hand.validfn(hand))
tree.components.finiteuses.current=1.05;stat.current=157;hand.success();progress=2
back=assert(Books.Observe(h,s));assert(back.phase=="shelve_book" and Books.Work(h,s,back) and transfer.go())
assert(b.components.container:GetItemSlot(tree) and loaded.reading.phase=="awaiting_effect")
clock=40;TheWorld.state.time=clock/480
assert(Books.Work(h,s,Books.Observe(h,s))=="completed")
assert(not Books.Observe(h,s) and not h.bookSanityTarget)
b.components.container.slots[1]=nil;inv.slots[1]=nil
assert(not Books.Observe(h,s),"no stock book must not create a recipe job")
print("PASS shelf loan, sanity demand, repeated casts, raw final use, exact copy on reload, occupied/replaced shelf, player-only book supply")
