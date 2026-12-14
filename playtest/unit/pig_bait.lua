-- Exercise the same item, slot and perish-time accounting used during actual
-- village packing. Slots occupied by one prefab cannot carry another's stack.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
FOODTYPE={VEGGIE="veggie",MEAT="meat",ELEMENTAL="elemental"}
TUNING={ROCK_FRUIT_MINES=1,ROCK_FRUIT_LOOT={RIPE_CHANCE=.65}}
local yes=function()return true end
local Bait=require("wicker_pig_bait")
local cold=false
package.loaded.wicker_stone_pantry={Inspect=function()return {hasSalt=cold,target=20} end,
    BaitAvailable=function(v)return v.components.perishable:IsSpoiled() end}
package.loaded.wicker_inventory={IsSalt=function(v)return v.prefab=="saltbox" or v.salt==true end}
package.loaded.wicker_light_fuel={BulbReserve=function(h)return h.reserve.lightbulb+2 end}
package.loaded.wicker_perish={PerishRate=function()return 1 end}
local raw="rock_avocado_fruit_ripe"
local serial=0
local function food(name,n,left,percent)
    serial=serial+1
    local v={GUID=serial,prefab=name,n=n,HasTag=function(_,k)return k=="preparedfood" and name=="ratatouille" end}
    local p={perishremainingtime=left,GetPercent=function()return percent end,
        IsFresh=function()return percent>.5 end,IsSpoiled=function()return percent<.25 end}
    v.components={inventoryitem={},stackable={maxsize=40,StackSize=function()return n end,
        CanStackWith=function(_,other)return name==other.prefab end},perishable=p,
        edible={foodtype=name=="monstermeat" and FOODTYPE.MEAT or name=="rock_avocado_fruit" and FOODTYPE.ELEMENTAL or FOODTYPE.VEGGIE,
            GetHealth=function()return name=="monstermeat" and -10 or 0 end}}
    return v
end
local function setup(nslots)
    local h={actor={components={}},reserve={lightbulb=5,petals=1},pack={},store={}}
    h.actor.components.inventory={GetOverflowContainer=function()end,GetNumSlots=function()return nslots end,
        GetItemInSlot=function(_,i)return h.pack[i] end,CanTakeItemInSlot=yes}
    function h:reserved(name)return self.reserve[name] or 0 end
    function h:target(name,n)return n end
    function h:eachStock(fn)
        for _,v in pairs(self.pack) do fn(v,true) end
        for _,v in pairs(self.store) do fn(v,false) end
    end
    function h:counts()
        local c={};self:eachStock(function(v)c[v.prefab]=(c[v.prefab] or 0)+v.n end);return c
    end
    h.pack[1]=food("monstermeat",4,600,.9)
    return h
end
local h=setup(5)
local petals=food("petals",40,2200,.9)
local bulb=food("lightbulb",15,110,.18)
local fruit=food(raw,15,118,.18)
h.pack[2]=petals;h.store={fruit,bulb}
cold=true;h.store[3]=food(raw,20,800,.9);h.store[3].components.inventoryitem.owner={prefab="saltbox"}
assert(Bait.Batch(h,h:counts(),30)==40)
local rows,total,held=Bait.Stock(h,h:counts(),30,nil,40)
assert(total==40 and #rows==3 and held==17)
assert(rows[1].item==bulb and rows[1].units==8,"leave seven bulbs for team and lighting")
assert(rows[2].item==fruit and rows[2].units==15,"ageing stone fruit before carried fresh petals")
assert(rows[3].item==petals and rows[3].units==17)
assert(Bait.Allowance(h,h:counts(),h.store[3])==0,"preserve the healthy saltbox kitchen stock")
h.store[1].components.perishable.perishremainingtime=47
h.store[2].components.perishable.perishremainingtime=47
assert(Bait.Batch(h,h:counts(),30)==0,"fruit that rots before the end of a forty-bite batch no longer pays for departure")
h.store={food("ratatouille",40,180,.18),food("rock_avocado_fruit",80,999,1)}
assert(Bait.Batch(h,h:counts(),15)==0,"protected one of forty petals; cooked dishes and unbroken shells cannot be pig feed")
assert(Bait.StoneNeeded(h,h:counts(),15,40)==0,"no speculative shell mining while a saltbox provides a kitchen reserve")
cold=false;assert(Bait.StoneNeeded(h,h:counts(),15,40)==1)
h=setup(2);h.store={food("foliage",25,300,.7),food("petals",25,300,.7)}
assert(Bait.Batch(h,h:counts(),20)==0,"two different sorts cannot both claim the single empty pack slot")
h=setup(4);h.store={food("foliage",40,300,.9),food("petals",40,300,.9),food("petals",2,300,.9)}
assert(Bait.Batch(h,h:counts(),15)==80)
h.store[3]=nil
assert(Bait.Batch(h,h:counts(),15)==40,"re-size a batch if another player takes a stack")
assert(select(2,Bait.Stock(h,h:counts(),15,nil,40,true))==0,"field work cannot drop items still in storage")
print("PASS mixed 40/80 pig bait, spoilage and native duration, light and saltbox reserves, carried capacity and interrupted packing")
h=setup(3);h.reserve.petals=0
h.pack[2]=food("petals",40,300,.9);h.pack[3]=food("foliage",40,300,.9)
assert(Bait.Batch(h,h:counts(),15)==40,"80 paid vegetables release only 3 slots for 60 native manure")
h.pack[1]=food("monstermeat",8,300,.9)
assert(Bait.Batch(h,h:counts(),15)==0,"four remaining meat deny the second manure slot for a forty-unit payment")
h=setup(4);h.reserve.petals=0;h.pack[2]=food("petals",40,300,.9);h.pack[3]=food("foliage",40,300,.9)
assert(Bait.Batch(h,h:counts(),15)==80,"four physically usable medium manure slots")
h=setup(3);h.reserve.petals=0;h.pack[2]=food("petals",40,300,.9);h.pack[3]=food("foliage",40,300,.9)
h.store={food("poop",1,999,1)};h.store[1].components.stackable.maxsize=40
assert(Bait.Batch(h,h:counts(),15)==80,"an observed modded poop stack limit changes the return capacity")
print("PASS return capacity estimates by native manure stacks, partially consumed slots, modded maximum and fallback to 40")

h=setup(6);h.reserve.petals=0
h.pack[2]=food("petals",40,500,.9);h.pack[3]=food("foliage",40,500,.9)
assert(Bait.HuntBatch(h,h:counts(),15)==80,"room for four manure stacks, regular meat and pigskin")
h.pack[6]=food("flint",40,500,.9)
assert(Bait.HuntBatch(h,h:counts(),15)==40,"the same empty slot cannot be reserved for both meat and skin")
h.pack[5]=food("meat",39,500,.9)
assert(Bait.HuntBatch(h,h:counts(),15)==0,"a partial meat stack with one free unit cannot receive both meat drops")
h.pack[5]=food("meat",37,500,.9)
assert(Bait.HuntBatch(h,h:counts(),15,40)==40,"use existing stacks and size the cargo for this actual batch")
print("PASS manure, two regular meat and pigskin share real return slots")

h=setup(6);cold=true
function h:target(n,d)return n==raw and 20 or d end
h.reserve[raw]=3
local freshFruit=food(raw,2,1600,.8);freshFruit.components.inventoryitem.owner={salt=true}
local staleFruit=food(raw,12,250,.16);staleFruit.components.inventoryitem.owner={salt=true}
h.store={freshFruit,staleFruit}
local r,n=Bait.Stock(h,h:counts(),10)
assert(n==11 and #r==1 and r[1].item==staleFruit,"saltbox health target does not claim stale units; leave three actual team units")
h.reserve[raw]=0
assert(select(2,Bait.Stock(h,h:counts(),10))==12)
cold=false
assert(Bait.Spare(h,h:counts(),raw)==0,"without a saltbox the explicit whole food target is maintained")
print("PASS healthy reserve separate from spoilage in native and supported salt stores")

h=setup(6)
h.playerOrder={kind="manure",remaining=9,material="lightbulb"}
local supplied=food("lightbulb",12,700,.95)
h.pack[2]=supplied;h.store={food("lightbulb",40,150,.3),food("petals",40,500,.9)}
local commandRows,available=Bait.Stock(h,h:counts(),10,nil,9)
assert(available==9 and #commandRows==1 and commandRows[1].item==supplied and commandRows[1].held)
assert(Bait.CommandBatch(h,h:counts(),10,9)==9)
h.pack[2]=nil
assert(Bait.CommandBatch(h,h:counts(),10,9)==0,"identically named home supplies cannot replace the material a player handed over")
print("PASS command bait can be fresh, below a stack and limited to the supplied prefab in her pack")
