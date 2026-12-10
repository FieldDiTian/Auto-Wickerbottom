-- Guide order: craft one spellbook from home stock, then shelve it.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local function yes() return true end
local function no() return false end
local point={DistSq=function(self,q)return (self.x-q.x)^2+(self.z-q.z)^2 end}
function Vector3(x,y,z) return setmetatable({x=x,y=y,z=z},{__index=point}) end
local here=Vector3(0,0,0)
STRINGS={NAMES={BIRD_EGG="Egg",PAPYRUS="Papyrus"}}
local recipes={
    book_birds={product="book_birds",ingredients={{type="papyrus",amount=2},{type="bird_egg",amount=2}}},
    book_brimstone={product="book_brimstone",ingredients={{type="papyrus",amount=2},{type="redgem",amount=1}}},
    book_fire={product="book_fire",ingredients={{type="book_brimstone",amount=1},{type="featherpencil",amount=1},{type="papyrus",amount=2}}},
}
function GetValidRecipe(id) return recipes[id] end
local owner={}
TheWorld={components={wicker_survivor=owner}}
package.loaded.wicker_storage={AtHome=function(h,v,p) return v:IsValid() and p~=nil end}
package.loaded.wicker_dark={WorkAccess=yes}
package.loaded.wicker_books={Rules={book_birds={},book_brimstone={},book_fire={}}}
local planned,crafted={},0
package.loaded.wicker_knowledge={
    Plan=function(_,name) return planned.step,planned.why end,
    Craft=function(_,name,_,needed) assert(needed()); crafted=crafted+1; return true end,
}
local Craft=require("wicker_command_book_craft")

local function storage(entity,n)
    local c={slots={},inst=entity,canbeopened=true}
    function c:GetItemInSlot(i) return self.slots[i] end
    function c:GetNumSlots() return n end
    function c:GetItemSlot(item) for i,v in pairs(self.slots) do if v==item then return i end end end
    function c:CanAcceptCount(_,count) for i=1,n do if not self.slots[i] then return count end end return 0 end
    c.CanTakeItemInSlot=yes
    function c:IsOpenedByOthers() return false end
    function c:MoveItemFromCountOfSlot(slot,to,count)
        assert(count==1)
        local dest=to.components.inventory or to.components.container
        local v=assert(self.slots[slot])
        for i=1,dest:GetNumSlots() do if not dest.slots[i] then
            self.slots[slot]=nil; dest.slots[i]=v; v.components.inventoryitem.owner=to; return
        end end
        error("no room")
    end
    return c
end
local listeners={}
local actor={IsValid=yes,HasTag=no,GetPosition=function() return here end,GetBufferedAction=function() end,components={}}
function actor:ListenForEvent(event,fn) listeners[event]=listeners[event] or {}; table.insert(listeners[event],fn) end
function actor:GetDistanceSqToInst(v) return here:DistSq(v:GetPosition()) end
owner.actor=actor
AllPlayers={actor}
local inv=storage(actor,4); actor.components.inventory=inv
function inv:GetOverflowContainer() end
local function book(prefab,uses)
    local v={prefab=prefab,GUID=uses*100+#prefab,IsValid=yes,HasTag=no,components={book={}}}
    v.components.finiteuses={GetUses=function() return uses end,GetPercent=function() return uses/5 end}
    v.components.inventoryitem={GetGrandOwner=function(self) return self.owner end}
    return v
end
local function bookcase()
    local p=Vector3(3,0,0)
    local v={prefab="bookstation",IsValid=yes,HasTag=no,GetPosition=function() return p end,components={}}
    v.components.container=storage(v,2)
    return v
end
local counts={}
local h={actor=actor,nearby={}}
function h:counts() return counts end
h.available=yes
local visits={}
function h:atContainer(target,operate,valid,label)
    if valid and not valid() then return false end
    visits[#visits+1]={target=target,label=label}
    return operate()
end
local s={home=here}
local function order(bookName) local o={kind="craft_book",book=bookName,id=#visits+10,user="u"}; owner.playerOrder=o; return o end

-- Only the active craft order unlocks book recipes, and only its own tree.
owner.playerOrder=nil
assert(not Craft.Allows("book_fire"),"her own planner never makes books")
local o=order("book_fire")
assert(Craft.Allows("book_fire") and Craft.Allows("book_brimstone") and not Craft.Allows("book_birds"))
assert(Craft.IsBook("book_fire") and not Craft.IsBook("book_moon"))

-- An upgraded book takes the most worn base copy from the home bookcase.
local shelfA=bookcase(); h.nearby={shelfA}
local fresh,worn=book("book_brimstone",5),book("book_brimstone",2)
shelfA.components.container.slots={fresh,worn}
fresh.components.inventoryitem.owner,worn.components.inventoryitem.owner=shelfA,shelfA
assert(Craft.Work(h,s,o)==true and visits[#visits].label=="WITHDRAW_BASE_BOOK")
assert(worn.components.inventoryitem.owner==actor and fresh.components.inventoryitem.owner==shelfA)
assert(owner.bookLoans[worn].order==o.id and not owner.bookLoans[worn].used,"an unused base copy can go back to the shelf")

-- With the base copy counted, the stock planner crafts through the native builder.
counts.book_brimstone=1
planned.step={kind="craft"}
assert(Craft.Work(h,s,o)==true and crafted==1)

-- builditem marks the ordered product, not a base book crafted on the way.
local made=book("book_fire",5)
for _,fn in ipairs(listeners.builditem) do fn(actor,{item=book("book_brimstone",5)}) end
assert(not o.made)
inv.slots[2]=made; made.components.inventoryitem.owner=actor
for _,fn in ipairs(listeners.builditem) do fn(actor,{item=made}) end
assert(o.made and owner.bookLoans[made].order==o.id and not Craft.Allows("book_fire"))
assert(#listeners.builditem==1,"one listener per actor")

-- The crafted copy goes onto a home bookcase, then the order reports done.
local shelfB=bookcase(); h.nearby={shelfB}
-- The unused base copy she took for this order goes back as well.
for _=1,2 do assert(Craft.Work(h,s,o)==true and visits[#visits].label=="SHELVE_BOOK") end
assert(made.components.inventoryitem.owner==shelfB and worn.components.inventoryitem.owner==shelfB)
local result,message=Craft.Work(h,s,o)
assert(result=="done" and message:find("bookcase",1,true),tostring(message))

-- No free bookcase slot: she keeps the book and the order still completes.
o=order("book_birds"); o.made=true
local spare=book("book_birds",5); inv.slots[3]=spare; spare.components.inventoryitem.owner=actor
require("wicker_book_shelf").Mark(owner,spare,nil,false,o.id)
h.nearby={}
result,message=Craft.Work(h,s,o)
assert(result=="done" and message:find("carrying",1,true),tostring(message))

-- Missing materials end the order at once and name each shortage.
o=order("book_birds")
counts={papyrus=2}
planned.step,planned.why=nil,"missing:bird_egg"
result,message=Craft.Work(h,s,o)
assert(result=="failed" and message:find("Egg 0/2",1,true) and not message:find("Papyrus",1,true),message)

-- A missing station is a wait with a reason, under the order's patience clock.
planned.why="recipe_unavailable:book_birds"
result,message=Craft.Work(h,s,o)
assert(result==false and message:find("crafting station",1,true),message)
print("PASS book craft order: gated recipes, base copy from the shelf, builditem receipt, shelving and shortages")
