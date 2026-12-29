-- Forecast errands only after arbitration. Current exposure and an
-- imminent loss of light retain their direct, time-critical controllers.
local HTN=require("robot/htn")
local Rule=require("robot/rule")
local T=require("robot/transition")
local Proposal=require("robot/proposal")
local Prep={}
local summer={take="RUMMAGE",chill="RUMMAGE",swap="RUMMAGE",eat="EAT",sustain="ADDFUEL",
    ground_stone="DROP",recover_stone="PICKUP",cool_stone="WAIT",return_pit="WALKTO",camp="WALKTO",recover="WAIT"}
local function path(h,s,tree,row)
    local id,p=row.id or row.kind,row.plan
    local q,edges=tree.state.q,{}
    local input="source:available/"..id
    q[input]=1
    local function edge(verb,name,site,duration,receipt)
        local key=id.."/"..(#edges+1)
        local out="flag:prepared/"..key
        local cost=site and math.sqrt(h.actor:GetDistanceSqToInst(site))/math.max(1,s.speed) or 0
        edges[#edges+1]={rule=Rule.New(key,name,verb,{seconds=duration+cost,consume={[input]=1},
            produce={[out]=1},verify=receipt}),step={entity=site,row=row}}
        input=out
    end
    if id=="cover" or row.kind=="lamp" then
        local item=p.item
        if p.kind=="pickup" then edge("PICKUP",item.prefab,item,2,"picked up the unclaimed item")
        elseif p.kind~="equip" then edge("FETCH",item.prefab,item.components.inventoryitem.owner,2,"withdrawal confirmed") end
        if id=="cover" then edge("EQUIP",item.prefab,nil,1,"shade in requested slot") end
    elseif id=="summer" then
        local name=p.item and p.item.prefab or p.kind
        if p.kind=="pickup" then
            edge("PICKUP",name,p.item,2,"spare thermal stone recovered")
            edge("RUMMAGE",p.box.prefab,p.box,2,"spare stone in ice box")
        elseif p.kind=="stone_space" and p.start then
            edge("RUMMAGE","surplus",nil,2,"space for the cooled stone")
            edge("RUMMAGE",p.box.prefab,p.box,2,p.reason)
        elseif p.kind=="stage" or p.kind=="fire_stone" then
            edge("FETCH",name,p.item.components.inventoryitem.owner,2,"same stone withdrawn")
            if p.kind=="stage" then edge("RUMMAGE",p.box.prefab,p.box,2,"stone in ice box")
            else edge("WALKTO",p.box.prefab,p.box,2,"stone at cold fire") end
        else
            local action=summer[p.kind]
            if not action then return end
            edge(action,action=="RUMMAGE" and p.box.prefab or name,
                p.kind=="recover_stone" and p.item or p.box,2,p.reason)
        end
    elseif id=="kit" then
        if p.kind=="fetch" then edge("FETCH",p.prefab,nil,2,"kit material in pack") end
        local name=p.recipe and p.recipe.name or (TheWorld.state.issummer and "coldfire" or "campfire")
        edge("BUILD",name,nil,3,"fire buffered by builder")
    elseif id=="backup" and type(p)=="table" then
        edge(p.kind=="pickup" and "PICKUP" or "PICK",p.entity.prefab,p.entity,2,"torch ingredient in pack")
    else
        edge(row.verb,row.name,row.entity,row.verb=="BUILD" and 3 or 1,row.reason)
    end
    local final=edges[#edges].rule
    final.produce,final.penalty=tree.goal,row.penalty
    tree:Route(id,edges)
end

function Prep.Select(h,s,rows)
    if #rows==0 then return end
    local origin=h.origin or {source="survival",reason="prepare for trip",exit="shortfall reassessed"}
    local tree=HTN.New(origin,T.Project(s.world,s,{}),{["flag:prepared"]=1},s.world.reserved)
    for _,row in ipairs(rows) do path(h,s,tree,row) end
    local step,report=Proposal.Solve(h,s,"preparation",tree)
    if step then h.proposal=report end
    return step and step.row,report.status
end

function Prep.Fuel(h,s,fire,rows,budget)
    local tree=HTN.New(h.origin or {source="survival",reason="fuel",exit="fuel verified"},
        T.Project(s.world,s,{}),{["flag:fueled"]=1},s.world.reserved)
    local best=0
    for _,r in ipairs(rows) do best=math.max(best,r.value) end
    local need=type(budget)=="number" and math.max(1,budget) or best
    for _,r in ipairs(rows) do
        local item=r.item
        local id="fuel/"..fire.GUID.."/"..item.GUID
        local source,held="source:"..id,"tool:"..id
        local edges={}
        if r.store then
            local dist=math.sqrt(h.actor:GetDistanceSqToInst(r.store))
            tree.state.q[source]=1
            edges[1]={rule=Rule.New("take/"..id,item.prefab,"FETCH",{consume={[source]=1},produce={[held]=1},
                seconds=2+dist/math.max(1,s.speed),verify="spare fuel in pack"}),step={entity=r.store,row=r}}
        else tree.state.q[held]=1 end
        local waste=math.max(0,r.value-need)/need
        -- For a machine the cost of walking back depends on how much
        -- the selected stack can actually supply. Each native ADDFUEL
        -- still consumes and confirms only one item.
        local available=r.value
        if r.store and fire.prefab=="firesuppressor" and type(budget)=="number" then
            local stack=item.components.stackable
            local units=stack and stack:StackSize() or 1
            local space=h.actor.components.inventory:CanAcceptCount(item,units)
            available=r.value*math.max(1,math.min(units,space))
        end
        local deficit=math.max(0,need-available)/need
        local penalty=20*deficit+math.min(5,waste)+(item.prefab=="glommerfuel" and 30 or 0)
        edges[#edges+1]={rule=Rule.New(id,fire.prefab,item:GetIsWet() and "ADDWETFUEL" or "ADDFUEL",
            {consume={[held]=1},produce=tree.goal,seconds=2,penalty=penalty,verify="actual fuel increased"}),
            step={entity=fire,row=r}}
        tree:Route(id,edges)
    end
    local step,report=Proposal.Solve(h,s,"fuel",tree)
    if step then h.proposal=report end
    return step and step.row,report.status
end
return Prep
