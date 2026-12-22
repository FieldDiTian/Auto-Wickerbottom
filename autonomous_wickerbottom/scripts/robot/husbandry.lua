local HTN=require("robot/htn")
local Rule=require("robot/rule")
local T=require("robot/transition")
local Proposal=require("robot/proposal")
local Animal={}
local verbs={brush="BRUSH",snack="GIVE",saddle="SADDLE",mount="MOUNT",meal="GIVE"}
local sources={fetch="FETCH",pickup="PICKUP",craft="BUILD"}

local function service(h,s,rows,penFor,feeding)
    local goal=s.playerOrder and s.provenance(s,"player_order",s.playerOrder,s.playerOrder.kind) or {source="local",reason=feeding and "training meal" or "domestication",exit="animal receipt"}
    local state=T.Project(s.world,s,{})
    local tree=HTN.New(goal,state,{["flag:serviced"]=1},s.world.reserved)
    for _,p in ipairs(rows) do
        local cow=p.entity
        local kind=feeding and "meal" or p.kind
        local id=kind.."/"..cow.GUID
        local pen,blocked=penFor(cow)
        if not blocked and cow:IsValid() and h:available(cow) then
            local edges={}
            local function edge(r,where) edges[#edges+1]={rule=r,step={point=where,candidate=p}} end
            local use,requirement={},{}
            if kind~="mount" then
                local name=feeding and "beefalofeed" or p.name or "brush"
                local tool="tool:"..name
                local action=sources[p.method]
                if action then
                    local source="source:"..id
                    local from=p.item and (p.method=="pickup" and p.item or p.item.components.inventoryitem.owner)
                    state.q[source]=1
                    edge(Rule.New("obtain/"..id,name,action,{consume={[source]=1},produce={[tool]=1},slots=1,
                        seconds=(from and math.sqrt(h.actor:GetDistanceSqToInst(from))/math.max(1,s.speed) or 4)+1,
                        verify="same usable item received"}),from and from:GetPosition())
                elseif feeding and not h:held(name) then
                    -- A cow is still a candidate when the feed must be cooked.
                    -- Select the recipient before expanding her ingredient bill.
                    local demand="site:hungry/"..cow.GUID
                    state.q[demand]=1
                    requirement[demand]=1
                else state.q[tool]=1 end
                if not feeding or h:held(name) then use[tool]=1 end
            end
            if pen and (not feeding or h:held("beefalofeed")) then
                local gate=pen.gate
                if not gate._isopen:value() then
                    edge(Rule.New("gate/"..id,gate.prefab,"ACTIVATE",{seconds=2,verify="gate opened by resident"}),gate:GetPosition())
                end
                edge(Rule.New("enter/"..id,gate.prefab,"WALKTO",{seconds=1,verify="inside enclosure"}),pen.entry)
            end
            local penalty=feeding and 15*p.hunger/math.max(.01,p.threshold or .2) or kind=="brush" and 0 or 15
            local need=feeding and not h:held("beefalofeed")
            edge(Rule.New("care/"..id,cow.prefab,need and "OBSERVE" or verbs[kind],{seconds=1+p.distance/math.max(1,s.speed),
                consume=use,requires=requirement,produce=tree.goal,penalty=penalty,
                verify=need and "training meal due" or "cow hunger, trainer, saddle or rider changed"}),cow:GetPosition())
            tree:Route(id,edges)
        end
    end
    local first,report=Proposal.Solve(h,s,feeding and "training_meal" or "domestication",tree)
    return first and first.candidate,report
end

-- A pending close remains an obligation even after the animal has eaten.
-- Reprice the walk from the actual refuge after every interruption.
function Animal.Close(h,s,access)
    local gate,exit=h.openGate,h.exitPoint
    s.gateTarget,s.gatePlan=nil,nil
    if not s.pen or not gate or not exit or not gate:IsValid() or not gate._isopen:value() then return end
    local distance=h.actor:GetPosition():Dist(exit)
    local walking=distance>1.5
    local state=T.Project(s.world,s,{})
    local goal=s.provenance(s,"close_pen",nil,"gate opened by bot")
    local tree=HTN.New(goal,state,{["flag:closed"]=1},s.world.reserved)
    local edges={}
    if not walking or not TheWorld.state.isnight or access(h.actor,nil,exit) then
        if walking then
            edges[#edges+1]={rule=Rule.New("exit/"..gate.GUID,gate.prefab,"WALKTO",
                {seconds=distance/math.max(s.speed,1),verify="at the recorded outside point"}),step={point=exit}}
        end
        edges[#edges+1]={rule=Rule.New("close/"..gate.GUID,gate.prefab,"ACTIVATE",
            {seconds=1,produce=tree.goal,verify="gate is closed"}),step={entity=gate}}
        tree:Route("close/"..gate.GUID,edges)
    end
    s.gateTarget,s.gatePlan=Proposal.Solve(h,s,"close_pen",tree)
    if s.gateTarget then s.gateTarget.distance=distance end
end

function Animal.Survey(h,s)
    if not s.world or s.playerOrder and s.playerOrder.kind~="beefalo" or s.moveOrder or s.follow or s.standby or s.orderedCaveTrip then return end
    if s.pen then Animal.Close(h,s,require("wicker_dark").WorkAccess) end
    local Pen=require("wicker_beefalo_pen")
    local function entrance(cow)
        local pen,blocked=Pen.Find(h,cow)
        if blocked or pen and not Pen.Safe(h,pen) then return nil,true end
        if pen and not Pen.Inside(h,pen) then return pen end
    end
    if s.cow and s.cowOptions then s.cow,s.feedPlan=service(h,s,s.cowOptions,entrance,true) end
    if s.beefaloCare and s.careOptions then s.beefaloCare,s.carePlan=service(h,s,s.careOptions,entrance,false) end
end

-- Only a witnessed single-output recipe may supply this branch. A partially
-- gathered batch is a separate subgoal when the pantry cannot cover it.
function Animal.Feed(h,s,cow,pots,available,materials)
    local state=T.FromWorld(s.world,s,h)
    state.q["ground:beefalofeed"],state.q["ground:twigs"]=nil,nil
    local food="bag:beefalofeed"
    local tree=HTN.New(h.origin or {source="local",reason="feed",exit="hunger increased"},state,
        {["flag:fed"]=1},s.world.reserved)
    local function serve(key)
        return {rule=Rule.New("feed/"..key,cow.prefab,"GIVE",{consume={[food]=1},produce=tree.goal,
            seconds=1,verify="one feed spent and target hunger increased"}),step={kind="give",entity=cow}}
    end
    if available("beefalofeed")>0 then
        tree:Acquire("beefalofeed",1,{kind="meal"})
        local give=serve(cow.GUID)
        tree:Add(give.rule,give.step)
    else
        local pending=false
        for _,row in ipairs(pots) do if row.pending then pending=true end end
        if not pending and available("twigs")<4 then
            tree.goal={["flag:twigs"]=1}
            for _,r in ipairs(materials) do
                local v=r.entity
                local key="source:twigs/"..v.GUID
                state.q[key]=1
                local action=r.kind=="material_work" and r.action or r.kind=="material_pickup" and "PICKUP"
                    or r.kind=="material_harvest" and "HARVEST" or "PICK"
                tree:Add(Rule.New("twigs/"..v.GUID,v.prefab,action,{seconds=2+math.sqrt(h.actor:GetDistanceSqToInst(v))/math.max(1,s.speed),
                    consume={[key]=1},produce=tree.goal,verify="actual twig gain or work progress"}),{kind="material",entity=v,source=r})
            end
        else
            -- One hungry resident needs one serving. Each competing route
            -- can withdraw only the deficit and use only its own cooker.
            local carried=state.q["bag:twigs"] or 0
            for _,row in ipairs(pots) do
                if row.pending or not pending then
                    local v,edges=row.entity,{}
                    local id=tostring(v.GUID)
                    local travel=math.sqrt(h.actor:GetDistanceSqToInst(v))/math.max(1,s.speed)
                    local raw,done="transit:pot/"..id,"pot:feed/"..id
                    local function edge(kind,action,fields)
                        edges[#edges+1]={rule=Rule.New(kind.."/"..id,v.prefab,action,fields),step={kind=kind,entity=v}}
                    end
                    if row.pending then
                        state.q[row.ready and done or raw]=1
                    else
                        if carried<4 then
                            local n=4-carried
                            edges[#edges+1]={rule=Rule.New("take/"..id,"twigs","FETCH",{
                                consume={["store:twigs"]=n},produce={["bag:twigs"]=n},seconds=2,
                                slots=carried==0 and 1 or nil,moveFrom="store:twigs",
                                verify="remaining twigs in pack"}),step={kind="twigs"}}
                        end
                        -- Forecast the full cook duration only once. After starting,
                        -- reobserve the native stewer before waiting or collecting.
                        edge("cook","COOK",{consume={["bag:twigs"]=4},produce={[done]=1},seconds=2+row.wait,
                            verify="four twigs consumed and feed started"})
                    end
                    if row.pending and not row.ready then
                        edge("wait","WAIT",{consume={[raw]=1},produce={[done]=1},seconds=row.wait})
                    end
                    edge("harvest","HARVEST",{consume={[done]=1},produce={[food]=1},seconds=1+travel,
                        verify="same pot yielded feed"})
                    edges[#edges+1]=serve(cow.GUID.."/"..id)
                    tree:Route("feed/"..id,edges)
                end
            end
        end
    end
    T.Restrict(state,tree.rules,tree.goal)
    T.Stacks(state,s.world,tree.rules)
    local first,report=Proposal.Solve(h,s,"feed",tree)
    if first then h.proposal=report end
    return first,report.status
end
return Animal
