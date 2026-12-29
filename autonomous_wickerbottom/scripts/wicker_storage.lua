local Inventory=require("wicker_inventory")
-- The public storage API also exposes the inventory primitives.
local Storage=setmetatable({},{__index=Inventory})
local units=Inventory.Units
local locations=Inventory.Locations
local seed=Inventory.Seed
local FERTILIZER=require("wicker_garden").FertilizerSet
local protect=Inventory.Protect
local usable=Inventory.Usable
local room=Inventory.Room
local capacity=Inventory.Capacity
local preservedFood=Inventory.PreservedFood
local storageRoute=Inventory.StorageRoute
local accessCost=Inventory.AccessCost
local Ground=require("wicker_ground_storage")
local function destination(h,item,count,options,access)
    -- Gear lies in piles by the hearth, except what a summer wildfire could
    -- start on. A watering can went down to free a slot and was picked up again
    -- as tinder, 291 times over (SV1, winter day 269).
    if Ground.Wants(item) and not (TheWorld.state and TheWorld.state.issummer and item.components.burnable) then return end
    return Inventory.Destination(h,item,count,nil,options,access)
end

local function tidyable(item,stored)
    local c=item.components
    if c.equippable or c.tool or c.book or c.container or c.healer or item:HasTag("irreplaceable") then return false end
    return c.stackable~=nil or preservedFood(item) or stored[item.prefab]==true
end

local function kitchenBatch(mode)
    if type(mode)=="table" and require("robot/kitchen").CanUnload(mode) then return mode end
end

local function candidates(h,known,mode)
    local rows=locations(h)
    local bill=type(mode)=="table" and mode.recipeParts or nil
    protect(h,rows,bill)
    local incoming=capacity(h)
    local batch=kitchenBatch(mode)
    local neededForWork={}
    local pressure=batch~=nil or bill~=nil or incoming~=nil or Storage.FreeSlots(h.actor)==0
    if not (incoming or batch or bill) then
        for id,n in pairs(h.fieldDoses or {}) do neededForWork[id]=n end
        if h.fetched and mode~="collect" then
            require("wicker_stock").ForUnfinishedWork(h,neededForWork,pressure)
        end
    end
    local hearth=TheWorld.components.wicker_hearth
    local commitments=require("robot/field").SeedDemand(hearth and hearth.farmPlans,TheWorld.state and TheWorld.state.season)
    local state=TheWorld.components.wicker_survivor
    local transfer=not pressure and state and state.saltTransfer
    local holding=0
    if transfer and transfer.count>0 and h.materialHome and transfer.x==h.materialHome.x and transfer.z==h.materialHome.z then
        local _,n=h.actor.components.inventory:Has(transfer.name,1)
        holding=math.min(transfer.count,math.max(0,n-transfer.base))
    end
    local keep={}
    local stagingStone,opening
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
            and (r.id=="rock_avocado_fruit" or r.id=="rock_avocado_fruit_ripe" and require("wicker_saltbox").Useful(h,item)) then
            if stagingStone==nil then stagingStone=require("wicker_stone_fruit").Staging(h,incoming) end
            if stagingStone then r.keep=r.n end
        end
        if r.id=="rock_avocado_fruit" and not incoming then
            if opening==nil then opening=require("wicker_stone_fruit").Opening(h,h.materialHome) end
            local kept=math.min(opening,r.n)
            r.keep,opening=math.max(r.keep,kept),opening-kept
        end
        local knownStock=known[r.id] or preservedFood(item) or item:HasTag("preparedfood") or h:target(r.id,0)>0 or h:reserved(r.id)>0
        local duplicate=(item.components.tool or item.components.equippable) and r.keep==0
        -- Tidying puts away whatever is beyond what she keeps, also the rest
        -- of a stack she keeps part of (4 twigs for torches, the other 15 go).
        local tidied=tidy and r.n>r.keep and (tidyable(item,stored) or duplicate)
        -- This limits routine unloading only. A dose can still be spent
        -- on an alarm, and an actual slot request can evict it.
        if (h.fertilizerNeed or 0)>0 and FERTILIZER[r.id] then
            r.keep=r.n
        elseif (neededForWork[r.id] or 0)>0 then
            r.keep=math.max(r.keep,math.min(r.n,neededForWork[r.id]))
            neededForWork[r.id]=neededForWork[r.id]-r.n
        end
        local needed=commitments[r.id] or 0
        if needed>0 and not incoming then
            r.keep=math.max(r.keep,math.min(needed,r.n))
            commitments[r.id]=math.max(0,needed-r.n)
        end
        -- During a field round the seeds she carries are for sowing.
        if seed(item) and not pressure and (h.farmStatus=="work" or h.farmStatus=="blocked")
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
    if batch or bill then
        -- Recheck at the lid and after each transfer. A partly filled
        -- recipe must keep its ingredients, even across interruptions.
        local surplus={}
        if batch and h.cookJob==batch or bill and Storage.FreeSlots(h.actor)<mode.slots and mode.needed() then
            local parts=bill or batch.total
            for _,r in ipairs(keep) do
                if r.canFree and not parts[r.id] then surplus[#surplus+1]=r end
            end
        end
        keep=surplus
    end
    -- The Guide's collect order: only what she picked up at the mark,
    -- h.collectWant[prefab] units of each, whatever she would keep otherwise.
    if mode=="collect" then
        local want,only={},{}
        for id,n in pairs(h.collectWant or {}) do want[id]=n end
        for _,r in ipairs(rows) do
            local n=h.collectGear==r.item and r.n or math.min(r.n,want[r.id] or 0)
            if n>0 then
                want[r.id]=(want[r.id] or 0)-n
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
    return keep,pressure,stagingStone,haul,rows,incoming
end

function Storage.Plan(h,known,mode,choices)
    local rows,pressure,stagingStone,haul,all,incoming=candidates(h,known,mode)
    -- One result per box for this scan only. Recheck at dispatch and in flight.
    local access=TheWorld.state and (TheWorld.state.isnight or TheWorld.state.isdusk) and {} or nil
    local partial,produce,first,loose
    for _,r in ipairs(rows) do
        local count=r.n-r.keep
        local destinations=choices and {}
        local best,bestCount,sum,rank=destination(h,r.item,count,destinations,access)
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
            if choices then
                plan.priority=pressure and (plan.makesRoom and (own and 5 or 4) or 1)
                    or plan.preserve and 3 or plan.harvest and 2 or 1
                for _,dest in ipairs(destinations) do
                    if dest.rank==rank then
                        local candidate={}
                        for k,v in pairs(plan) do candidate[k]=v end
                        candidate.entity,candidate.count=dest.entity,dest.count
                        candidate.freesSlot=r.canFree and dest.count>=r.n
                        candidate.distance=math.sqrt(h.actor:GetDistanceSqToInst(dest.entity))
                        candidate.preference=require("robot/haul").Preference(dest)
                        choices[#choices+1]=candidate
                    end
                end
            end
            if pressure then
                -- Free room with the harvest first; seeds and set-aside items
                -- stay with her for the task that needs them.
                if plan.makesRoom and own and not choices then return plan end
                if plan.makesRoom then first=first or plan end
                partial=partial or plan
            elseif plan.preserve then
                -- Fresh food goes into cold storage before the rest of the haul.
                if not choices then return plan end
                produce=produce or plan
            elseif plan.harvest then
                produce=produce or plan
            else
                first=first or plan
            end
        -- Shelving a tool keeps it in shared stock. A ground pile
        -- removes it from the bill just like an ordinary DROP.
        elseif not loose and h.materialHome and Ground.Wants(r.item) and r.keep==0
            and require("robot/resource_spend").Available(h,r.id,1) then
            loose={point=h.materialHome,item=r.item,ground=true,slot=r.slot,source=r.src,count=count,
                freesSlot=r.canFree,makesRoom=r.canFree,haul=haul,tidy=mode=="tidy" or nil,
                distance=math.sqrt(h.actor:GetPosition():DistSq(h.materialHome))}
        end
    end
    local choice=pressure and (first or loose or partial) or partial or produce or first or loose
    if choice or kitchenBatch(mode) or type(mode)=="table" and mode.recipeParts or mode=="collect" or not h.materialHome or not (pressure or mode=="tidy") then return choice end
    -- Books never enter an ordinary chest or the equipment pile. Return
    -- unused copies through the same native shelf checks as a used loan.
    return require("wicker_book_shelf").Tidy(h,all,incoming)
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

-- Nothing at home would take it. With every slot full of rot, manure and stone
-- fruit she could neither open a fruit nor fetch a banana, and starved beside
-- both in five days of standing still (E05). Junk goes on the ground.
local JUNK={spoiled_food=1,poop=2,rocks=3,ash=4,flint=5,nitre=6}
-- Hungrier still, goods she can pick up again go down too. She starved with 80
-- stone fruit in a pack whose every slot was taken by twigs, husks and the
-- fruit: no room for the flesh, so none was opened (E05). The fruit first, as
-- it is opened on the ground.
local SPARE={rock_avocado_fruit=11,twigs=12,cutgrass=13,lunarplant_husk=14,silk=15,log=16}
Storage.SPARE_AT=.4
-- Charcoal, gold and three suits filled the pack, the chests were full too, and
-- she starved in a day and a half at full health beside 250 seeds (E05). Any
-- stack of plain material can lie on the ground for the length of a meal.
-- Gold and charcoal are food in the game, for others: only what she eats stays.
local function material(actor,v)
    local c=v.components
    local eater=actor.components.eater
    if not c.stackable or c.equippable or c.edible and (not eater or eater:PrefersToEat(v)) or c.healer or c.container or v:HasTag("irreplaceable") then return end
    return 20
end
-- Two flint picked up to make the pickaxe that opens stone fruit were the
-- first junk to go, and the fruit had her pick them up again: two days of it,
-- until she starved to no sanity at all (E05). A whole set of parts is not
-- junk: the tool made of it gives the slot back. Nor is half a set, with the
-- rest at home: her last slot held the twigs, they went down for the flint and
-- came up again every second, and she starved beside 1717 fruit (SV1).
local function toolParts(actor,h)
    local inv,builder=actor.components.inventory,actor.components.builder
    if not GetValidRecipe or not inv.Has or not builder then return {} end
    local hand=inv:GetEquippedItem(EQUIPSLOTS.HANDS)
    local function mines(v) return v and v.components.tool and v.components.tool:CanDoAction(ACTIONS.MINE) end
    if mines(hand) or inv:FindItem(mines) then return {} end
    local parts,fewest={},nil
    for _,name in ipairs({"pickaxe","goldenpickaxe"}) do
        local recipe,mine,missing=GetValidRecipe(name),{},0
        for _,i in ipairs(recipe and recipe.ingredients or {}) do
            local n=math.max(1,RoundBiasedUp(i.amount*(builder.ingredientmod or 1)))
            if not inv:Has(i.type,n) then
                if not h.counts or (h:counts()[i.type] or 0)<n then mine={} break end
                missing=missing+1
            end
            mine[#mine+1]=i.type
        end
        for _,part in ipairs(mine) do parts[part]=true end
        if #mine>0 and (not fewest or missing<fewest) then fewest=missing end
    end
    return parts,fewest
end
-- Each part she has yet to fetch needs a slot of its own. With one free slot
-- the plan for the pickaxe had no solution, and nothing said why: two days
-- without a meal beside 1717 stone fruit (SV1).
function Storage.PickRoom(h)
    if not h.counts or (h:counts().rock_avocado_fruit or 0)<=0 then return end
    local _,missing=toolParts(h.actor,h)
    return missing and missing>1 and missing or nil
end
-- What made room for a meal stays down that long. Tidying, the field and the
-- fruit each picked it up again at once, and the meal never came (SV1).
local PUT_DOWN=120
local function putDown(h,v) if h.retry then h.retry[v]=GetTime()+PUT_DOWN end end
local function canRelease(h,v)
    local stack=v.components.stackable
    if stack and stack.forcedropsingle and units(v)>1 then return false end
    return require("robot/resource_spend").Available(h,v.prefab,units(v))
end

local function releaseSlot(h,v,needed,label)
    local sent=h:point(h.actor:GetPosition(),v,ACTIONS.DROP,function() return v:IsValid() and needed() end,
        function() return not v:IsValid() or v.components.inventoryitem:GetGrandOwner()~=h.actor end,label,true)
    if sent then putDown(h,v) end
    return sent
end

function Storage.Jettison(h,slots)
    local actor=h.actor
    local inv=actor.components.inventory
    local hunger=actor.components.hunger
    local function tight() return inv:IsFull() or slots~=nil and Storage.FreeSlots(actor)<slots end
    if not h.point or not inv.IsFull or not tight() or not hunger or hunger:GetPercent()>=.6 then return false end
    local worst,rank
    local desperate=hunger:GetPercent()<Storage.SPARE_AT
    local parts=toolParts(actor,h)
    for _,v in pairs(inv.itemslots or {}) do
        local n=not parts[v.prefab] and (h:reserved(v.prefab)==0 and JUNK[v.prefab] or desperate and (SPARE[v.prefab] or material(actor,v)))
        if n and not v.components.inventoryitem.islockedinslot and (not rank or n<rank) and canRelease(h,v) then worst,rank=v,n end
    end
    if not worst then return false end
    return releaseSlot(h,worst,tight,"DROP_JUNK")
end

-- Three weapons, two suits, three hats and the garden tools, each held for its
-- own reason, filled every slot. At dusk 58 grass and 192 twigs lay in the
-- chest beside her with no room for either, and she died in the dark (winter,
-- day 307). With no room for what makes light, a piece she can do without
-- tonight waits on the ground at home.
local TONIGHT={minifan=1,deserthat=1,goggleshat=1,strawhat=1,watermelonhat=1,wateringcan=2,premiumwateringcan=2,
    farm_hoe=3,golden_farm_hoe=3,farm_plow_item=3,sewing_kit=4,razor=4,bugnet=4,fishingrod=4,shovel=5,goldenshovel=5,shovel_lunarplant=5,hammer=5}
-- Full of the morning's crops, she found no room for a lance with a Deerclops
-- 70 off, gave up, and went out to it with bare hands (SV1). For that, crops
-- and stacks may lie by the hearth. Arms, suits and a fire's makings stay.
local KEEP={log=true,cutgrass=true,twigs=true,boards=true,healingsalve=true,bandage=true}
-- So do the parts of what is being made: `parts` names them.
local function forArms(h,v)
    local c=v.components
    if not c.stackable or c.equippable or c.healer or c.container or KEEP[v.prefab] then return end
    return 20+(c.edible and 5 or 0)+(h:reserved(v.prefab)>0 and 10 or 0)
end
-- `keep`: what the room is being made for.
function Storage.ShedGear(h,needed,what,slots,arming,keep)
    local actor=h.actor
    local inv=actor.components.inventory
    local function tight() return inv:IsFull() or slots~=nil and Storage.FreeSlots(actor)<slots end
    if not h.point or not inv.IsFull or not tight() or not needed() then return false end
    local arms,suits,helms,torches={},{},{},{}
    local worst,rank
    local function offer(v,n) if (not rank or n<rank) and canRelease(h,v) then worst,rank=v,n end end
    local parts=toolParts(actor,h)
    local load=Storage.FlingerLoad(h)
    local can=TheWorld.state.issummer and h.fireCan
    for _,v in pairs(inv.itemslots or {}) do
        local c=v.components
        if v~=can and not (load and load.name==v.prefab) and not c.inventoryitem.islockedinslot
            and not v:HasTag("irreplaceable") and not (keep and keep[v.prefab])
            and not (type(arming)=="table" and arming[v.prefab]) then
            local junk=not parts[v.prefab] and h:reserved(v.prefab)==0 and JUNK[v.prefab]
            if junk then offer(v,junk/10) end
            if v.prefab=="torch" then torches[#torches+1]=v end
            if arming then
                local priority=forArms(h,v)
                if priority then offer(v,priority) end
            end
            local n=TONIGHT[v.prefab] or (c.oar or v.prefab:find("^handpillow_")) and 2
            local eyes=v:HasTag("goggles") and (require("wicker_season_gear").InStorm(actor) or require("wicker_season_gear").StormAbout())
            if n and not eyes and not (n==1 and TheWorld.state.issummer) then offer(v,5+n)
            elseif c.weapon and not c.tool and not c.fueled and not c.stackable and c.equippable
                and not v:HasTag("rangedweapon") and (c.equippable.walkspeedmult or 1)<=1 then
                arms[#arms+1]=v
            elseif c.armor and c.equippable then
                local pile=c.equippable.equipslot==EQUIPSLOTS.HEAD and helms or suits
                pile[#pile+1]=v
            end
        end
    end
    -- One weapon and one suit stay with her; the weakest of the rest goes.
    local function spare(pile,value,n)
        if #pile<2 then return end
        table.sort(pile,function(a,b) return value(a)<value(b) end)
        offer(pile[1],n)
    end
    -- Four torches and three helmets held the slots the sword needed (SV1).
    if arming then
        local function left(v) return v.components.fueled and v.components.fueled.currentfuel or 0 end
        table.sort(torches,function(a,b) return left(a)<left(b) end)
        if #torches>2 then offer(torches[1],18) end
        spare(helms,function(v) return v.components.armor.condition or 0 end,19)
    else
    -- Raid preparation immediately replaces a lost sidearm from the same
    -- flint. Rank carried weapons by what can actually serve in that role.
    spare(arms,function(v)
        if h.materialHome then return require("wicker_village_gear").Sidearm(h,v) or 0 end
        return type(v.components.weapon.damage)=="number" and v.components.weapon.damage or 0
    end,11)
    spare(suits,function(v) return v.components.armor.condition or 0 end,12)
    spare(helms,function(v) return v.components.armor.condition or 0 end,12)
    end
    if not worst then return false end
    print(string.format("[Wickerbot] SHED_GEAR %s for %s",worst.prefab,what or "light"))
    return releaseSlot(h,worst,function() return tight() and needed() end,"SHED_GEAR")
end

-- With a full pack the game leaves the last pickup on the cursor. It then
-- rejects every action that uses a held tool, without giving a reason. Put the
-- item away before the next action, trading the worst junk stack for it.
function Storage.ClearCursor(actor,using,h)
    local inv=actor.components.inventory
    local item=inv and inv.GetActiveItem and inv:GetActiveItem()
    if not item or item==using then return false end
    local dropped
    if inv.IsFull and inv:IsFull() and not JUNK[item.prefab]
        and (not inv.CanAcceptCount or inv:CanAcceptCount(item)<units(item)) then
        -- The cursor held tomato seeds. Dropping all nine rocks from a
        -- mining trip made the thermal stone impossible to build again.
        local due=h and h.resourcePlanFacts and h.resourcePlanFacts.due
        local function spare(v)
            if not h then return true end
            local hold=(due and due[v.prefab] or 0)+h:reserved(v.prefab)
            return hold<=0 or (h:counts()[v.prefab] or 0)-units(v)>=hold
        end
        local worst,rank
        for _,v in pairs(inv.itemslots or {}) do
            local n=JUNK[v.prefab]
            if n and v~=using and not v.components.inventoryitem.islockedinslot and (not rank or n<rank) and spare(v) then worst,rank=v,n end
        end
        if worst then dropped=worst.prefab;inv:DropItem(worst,true) end
    end
    inv:ReturnActiveItem()
    print("[Wickerbot] CURSOR cleared item="..tostring(item.prefab).." dropped="..tostring(dropped))
    return true
end

function Storage.Deposit(h,known,mode)
    local context=h.context
    local choices=context and context.world and {}
    local plan=Storage.Plan(h,known,mode,choices)
    if choices and #choices>0 and plan and not plan.ground and not plan.book then
        local status
        plan,status=require("robot/haul").Store(h,h.context,choices)
        if status=="budget" then return "continue" end
    end
    if not plan then
        if not kitchenBatch(mode) and not (type(mode)=="table" and mode.recipeParts) and Storage.Jettison(h) then return true end
        return false,"no shared storage can accept pack surplus",8,"storage"
    end
    local item,store,src,slot=plan.item,plan.entity,plan.source,plan.slot
    if plan.book then
        return require("wicker_book_shelf").Work(h,h.context or {home=h.materialHome},plan)
    end
    if plan.ground then
        local active=TheWorld.components.wicker_survivor
        local o=active and active.playerOrder
        return Ground.Drop(h,o and o.kind=="collect" and o or nil,item,function()
            if src:GetItemInSlot(slot)~=item or not h.materialHome or plan.point:DistSq(h.materialHome)>1 then return false end
            for _,r in ipairs(candidates(h,known,mode)) do
                if r.item==item then return r.keep==0 end
            end
            return false
        end,type(mode)=="table" and mode.recipeParts~=nil)
    end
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
                if choices then
                    local valid={}
                    local _,_,_,rank=destination(h,item,r.n-r.keep,valid)
                    for _,d in ipairs(valid) do
                        if d.entity==store and d.rank==rank then return math.min(plan.count,d.count) end
                    end
                    return 0
                end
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
                local preferred,n
                if choices then
                    -- The worker may already have yielded when this open
                    -- callback runs. Reobserve slots and compare destinations
                    -- for every extra stack before its own transfer receipt.
                    local options={}
                    destination(h,r.item,r.n-r.keep,options)
                    local pick=require("robot/haul").Destination(h,context,r.item,options)
                    if pick then preferred,n=pick.entity,pick.count end
                else preferred,n=destination(h,r.item,r.n-r.keep) end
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
        if choices then return false end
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
            if extra>0 then h.unloadUntil=GetTime()+12 end
            if extra<=0 then
                print(string.format("[Wickerbot] STORE_SKIP %s at %s: no longer surplus or no longer best here",id,store.prefab))
            end
            return extra>0
        end
        local moved=Storage.Put(h,src,slot,item,store,n)
        if moved<=0 then return false end
        others()
        -- Keep unloading the rest of the haul while standing at the stores.
        h.unloadUntil=GetTime()+12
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
