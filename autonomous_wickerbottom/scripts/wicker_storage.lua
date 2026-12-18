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
local function destination(h,item,count,options)
    if Ground.Wants(item) then return end
    return Inventory.Destination(h,item,count,nil,options)
end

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
            and (r.id=="rock_avocado_fruit" or r.id=="rock_avocado_fruit_ripe" and require("wicker_saltbox").Useful(h,item)) then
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
    local partial,produce,first,loose
    for _,r in ipairs(rows) do
        local count=r.n-r.keep
        local destinations=choices and {}
        local best,bestCount,sum,rank=destination(h,r.item,count,destinations)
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
        elseif not loose and h.materialHome and Ground.Wants(r.item) and r.keep==0 then
            loose={point=h.materialHome,item=r.item,ground=true,slot=r.slot,source=r.src,count=count,
                freesSlot=r.canFree,makesRoom=r.canFree,haul=haul,tidy=mode=="tidy" or nil,
                distance=math.sqrt(h.actor:GetPosition():DistSq(h.materialHome))}
        end
    end
    local choice=pressure and (first or loose or partial) or partial or produce or first or loose
    if choice or mode=="collect" or not h.materialHome or not (pressure or mode=="tidy") then return choice end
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

function Storage.Deposit(h,known,mode)
    local context=h.context
    local choices=context and context.world and {}
    local plan=Storage.Plan(h,known,mode,choices)
    if choices and #choices>0 and plan and not plan.ground and not plan.book then
        local status
        plan,status=require("robot/haul").Store(h,h.context,choices)
        if status=="budget" then return "continue" end
    end
    if not plan then return false,"no shared storage can accept pack surplus",8,"storage" end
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
        end)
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
