-- Native observation adapter. Build a short, ordered bill before surveying
-- sources so the planner and the worker use the same demand this frame.
local Plan=require("robot/resource_plan")
local Craft=require("robot/craft_goal")
local Account=require("robot/resource_account")
local Runtime={}
-- An existing pick can be consumed. Expand missing ones into flint and twigs.
local coolingParts=setmetatable({pickaxe=true},{__index=Craft.INTERMEDIATE})
-- Resource -> work capability. These are acquisition methods, independent
-- of the product whose bill asked for the resource.
local methods={
    {action="MINE",tool="pickaxe",outputs={"rocks","flint","goldnugget"}},
    {action="CHOP",tool="axe",outputs={"log","charcoal"}},
    {action="DIG",tool="shovel",outputs={"dug_grass","dug_sapling","dug_berrybush","dug_berrybush2","dug_berrybush_juicy"}},
}

local function capacity(h,action)
    local K=require("wicker_knowledge")
    local groups,seen,tools={},{},{}
    local function inspect(v,held)
        if seen[v] or not v.components.tool or not h:available(v) then return end
        if not held and h.actor.components.inventory:CanAcceptCount(v,1)<=0 then return end
        seen[v]=true
        local stats=K.ToolStats(h.actor,v,action)
        if stats and K.ToolUsable(h,v,action) then
            local name=v.prefab or "unknown"
            groups[name]=groups[name] or {}
            table.insert(groups[name],stats.remaining)
            tools[#tools+1]=v
        end
    end
    for _,v in pairs(h.actor.components.inventory.equipslots or {}) do inspect(v,true) end
    h:eachStock(inspect,true)
    return Plan.Capacity(groups,function(k) return h:reserved(k) end),tools
end

-- A nearby legal pickup can avoid work, but cannot pay a recipe before
-- collection. Never subtract it from the actual bill or the stock account.
local function looseAlternatives(h,gaps)
    local seen={}
    for _,v in ipairs(h.nearby or {}) do
        local k=v.prefab
        if gaps[k] and not seen[v] and v:IsValid() and v.components.inventoryitem
            and h.actor:GetDistanceSqToInst(v)<=64 then
            seen[v]=true
            local _,n=require("wicker_material_index").Pickup(h,v,k)
            if n and n>0 and require("wicker_field_safety").SafeAt(h.actor,v:GetPosition()) then
                gaps[k]=gaps[k]>n and gaps[k]-n or nil
            end
        end
    end
end

local function workload(h,method,gaps,tools)
    local sites={}
    local action=ACTIONS[method.action]
    local K=require("wicker_knowledge")
    local yields=require("wicker_yields")
    -- Reuse the last local survey. Check live work left even when the
    -- scene is cached, and bound the number of loot tables read per pass.
    local inspected=0
    for _,v in ipairs(h.resourceScan or h.nearby or {}) do
        local work=v:IsValid() and v.components.workable
        if work and work:GetWorkAction()==action and work:CanBeWorked() and h:available(v) then
            inspected=inspected+1
            local out=yields.Outputs(v,method.action)
            local useful=false
            for k in pairs(out) do if gaps[k] then useful=true end end
            if useful then
                local hits
                for _,tool in ipairs(tools) do
                    local stats=K.ToolStats(h.actor,tool,action,v)
                    if stats and (not hits or stats.hits<hits) then hits=stats.hits end
                end
                if hits or not work.tough then
                    sites[#sites+1]={hits=hits or math.max(1,math.ceil(work:GetWorkLeft())),outputs=out}
                end
            end
            if inspected>=12 then break end
        end
    end
    return Plan.Workload(gaps,sites)
end

local function normalize(actor,r)
    local out={ingredients={},numtogive=r.override_numtogive_fn and r.override_numtogive_fn(r,actor) or r.numtogive}
    for _,i in ipairs(r.ingredients or {}) do
        local n=i.amount>0 and math.max(1,RoundBiasedUp(i.amount*actor.components.builder.ingredientmod)) or 0
        out.ingredients[#out.ingredients+1]={type=i.type,amount=n}
    end
    return out
end

local function recipeFor(h,name,free)
    local k=require("wicker_knowledge")
    local choices=k.Candidates and k.Candidates(name) or {GetValidRecipe(name)}
    local permission=require("wicker_craft_permission")
    local best,score
    for _,r in ipairs(choices) do
        -- Wilson turns marble into cut stone. Counted as hers it was the
        -- cheapest way, and everything of stone waited for marble (E05).
        local builder=h.actor.components.builder
        if not permission.Blocked(h,r) and (not r.name or not builder.CanLearn or builder:CanLearn(r.name)) then
            local bill=normalize(h.actor,r)
            local missing=0
            for _,ing in ipairs(bill.ingredients) do
                missing=missing+math.max(0,ing.amount-math.max(0,free[ing.type] or 0))
            end
            local cost=missing/math.max(1,bill.numtogive or 1)
            if not score or cost<score then best,score=bill,cost end
        end
    end
    return best
end

-- Reserve the replacement's bill only while a live deficit depends
-- on that capability. Do not turn a distant forecast into a craft.
local function allocate(h,plan,free,s,machine)
    local rows,original,deadlines={},{},{}
    for _,b in ipairs(plan.bills) do
        if not b.forecast and not b.suspended then
            for k,n in pairs(b.needs) do
                original[k]=(original[k] or 0)+n
                if b.deadline then deadlines[k]=math.min(deadlines[k] or math.huge,b.deadline) end
            end
        end
    end
    plan.tools,plan.capabilities={},{}
    local function protect(action,name,uses,demand,unknown,gaps,deadline,from)
        plan.capabilities[action]={uses=uses,work=demand,unknown=unknown,from=from}
        if uses>=demand then return end
        local cost=Craft.Needs(name,free,function(n) return recipeFor(h,n,free) end)
        if not cost then return end
        if gaps then
            -- No tool can be its own only source of materials.
            local useful=false
            for k in pairs(gaps) do if not cost[k] then useful=true end end
            if not useful then return end
        end
        local row={id="tool/"..action,name=name,source="tool",needs=cost,uses=uses,work=demand,deadline=deadline}
        rows[#rows+1]=row
        plan.tools[action]=row
        for k,n in pairs(cost) do
            plan.total[k]=(plan.total[k] or 0)+n
            if uses==0 then plan.due[k]=(plan.due[k] or 0)+n end
        end
    end
    for _,method in ipairs(methods) do
        local gaps={}
        for _,k in ipairs(method.outputs) do
            local n=(original[k] or 0)-math.max(0,free[k] or 0)
            if n>0 then gaps[k]=n end
        end
        if next(gaps) then looseAlternatives(h,gaps) end
        if next(gaps) then
            local uses,tools=capacity(h,ACTIONS[method.action])
            local demand,unknown=workload(h,method,gaps,tools)
            local deadline
            for k in pairs(gaps) do
                if deadlines[k] then deadline=math.min(deadline or math.huge,deadlines[k]) end
            end
            protect(method.action,method.tool,uses,demand,unknown,gaps,deadline)
        end
    end
    local farm=machine and machine.stalls and machine.stalls.farm
    if (s.tillDemand or 0)>0 and not (farm and farm.hold and farm.hold>GetTime()) then
        local uses,from=require("wicker_farm").TillCapacity(h)
        protect("TILL","farm_hoe",uses,s.tillDemand,0,nil,nil,from)
    end
    if s.hearthDeadline and s.lightGoal then
        local seconds=s.portableSeconds or 0
        -- Only lamps that can be withdrawn now are alternatives. The
        -- survival worker still chooses the lamp, hearth or torch.
        local Gear=require("wicker_light_gear")
        local seen={}
        h:eachStock(function(v,held)
            if not held and not seen[v] and h:available(v) and h:reserved(v.prefab)==0
                and Gear.Working(v) and h.actor.components.inventory:CanAcceptCount(v,1)>0 then
                seen[v]=true
                seconds=seconds+Gear.Seconds(v)
            end
        end,true)
        protect("LIGHT","torch",seconds,s.lightGoal,0,nil,0,"night")
    end
    Plan.ToolOrder(rows,free)
    for _,row in ipairs(plan.bills) do if not row.suspended then rows[#rows+1]=row end end
    plan.requests=rows
    -- Seed goes into the ground first and comes back twofold; a recipe takes
    -- what the beds leave. A growth book held the first five for thirty days,
    -- nothing was sown, and she starved the next winter, twice (SV1).
    local pending=plan.pending
    if (free.seeds or 0)>0 and not (pending and pending.needs and pending.needs.seeds) then
        local rest={}
        for k,n in pairs(free) do rest[k]=n end
        rest.seeds=0
        free=rest
    end
    plan.claims=Plan.Assign(rows,free,pending)
end

function Runtime.Observe(h,s,resident,machine)
    local pendingDebit=Plan.Pending(machine)
    local settlement=require("wicker_settle")
    local base=settlement.Upcoming(h,s.home)
    local jobs,deadlines={},{}
    for _,entry in ipairs(h.strategyAgenda and h.strategyAgenda.items or {}) do
        if entry.due then deadlines[entry.id]=entry.due end
    end
    local function push(source,name,future,quantity)
        local task=machine and machine.Record and machine:Record(source)
        local run=task and task.run
        local id=source.."/"..name.."/"..tostring(run or "proposed")
        jobs[#jobs+1]={id=id,name=name,source=source,forecast=future,deadline=deadlines[name],quantity=quantity}
    end
    if base[1] then push("settle_base",base[1].name,false) end
    -- Keep the rod first. Read the live stock against the dawn target,
    -- without re-scanning the entire yard on every movement frame.
    local cooling=h.strategyAgenda and h.strategyAgenda.cooling
    if cooling and (TheWorld.state.isspring or TheWorld.state.issummer) and not (s.hounds or s.danger or s.foodUrgent
            or s.playerOrder or s.moveOrder or s.follow or s.fireReturn or s.hearthDeadline) then
        local gap=math.min(cooling,h.strategyAgenda.coolingTarget-(s.counts.heatrock or 0))
        if gap>0 then push("prepare_survival","heatrock",false,gap) end
    end
    local field=resident.fieldExpansion
    if field and (field.source=="missing" or field.source=="craft") then
        push("plow_field",require("wicker_field_expand").PLOW,false)
    end
    local agenda=h.strategyAgenda and h.strategyAgenda.goals or {}
    local pending={}
    for _,name in ipairs(agenda) do
        local hunting=h.strategyAgenda.hunt and (name=="spear" or name=="armorwood")
        if hunting then deadlines[name]=deadlines[name] or deadlines.hunt end
        local owned
        if hunting then owned=require("wicker_craft_goal").Owns(h,name)
        else owned=(s.counts[name] or 0)>0 or h:held(name) end
        if not owned then pending[#pending+1]=name end
    end
    -- A dated goal can move ahead of other agenda items. Preserve the
    -- established order on ties and leave unrelated future stages closed.
    local first=1
    for i=2,#pending do
        if (deadlines[pending[i]] or math.huge)<(deadlines[pending[first]] or math.huge) then first=i end
    end
    if pending[1] then
        table.insert(pending,1,table.remove(pending,first))
        push("craft_goal",pending[1],false)
    end
    for i=2,Plan.HORIZON do
        if base[i] then push("settle_base",base[i].name,true) end
        if pending[i] then push("craft_goal",pending[i],true) end
    end
    local hearth=TheWorld.components and TheWorld.components.wicker_hearth
    local seeds=hearth and hearth.farmPlans and require("robot/field").SeedDemand(hearth.farmPlans,TheWorld.state.season)
    -- Before the first bed there are no crop slots to request seed.
    -- Carry a small starter batch only on the way past, never displacing
    -- actual planting plans or travelling to collect speculative seed.
    if field and field.have==0 and field.source and not next(seeds or {}) then
        local typed=0
        for name,n in pairs(s.counts or {}) do
            if name:sub(-6)=="_seeds" then typed=typed+math.max(0,n-h:reserved(name)) end
        end
        seeds={seeds=math.max(0,math.min(4,TUNING.FARM_PANT_OVERCROWDING_MAX_PLANTS or 4)-typed)}
    end
    local floors=h.strategyAgenda and h.strategyAgenda.targets
    local raw,held={},{}
    local delivery=require("robot/resource_delivery")
    if #jobs>0 or pendingDebit or delivery.HasCarried(h,TheWorld) or (s.tillDemand or 0)>0 or s.hearthDeadline or next(seeds or {}) or next(floors or {}) then
        raw,held=Account.Live(h,function(v) return not v:HasTag("nocrafting") end)
    end
    delivery.Reconcile(h,TheWorld,held)
    local free=Account.Net(raw,held,function(k) return h:reserved(k) end)
    local plan=Plan.Expand(jobs,free,function(name) return recipeFor(h,name,free) end,
        cooling and coolingParts or Craft.INTERMEDIATE,Plan.HORIZON*2)
    plan.pending=pendingDebit
    -- Stalled autonomous work keeps its demand, but releases its stock
    -- for other consumers until the retry window opens.
    for _,b in ipairs(plan.bills) do
        local stall=machine and machine.stalls and machine.stalls[b.source]
        b.suspended=stall and stall.hold and stall.hold>GetTime()
        -- The first dispatch gives a proposal its run number. Carry the
        -- same owner across this boundary until the native receipt lands.
        if pendingDebit and pendingDebit.owner and b.source==pendingDebit.source and b.name==pendingDebit.name then
            b.id=pendingDebit.owner
        end
    end
    allocate(h,plan,free,s,machine)
    -- Sorting can run before the next resource census. Retain a short
    -- lease on the work types, never on a specific inventory entity.
    local carry={}
    if base[1] then
        for _,tool in ipairs(settlement.TOOLS or {}) do carry[tool.action]=true end
    end
    for action,cap in pairs(plan.capabilities) do
        if (cap.work or 0)>0 then carry[action]=true end
    end
    h.carryWork=next(carry) and {actions=carry,world=TheWorld,actor=h.actor,home=s.home,expires=GetTime()+6} or nil
    Plan.Floor(plan,seeds)
    Plan.Floor(plan,floors)
    plan.available=free
    local goal
    resident.settleTargets=nil
    for _,b in ipairs(plan.bills) do
        if not b.forecast then
            if b.source=="settle_base" then resident.settleTargets=b.needs
            elseif b.source=="plow_field" then field.targets=b.needs
            elseif b.source=="craft_goal" then goal={name=b.name,needs=b.needs} end
        end
    end
    resident.craftGoal=goal
    h.craftGoalMemo={at=GetTime(),goal=goal}
    s.resourcePlanFacts,h.resourcePlanFacts=plan,plan
    -- A changed plan invalidates even a cached empty resource scan.
    local parts={pendingDebit and pendingDebit.id or "-",tostring(s.playerOrder and s.playerOrder.id or "-"),tostring(s.moveOrder~=nil),
        tostring(s.foodUrgent),tostring(s.hearthDeadline),tostring(s.packSlots),tostring(s.hounds),tostring(TheWorld and TheWorld.state.phase)}
    for _,b in ipairs(plan.bills) do parts[#parts+1]=b.id.."/"..tostring(b.forecast).."/"..tostring(b.deadline).."/"..tostring(b.suspended) end
    for k,n in pairs(plan.total) do
        parts[#parts+1]=k.."/"..n.."/"..(free[k] or -h:reserved(k)).."/"..(plan.due[k] or 0)
    end
    for action,row in pairs(plan.tools) do
        -- Continuous fuel burn must not force a full landscape survey
        -- every frame. A change of capability or bill is enough.
        parts[#parts+1]=action.."/"..(row.uses==0 and "missing" or "low")
    end
    table.sort(parts)
    plan.signature=table.concat(parts,";")
    if h.resourceSignature~=plan.signature then
        h.resourceSignature=plan.signature
        require("robot/resource_outcome").Deficits(h,plan,raw,held)
        settlement.Forget(h)
        require("wicker_observe_spread").Forget(h,"resources")
    end
end

return Runtime
