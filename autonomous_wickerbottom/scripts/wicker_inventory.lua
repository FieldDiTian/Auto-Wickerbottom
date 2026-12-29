local Delivery=require("wicker_order_delivery")
local PigClaims=require("wicker_pig_claims")
local Storage={RADIUS=require("wicker_home_range").StorageRadius}
local lights=setmetatable({},{__index=function(_,prefab) return require("wicker_light_gear").IsPrefab(prefab) end})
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

-- Cursor overflow can fall to the ground before the next task starts.
function Storage.PackedCount(inv,prefab)
    local _,n=inv:Has(prefab,1)
    local cursor=inv:GetActiveItem()
    if cursor and cursor.prefab==prefab then return n-units(cursor) end
    return n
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
local function farmFood(item) return item:HasTag("weighable_OVERSIZEDVEGGIES") end
Storage.IsFarmSeed=seed

local Use=require("wicker_item_use")
-- Leaving a load in the pack does not reserve it against ADDFUEL.
function Storage.FlingerLoad(h)
    local load=h.flingerLoad
    if load and load.fire:IsValid() and load.fire.components.fueled
        and require("wicker_flingomatic").Low(load.fire) then
        -- A fight can outlast the trip timer. Keep actual cargo while a
        -- summer machine is below reserve, even during a rescue.
        if GetTime()>=load.expires then
            if load.packed and TheWorld.state.issummer and require("wicker_flingomatic").Low(load.fire,true)
                and h:held(load.name) then return load end
            h.flingerLoad=nil
            return
        end
        -- Allow one trip to the chest, then one trip from receipt to the
        -- machine. A failed withdrawal cannot renew the reservation.
        if not load.packed and h.held and h:held(load.name) then
            load.packed=true
            load.expires=GetTime()+TUNING.SEG_TIME
        end
        return load
    end
    h.flingerLoad=nil
end

local function protect(h,rows,bill)
    local need,toolKept={},{}
    local needPick=h.bulbNeedsPick and ACTIONS.MINE
    local work=h.carryWork
    local wanted={}
    if work and work.world==TheWorld and work.actor==h.actor and work.home==h.materialHome and GetTime()<work.expires then
        for action in pairs(work.actions) do wanted[action]=true end
    end
    for action,expires in pairs(h.toolLease or {}) do
        if GetTime()<expires then wanted[action]=true end
    end
    -- Equipment satisfies a capability first. Otherwise keep the best
    -- working copy in the pack and allow storage of redundant copies.
    local function fulfill(item)
        local c=item.components
        if not next(wanted) or item:HasTag("usesdepleted") then return false end
        local used=false
        for action in pairs(wanted) do
            if action=="TILL" and c.farmtiller or c.tool and c.tool.CanDoAction and ACTIONS[action]
                and c.tool:CanDoAction(ACTIONS[action]) then
                wanted[action]=nil
                used=true
            end
        end
        return used
    end
    local torches,otherLight=0,0
    local budget=require("wicker_light_budget")
    local function observeLight(item)
        if lights[item.prefab] and require("wicker_light_gear").Working(item,h.actor) then
            if require("wicker_light_gear").PackRank(item)==1 then torches=torches+1
            else otherLight=otherLight+budget.Seconds(item,h.actor) end
        end
    end
    local function hold(id,n) if id then need[id]=math.max(need[id] or 0,n or 0) end end
    for id,n in pairs(h.tripFood or {}) do hold(id,n) end
    local home=h.materialHome and h.actor.components.hunger and require("wicker_rations").HomeCarry(h) or h.homeRations
    for id,n in pairs(home or {}) do hold(id,n) end
    if h.nightHearth and h.nightHearth:IsValid() then
        hold("log",require("wicker_camp_stock").WoodGoal())
        if h.campFuel then hold(h.campFuel.name,h.campFuel.count) end
    end
    if h.overnightFuel then require("wicker_fire_fuel").KeepNight(h,hold) end
    local load=Storage.FlingerLoad(h)
    if load then hold(load.name,load.count) end
    if h.fireCan and TheWorld.state.issummer then hold(h.fireCan.prefab,1) end
    if h.felling then
        if h.felling.tree:IsValid() and GetTime()<h.felling.expires and TheWorld.state.isday then
            hold("pinecone",require("wicker_treeguard").CONES)
        else h.felling=nil end
    end
    if h.fishedPond then hold("pondfish",6) end
    -- What she has just taken out for the goal in hand stays out: the pack was
    -- put away between every two withdrawals, and nothing was ever made (E05).
    if h.craftHold and GetTime()-h.craftHold.at<60 then
        for id,n in pairs(h.craftHold.needs or {}) do hold(id,n) end
    end
    local state=TheWorld.components.wicker_survivor
    Delivery.Reserve(state,hold)
    local trade=state and state.exchange
    if trade then
        if trade.phase=="offering" or trade.phase=="outbound" then hold(trade.input,trade.beforeInput or 1) end
        hold(trade.id=="gold_trade" and "goldnugget" or "bird_egg",trade.received)
    end
    local pending=h.pendingTrade
    if pending and pending.item then hold(pending.item.prefab,1) end
    for id,n in pairs(feeds) do if h.needsFodder then hold(id,n) end end
    for id,n in pairs(require("wicker_cook_job").Planned(h)) do if n>0 then hold(id,n) end end
    -- Keep a single portable shade through helmet and tool changes.
    -- Sorting a newly built Eyebrella on the ground interrupted its own
    -- pickup twice before the afternoon heat arrived.
    local shade,shadeRank=nil,0
    local rainCover=TheWorld.state.israining and h.rainObservation and h.rainObservation.cover
    local function weatherGear(item,row)
        local w=TheWorld.state
        local spring=w.isspring and item.components.waterproofer and require("wicker_rain").Strong(item)
        if not (spring or w.issummer or w.israining or w.isacidraining) then return end
        local rank=item==rainCover and 4 or item.prefab=="eyebrellahat" and 3
            or spring and 2 or item.prefab=="umbrella" and 1 or 0
        if rank>shadeRank and not require("wicker_worn_out").Is(item)
            and (not row or h:reserved(item.prefab)==0) then shade,shadeRank=row,rank end
    end
    for _,item in pairs(h.actor.components.inventory.equipslots) do
        weatherGear(item)
        observeLight(item)
        fulfill(item)
        if item.components.tool then toolKept[item.prefab]=true end
        if needPick and item.components.tool and item.components.tool:CanDoAction(needPick) then needPick=nil end
        if require("wicker_light_gear").Refillable(item) then hold("lightbulb",2) end
    end
    local now=GetTime()
    local function prepared(r)
        return r.item.components.tool~=nil and h.packedFor~=nil and (h.packedFor[r.item.GUID] or 0)>now
    end
    table.sort(rows,function(a,b)
        if prepared(a)~=prepared(b) then return prepared(a) end
        if a.quality~=b.quality then return a.quality>b.quality end
        return a.item.GUID<b.item.GUID
    end)
    local edible={}
    local stone,thermalValue,kit
    local calm,calmValue=nil,0
    -- The lamp took the place of her winter hat at dusk and the hat was put
    -- away. By morning the lamp was stowed too: she set off for bulbs with a
    -- bare head and came home at -20 (SV1).
    local cap,capValue=nil,0
    local function capWarmth(item)
        local eq,ins=item and item.components.equippable,item and item.components.insulator
        if not eq or eq.equipslot~=EQUIPSLOTS.HEAD or not ins or not ins.GetInsulation then return 0 end
        local n,kind=ins:GetInsulation()
        return kind~="summer" and n or 0
    end
    if require("wicker_cold_season")() then capValue=capWarmth(h.actor.components.inventory.equipslots[EQUIPSLOTS.HEAD]) end
    for _,r in ipairs(rows) do
        local item,c=r.item,r.item.components
        weatherGear(item,r)
        observeLight(item)
        if pending and pending.item==item then r.keep=1 end
        -- Pack one usable sewing tool. A stack of tape supplies one
        -- charge just as well when no needle is available.
        if c.sewing and (not kit or c.finiteuses and not kit.item.components.finiteuses)
            and h:reserved(r.id)==0 and require("wicker_gear_repair").UsableKit(h,item) then kit=r end
        if r.id=="heatrock" and c.temperature and h:reserved(r.id)==0 and not require("wicker_worn_out").Is(item) then
            local value=c.temperature:GetCurrent()
            if TheWorld.state.issummer then value=-value
            elseif not require("wicker_cold_season")() then value=c.fueled and c.fueled:GetPercent() or 0 end
            if not stone or value>thermalValue then stone,thermalValue=r,value end
        end
        if require("wicker_cold_season")() and c.equippable and not c.armor and not c.tool then
            local value=require("wicker_sanity").KeepHat(h,item)
            if value>calmValue then calm,calmValue=r,value end
        end
        if require("wicker_cold_season")() and c.insulator then
            local value=capWarmth(item)
            if value>capValue then cap,capValue=r,value end
        end
        local picked=needPick and c.tool and c.tool:CanDoAction(needPick) and not item:HasTag("usesdepleted")
        if fulfill(item) or picked then
            r.keep,toolKept[r.id]=r.n,true
            if picked then needPick=nil end
        elseif lights[r.id] or c.book or item:HasTag("irreplaceable") or c.inventoryitem.canonlygoinpocket
            or h.waterOutbound and h.waterOutbound.can==item or h.waterReturn and h.waterReturn.item==item then r.keep=r.n
        elseif c.tool or c.equippable and not c.healer and not c.container then
            -- One of each tool or piece of gear she is using now or uses
            -- often stays with her (wicker_item_use); the rest and spare
            -- copies go home.
            local packed=h.packedFor and h.packedFor[item.GUID]
            local worn=bill and c.armor and c.equippable and h.actor.components.inventory:GetEquippedItem(c.equippable.equipslot)
            local spare=worn and worn.components.armor and h:reserved(r.id)==0
                and require("wicker_combat_gear").PreparationArmor(h,worn,75)
            if not spare and packed and now<packed or require("wicker_sanity").KeepGarment(h,item) then
                r.keep=r.n
                if c.tool then toolKept[r.id]=true end
            elseif not spare and not toolKept[r.id] and Use.Keep(h,item) then r.keep=r.n; toolKept[r.id]=true end
        elseif c.equippable or c.healer or c.container then r.keep=r.n end
        if r.id=="minerhat" or r.id=="lantern" then hold("lightbulb",2) end
        if c.edible and h.actor.components.eater:PrefersToEat(item) and c.edible:GetHealth(h.actor)>=0
            and c.edible:GetSanity(h.actor)>=0 then
            r.gain=c.edible:GetHunger(h.actor)
            if r.gain>0 and not (h.materialHome and (seed(item) or farmFood(item))) then edible[#edible+1]=r end
        end
    end
    if shade then shade.keep=1 end
    if stone then stone.keep=1 end
    if calm then calm.keep=calm.n end
    if cap then cap.keep=1 end
    local settled=h.materialHome and TheWorld.state.season
    -- Another light does not help where only furnaces shine on a hot night: the
    -- grass went back to the chest each time she had packed it (E05).
    local Survival=package.loaded.wicker_survival
    local kindling=torches==0 and require("wicker_corpse_fire").Kit() or torches<2 and Survival and Survival.Scorching
        and Survival.Scorching(h)
    -- A miner hat with 1.5 seconds left put the makings of a second torch
    -- straight back in the chest. Keep the campfire grass separately below.
    local night=settled and select(2,budget.NightWindow())
    local spare=otherLight>0 and (not settled or budget.CoversNight(otherLight,night))
    if (not spare and (settled or torches<2) or kindling) and GetValidRecipe then
        local torch=GetValidRecipe("torch")
        local kits=settled and math.max(2,budget.TorchKits(otherLight,night)) or 1
        for _,ingredient in ipairs(torch and torch.ingredients or {}) do
            local n=math.max(1,RoundBiasedUp(ingredient.amount*h.actor.components.builder.ingredientmod))
            -- Keep the grass already fetched while searching for the missing
            -- twigs. Native crafting may put the first torch directly in hand.
            hold(ingredient.type,kits*n)
        end
    end
    if TheWorld.state.issummer and h.materialHome and h.summerPit then hold("nitre",require("wicker_fire_fuel").COOL_STOCK) end
    if require("wicker_cold_season")() and GetValidRecipe then
        local grass=require("wicker_camp_stock").WinterCampGrass(h.actor)
        if grass>0 then hold("cutgrass",(need.cutgrass or 0)+grass) end
        hold("log",require("wicker_camp_stock").WinterCampLogs(h.actor))
    end
    if kit then kit.keep=math.max(kit.keep,1) end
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
    local cargo=require("wicker_pig_cargo").HeldCargo(h)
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

function Storage.Openable(h,store)
    if not Storage.AtHome(h,store,h.materialHome) then return end
    local c=store:IsValid() and store.components.container
    return c and c.canbeopened~=false and not c.readonlycontainer and not c:IsOpenedByOthers(h.actor) and c
end
local function usable(h,store)
    local c=Storage.Openable(h,store)
    return c and h:available(store) and c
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

-- Rot fits an ice box but gains nothing there. In spring 14 of the 18 cold
-- slots at one home held it, 225 pieces, while 30 asparagus and 74 meat spoiled
-- in the chests and she lived on raw berries until her mind was gone (E05).
-- It goes to an ordinary chest first, and fresh food trades places with it.
local ROT={spoiled_food=true,rottenegg=true,spoiled_fish=true,spoiled_fish_small=true}
local function cold(store) return store.prefab=="icebox" or store:HasTag("fridge") end
local function rotSlot(store,c,item,count)
    if not cold(store) or not preservedFood(item) or seed(item) or count<units(item) or not c.SwapActiveItemWithSlot then return end
    local best,least
    for slot=1,c:GetNumSlots() do
        local v=c:GetItemInSlot(slot)
        if v and ROT[v.prefab] and c:CanTakeItemInSlot(item,slot) then
            local n=units(v)
            if not least or n<least then best,least=slot,n end
        end
    end
    return best
end
local function space(store,c,item,count)
    local n=room(c,item,count)
    return n>0 and n or rotSlot(store,c,item,count) and count or 0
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
    if lights[item.prefab] then return "light" end
    if c.tool or c.weapon then return "tool" end
    if c.equippable or c.armor then return "gear" end
    if minerals[item.prefab] or item:HasTag("molebait") or item:HasTag("gem") then return "mineral" end
    if c.fuel then return "fuel" end
    return "material"
end

-- Compare only stores which can actually accept the next transfer.
-- A full matching stack still counts when another slot in that chest is free.
local function grouping(c,item,category)
    local largest,total,kin=0,0,0
    for slot=1,c:GetNumSlots() do
        local v=c:GetItemInSlot(slot)
        if v then
            if v.prefab==item.prefab then
                local n=units(v)
                largest=math.max(largest,n)
                total=total+n
            elseif Storage.Category(v)==category then kin=kin+1 end
        end
    end
    return largest,total,kin
end

-- Tidying at home puts away ordinary stackables, perishable food and copies
-- of anything the home already stores. Books and containers stay; tools and
-- gear go home unless she is using them or uses them often (protect).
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

-- RUMMAGE includes a walk. A routine trip needs a lit route even
-- when the pack has enough light to cover the rest of the night.
function Storage.ContainerAccess(h,target,preview)
    local owner=TheWorld.components and TheWorld.components.wicker_survivor
    local task=not preview and owner and owner.machine and owner.machine.current
    local tasks=require("robot/tasks")
    local routine=(preview or task and task.tier<4 and not tasks.Flag(task.id,"survivalSupplies"))
        and h.actor:GetPosition():DistSq(target:GetPosition())>4
    local reserve=routine and task and tasks.ReserveLight(h,task)
    return require("wicker_dark").WorkAccess(h.actor,target,nil,nil,routine,h,reserve)
end

local function destination(h,item,count,filter,options,access)
    if not filter and item.prefab=="ice" and h.crystalIce then filter="icebox" end
    local food,isSeed=preservedFood(item),seed(item)
    local category=Storage.Category(item)
    local best,quantity,rank,total=nil,0,-1,0
    local rows=options or {}
    local bestCost,bestStack,bestTotal,bestKin=math.huge,0,0,0
    for _,store in ipairs(h.stores or {}) do
        local c=usable(h,store)
        local allowed=not filter and not (isSeed and saltbox(store))
            or filter=="salt" and saltbox(store) or filter=="ordinary" and not saltbox(store)
            or filter=="icebox" and store.prefab=="icebox"
        local n=c and allowed and space(store,c,item,count) or 0
        -- Discard unlit routes before ranking storage classes. An already
        -- owned lamp remains a valid prerequisite for atContainer.
        local state=TheWorld and TheWorld.state
        if n>0 and (access or h.context and h.context.world) and state and (state.isnight or state.isdusk) then
            local available=access and access[store]
            if available==nil then
                local lit,lamp=Storage.ContainerAccess(h,store,not h.context)
                available=not not (lit or lamp)
                if access then access[store]=available end
            end
            if not available then n=0 end
        end
        if n>0 and item.prefab=="rock_avocado_fruit_ripe" and saltbox(store) then
            local _,space=require("wicker_saltbox").Slot(c,item)
            n=math.min(n,space)
        end
        if n>0 then
            local priority=0
            if (item.prefab=="lightbulb" or item.prefab=="ice" or isSeed) and store.prefab=="icebox" then priority=3
            elseif food and not isSeed then
                if saltbox(store) then priority=2
                elseif cold(store) then priority=1 end
            elseif ROT[item.prefab] and cold(store) then priority=-.5
            end
            total=total+n
            local stack,same,kin=grouping(c,item,category)
            rows[#rows+1]={entity=store,count=n,rank=priority,stack=stack,same=same,kin=kin,
                handling=accessCost(h,store)}
            -- Preview only. Live allocation below uses all matching stores.
            if priority>=rank then
                local largest,same,kin=grouping(c,item,category)
                local cost=accessCost(h,store)
                local better
                if priority~=rank then better=priority>rank
                elseif largest~=bestStack then better=largest>bestStack
                elseif same~=bestTotal then better=same>bestTotal
                elseif kin~=bestKin then better=kin>bestKin
                elseif n~=quantity then better=n>quantity
                else better=cost<bestCost end
                if better then
                    best,quantity,rank,bestCost=store,n,priority,cost
                    bestStack,bestTotal,bestKin=largest,same,kin
                end
            end
        end
    end
    if not options and #rows>1 and h.context and h.context.world then
        local pick=require("robot/haul").Destination(h,h.context,item,rows)
        if not pick then return nil,0,total,rank end
        return pick.entity,pick.count,total,pick.rank
    end
    return best,quantity,total,rank
end

-- mode "tidy" also offers ordinary carried items that belong in home storage.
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
    local order
    n,order=Delivery.Begin(h,item,store,n)
    local wanted=math.min(n,units(item))
    n=room(c,item,wanted)
    local swap=n<=0 and rotSlot(store,c,item,wanted)
    if swap then n=wanted end
    if n<=0 then return 0 end
    local id=item.prefab
    local _,before=inv:Has(id,1)
    local stored=countIn(c,id)
    local to,space,_,mixed
    if id=="rock_avocado_fruit_ripe" and saltbox(store) then
        to,space,_,mixed=require("wicker_saltbox").Slot(c,item)
        if not to then return 0 end
        n=math.min(n,space)
    end
    if swap then
        if inv:GetActiveItem() or not c:IsOpenedBy(h.actor) then return 0 end
        src:TakeActiveItemFromAllOfSlot(slot,h.actor)
        if inv:GetActiveItem()~=item then return 0 end
        c:SwapActiveItemWithSlot(swap,h.actor)
        if inv:GetActiveItem() then inv:ReturnActiveItem(src==inv and slot or nil) end
        print(string.format("[Wickerbot] ROT_OUT %s x%d took a cold slot from rot",id,n))
    elseif mixed then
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
    if h.resourceDelivery then
        local delivered=require("robot/resource_delivery").Stored(h,TheWorld,id,moved,store.GUID,GetTime())
        if delivered then
            require("wicker_recorder").Note("resource_stored",{product=id,units=delivered,store=store.GUID})
        end
    end
    if order then Delivery.Confirm(h,order,moved)
    else PigClaims.Stored(h,id,moved) end
    return moved
end

Storage.Units=units
Storage.Locations=locations
Storage.Seed=seed
Storage.Protect=protect
Storage.Capacity=capacity
Storage.PreservedFood=preservedFood
Storage.StorageRoute=storageRoute
return Storage
