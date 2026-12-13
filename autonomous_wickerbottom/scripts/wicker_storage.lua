local Storage={RADIUS=28}
local lights={torch=true,lantern=true,minerhat=true,molehat=true,lighter=true}
local feeds={beefalofeed=1,twigs=4}
local function units(item) return item.components.stackable and item.components.stackable:StackSize() or 1 end

-- Native PICKUP can equip the target directly into an empty slot.
-- Inventory:Has counts pack slots, the active item and overflow storage.
function Storage.PickupGain(inv,item,before)
    local _,count=inv:Has(item.prefab,1)
    local eq=item:IsValid() and item.components.equippable
    if eq and inv:GetEquippedItem(eq.equipslot)==item then return units(item) end
    return count-before
end

function Storage.IsPlayerSupply(prefab)
    return prefab=="wicker_summoning_papyrus"
end

function Storage.FreeSlots(actor)
    local inv=actor.components.inventory
    local free=0
    for _,src in ipairs({inv,inv:GetOverflowContainer()}) do
        for i=1,src:GetNumSlots() do if not src:GetItemInSlot(i) then free=free+1 end end
    end
    return free
end

-- The native output entity may not exist yet. Existing stock supplies a
-- real representative for slot filters and stacking, without creating loot.
function Storage.CanReceive(h,prefab)
    local inv=h.actor.components.inventory
    local sample
    local allowed=false
    local each=h.eachStockOf and function(fn) h:eachStockOf(prefab,fn) end or function(fn) h:eachStock(fn) end
    each(function(item)
        if item.prefab==prefab and not item.components.inventoryitem.islockedinslot then
            sample=item
            if not allowed and inv:CanAcceptCount(item,1)>0 then allowed=true end
        end
    end)
    if sample then return allowed end
    for _,item in ipairs(h.nearby or {}) do
        if item.prefab==prefab and item:IsValid() and item.components.inventoryitem then return inv:CanAcceptCount(item,1)>0 end
    end
    for i=1,inv:GetNumSlots() do if not inv:GetItemInSlot(i) then return true end end
    local bag=inv:GetOverflowContainer()
    if bag and not bag.readonlycontainer and not bag.itemtestfn then
        for i=1,bag:GetNumSlots() do if not bag:GetItemInSlot(i) then return true end end
    end
    return false
end

local function locations(h)
    local inv=h.actor.components.inventory
    local rows={}
    for _,src in ipairs({inv,inv:GetOverflowContainer()}) do
        for slot=1,src:GetNumSlots() do
            local item=src:GetItemInSlot(slot)
            if item and not Storage.IsPlayerSupply(item.prefab) and item.components.inventoryitem and not item.components.inventoryitem.islockedinslot then
                local p=item.components.perishable
                local uses=item.components.finiteuses
                rows[#rows+1]={item=item,id=item.prefab,n=units(item),src=src,slot=slot,keep=0,
                    quality=uses and uses:GetPercent() or p and p:GetPercent() or 1}
            end
        end
    end
    return rows
end

-- Native generic and typed seeds share deployedfarmplant. Fresh harvests
-- carry the oversized-produce weighing tag even at their ordinary size.
local function seed(item) return item:HasTag("deployedfarmplant") end
local FERTILIZER={spoiled_food=true,rottenegg=true,poop=true,guano=true,compost=true}
local function farmFood(item) return item:HasTag("weighable_OVERSIZEDVEGGIES") end
Storage.IsFarmSeed=seed

local Use=require("wicker_item_use")
local function protect(h,rows)
    local need,toolKept={},{}
    local torches,otherLight=0,false
    local function observeLight(item)
        if lights[item.prefab] and (not item.components.fueled or not item.components.fueled:IsEmpty()) then
            if item.prefab=="torch" then torches=torches+1 else otherLight=true end
        end
    end
    local function hold(id,n) if id then need[id]=math.max(need[id] or 0,n or 0) end end
    for id,n in pairs(h.tripFood or {}) do hold(id,n) end
    local home=h.materialHome and h.actor.components.hunger and require("wicker_rations").HomeCarry(h) or h.homeRations
    for id,n in pairs(home or {}) do hold(id,n) end
    if h.nightHearth and h.nightHearth:IsValid() then
        hold("log",require("wicker_climate").WoodGoal())
        if h.campFuel and h.campFuel~="log" then hold(h.campFuel,8) end
    end
    if h.fishedPond then hold("pondfish",6) end
    local state=TheWorld.components.wicker_survivor
    local order=state and state.playerOrder
    if order and order.material then hold(order.material,order.remaining) end
    local pasture=state and state.pastures and state.pastures.trip
    if order and order.kind=="pasture_manure" and pasture and pasture.orderId==order.id then
        hold("poop",pasture.picked)
    end
    local trade=state and state.exchange
    if trade then
        if trade.phase=="offering" or trade.phase=="outbound" then hold(trade.input,trade.beforeInput or 1) end
        hold(trade.id=="gold_trade" and "goldnugget" or "bird_egg",trade.received)
    end
    local pending=h.pendingTrade
    if pending and pending.item then hold(pending.item.prefab,1) end
    for id,n in pairs(feeds) do if h.needsFodder then hold(id,n) end end
    for id,n in pairs(require("wicker_cooking").Planned(h)) do if n>0 then hold(id,n) end end
    for _,item in pairs(h.actor.components.inventory.equipslots) do
        observeLight(item)
        if item.components.tool then toolKept[item.prefab]=true end
        if item.prefab=="minerhat" or item.prefab=="lantern" then hold("lightbulb",2) end
    end
    table.sort(rows,function(a,b)
        if a.quality~=b.quality then return a.quality>b.quality end
        return a.item.GUID<b.item.GUID
    end)
    local edible={}
    local stone,thermalValue
    for _,r in ipairs(rows) do
        local item,c=r.item,r.item.components
        observeLight(item)
        if pending and pending.item==item then r.keep=1 end
        if r.id=="sewing_kit" and c.sewing and (not c.finiteuses or c.finiteuses:GetUses()>0)
            and h:reserved(r.id)==0 then hold(r.id,1) end
        if r.id=="heatrock" and c.temperature and h:reserved(r.id)==0 and not require("wicker_worn_out").Is(item) then
            local value=c.temperature:GetCurrent()
            if TheWorld.state.issummer then value=-value
            elseif not TheWorld.state.iswinter then value=c.fueled and c.fueled:GetPercent() or 0 end
            if not stone or value>thermalValue then stone,thermalValue=r,value end
        end
        if lights[r.id] or c.book or item:HasTag("irreplaceable") or c.inventoryitem.canonlygoinpocket then r.keep=r.n
        elseif c.tool or c.equippable and not c.healer and not c.container then
            -- One of each tool or piece of gear she is using now or uses
            -- often stays with her (wicker_item_use); the rest and spare
            -- copies go home.
            if not toolKept[r.id] and Use.Keep(h,item) then r.keep=r.n; toolKept[r.id]=true end
        elseif c.equippable or c.healer or c.container then r.keep=r.n end
        if r.id=="minerhat" or r.id=="lantern" then hold("lightbulb",2) end
        if c.edible and h.actor.components.eater:PrefersToEat(item) and c.edible:GetHealth(h.actor)>=0
            and c.edible:GetSanity(h.actor)>=0 then
            r.gain=c.edible:GetHunger(h.actor)
            if r.gain>0 and not (h.materialHome and (seed(item) or farmFood(item))) then edible[#edible+1]=r end
        end
    end
    if stone then stone.keep=1 end
    local settled=h.materialHome and TheWorld.state.season
    if not otherLight and (settled or torches<2) and GetValidRecipe then
        local torch=GetValidRecipe("torch")
        for _,ingredient in ipairs(torch and torch.ingredients or {}) do
            local n=math.max(1,RoundBiasedUp(ingredient.amount*h.actor.components.builder.ingredientmod))
            -- Keep the grass already fetched while searching for the missing
            -- twigs. Native crafting may put the first torch directly in hand.
            hold(ingredient.type,settled and 2*n or n)
        end
    end
    if TheWorld.state.iswinter and GetValidRecipe then
        local grass=require("wicker_survival").WinterCampGrass(h.actor)
        if grass>0 then hold("cutgrass",(need.cutgrass or 0)+grass) end
    end
    -- Protect travel rations by prefab and use the freshest carried units first.
    -- All items remaining in a shared chest still count toward the team's reserves.
    for _,r in ipairs(rows) do need[r.id]=math.max(0,(need[r.id] or 0)-r.keep) end
    for _,r in ipairs(rows) do
        local n=math.min(r.n-r.keep,need[r.id] or 0)
        r.keep=r.keep+n
        need[r.id]=(need[r.id] or 0)-n
    end
    local meals=2
    local hunger=h.actor.components.hunger
    local calories=0
    if h.foodSearchSince and hunger then
        calories=hunger.hungerrate*hunger.burnrate*hunger.burnratemodifiers:Get()*TUNING.TOTAL_DAY_TIME
    end
    for _,r in ipairs(edible) do
        meals=meals-r.keep
        calories=calories-r.gain*r.keep
    end
    table.sort(edible,function(a,b)
        if a.gain~=b.gain then return a.gain>b.gain end
        if a.quality~=b.quality then return a.quality>b.quality end
        return a.item.GUID<b.item.GUID
    end)
    for _,r in ipairs(edible) do
        if meals<=0 and calories<=0 then break end
        local n=math.min(math.max(meals,math.ceil(calories/r.gain)),r.n-r.keep)
        r.keep,meals=r.keep+n,meals-n
        calories=calories-n*r.gain
    end
    local cargo=require("wicker_pig_bait").HeldCargo(h)
    if cargo then
        for _,r in ipairs(rows) do r.keep=math.min(r.n,r.keep+(cargo[r.item] or 0)) end
    end
end

-- Use the same two meal, travel, recipe and trade protections when moving
-- ingredients between stores. A preview row is never inserted in the game.
function Storage.PackSurplus(h,id,extra,quantity)
    local rows=locations(h)
    if extra then
        local perish=extra.components.perishable
        rows[#rows+1]={item=extra,id=id,n=quantity,keep=0,quality=perish and perish:GetPercent() or 1}
    end
    protect(h,rows)
    local total=0
    for _,r in ipairs(rows) do if r.id==id then total=total+r.n-r.keep end end
    return total,rows
end

local Range
function Storage.AtHome(h,store,expected)
    if not store:IsValid() or store:HasTag("INLIMBO") or store:HasTag("burnt") or store:HasTag("fire") then return false end
    local home=h.materialHome
    if h.currentHome then home=h.currentHome() end
    if not home then return false end
    if expected and home:DistSq(expected)>1 then return false end
    Range=Range or require("wicker_home_range")
    return Range.Contains(home,store:GetPosition(),Storage.RADIUS)
end

local function usable(h,store)
    if not Storage.AtHome(h,store,h.materialHome) then return end
    local c=store:IsValid() and store.components.container
    return c and c.canbeopened~=false and not c.readonlycontainer and h:available(store) and not c:IsOpenedByOthers(h.actor) and c
end
local function room(c,item,n)
    if not c:CanTakeItemInSlot(item,nil) then return 0 end
    return math.min(n,c:CanAcceptCount(item,n))
end

-- A capacity retry can depend on where the empty slot is: pocket-only items
-- still cannot enter an empty backpack. Recheck the candidate's exact slot.
local function capacity(h)
    local item=h.spaceFor
    if item and (not item:IsValid() or item.components.inventoryitem.owner~=h.spaceOwner or h.actor.components.inventory:CanAcceptCount(item,1)>0) then
        h.spaceFor=nil
        item=nil
    end
    return item
end

local function preservedFood(item)
    local c=item.components
    return item:HasTag("saltbox_valid") or c.perishable and (c.edible~=nil or c.cookable~=nil)
end

-- Home stores are grouped the way a player sorts them: seeds, food, gear,
-- minerals, fuel and other materials. Only the destination order uses this.
local minerals={rocks=true,flint=true,nitre=true,goldnugget=true,marble=true,moonrocknugget=true,
    thulecite=true,thulecite_pieces=true,saltrock=true}
function Storage.Category(item)
    local c=item.components
    if seed(item) then return "seed" end
    if item:HasTag("preparedfood") or c.perishable and (c.edible or c.cookable) then return "food" end
    -- Tools go to the chest that already holds tools, clothes to clothes.
    if c.tool or c.weapon then return "tool" end
    if c.equippable or c.armor then return "gear" end
    if minerals[item.prefab] or item:HasTag("molebait") or item:HasTag("gem") then return "mineral" end
    if c.fuel then return "fuel" end
    return "material"
end

-- 2: the store has a same-prefab stack with room, 1: it already holds this
-- category, 0: neither. A native move fills existing stacks before a free slot.
-- How well a store suits this item: an open stack of it first, then the
-- store holding the most stacks of the same item, then the most of the
-- same category.
local function grouping(c,item,category)
    local same,kin=0,0
    for slot=1,c:GetNumSlots() do
        local v=c:GetItemInSlot(slot)
        if v then
            local stack=v.components.stackable
            if v.prefab==item.prefab and stack and stack:RoomLeft()>0 then return 1e6 end
            if v.prefab==item.prefab then same=same+1
            elseif Storage.Category(v)==category then kin=kin+1 end
        end
    end
    return same*1000+kin
end

-- Tidying at home puts away ordinary stackables, perishable food and copies
-- of anything the home already stores. Books and containers stay; tools and
-- gear go home unless she is using them or uses them often (protect).
local function tidyable(item,stored)
    local c=item.components
    if c.equippable or c.tool or c.book or c.container or c.healer or item:HasTag("irreplaceable") then return false end
    return c.stackable~=nil or preservedFood(item) or stored[item.prefab]==true
end

local function candidates(h,known,mode)
    local rows=locations(h)
    protect(h,rows)
    local incoming=capacity(h)
    local pressure=incoming~=nil or Storage.FreeSlots(h.actor)==0
    local state=TheWorld.components.wicker_survivor
    local transfer=not pressure and state and state.saltTransfer
    local holding=0
    if transfer and transfer.count>0 and h.materialHome and transfer.x==h.materialHome.x and transfer.z==h.materialHome.z then
        local _,n=h.actor.components.inventory:Has(transfer.name,1)
        holding=math.min(transfer.count,math.max(0,n-transfer.base))
    end
    local keep={}
    local stagingStone
    local tidy=mode=="tidy"
    local stored={}
    if tidy then
        for _,store in ipairs(h.stores or {}) do
            local c=usable(h,store)
            if c then
                for slot=1,c:GetNumSlots() do
                    local v=c:GetItemInSlot(slot)
                    if v then stored[v.prefab]=true end
                end
            end
        end
    end
    -- The carried harvest: surplus home stock in whole slots or partial stacks.
    local haul={slots=0,units=0}
    for _,r in ipairs(rows) do
        local item=r.item
        if holding>0 and r.id==transfer.name then
            local n=math.min(holding,r.n-r.keep)
            r.keep,holding=r.keep+n,holding-n
        end
        if state and state.stonePantry and state.stonePantry.active
            and (r.id=="rock_avocado_fruit" or r.id=="rock_avocado_fruit_ripe" and require("wicker_stone_pantry").Useful(h,item)) then
            if stagingStone==nil then stagingStone=require("wicker_stone_fruit").Staging(h,incoming) end
            if stagingStone then r.keep=r.n end
        end
        local knownStock=known[r.id] or preservedFood(item) or item:HasTag("preparedfood") or h:target(r.id,0)>0 or h:reserved(r.id)>0
        local duplicate=(item.components.tool or item.components.equippable) and r.keep==0
        -- Tidying puts away whatever is beyond what she keeps, also the rest
        -- of a stack she keeps part of (4 twigs for torches, the other 15 go).
        local tidied=tidy and r.n>r.keep and (tidyable(item,stored) or duplicate)
        -- Fertilizer carried for barren home plants is kept for them.
        if (h.fertilizerNeed or 0)>0 and FERTILIZER[r.id] then r.keep=r.n end
        -- During a field round the seeds she carries are for sowing.
        if seed(item) and not tidy and (h.farmStatus=="work" or h.farmStatus=="blocked")
            and h.chore and (h.chore.id=="farm" or h.chore.id=="fertilize_field") then r.keep=r.n end
        if r.n>r.keep and knownStock then
            haul.units=haul.units+r.n-r.keep
            if r.keep==0 then haul.slots=haul.slots+1 end
        end
        if r.n>r.keep and (knownStock or duplicate or pressure or tidied) then
            r.canFree=r.keep==0 and (not incoming or r.src:CanTakeItemInSlot(incoming,r.slot))
            r.rank=(pressure and r.canFree and 10 or 0)+(knownStock and 3 or duplicate and 2 or tidied and 1 or 0)
            keep[#keep+1]=r
        end
    end
    -- The Guide's collect order: only what she picked up at the mark,
    -- h.collectWant[prefab] units of each, whatever she would keep otherwise.
    if mode=="collect" then
        local want,only={},{}
        for id,n in pairs(h.collectWant or {}) do want[id]=n end
        for _,r in ipairs(rows) do
            local n=math.min(r.n,want[r.id] or 0)
            if n>0 then
                want[r.id]=want[r.id]-n
                r.keep=r.n-n
                r.canFree=r.keep==0
                r.rank=1
                only[#only+1]=r
            end
        end
        keep=only
    end
    table.sort(keep,function(a,b)
        if a.rank~=b.rank then return a.rank>b.rank end
        if a.quality~=b.quality then return a.quality<b.quality end
        if a.n~=b.n then return a.n<b.n end
        return a.item.GUID<b.item.GUID
    end)
    if tidy then
        local slots=0
        for _,r in ipairs(keep) do if r.keep==0 then slots=slots+1 end end
        haul.tidySlots=slots
    end
    return keep,pressure,stagingStone,haul
end

local function storageRoute(h,store)
    local pos=store:GetPosition()
    local home=h.materialHome
    return string.format("storage/%d,%d/%s/%d,%d",math.floor(home.x/4),math.floor(home.z/4),
        store.prefab,math.floor(pos.x/2),math.floor(pos.z/2))
end

local function accessCost(h,store)
    local distance=math.sqrt(h.actor:GetDistanceSqToInst(store))
    local move=h.actor.components.locomotor
    local travel=distance/(move and math.max(1,move:GetRunSpeed()) or 6)
    local model=TheWorld.components.wicker_experience
    local handling,blocked=4,0
    if model and model.enabled then
        local route=storageRoute(h,store)
        handling=model:Predict(route,"handling",handling,2)
        blocked=model:Predict(route,"contested",blocked,2)
    end
    return travel+handling+blocked*(travel+3),travel
end

local function saltbox(store) return store.prefab=="saltbox" or store:HasTag("saltbox") end

local function destination(h,item,count,filter)
    local food,isSeed=preservedFood(item),seed(item)
    local category=Storage.Category(item)
    local best,quantity,rank,total=nil,0,-1,0
    local bestCost,bestGroup=math.huge,-1
    for _,store in ipairs(h.stores or {}) do
        local c=usable(h,store)
        local allowed=not filter and not (isSeed and saltbox(store))
            or filter=="salt" and saltbox(store) or filter=="ordinary" and not saltbox(store)
            or filter=="icebox" and store.prefab=="icebox"
        local n=c and allowed and room(c,item,count) or 0
        if n>0 and item.prefab=="rock_avocado_fruit_ripe" and saltbox(store) then
            local _,space=require("wicker_stone_pantry").Slot(c,item)
            n=math.min(n,space)
        end
        if n>0 then
            local priority=0
            if (item.prefab=="lightbulb" or isSeed) and store.prefab=="icebox" then priority=3
            elseif food and not isSeed then
                if saltbox(store) then priority=2
                elseif store.prefab=="icebox" or store:HasTag("fridge") then priority=1 end
            end
            total=total+n
            -- Within the preservation rank: an existing stack, then a store
            -- already holding this category, then the larger, nearer space.
            local group=priority>=rank and grouping(c,item,category) or -1
            if priority>rank or priority==rank and (group>bestGroup or group==bestGroup and n>=quantity) then
                local cost=accessCost(h,store)
                if priority>rank or group>bestGroup or n>quantity or cost<bestCost then
                    best,quantity,rank,bestCost,bestGroup=store,n,priority,cost,group
                end
            end
        end
    end
    return best,quantity,total,rank
end

-- mode "tidy" also offers ordinary carried items that belong in home storage.
function Storage.Plan(h,known,mode)
    local rows,pressure,stagingStone,haul=candidates(h,known,mode)
    local partial,produce,first
    for _,r in ipairs(rows) do
        local count=r.n-r.keep
        local best,bestCount,sum,rank=destination(h,r.item,count)
        if best then
            -- preserve: carried harvest food that a salt box or fridge will
            -- keep fresh. harvest: produce picked at home or in the field.
            -- Seeds carried for sowing and anything a task has set aside are
            -- part of neither.
            local own=not seed(r.item) and h:reserved(r.id)<=0
            local plan={entity=best,item=r.item,source=r.src,slot=r.slot,count=bestCount,stoneStaging=stagingStone or nil,
                freesSlot=r.canFree and bestCount>=r.n,makesRoom=r.canFree and sum>=r.n,haul=haul,
                preserve=own and preservedFood(r.item) and r.item.components.perishable~=nil and rank>=1 or nil,
                harvest=own and (h.Produce and h.Produce[r.id] or preservedFood(r.item) and rank>=1
                    or h.tidiedLitter and h.tidiedLitter[r.id]) or nil,
                tidy=mode=="tidy" or nil,distance=math.sqrt(h.actor:GetDistanceSqToInst(best))}
            if pressure then
                -- Free room with the harvest first; seeds and set-aside items
                -- stay with her for the task that needs them.
                if plan.makesRoom and own then return plan end
                if plan.makesRoom then first=first or plan end
                partial=partial or plan
            elseif plan.preserve then
                -- Fresh food goes into cold storage before the rest of the haul.
                return plan
            elseif plan.harvest then
                produce=produce or plan
            else
                first=first or plan
            end
        end
    end
    if pressure then return first or partial end
    return partial or produce or first
end

-- Include hinges that change eligibility even when team totals remain constant:
-- the pack slot, the remaining room in each chest stack, and another opener.
function Storage.Signature(h)
    local hash=17
    local function add(n) hash=(hash*131+n)%2147483647 end
    local function scan(c)
        add(c:GetNumSlots())
        for slot=1,c:GetNumSlots() do
            local item=c:GetItemInSlot(slot)
            if item then add(slot); add(item.GUID); add(units(item)) end
        end
    end
    local inv=h.actor.components.inventory
    scan(inv)
    local bag=inv:GetOverflowContainer()
    if bag then scan(bag) end
    for _,store in ipairs(h.stores or {}) do
        add(store.GUID)
        local c=usable(h,store)
        if c then add(1); scan(c) else add(0) end
    end
    return hash
end

local function countIn(c,id)
    local n=0
    for slot=1,c:GetNumSlots() do
        local v=c:GetItemInSlot(slot)
        if v and v.prefab==id then n=n+units(v) end
    end
    return n
end

Storage.Usable=usable
Storage.Room=room
Storage.IsSalt=saltbox
Storage.Destination=destination
Storage.AccessCost=accessCost
Storage.CountIn=countIn

function Storage.Put(h,src,slot,item,store,n)
    local inv,c=h.actor.components.inventory,usable(h,store)
    if not c or not item:IsValid() or src~=inv and src~=inv:GetOverflowContainer() or src:GetItemInSlot(slot)~=item then return 0 end
    local order=h.playerOrder
    local ordered=order and order.kind=="bulbs" and item.prefab=="lightbulb" and store.prefab=="icebox" and order.remaining>0
    if ordered then n=math.min(n,order.remaining) end
    n=room(c,item,math.min(n,units(item)))
    if n<=0 then return 0 end
    local id=item.prefab
    local _,before=inv:Has(id,1)
    local stored=countIn(c,id)
    local to,space,_,mixed
    if id=="rock_avocado_fruit_ripe" and saltbox(store) then
        to,space,_,mixed=require("wicker_stone_pantry").Slot(c,item)
        if not to then return 0 end
        n=math.min(n,space)
    end
    if mixed then
        if inv:GetActiveItem() or not c:IsOpenedBy(h.actor) then return 0 end
        src:TakeActiveItemFromCountOfSlot(slot,math.min(n,space),h.actor)
        if inv:GetActiveItem() then
            if c:GetItemInSlot(to) then c:AddAllOfActiveItemToSlot(to,h.actor)
            else c:PutAllOfActiveItemInSlot(to,h.actor) end
            if inv:GetActiveItem() then inv:ReturnActiveItem() end
        end
    elseif src==inv then inv:MoveItemFromCountOfSlot(slot,store,n)
    else src:MoveItemFromCountOfSlot(slot,store,n,h.actor) end
    local _,after=inv:Has(id,1)
    local moved=before-after
    if moved<=0 or countIn(c,id)-stored~=moved then return 0 end
    if ordered then
        order.remaining=math.max(0,order.remaining-moved)
    end
    if order and order.kind=="pasture_manure" and id=="poop" and (order.pastureDue or 0)>0 then
        local credited=math.min(moved,order.pastureDue)
        order.pastureDue=order.pastureDue-credited
        order.pastureStored=(order.pastureStored or 0)+credited
    end
    return moved
end

function Storage.Deposit(h,known,mode)
    local plan=Storage.Plan(h,known,mode)
    if not plan then return false,"no shared storage can accept pack surplus",8,"storage" end
    local item,store,src,slot=plan.item,plan.entity,plan.source,plan.slot
    local id=item.prefab
    local model=TheWorld.components.wicker_experience
    local route=model and storageRoute(h,store)
    local started=GetTime()
    local _,travel=accessCost(h,store)
    local dispatched,learned=false,false
    local function movable()
        local c=usable(h,store)
        local inv=h.actor.components.inventory
        if dispatched and not learned and model and store:IsValid() and store.components.container
            and store.components.container:IsOpenedByOthers(h.actor) then
            model:RecordMetric(route,"contested",1)
            learned=true
        end
        if not c or src~=inv and src~=inv:GetOverflowContainer() or src:GetItemInSlot(slot)~=item then return 0 end
        local list=candidates(h,known,mode)
        for _,r in ipairs(list) do
            if r.item==item then
                local preferred,n=destination(h,item,r.n-r.keep)
                return preferred==store and n or 0
            end
        end
        return 0
    end
    -- While the store is open, put away everything else whose best home is
    -- this store too, so one opening does the whole errand.
    local function others()
        local done=0
        for _=1,16 do
            local moved=false
            for _,r in ipairs(candidates(h,known,mode)) do
                local preferred,n=destination(h,r.item,r.n-r.keep)
                if preferred==store and n>0 then
                    local put=Storage.Put(h,r.src,r.slot,r.item,store,n)
                    if put>0 then
                        print(string.format("[Wickerbot] HOUSEWORK %s %s x%d in %s",plan.tidy and "TIDY" or "STORE",r.id,put,store.prefab))
                        done,moved=done+1,true
                        break
                    end
                end
            end
            if not moved then break end
        end
        return done
    end
    local function forStore()
        for _,r in ipairs(candidates(h,known,mode)) do
            local preferred,n=destination(h,r.item,r.n-r.keep)
            if preferred==store and n>0 then return true end
        end
        return false
    end
    dispatched=h:atContainer(store,function()
        local n=movable()
        if n<=0 then
            -- The planned item changed its mind (a task now keeps it); the
            -- visit still puts away whatever else belongs here.
            local extra=others()
            if extra<=0 then
                print(string.format("[Wickerbot] STORE_SKIP %s at %s: no longer surplus or no longer best here",id,store.prefab))
            end
            return extra>0
        end
        local moved=Storage.Put(h,src,slot,item,store,n)
        if moved<=0 then return false end
        others()
        -- Keep unloading the rest of the haul while standing at the stores.
        h.unloadUntil=GetTime()+10
        if model and not learned then
            model:RecordMetric(route,"handling",math.max(0,GetTime()-started-travel))
            model:RecordMetric(route,"contested",0)
            learned=true
        end
        print(string.format("[Wickerbot] HOUSEWORK %s %s x%d in %s",plan.tidy and "TIDY" or "STORE",id,moved,store.prefab))
        return true
    end,function() return movable()>0 or forStore() end,"STORE_"..id)
    return dispatched
end

return Storage
