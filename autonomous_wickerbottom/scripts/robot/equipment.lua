-- Equipment selection is separate from the live slot checks at submission.
-- A carried item, a loose item and one inside a container are different
-- sources. Never attribute the benefit of wearing an item to its pickup.
local HTN=require("robot/htn")
local Rule=require("robot/rule")
local T=require("robot/transition")
local Proposal=require("robot/proposal")
local Equipment={}
local verbs={craft="BUILD",pickup="PICKUP",fetch="FETCH",take="RUMMAGE"}

function Equipment.Choose(h,s,key,rows)
    local state=T.Project(s.world,s,{})
    local tree=HTN.New(h.origin or {source="survival",reason=key,exit="gear ready"},state,
        {["flag:ready"]=1},s.world.reserved)
    local goals,best={},{}
    for _,p in ipairs(rows) do
        local role=p.role or "ready"
        goals["flag:"..role]=1
        best[role]=math.max(best[role] or 0,p.value or 0)
    end
    if next(goals) then tree.goal=goals end
    for _,p in ipairs(rows) do
        local role=p.role or "ready"
        local goal={["flag:"..role]=1}
        local repair=p.kit or p.kind=="craft_kit"
        local item=repair and p.kit or p.item
        local name=p.name or item and item.prefab or "cane"
        local id=role.."/"..p.kind.."/"..tostring(item and item.GUID or name).."/"..tostring(p.item and p.item.GUID or "-")
        local kind=p.kind:gsub("_kit$","")
        local verb=verbs[kind]
        local carry=p.packKit or p.goal=="stone" or p.goal=="cover" or p.carry
        local gain=best[role]>0 and 12*(1-(p.value or 0)/best[role]) or 0
        local stock="source:gear/"..id
        local available="tool:gear/"..id
        local edges={}
        if verb then
            local v=p.box or p.entity
            if item and kind=="fetch" and item.components.inventoryitem then v=item.components.inventoryitem.owner end
            if kind=="pickup" then v=item end
            state.q[stock]=1
            local travel=v and math.sqrt(h.actor:GetDistanceSqToInst(v))/math.max(1,s.speed or 1) or 0
            edges[1]={rule=Rule.New("get/"..id,kind=="take" and v.prefab or name,verb,{
                seconds=(kind=="craft" and (p.eta or 4) or 2)+travel,consume={[stock]=1},slots=1,
                penalty=carry and gain or 0,produce=carry and goal or {[available]=1},
                verify="eligible item held after transfer or build"}),step={entity=v,candidate=p}}
        else state.q[available]=1 end
        if not carry then
            local use={[available]=1}
            if repair then
                local wear="tool:worn/"..p.item.GUID
                state.q[wear],use[wear]=1,1
            end
            edges[#edges+1]={rule=Rule.New("apply/"..id,repair and p.item.prefab or name,repair and "SEW" or "EQUIP",{
                seconds=1,consume=use,penalty=gain,produce=goal,
                verify=repair and "durability up and sewing charge spent" or "item in requested slot"}),
                step={candidate=p}}
        end
        if not tree.byID["get/"..id] and not tree.byID["apply/"..id] then
            if p.role then
                -- Independent slots may be prepared in either order. Each
                -- consumes a single opportunity, even across alternatives.
                local token="actor:slot/"..role
                state.q[token]=1
                edges[1].rule.consume[token]=1
                for _,edge in ipairs(edges) do tree:Add(edge.rule,edge.step) end
            else tree:Route(id,edges) end
        end
    end
    local step,report=Proposal.Solve(h,s,key,tree)
    if step then h.proposal=report end
    return step and step.candidate,report.status
end
return Equipment
