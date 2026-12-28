-- Resolve one physical source, preparation and recovery method together.
-- WAIT, PICK, EQUIP and EAT have distinct receipts. A projected serving
-- is discarded on the next census unless cooking actually yielded it.
local HTN=require("robot/htn")
local Rule=require("robot/rule")
local T=require("robot/transition")
local Proposal=require("robot/proposal")
local Recovery={}
local take={pickup="PICKUP",material="PICKUP",fetch="FETCH",craft="BUILD"}
local function method(h,s,tree,p)
    local item,fire,kind=p.entity,p.fire,p.kind
    if not item:IsValid() or fire and not fire:IsValid() then return end
    local name=p.name or item.prefab
    local id=kind.."/"..name.."/"..item.GUID.."/"..(fire and fire.GUID or "-")
    local q,edges=tree.state.q,{}
    local function edge(verb,subject,target,seconds,use,output,verify,penalty)
        local key=verb.."/"..id
        edges[#edges+1]={rule=Rule.New(key,subject,verb,{seconds=seconds,consume=use,produce=output,
            penalty=penalty,verify=verify}),step={entity=target,row=p}}
    end
    local supply="source:"..id
    q[supply]=1
    local travel=(p.distance or 0)/math.max(1,s.speed)
    if fire then
        local raw=p.product and item.prefab or "green_cap"
        local cooked=p.product or "green_cap_cooked"
        local input="bag:"..raw.."/"..id
        local output="bag:"..cooked.."/"..id
        local heat="facility:heat/"..id
        if kind=="fuel_cap" then
            edge("ADDFUEL",fire.prefab,fire,2,nil,{[heat]=1},"fire gained usable seconds")
        else q[heat]=1 end
        if p.source=="fetch" or p.source=="pick" then
            local fetch=p.source=="fetch"
            edge(fetch and "FETCH" or "PICK",fetch and raw or item.prefab,
                fetch and item.components.inventoryitem.owner or item,2+travel,{[supply]=1},{[input]=1},
                "unreserved green cap in pack")
        else q[input]=1 end
        edge("COOK",fire.prefab,fire,math.max(2,(p.eta or 2)-travel),{[input]=1,[heat]=1},{[output]=1},
            "raw decreased and edible cooked product increased",p.fresh)
        edge("EAT",cooked,nil,1,{[output]=1},tree.goal,"edible consumed, recheck requested stat",p.penalty)
    elseif kind=="pick" then
        edge("PICK",item.prefab,item,2+travel,{[supply]=1},tree.goal,"wild flower picked and sanity increased",4)
    else
        local gear="tool:"..id
        if take[kind] then
            local target=kind=="fetch" and item.components.inventoryitem.owner or item
            edge(take[kind],name,target,(p.eta or 2)+travel,{[supply]=1},{[gear]=1},"gear now available in pack")
        else q[gear]=1 end
        edge("EQUIP",name,nil,1,{[gear]=1},tree.goal,"slot changed and dapperness improved",p.penalty)
    end
    if not tree.byID[edges[1].rule.id] then tree:Route(id,edges) end
end

function Recovery.Choose(h,s,key,rows)
    if #rows==0 then return end
    local tree=HTN.New(h.origin or {source="survival",reason=key,exit="recovery confirmed"},
        T.Project(s.world,s,{}),{["flag:recovery"]=1},s.world.reserved)
    local best=0
    for _,p in ipairs(rows) do best=math.max(best,p.gain or 0) end
    for _,p in ipairs(rows) do
        if p.gain and best>0 then p.penalty=6*(1-p.gain/best) end
        method(h,s,tree,p)
    end
    local step,report=Proposal.Solve(h,s,key,tree)
    if step then h.proposal=report end
    return step and step.row,report.status
end
function Recovery.Treatment(h,s,rows)
    local state=T.Project(s.world,s,{})
    local tree=HTN.New(h.origin,state,{["flag:treated"]=1},s.world.reserved)
    local max=0
    for _,p in ipairs(rows) do max=math.max(max,p.gain) end
    for _,p in ipairs(rows) do
        local id=p.name.."/"..tostring(p.item and p.item.GUID or "new")
        local dose="tool:dose/"..id
        local edges={}
        if p.held then state.q[dose]=1
        else
            local source="source:"..id
            state.q[source]=1
            edges[1]={rule=Rule.New("prepare/"..id,p.name,p.kind=="fetch" and "FETCH" or "BUILD",
                {seconds=(p.kind=="fetch" and 2 or 4)+p.distance/math.max(1,s.speed),
                consume={[source]=1},produce={[dose]=1},verify="available treatment in inventory"}),
                step={entity=p.entity,row=p}}
        end
        edges[#edges+1]={rule=Rule.New("apply/"..id,p.name,"HEAL",{consume={[dose]=1},seconds=1,
            produce=tree.goal,penalty=math.max(0,max-p.gain)+p.waste*.05,
            verify="medicine consumed and observed healing or active salve"}),step={row=p}}
        tree:Route(id,edges)
    end
    local step,report=Proposal.Solve(h,s,"treatment",tree)
    if step then h.proposal=report end
    return step and step.row,report.status
end
return Recovery
