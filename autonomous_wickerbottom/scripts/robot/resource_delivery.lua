-- This journal contains evidence and search hints only. Inventory and
-- storage are always counted independently from the live components.
local Delivery={LIMIT=8,RADIUS=7,LOCAL=18,AGE=480}
local work={MINE=true,CHOP=true,DIG=true,HAMMER=true}
local harvest={PICK=true,HARVEST=true}

local function journal(h,world)
    local j=h.resourceDelivery
    if not j or j.world~=world then
        j={world=world,sites={},receipts={},stored={}}
        h.resourceDelivery=j
    end
    return j
end

local function append(list,entry)
    if #list>=Delivery.LIMIT then table.remove(list,1) end
    list[#list+1]=entry
end

local function demand(plan,name)
    for _,row in ipairs(plan.requests or {}) do
        if not row.forecast and row.needs[name] then return row.id end
    end
end

function Delivery.Start(h,world,task,token,trace,verb,product)
    if not trace.x or not trace.z or not task then return end
    if not work[verb] and not harvest[verb] and verb~="ATTACK" and verb~="PICKUP" then return end
    local plan=h.resourcePlanFacts
    if not plan or not next(plan.total) or verb=="PICKUP" and not plan.total[product] then return end
    return {journal=journal(h,world),demand=demand(plan,product),worker=task.id,run=task.run,
        token=token,guid=trace.guid,x=trace.x,z=trace.z,verb=verb,product=product,
        wanted=plan.total,lots={},before={},expected={}}
end

local function amount(v)
    return v.components.stackable and v.components.stackable:StackSize() or 1
end

-- Do not infer provenance from proximity. Unknown lots can still enter
-- ordinary gathering, but never the yield of a particular work action.
function Delivery.Drop(step,v)
    if not step or not v or not v.GUID or not v:IsValid() or not step.wanted[v.prefab] then return end
    step.lots[v.GUID]={name=v.prefab,n=amount(v)}
end

local function count(inv,k)
    local _,n=inv:Has(k,1)
    return n or 0
end

function Delivery.Watch(h,step,target)
    if not step then return end
    if step.product then step.stockBefore=count(h.actor.components.inventory,step.product) end
    if step.verb=="PICKUP" or not target or not target.ListenForEvent then return end
    local actor=h.actor
    local inv=actor.components.inventory
    local callbacks={}
    local function listen(source,event,fn)
        actor:ListenForEvent(event,fn,source)
        callbacks[#callbacks+1]={source,event,fn}
    end
    local function stop()
        for _,row in ipairs(callbacks) do
            actor:RemoveEventCallback(row[2],row[3],row[1])
        end
        callbacks={}
    end
    step.stop=stop
    if work[step.verb] then
        listen(target,"worked",function(_,data)
            step.ownHit=data and data.worker==actor
        end)
    elseif step.verb=="ATTACK" then
        listen(actor,"killed",function(_,data)
            if data and data.victim==target then
                local p=target:GetPosition()
                step.killed,step.x,step.z=true,p.x,p.z
            end
        end)
    elseif harvest[step.verb] then
        local function expect(k,n)
            if not k or not step.wanted[k] then return end
            step.before[k]=step.before[k] or count(inv,k)
            step.expected[k]=(step.expected[k] or 0)+n
        end
        if step.verb=="PICK" then
            listen(actor,"picksomething",function(_,data)
                if data and data.object==target and data.loot then
                    for _,v in ipairs(data.loot.prefab and {data.loot} or data.loot) do
                        expect(v.prefab,amount(v))
                    end
                end
            end)
        else
            local c=target.components
            local source=c.harvestable or c.dryer or c.stewer
            if source then expect(source.product,math.max(1,math.floor(source.produce or 1))) end
        end
    end
    listen(target,"loot_prefab_spawned",function(_,data)
        if data and (not work[step.verb] or step.ownHit) then
            Delivery.Drop(step,data.loot)
            if step.killed and step.closed then
                h.resourceScan=nil
                require("wicker_observe_spread").Forget(h,"resources")
            end
        end
    end)
end

function Delivery.Cancel(step)
    if not step or step.closed then return end
    step.closed=true
    if step.stop then step.stop() end
end

local function record(step,now)
    return {demand=step.demand,worker=step.worker,run=step.run,token=step.token,verb=step.verb,
        guid=step.guid,x=step.x,z=step.z,product=step.product,at=now}
end

local function receive(h,step,name,gain,now)
    local j=step.journal
    local event=record(step,now)
    event.product,event.gained,event.carried=name,gain,gain
    event.before=step.before[name] or step.stockBefore
    if event.before then event.after=count(h.actor.components.inventory,name) end
    if h.resourcePlanFacts then event.demand=demand(h.resourcePlanFacts,name) or event.demand end
    if step.verb=="PICKUP" then
        for i=#j.sites,1,-1 do
            local site=j.sites[i]
            local lot=site.lots[step.guid]
            if lot and lot.name==name and lot.n>0 then
                local n=math.min(gain,lot.n)
                event.nearWork,event.attributed=site.token,n
                site.received[name]=(site.received[name] or 0)+n
                lot.n=lot.n-n
                if site.inspected then site.inspected[name]=nil end
                break
            end
        end
    end
    append(j.receipts,event)
    return event
end

function Delivery.Finish(h,world,step,ok,finished,gain,now)
    if not step or step.closed then return end
    if not ok or step.journal~=h.resourceDelivery or step.journal.world~=world then
        Delivery.Cancel(step)
        return
    end
    step.closed=true
    if step.stop then
        -- Death animations can spawn their loot after ATTACK completes.
        if step.killed then h.actor:DoTaskInTime(6,step.stop) else step.stop() end
    end
    if step.verb=="PICKUP" then
        if gain and gain>0 then return receive(h,step,step.product,gain,now) end
        return
    end
    if step.verb=="ATTACK" and not step.killed then return end
    local event=record(step,now)
    if harvest[step.verb] then
        for k,n in pairs(step.before) do
            local added=math.min(step.expected[k],count(h.actor.components.inventory,k)-n)
            if added>0 then
                receive(h,step,k,added,now)
                event.gains=event.gains or {}
                event.gains[k]=added
            end
        end
    end
    if finished or step.killed or next(step.lots) then
        event.lots,event.received=step.lots,{}
        append(step.journal.sites,event)
    elseif not event.gains then return end
    return event
end

function Delivery.HasCarried(h,world)
    local j=h.resourceDelivery
    if not j or j.world~=world then return false end
    for _,r in ipairs(j.receipts) do
        if r.carried>0 then return true end
    end
    return false
end

-- Reconcile fungible carried quantities after consumption or spoilage.
-- Keep the most recent gains only, never more than the actual bag count.
function Delivery.Reconcile(h,world,bag)
    local j=h.resourceDelivery
    if not j or j.world~=world then return end
    local claimed={}
    for i=#j.receipts,1,-1 do
        local r=j.receipts[i]
        local k=r.product
        r.carried=math.min(r.carried,math.max(0,(bag[k] or 0)-(claimed[k] or 0)))
        claimed[k]=(claimed[k] or 0)+r.carried
    end
end

function Delivery.Stored(h,world,name,moved,store,now)
    local j=h.resourceDelivery
    if not j or j.world~=world or moved<=0 then return end
    local left=moved
    for _,r in ipairs(j.receipts) do
        if r.product==name and r.carried>0 and left>0 then
            local n=math.min(r.carried,left)
            r.carried,left=r.carried-n,left-n
            append(j.stored,{at=now,product=name,fromToken=r.token,demand=r.demand,store=store,units=n})
        end
    end
    if left<moved then return moved-left end
end

-- Keep sparse native GUIDs out of the JSON array encoder. The recorder
-- decorates its input with session fields, so give it a detached event.
function Delivery.Trace(event)
    local out={}
    for k,v in pairs(event) do if type(v)~="table" then out[k]=v end end
    out.gains=event.gains
    if event.lots then
        out.drops={}
        for guid,lot in pairs(event.lots) do
            out.drops[#out.drops+1]={guid=guid,name=lot.name,n=lot.n}
        end
    end
    return out
end

-- Only a confirmed, uncollected lot matching a current shortfall can
-- reopen a journey. A remembered coordinate licenses inspection only.
function Delivery.Resume(h,world,pos,now,plan,price)
    local j=h.resourceDelivery
    if not j or j.world~=world or not plan then return end
    local best,seconds,why
    for _,site in ipairs(j.sites) do
        local age=now-site.at
        local d=(pos.x-site.x)^2+(pos.z-site.z)^2
        if d>Delivery.LOCAL^2 and age>=0 and age<Delivery.AGE and (site.retry or 0)<=now then
            local seen={}
            for _,lot in pairs(site.lots) do
                local k=lot.name
                if lot.n>0 and not seen[k] and not (site.inspected and site.inspected[k]) and plan.due[k] and plan.due[k]>(plan.available[k] or 0) then
                    seen[k]=true
                    local time,reason=price(site,k,Delivery.AGE-age)
                    if time and (not seconds or time<seconds) then
                        best,seconds={site=site,item=k,roundTrip=time},time
                    elseif reason then why=reason end
                end
            end
        end
    end
    return best,why
end

-- Walking to a coordinate spends its evidence for this product. Nearby
-- pickups remain eligible. An actual partial pickup can justify another trip.
function Delivery.Arrive(h,world,pos,site,name)
    local j=h.resourceDelivery
    if not j or j.world~=world or (pos.x-site.x)^2+(pos.z-site.z)^2>Delivery.LOCAL^2 then return false end
    for _,row in ipairs(j.sites) do
        if (pos.x-row.x)^2+(pos.z-row.z)^2<=Delivery.LOCAL^2 then
            row.inspected=row.inspected or {}
            row.inspected[name]=true
        end
    end
    return true
end

function Delivery.Needed(h,world,site,name,now)
    local j,plan=h.resourceDelivery,h.resourcePlanFacts
    if not j or j.world~=world or not plan or not plan.due[name] or site.inspected and site.inspected[name]
        or plan.due[name]<=(plan.available[name] or 0) or now<site.at or now-site.at>=Delivery.AGE then return false end
    for _,row in ipairs(j.sites) do
        if row==site then
            for _,lot in pairs(row.lots) do if lot.n>0 and lot.name==name then return true end end
        end
    end
    return false
end

function Delivery.Survey(h,world,pos,now,plan,scan)
    local j=h.resourceDelivery
    if not j or j.world~=world or not plan then return end
    local found={}
    for i=#j.sites,1,-1 do
        local site=j.sites[i]
        if now<site.at or now-site.at>Delivery.AGE then
            table.remove(j.sites,i)
        elseif (pos.x-site.x)^2+(pos.z-site.z)^2<=Delivery.LOCAL^2 then
            local present=false
            local live={}
            for _,item in ipairs(scan(site.x,site.z,Delivery.RADIUS)) do
                local ii=item:IsValid() and item.components.inventoryitem
                local lot=site.lots[item.GUID]
                if lot and lot.name==item.prefab and lot.n>0 and ii and not ii.owner
                    and ii.canbepickedup~=false and not item:IsInLimbo() then
                    lot.n=math.min(lot.n,amount(item))
                    live[item.GUID]=lot
                    if plan.total[item.prefab] then found[item]=site end
                    present=true
                end
            end
            if now-site.at>=(site.verb=="ATTACK" and 6 or 2) then
                site.lots=live
                if not present then table.remove(j.sites,i) end
            end
        end
    end
    return found
end

return Delivery
