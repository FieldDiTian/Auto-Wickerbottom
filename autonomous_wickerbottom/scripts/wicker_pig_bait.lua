local Bait={}
-- One prefab of her stock; mock houses without the index walk it all.
local function stockOf(h,name,fn)
    if h.eachStockOf then return h:eachStockOf(name,fn) end
    h:eachStock(function(v,held) if v.prefab==name then fn(v,held) end end)
end
local flesh,shell="rock_avocado_fruit_ripe","rock_avocado_fruit"
local freePlants={petals=true,petals_evil=true,foliage=true}
local function size(v) return v.components.stackable and v.components.stackable:StackSize() or 1 end
local function life(h,item)
    local p=item.components.perishable
    if not p then return math.huge end
    -- Once packed the former icebox/saltbox no longer preserves it.
    local rate=require("wicker_rations").PerishRate(h.actor,item)
    return rate>0 and (p.perishremainingtime or 0)/rate or math.huge
end
local function fresh(v)
    local p=v.components.perishable
    return p and (p.IsFresh and p:IsFresh() or not p.IsFresh and p:GetPercent()>.5)
end
local function pantry(h)
    local stone=require("wicker_stone_fruit")
    local home=h.currentHome and h.currentHome() or h.materialHome
    return stone.Pantry(h,home)
end
local function orderBait(h,name)
    local o=h.playerOrder
    return o and o.kind=="manure" and o.material==name and o
end
function Bait.Spare(h,counts,name)
    local o=orderBait(h,name)
    if o then return math.min(o.remaining,counts[name] or 0) end
    local floor=h:reserved(name)
    if name=="lightbulb" then floor=require("wicker_light_fuel").BulbReserve(h)
    elseif h.target and (name~=flesh or not pantry(h).hasSalt) then floor=math.max(floor,h:target(name,0)) end
    return math.max(0,(counts[name] or 0)-floor)
end
local function healthySurplus(h)
    local p=pantry(h)
    if not p.hasSalt then return math.huge end
    local count=0
    stockOf(h,flesh,function(v) if fresh(v) then count=count+size(v) end end)
    return math.max(0,count-p.target)
end
function Bait.Allowance(h,counts,item)
    local n=Bait.Spare(h,counts,item.prefab)
    if not orderBait(h,item.prefab) and item.prefab==flesh and fresh(item) then n=math.min(n,healthySurplus(h)) end
    return math.min(n,size(item))
end
function Bait.Edible(item,pig)
    return item.components.edible and item.components.edible.foodtype==FOODTYPE.VEGGIE
        and (not pig or pig.components.eater:CanEat(item))
end
local function meatEligible(h,item,seconds,pig)
    if item.prefab~="monstermeat" and item.prefab~="cookedmonstermeat" then return end
    local remaining=life(h,item)
    if remaining>seconds+2 and (not pig or item.components.edible and item.components.edible:GetHealth(pig)<0) then
        return 1,item.components.perishable and item.components.perishable:GetPercent() or 1,remaining
    end
end
function Bait.Eligible(h,item,seconds,pig)
    if not Bait.Edible(item,pig) then return end
    if h.playerOrder and h.playerOrder.kind=="manure" then
        if orderBait(h,item.prefab) and life(h,item)>seconds+2 then return 4,1,life(h,item) end
        return
    end
    if item:HasTag("preparedfood") then return end
    local name=item.prefab
    local p=item.components.perishable
    local fraction=p and p:GetPercent() or 1
    local nearRot=p and (p.IsSpoiled and p:IsSpoiled() or not p.IsSpoiled and fraction<=.2)
    local grade
    if name=="lightbulb" then
        if fraction>.35 then return end
        grade=4
    elseif name==flesh then
        local holder=item.components.inventoryitem and item.components.inventoryitem.owner
        if holder and require("wicker_storage").IsSalt(holder) and not require("wicker_stone_fruit").BaitAvailable(item) then return end
        grade=nearRot and 4 or fresh(item) and 1 or 2
    elseif freePlants[name] then grade=nearRot and 4 or 3
    elseif p and (nearRot or fraction<=.5) then grade=nearRot and 3 or 2
    else return end
    local remaining=life(h,item)
    if remaining>seconds+2 then return grade,fraction,remaining end
end

local function packSlots(h)
    local inv=h.actor.components.inventory
    local slots={}
    local function append(container)
        if not container or container.readonlycontainer then return end
        for i=1,container:GetNumSlots() do
            local item=container:GetItemInSlot(i)
            slots[#slots+1]={container=container,slot=i,item=item,n=item and size(item) or 0}
        end
    end
    append(inv);append(inv:GetOverflowContainer())
    return slots
end
local function fit(slots,item,n)
    if n<=0 then return 0 end
    local added=0
    local st=item.components.stackable
    for _,existing in ipairs({true,false}) do
        for _,slot in ipairs(slots) do
            if (slot.item~=nil)==existing and slot.container:CanTakeItemInSlot(item,slot.slot)
                and (not existing or st and slot.item.components.stackable and slot.item.components.stackable:CanStackWith(item)) then
                local stack=existing and slot.item.components.stackable or st
                local limit=slot.container.acceptsstacks==false and 1 or stack and
                    (stack.originalmaxsize or stack.maxsize) or 1
                local delta=math.max(0,math.min(n-added,limit-slot.n))
                if delta>0 then
                    slot.n=slot.n+delta;slot.item=slot.item or item
                    slot.spent=(slot.spent or 0)+delta;added=added+delta
                end
                if added==n then return added end
            end
        end
    end
    return added
end

local function stock(h,counts,seconds,pig,allowed,limit,heldOnly,slots)
    local rows,names={},{}
    h:eachStock(function(item,held)
        if (heldOnly or allowed==Bait.Eligible and orderBait(h,item.prefab)) and not held or item.components.inventoryitem and item.components.inventoryitem.islockedinslot then return end
        local grade,percent,remaining=allowed(h,item,seconds,pig)
        if not grade then return end
        if names[item.prefab]==nil then names[item.prefab]=Bait.Spare(h,counts,item.prefab) end
        if names[item.prefab]>0 then
            rows[#rows+1]={item=item,name=item.prefab,held=held==true,grade=grade,fresh=percent,life=remaining}
        end
    end)
    table.sort(rows,function(a,b)
        if a.grade~=b.grade then return a.grade>b.grade end
        if a.life~=b.life then return a.life<b.life end
        if a.fresh~=b.fresh then return a.fresh<b.fresh end
        if a.held~=b.held then return a.held end
        return (a.item.GUID or 0)<(b.item.GUID or 0)
    end)
    local selected,total,carried={},0,0
    local healthy
    for _,r in ipairs(rows) do
        local n=math.min(size(r.item),names[r.name],(limit or math.huge)-total)
        if n>0 and not orderBait(h,r.name) and r.name==flesh and fresh(r.item) then
            if healthy==nil then healthy=healthySurplus(h) end
            n=math.min(n,healthy)
        end
        if slots and not r.held then n=fit(slots,r.item,n) end
        if n>0 then
            if healthy and r.name==flesh and fresh(r.item) then healthy=healthy-n end
            if slots and r.held then
                for _,slot in ipairs(slots) do if slot.item==r.item then slot.spent=(slot.spent or 0)+n;break end end
            end
            r.units=n; names[r.name]=names[r.name]-n
            selected[#selected+1]=r; total=total+n
            if r.held then carried=carried+n end
        end
        if limit and total>=limit then break end
    end
    return selected,total,carried
end
-- Native EAT settles at frame 20. Allow the werepig's half-second behaviour
-- update between mouths. Stacks are simultaneously on the ground, so every
-- selected one must remain usable even if the pig chooses to eat it last.
local function feedingWindow(seconds,n)
    return seconds+math.max(0,(n or 1)-1)*(20*(FRAMES or 1/30)+.5)
end
-- Reserve the slots actually released by payments. Matching stacks and
-- filtered slots come first so all return cargo shares one inventory budget.
local function fitReturn(h,slots,assigned,name,needed,defaultMax)
    local sample
    stockOf(h,name,function(v) if not sample and not v.skinname then sample=v end end)
    local stack=sample and sample.components.stackable
    local filled=0
    for pass=1,3 do
        for _,slot in ipairs(slots) do
            local c,left=slot.container,slot.n-(slot.spent or 0)
            local old=left>0 and slot.item or nil
            local tier=old and 1 or c.itemtestfn and 2 or 3
            if tier==pass and not assigned[slot] and
                (not old or old.prefab==name and not old.skinname and (not stack or stack:CanStackWith(old))) and
                (sample and c:CanTakeItemInSlot(sample,slot.slot) or not sample and not c.itemtestfn) then
                local st=old and old.components.stackable or stack
                local cap=c.acceptsstacks==false and 1 or c.infinitestacksize and needed+left
                    or st and (st.originalmaxsize or st.maxsize) or defaultMax
                local take=math.min(needed-filled,math.max(0,cap-left))
                if take>0 then assigned[slot]=true;filled=filled+take end
                if filled==needed then return filled end
            end
        end
    end
    return filled
end

local function packPlan(h,counts,seconds,limit,pig,withLoot)
    local slots=packSlots(h)
    -- Four separate native gifts share space with the outgoing vegetables.
    local _,meat=stock(h,counts,seconds,pig,meatEligible,4,false,slots)
    if meat<4 then return {},0,0,false end
    local rows,n,carried=stock(h,counts,feedingWindow(seconds,limit),pig,Bait.Eligible,limit,false,slots)
    local assigned={}
    local canBring=fitReturn(h,slots,assigned,"poop",limit,TUNING.STACK_SIZE_MEDITEM or 20)>=limit
    if canBring and withLoot then
        canBring=fitReturn(h,slots,assigned,"meat",2,TUNING.STACK_SIZE_MEDITEM or 20)==2
            and fitReturn(h,slots,assigned,"pigskin",1,TUNING.STACK_SIZE_SMALLITEM or 40)==1
    end
    if n>=limit and not canBring then return {},0,0,false end
    return rows,n,carried,canBring,slots
end
function Bait.Stock(h,counts,seconds,pig,limit,heldOnly)
    if limit and not heldOnly then return packPlan(h,counts,seconds,limit,pig) end
    return stock(h,counts,feedingWindow(seconds,limit),pig,Bait.Eligible,limit,heldOnly)
end
function Bait.Meat(h,counts,seconds,pig)
    return stock(h,counts,seconds,pig,meatEligible)
end
Bait.MeatEligible=meatEligible

function Bait.Packed()
    local state=TheWorld and TheWorld.components and TheWorld.components.wicker_survivor
    local t=state and state.pigVillage and state.pigVillage.trip
    return t and not t.back and not t.parked and t.pack or nil
end
-- Distinguish the field cargo from edible rations sharing a prefab. Unstored
-- items in the pack are authoritative even if another player moved a chest.
function Bait.HeldCargo(h)
    local pack=Bait.Packed()
    if not pack then return end
    local rows,assigned,shares={},{},{}
    h:eachStock(function(item,held)
        if held and (pack[item.prefab] or 0)>0 then
            local p=item.components.perishable
            rows[#rows+1]={item=item,quality=p and p:GetPercent() or 1}
        end
    end)
    table.sort(rows,function(a,b)
        if a.quality~=b.quality then return a.quality<b.quality end
        return a.item.GUID<b.item.GUID
    end)
    for _,r in ipairs(rows) do
        local name=r.item.prefab
        local n=math.min(size(r.item),pack[name]-(assigned[name] or 0))
        shares[r.item]=n
        assigned[name]=(assigned[name] or 0)+n
    end
    return shares,pack
end
local function affordableBatch(h,counts,seconds,pig,withLoot,maximum)
    for _,n in ipairs({80,40}) do
        if not maximum or n<=maximum then
            local _,total=packPlan(h,counts,seconds,n,pig,withLoot)
            if total>=n then return n end
        end
    end
    return 0
end
function Bait.CommandBatch(h,counts,seconds,n)
    for _,withLoot in ipairs({true,false}) do
        local _,total,_,fits=packPlan(h,counts,seconds,n,nil,withLoot)
        if total>=n and fits then return n,withLoot end
    end
    return 0
end
function Bait.Batch(h,counts,seconds,pig,maximum)
    return affordableBatch(h,counts,seconds,pig,false,maximum)
end
function Bait.HuntBatch(h,counts,seconds,maximum)
    return affordableBatch(h,counts,seconds,nil,true,maximum)
end
function Bait.StoneNeeded(h,counts,seconds,desired)
    if (counts[shell] or 0)==0 or pantry(h).hasSalt then return 0 end
    local goal=desired and desired>=80 and 80 or 40
    if Bait.Batch(h,counts,seconds)>=goal then return 0 end
    local _,have,_,paid,slots=packPlan(h,counts,seconds,goal)
    if not paid or not slots then return 0 end
    -- Unopened shells are not the outbound edible item. Query only a truly
    -- free ordinary slot when no already-mined sample exists for native filters.
    local slotsOut={}
    for _,slot in ipairs(slots) do slotsOut[#slotsOut+1]={item=slot.item,n=slot.n,container=slot.container,slot=slot.slot} end
    if fitReturn(h,slotsOut,{},flesh,goal-have,TUNING.STACK_SIZE_SMALLITEM or 40)<goal-have then return 0 end
    local gap=goal-have
    local chance=TUNING.ROCK_FRUIT_LOOT and TUNING.ROCK_FRUIT_LOOT.RIPE_CHANCE or 0
    if gap>0 and math.floor(Bait.Spare(h,counts,shell)*chance)>=gap then return gap end
    return 0
end
return Bait
