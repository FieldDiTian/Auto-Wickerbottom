-- Menu order and reservations constrain the batch allocation. The next
-- physical operation is chosen from the current contents of each pot/box.
local HTN=require("robot/htn")
local T=require("robot/transition")
local Rule=require("robot/rule")
local Proposal=require("robot/proposal")
local World=require("robot/world")
local Kitchen={}

-- COOK releases slots only after the whole bill is in the pack.
function Kitchen.CanUnload(job)
    return job.intent=="team" or job.intent=="sanity"
end

function Kitchen.PackGap(world,fetch)
    if not world.free then return 0 end
    local slots=0
    for id,n in pairs(fetch) do
        local excess=math.max(0,n-(world.room[id] or 0))
        slots=slots+math.ceil(excess/(world.capacity[id] or 1))
    end
    return math.max(0,slots-world.free)
end

local function seconds(h,s,entity)
    return 1+math.sqrt(h.actor:GetDistanceSqToInst(entity))/math.max(1,s.speed or 1)
end

local function context(h,s)
    s=s or h.context
    if s and s.world then return s end
    -- A kitchen preview outside a brain pass has no home census. Only use
    -- sources individually checked by the kitchen, never invent spare units.
    return {world=World.New("local",GetTime(),{}),speed=h.actor.components.locomotor:GetRunSpeed()}
end

local function origin(job,s)
    local o=s.playerOrder
    if job.intent=="dragonpie" then return {source="local",reason="dragonpie",exit="team serving stored"} end
    if job.intent=="order" then
        return {source="guide",reason="cook",exit="ordered pots reconciled",order=job.orderId,
            quantity=#job.pots}
    end
    if o and job.intent=="ration" then
        return {source="guide",reason="pack food",exit="rations packed",order=o.id,quantity=1}
    end
    return {source="survival",reason=job.intent,exit="meal ready",quantity=1}
end

-- Read each accepted lot once. The lot selector preserves the oldest-first
-- policy and orders may use already-carried ingredients after a stack merge.
-- Each transfer is bound to the box and requested quantities, not a dish.
function Kitchen.Start(h,job,sources)
    local s=context(h)
    local world=s.world
    local facts,boxes={},{}
    for id,n in pairs(job.total) do
        if n>0 then
            local held=n
            local visits,previous,boxkey={}
            local ok=sources(h,job,id,n,function(item,count)
                local store=item.components.inventoryitem.owner
                local guid=tostring(store.GUID)
                -- A subsequent visit to the same container may have to
                -- wait for older units from a different container.
                if guid~=previous then
                    visits[guid]=(visits[guid] or 0)+1
                    boxkey=visits[guid]==1 and guid or guid.."-"..visits[guid]
                    previous=guid
                end
                local box=boxes[boxkey] or {entity=store,lots={},units={},offset={}}
                boxes[boxkey]=box
                if not box.units[id] then box.offset[id]=n-held end
                box.lots[#box.lots+1]={item=item,id=id,n=count,sequence=n-held}
                box.units[id]=(box.units[id] or 0)+count
                held=held-count
            end)
            if not ok then return nil,"changed" end
            if s==h.context then
                local bag,store,bs,ss=World.Spendable(world,id,GetTime(),h)
                if bs=="expired" or ss=="expired" or bag+store<n then return nil,"changed" end
            end
            facts["bag:"..id],facts["store:"..id]=held,n-held
        end
    end
    local state=T.Project(world,s,facts)
    local tree=HTN.New(origin(job,s),state,{["flag:started"]=1},world.reserved)
    for guid,box in pairs(boxes) do
        table.sort(box.lots,function(a,b)
            if a.id~=b.id then return a.id<b.id end
            return a.sequence<b.sequence
        end)
        local all,received,expiry,prior={},{},{},{}
        for id,n in pairs(box.units) do
            if box.offset[id]>0 then prior["bag:"..id]=facts["bag:"..id]+box.offset[id] end
            all["store:"..id],all["source:"..guid.."/"..id]=n,n
            received["bag:"..id],expiry["bag:"..id]=n,"store:"..id
        end
        tree:Add(Rule.New("load/"..guid,box.lots[1].id,"FETCH",{seconds=seconds(h,s,box.entity),
            requires=prior,consume=all,produce=received,transfers=expiry,verify="withdrawal quantities observed"}),
            {kind="fetch",entity=box.entity,amounts=box.units,lots=box.lots})
        for id,n in pairs(box.units) do
            local token="source:"..guid.."/"..id
            local stock="store:"..id
            state.q[token]=n
            -- Keep the oldest selected lot at the front. A smaller first
            -- withdrawal is still legal when only one pot fits in the pack.
            local sizes={[n]=true}
            for _,p in ipairs(job.pots) do
                local missing=not p.done and p.need[id] and p.need[id]-(facts["bag:"..id] or 0)
                if missing and missing>0 then sizes[math.min(n,missing)]=true end
            end
            for amount in pairs(sizes) do
                local idKey="fetch/"..guid.."/"..id.."/"..amount
                tree:Add(Rule.New(idKey,id,"FETCH",{seconds=seconds(h,s,box.entity),penalty=1,
                    requires={["bag:"..id]=prior["bag:"..id]},
                    consume={[token]=amount,[stock]=amount},produce={["bag:"..id]=amount},moveFrom=stock,
                    verify="withdrawn units in pack"}),{kind="fetch",entity=box.entity,amounts={[id]=amount},lots=box.lots})
            end
        end
    end
    local first=true
    for index,p in ipairs(job.pots) do
        if not p.done and (first or h.freeSlots and h:freeSlots()==0) then
            local key="facility:pot/"..p.guid
            state.q[key]=1
            local inputs={}
            for id,n in pairs(p.need) do inputs["bag:"..id]=n end
            local id="cook/"..p.guid.."/"..table.concat(p.batch,",")
            tree:Add(Rule.New(id,p.pot.prefab,"COOK",{seconds=seconds(h,s,p.pot),penalty=first and 0 or index,
                consume=inputs,reuse={[key]=1},produce={["flag:started"]=1},
                verify="pot accepted four ingredients and created a receipt"}),
                {kind="fill",pot=p.pot,batch=p})
            first=false
        end
    end
    T.Stacks(state,world,tree.rules)
    local step,report,plan=Proposal.Solve(h,s,"kitchen",tree)
    if step then h.proposal=report end
    if not step and plan.status=="unavailable" and world.free and Kitchen.CanUnload(job) then
        local fetch={}
        for id in pairs(job.total) do fetch[id]=facts["store:"..id] or 0 end
        local gap=Kitchen.PackGap(world,fetch)
        if gap>0 then return nil,"full",world.free+gap end
    end
    return step,plan.status
end

-- Reconcile only rows belonging to this order. A projected serving never
-- authorises a real withdrawal: the order ledger has to say 'carried'.
function Kitchen.Settle(h,s,o,ready,carried,soon,destination)
    s=context(h,s)
    local state=T.Project(s.world,s,{})
    local tree=HTN.New({source="guide",reason="cook",exit="dish stored or taken",order=o.id,
        quantity=#ready+#carried},state,{["flag:served"]=1},s.world.reserved)
    for _,r in ipairs(ready) do
        local pot,dish=r.pot,r.row.dish
        if not pot.components.container:IsOpenedByOthers(h.actor) and h:canReceive(dish) then
            local key="pot:"..pot.GUID
            local cargo="transit:serving/"..pot.GUID
            state.q[key]=1
            tree:Add(Rule.New("harvest/"..pot.GUID,pot.prefab,"HARVEST",{seconds=seconds(h,s,pot),
                consume={[key]=1},produce={[cargo]=1},verify="receipt moved to carried"}),
                {kind="harvest",pot=pot,entry=r})
            -- Storage can change during harvest. Determine the actual shelf
            -- only after seeing the new stack and its protected baseline.
            tree:Add(Rule.New("place/"..pot.GUID,dish,"STORE",{seconds=1,
                consume={[cargo]=1},produce={["flag:served"]=1},verify="storage or retained portion"}),
                {kind="reobserve"})
        end
    end
    if not (soon and #ready==0 and not s.full) then
        local used={}
        for _,row in ipairs(carried) do
            if not used[row.dish] then
                local dest,_,_,_,n=destination(h,row)
                if dest then
                    used[row.dish]=true
                    local bag,box="bag:"..row.dish,"facility:store/"..dest.GUID
                    state.q[bag],state.q[box]=n,1
                    tree:Add(Rule.New("deliver/"..dest.GUID.."/"..row.dish,dest.prefab,"RUMMAGE",{
                        seconds=seconds(h,s,dest),penalty=#tree.rules>0 and #ready>0 and not s.full and 60 or 0,
                        consume={[bag]=n},reuse={[box]=1},produce={["flag:served"]=1,["store:"..row.dish]=n},
                        verify="receipt balance decreased by actual delivery"}),
                        {kind="deliver",entity=dest,row=row})
                end
            end
        end
    end
    if #tree.rules==0 then return end
    local step,report,plan=Proposal.Solve(h,s,"serve",tree)
    if step then h.proposal=report end
    return step,plan.status
end
-- Inputs have already been checked against each pot's spoilage horizon.
-- An unmet flesh bill can authorize opening shells, never a projected pie.
function Kitchen.Pie(h,s,rows)
    if #rows==0 then return end
    local scene=Proposal.Scene(h,s)
    local tree=HTN.New({source="local",reason="dragonpie",exit="ready bill or bounded opening"},
        T.Start({}),{["flag:pie_next"]=1},scene.world.reserved)
    for i,row in ipairs(rows) do
        local pot=row.pot
        local id=tostring(pot.GUID or i)
        local site="facility:pie/"..id
        tree.state.q[site]=1
        local need,move,receive,bill={},{},{},{}
        for name,r in pairs(row.stock) do
            local n=name=="dragonfruit" and 1 or 3
            local bag,store="bag:"..id.."/"..name,"store:"..id.."/"..name
            local held=math.min(r.held,r.free)
            tree.state.q[bag],tree.state.q[store]=held,r.free-held
            if row.gap>0 then
                need[bag]=held>0 and held or nil
                need[store]=r.free>held and r.free-held or nil
            else
                bill[bag]=n
                if held<n then move[store],receive[bag]=n-held,n-held end
            end
        end
        local edges={}
        if next(move) then
            edges[1]={rule=Rule.New("fetch/"..id,"ingredients","FETCH",{seconds=2,
                consume=move,produce=receive,verify="fresh units in inventory"}),step=row}
        end
        edges[#edges+1]={rule=Rule.New("pie/"..id,pot.prefab,row.gap>0 and "PREPARE" or "COOK",{
            seconds=1+math.sqrt(h.actor:GetDistanceSqToInst(pot))/math.max(1,scene.speed),
            penalty=60*row.gap,requires=need,consume=bill,reuse={[site]=1},produce=tree.goal,
            verify="recount after cracking or match real pot receipt"}),step=row}
        tree:Route(id,edges)
    end
    local row,report=Proposal.Solve(h,scene,"pie",tree)
    return row,report.status
end
return Kitchen
