-- Both marked and autonomous plots use these methods. The field ledger
-- owns seasons, crop compatibility, connected rounds and seed assignments.
local Rule=require("robot/rule")
local HTN=require("robot/htn")
local T=require("robot/transition")
local Proposal=require("robot/proposal")
local Field={}

-- Only active, unsown positions commit seed. A change of worker, including
-- a safety interrupt, does not cancel a plot. A season or ledger change does.
function Field.SeedDemand(plans,season)
    local want={}
    for _,b in pairs(plans and plans.active or {}) do
        if (b.layoutSeason or b.season)==season then
            for _,slot in ipairs(b.slots or {}) do
                if slot.status=="planned" and slot.seed then
                    want[slot.seed]=(want[slot.seed] or 0)+1
                end
            end
        end
    end
    return want
end
local action={harvest="PICK",tend="INTERACT_WITH",clean="DIG",water="POUR_WATER_GROUNDTILE",sow="PLANTSOIL",
    fertilize="FERTILIZE",unload="RUMMAGE",open_giant="HAMMER",collect_giant="PICKUP"}
local function at(p) return string.format("%.2f,%.2f",p.x,p.z) end
local function location(row)
    return row.point or row.tile or row.entity and row.entity:GetPosition()
end
local function complete(h,s,key,tree,selectLast)
    T.Restrict(tree.state,tree.rules,tree.goal)
    local step,report,plan=Proposal.Solve(h,s,key,tree)
    if step then
        local leaf=tree.steps[plan.path[#plan.path]]
        if selectLast then step=leaf
        elseif step.kind=="fetch" then step.site=leaf.site end
    end
    if step and key=="field" then s.fieldPlan=report
    elseif step then h.proposal=report end
    return step,plan.status
end

-- Scheduling constraints, in descending order: committed trip/round,
-- expiring stage, sowing and feeding the soil, gathering fertilizer. Costs only compare
-- sites still eligible inside the selected group.
local function group(t)
    if t.waterTrip then return 10 end
    if t.processing then return t.action=="collect_giant" and 9 or 8 end
    -- Grown bindweed shuts every crop around it, ripe or rotten.
    if t.action=="clean" and t.guard then return 7.5 end
    local score=t.continuing and 4 or 0
    if t.deadlineDue then return score+3 end
    if t.action=="fertilizer_supply" then return -1 end
    if t.action=="fertilize" or t.action=="sow" or t.action=="seed_supply" or t.action=="harvest" or t.processing then return score+2 end
    return score+1
end

function Field.Select(h,s,rows,order)
    local state=T.FromWorld(s.world,s)
    local top
    for _,r in ipairs(rows) do
        if (not r.entity or r.entity:IsValid()) and (not top or group(r)>top) then top=group(r) end
    end
    local origin=order and s.provenance(s,"player_order",order,order.kind)
        or {source="local",reason="cultivated plot",exit="plot serviced"}
    local tree=HTN.New(origin,state,{["flag:serviced"]=1},s.world.reserved)
    local seen={}
    local function method(r)
        local p=location(r)
        if not p or r.entity and not r.entity:IsValid() then return end
        local kind=r.action
        local id=kind.."/"..at(p).."/"..tostring(r.entity and r.entity.GUID or r.plot or "-")
        if seen[id] then return end
        seen[id]=true
        local goal=order and origin or {source="local",reason=r.reason,exit=kind.." observed at "..at(p),quantity=1}
        local needed={}
        if r.lamp then
            local light="flag:lit/"..r.lamp.GUID
            if not tree.producers[light] then
                tree:Add(Rule.New("lamp/"..r.lamp.GUID,r.lamp.prefab,"EQUIP",{seconds=1,once=light,
                    produce={[light]=1},verify="route lighting equipped"}),r,goal)
            end
            needed[light]=1
        end
        local consume={}
        if r.supply then
            local source=r.supply.entity
            if not source or not source:IsValid() then return end
            local token="source:"..source.GUID
            local cargo="transit:"..id
            state.q[token]=1
            local verb=r.supply.kind=="material_pickup" and "PICKUP" or r.supply.kind=="material_harvest" and "HARVEST" or "PICK"
            tree:Add(Rule.New("supply/"..id,source.prefab,verb,{seconds=1,requires=needed,consume={[token]=1},
                produce={[cargo]=1},verify="actual seed or fertilizer received"}),r,goal)
            consume[cargo]=1
            kind=(kind=="fertilizer_supply" or kind=="fertilize") and "fertilize" or "sow"
        elseif r.material then
            local name=r.material
            if h:held(name) then state.q["bag:"..name]=1
            else
                state.q["store:"..name]=math.min(r.amount or 1,math.max(0,(s.world.store[name] or 0)))
                tree:Acquire(name,r.amount or 1,r)
            end
            consume["bag:"..name]=1
        end
        local verb=r.native or action[kind]
        if kind=="open_giant" then
            if r.carried then verb="DROP"
            else
                local info=require("robot/worksite").Observe(h,"HAMMER",r.entity,state)
                if not info then return end
                local tool,equipped=tree:Tool(info,r)
                consume[tool],needed[equipped]=1,1
            end
        end
        if not verb then return end
        local seconds=(r.eta or 2)+(r.distance or 0)/math.max(1,s.speed)
        local subject=r.entity and r.entity.prefab or kind
        local site="site:"..id
        state.q[site]=1
        consume[site]=1
        tree:Add(Rule.New("field/"..id,subject,verb,{seconds=seconds,requires=needed,consume=consume,
            produce={["flag:serviced"]=1},penalty=math.max(0,100-(r.urgency or 100)),
            verify=kind.." actual occupancy, crop or soil change"}),r,goal)
    end
    for _,r in ipairs(rows) do if group(r)==top then method(r) end end
    local choice,status=complete(h,s,order and "marked_field" or "field",tree,true)
    return choice,status
end

function Field.Dose(h,s,tile,rows)
    local state=T.Project(s.world,s,{})
    local tree=HTN.New(h.origin,state,{["flag:amended"]=1},s.world.reserved)
    local max=0
    for _,r in ipairs(rows) do max=math.max(max,r.gain) end
    for _,r in ipairs(rows) do
        local id=at(tile).."/"..r.item.GUID
        local edges={}
        local dose="tool:dose/"..id
        if r.held then state.q[dose]=r.uses
        else
            local source="source:"..id
            local box=r.item.components.inventoryitem.owner
            state.q[source]=r.uses
            edges[1]={rule=Rule.New("fetch/"..id,r.item.prefab,"FETCH",{consume={[source]=r.each},
                produce={[dose]=r.each},seconds=2+math.sqrt(h.actor:GetDistanceSqToInst(box))/math.max(1,s.speed),
                verify="unreserved fertilizer in pack"}),step={entity=box,row=r}}
        end
        edges[#edges+1]={rule=Rule.New("dose/"..id,r.item.prefab,"DEPLOY_TILEARRIVE",{
            seconds=2+h.actor:GetPosition():Dist(tile)/math.max(1,s.speed),consume={[dose]=1},
            penalty=(max-r.gain)*2+r.waste*.1,produce=tree.goal,
            verify="dose spent and at least one required soil nutrient increased"}),step={point=tile,row=r}}
        tree:Route(id,edges)
    end
    local step,status=complete(h,s,"soil_dose",tree)
    return step and step.row,status
end

function Field.Survey(h,s)
    if not s.world or not s.fieldOptions or #s.fieldOptions==0 or s.danger or s.retreat then return end
    if s.playerOrder or s.moveOrder or s.follow or s.standby or s.orderedCaveTrip then return end
    s.field=Field.Select(h,s,s.fieldOptions)
end

-- A disturbed mound needs clearing/tilling before planting. One seed
-- withdrawal serves every compatible slot, and is skipped when carried.
function Field.Till(h,s,rows,hoe,from,equipped)
    local state=T.Project(s.world,s,{})
    local tree=HTN.New(h.origin or {source="guide",reason="till",exit="no vacancies"},state,
        {["flag:tilled"]=1},s.world.reserved)
    local tool,held="tool:hoe","tool:equipped"
    if from=="held" then state.q[tool]=1
    elseif from then
        local verb=from=="store" and "FETCH" or from=="ground" and "PICKUP" or "BUILD"
        state.q["source:hoe"]=1
        tree:Add(Rule.New("obtain",hoe,verb,{seconds=2,consume={["source:hoe"]=1},
            produce={[tool]=1},verify="usable farmtiller held"}),{kind=from})
    end
    if equipped then state.q[held]=1
    elseif hoe then
        tree:Add(Rule.New("equip",hoe,"EQUIP",{seconds=1,consume={[tool]=1},
            produce={[held]=1},verify="usable farmtiller equipped"}),{kind="equip"})
    end
    for _,r in ipairs(rows) do
        local id=at(r.point)
        local place="site:vacancy/"..id
        local distance=h.actor:GetPosition():Dist(r.point)/math.max(1,s.speed)
        state.q[place]=1
        if r.clear then
            tree:Add(Rule.New("clear/"..id,"obstruction","PICKUP",{seconds=2+distance,
                consume={[place]=1},produce=tree.goal,verify="clear obstruction then recheck vacancy"}),r)
        elseif hoe then
            tree:Add(Rule.New("till/"..id,hoe,"TILL",{seconds=1+distance,requires={[held]=1},
                consume={[place]=1},produce=tree.goal,verify="new mound at ordered point"}),r)
        end
    end
    return complete(h,s,"till",tree,true)
end

function Field.Plant(h,s,order,rows,wanted)
    local state=T.FromWorld(s.world,s,h)
    local origin=order and s.provenance(s,"player_order",order,order.kind)
        or {source="local",reason="seasonal seed layout",exit="seedling observed",quantity=#rows}
    local tree=HTN.New(origin,state,{["flag:sown"]=1},s.world.reserved)
    local seen={}
    for _,r in ipairs(rows) do
        local p,name=r.point,r.name
        local key=name.."/"..at(p)
        local seed,stock="bag:"..name,"store:"..name
        local held=state.q[seed] or 0
        local n=math.min(wanted[name] or 1,held+(state.q[stock] or 0))
        if not seen[key] and n>0 then
            seen[key]=true
            local edges={}
            local function add(rule,kind)
                edges[#edges+1]={rule=rule,step={kind=kind,site=r,point=p,name=name,total=n,entity=r.hole}}
            end
            local bed="site:mound/"..at(p)
            local slot="site:open/"..at(p)
            if r.clear then
                local obstacle="site:blocked/"..at(p)
                state.q[obstacle]=1
                add(Rule.New("clear/"..key,"debris","PICKUP",{seconds=2,consume={[obstacle]=1},
                    produce={[slot]=1},verify="tile open for tilling"}),"clear")
            elseif r.hole then state.q[bed]=1 else state.q[slot]=1 end
            -- With one free slot, taking the seeds can evict the materials
            -- needed for a hoe. Make the mound first when planting at home.
            -- The plan still requires available, unreserved seeds.
            local tillFirst=not order and not r.hole and held<1 and s.packSlots==1
            local function till(source)
                add(Rule.New("till/"..key,"soil","TILL",{seconds=3,consume={[slot]=1},
                    requires={[source]=1},produce={[bed]=1},verify="new soil mound at exact point"}),"till")
            end
            if tillFirst then till(stock) end
            if held<1 then
                add(Rule.New("fetch/"..key,name,"FETCH",{seconds=2,consume={[stock]=n},
                    produce={[seed]=n},moveFrom=stock,verify="chosen seed count in pack"}),"fetch")
            end
            if not r.hole and not tillFirst then till(seed) end
            add(Rule.New("plant/"..key,r.hole and r.hole.prefab or "farm_soil","PLANTSOIL",{
                seconds=1+h.actor:GetPosition():Dist(p)/math.max(1,s.speed),
                penalty=r.preference or 0,consume={[bed]=1,[seed]=1},produce=tree.goal,
                verify="matching seedling at reserved point"}),"plant")
            tree:Route(key,edges)
        end
    end
    T.Stacks(state,s.world,tree.rules)
    local step,status=complete(h,s,"plant",tree)
    return step,status
end
-- The water observer rejects unsafe banks. Each remaining candidate
-- carries its own outward and return route. A dry can cannot water a plot.
function Field.Refill(h,s,can,tile,courses,deadline)
    local o=s.playerOrder
    local origin=o and o.kind=="water" and s.provenance(s,"player_order",o,o.kind)
        or {source="local",reason="soil moisture",exit="water spent on dry plot"}
    local state=T.Project(s.world,s,{})
    local tree=HTN.New(origin,state,{["flag:watered"]=1},s.world.reserved)
    local active="tool:wateringcan"
    local item=can.item
    if can.held then state.q[active]=1
    else
        local token="source:can/"..item.GUID
        state.q[token]=1
        tree:Add(Rule.New("can/"..item.GUID,item.prefab,can.ground and "PICKUP" or "FETCH",{
            seconds=2,consume={[token]=1},produce={[active]=1},verify="same can acquired"}),{entity=item})
    end
    local timely=false
    for _,c in ipairs(courses) do if c.seconds<=deadline then timely=true end end
    for _,c in ipairs(courses) do
        if not timely or c.seconds<=deadline then
            local id=tostring(c.source.GUID)
            local ready,atBank,water,home="flag:lit/"..id,"site:bank/"..id,"transit:water/"..id,"site:return/"..id
            local step={entity=c.source,course=c}
            if c.lamp then
                tree:Add(Rule.New("light/"..id,c.lamp.prefab,"EQUIP",{seconds=1,once=ready,
                    requires={[active]=1},produce={[ready]=1},verify="usable lamp worn"}),{entity=c.lamp})
            else state.q[ready]=1 end
            local leg=math.max(0,c.seconds-3)/2
            tree:Add(Rule.New("bank/"..id,c.source.prefab,"WALKTO",{
                requires={[ready]=1,[active]=1},once=atBank,produce={[atBank]=1},seconds=leg,
                penalty=math.max(0,(c.score or c.seconds)-c.seconds),verify="bank remains accessible"}),step)
            tree:Add(Rule.New("fill/"..id,c.source.prefab,"FILL",{seconds=2,
                consume={[atBank]=1},reuse={[active]=1},produce={[water]=1},verify="can uses increased"}),step)
            tree:Add(Rule.New("back/"..id,"plot","WALKTO",{seconds=leg,
                consume={[water]=1},produce={[home]=1},verify="can returned with water"}),{point=tile})
            tree:Add(Rule.New("pour/"..id,"soil","POUR_WATER_GROUNDTILE",{seconds=1,
                consume={[home]=1},reuse={[active]=1},produce={["flag:watered"]=1},
                verify="uses decreased and tile moisture changed"}),{point=tile,course=c})
        end
    end
    local choice,status=complete(h,s,"irrigate",tree,true)
    return choice and choice.course,status
end

return Field
