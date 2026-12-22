local Storage=require("wicker_inventory")
local FoodStorage={}
local BATCH=8

local function units(v) return v.components.stackable and v.components.stackable:StackSize() or 1 end

local function preservation(v)
    local c=v and v:IsValid() and v.components
    if not c or not c.inventoryitem or c.inventoryitem.islockedinslot or not c.perishable or c.perishable:GetPercent()<=0
        or v:HasTag("preparedfood") or v:HasTag("irreplaceable") then return end
    if v.prefab=="lightbulb" or v.prefab=="ice" or Storage.IsFarmSeed(v) then return "icebox" end
    if c.cookable or v:HasTag("saltbox_valid") and c.edible then return "salt" end
end

local function held(h,name)
    local _,n=h.actor.components.inventory:Has(name,1)
    return n
end

local function owner() return TheWorld.components.wicker_survivor end

local function accessibleStock(h,name,mode)
    local n=0
    for _,store in ipairs(h.stores or {}) do
        if mode=="icebox" or not Storage.IsSalt(store) then
            local c=Storage.Usable(h,store)
            if c then n=n+Storage.CountIn(c,name) end
        end
    end
    return n
end

local function takeable(h,store,slot,v,shared)
    local c=Storage.Usable(h,store)
    local mode=preservation(v)
    if not c or c:GetItemInSlot(slot)~=v or not mode or mode=="salt" and Storage.IsSalt(store)
        or mode=="icebox" and store.prefab=="icebox" then return end
    local name=v.prefab
    local limit=math.min(BATCH,units(v),(shared or accessibleStock(h,name,mode))-h:reserved(name))
    if limit<=0 then return end
    limit=math.min(limit,h.actor.components.inventory:CanAcceptCount(v,limit))
    if limit<=0 then return end
    local dest,room=Storage.Destination(h,v,limit,mode)
    if not dest then return end
    -- A newly carried safe food may become one of the two retained servings.
    -- Include it only when at least one real surplus unit will reach salt.
    local packSurplus=Storage.PackSurplus(h,name,v,limit)
    local free=math.min(limit,packSurplus)
    local deposit=math.min(room,free)
    if deposit>0 then return limit-free+deposit,deposit,dest end
end

local function collection(h,rows)
    local hasCold=false
    for _,store in ipairs(h.stores or {}) do
        if (Storage.IsSalt(store) or store.prefab=="icebox") and Storage.Usable(h,store) then hasCold=true;break end
    end
    if not hasCold then return end
    local best
    local shared={}
    for _,store in ipairs(h.stores) do
        local c=Storage.Usable(h,store)
        if c then
            for slot=1,c:GetNumSlots() do
                local v=c:GetItemInSlot(slot)
                local mode=preservation(v)
                if mode and not (mode=="salt" and Storage.IsSalt(store) or mode=="icebox" and store.prefab=="icebox") then
                    if shared[v.prefab]==nil then shared[v.prefab]=accessibleStock(h,v.prefab,mode) end
                    local take,deposit,dest=takeable(h,store,slot,v,shared[v.prefab])
                    if take then
                        local exposed=store.prefab~="icebox" and not store:HasTag("fridge")
                        local walk=h.actor:GetPosition():Dist(store:GetPosition())+store:GetPosition():Dist(dest:GetPosition())
                        local cost=Storage.AccessCost(h,store)+store:GetPosition():Dist(dest:GetPosition())/math.max(1,h.actor.components.locomotor:GetRunSpeed())
                        local stale=v.components.perishable:GetPercent()
                        local option={stage="take",entity=store,slot=slot,item=v,name=v.prefab,count=deposit,take=take,
                            distance=walk,destination=dest,cost=cost,freshness=stale,exposed=exposed,mode=mode,reason=mode=="icebox"
                                and "move "..v.prefab.." to the home icebox" or "move raw "..v.prefab.." to a salt box"}
                        if rows then rows[#rows+1]=option end
                        if not best or exposed and not best.exposed or exposed==best.exposed and
                            (stale<best.freshness or stale==best.freshness and (deposit>best.count or deposit==best.count and cost<best.cost)) then
                            best=option
                        end
                    end
                end
            end
        end
    end
    return best
end

local function delivery(h,job)
    local remaining=math.min(job.count,math.max(0,held(h,job.name)-job.base))
    if remaining<=0 then return nil,"gone" end
    local free,rows=Storage.PackSurplus(h,job.name)
    if free<=0 then return nil,"protected" end
    for _,r in ipairs(rows) do
        local mode=job.mode or "salt"
        if r.id==job.name and r.n>r.keep and preservation(r.item)==mode then
            local n=math.min(remaining,r.n-r.keep)
            local dest,room
            local short=h:reserved(job.name)-accessibleStock(h,job.name)
            if short>0 and mode~="icebox" then
                -- The team increased its reservation while the stock was in
                -- transit. Return those units to the accessible pantry first.
                dest,room=Storage.Destination(h,r.item,math.min(n,short),"ordinary")
            else
                dest,room=Storage.Destination(h,r.item,n,mode)
                if not dest then dest,room=Storage.Destination(h,r.item,n,"ordinary") end
            end
            if dest then
                local salt=Storage.IsSalt(dest)
                local cold=mode=="icebox" and dest.prefab=="icebox"
                return {stage="put",entity=dest,src=r.src,slot=r.slot,item=r.item,count=room,name=job.name,
                    distance=h.actor:GetPosition():Dist(dest:GetPosition()),salt=salt,cold=cold,
                    reason=cold and "put "..job.name.." in the home icebox"
                        or salt and "put carried "..job.name.." into salt" or "return carried "..job.name.." to available storage"}
            end
        end
    end
    return nil,"no room"
end

function FoodStorage.Observe(h)
    local state=owner()
    if not state or not h.materialHome then return end
    local job=state.saltTransfer
    if job then
        if type(job.count)~="number" or type(job.base)~="number" or type(job.name)~="string" or
            job.x~=h.materialHome.x or job.z~=h.materialHome.z then
            state.saltTransfer=nil
            return
        end
        if job.count<=0 then
            return {stage="done",name=job.name,distance=0,reason="settle ingredient transfer"}
        end
        local plan,status=delivery(h,job)
        if status=="gone" or status=="protected" then state.saltTransfer=nil end
        return plan
    end
    return collection(h)
end

function FoodStorage.Work(h,plan)
    if not plan then return false end
    local state=owner()
    local job=state.saltTransfer
    local function sameHome()
        local home=h.materialHome
        if h.currentHome then home=h.currentHome() end
        return home and h.materialHome and home:DistSq(h.materialHome)<.01
    end
    if plan.stage=="done" then
        if not job or job.count~=0 then return false end
        state.saltTransfer=nil
        local verb=job.mode=="icebox" and "chilled" or "salted"
        return "completed",string.format("%s %d and returned %d %s",verb,job[verb] or 0,job.returned or 0,job.name)
    end
    if plan.stage=="put" then
        local function allowed()
            if not job or state.saltTransfer~=job or not sameHome() then return end
            local current=delivery(h,job)
            if current and current.entity==plan.entity and current.item==plan.item and current.slot==plan.slot and current.src==plan.src then return current end
        end
        return h:atContainer(plan.entity,function()
            local p=allowed()
            if not p then return false end
            local moved=Storage.Put(h,p.src,p.slot,p.item,p.entity,p.count)
            if moved<=0 then return false end
            job.count=math.max(0,job.count-moved)
            local label=p.cold and "chilled" or p.salt and "salted" or "returned"
            job[label]=(job[label] or 0)+moved
            return true
        end,function() return allowed()~=nil end,"PRESERVE_PUT_"..plan.name)
    end
    if job or plan.stage~="take" then return false end
    if h.context and h.context.world then
        local rows={}
        collection(h,rows)
        local status
        plan,status=require("robot/haul").Preserve(h,h.context,rows)
        if not plan then
            if status=="budget" then return "continue" end
            return false
        end
    end
    local function allowed()
        if state.saltTransfer or not sameHome() then return end
        return takeable(h,plan.entity,plan.slot,plan.item)
    end
    return h:atContainer(plan.entity,function()
        local n,deposit=allowed()
        if not n then return false end
        local name=plan.name
        local c=plan.entity.components.container
        local before,stored=held(h,name),Storage.CountIn(c,name)
        c:MoveItemFromCountOfSlot(plan.slot,h.actor,n,h.actor)
        local after=held(h,name)
        local moved=math.min(n,after-before,stored-Storage.CountIn(c,name))
        if moved<=0 then return false end
        local packSurplus=Storage.PackSurplus(h,name)
        local count=math.min(deposit,moved,packSurplus)
        if count>0 then
            state.saltTransfer={name=name,count=count,base=after-count,mode=preservation(plan.item) or plan.mode,
                x=h.materialHome.x,z=h.materialHome.z}
        end
        return true
    end,function() return allowed()~=nil end,"PRESERVE_TAKE_"..plan.name)
end

return FoodStorage
