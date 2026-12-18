-- Expand each validated bill independently. Quantity checks in the recipe
-- adapter include character ingredients, reserves, unlocks and product aliases.
-- GOAP chooses a feasible bill and the order of its withdrawals. No builder
-- calls or permission requests run during expansion.
local T=require("robot/transition")
local HTN=require("robot/htn")
local Rule=require("robot/rule")
local Proposal=require("robot/proposal")
local Fabrication={}

local function sorted(t)
    local keys={}
    for k in pairs(t) do keys[#keys+1]=k end
    table.sort(keys)
    return keys
end

-- Revalidate the selected first operation against a fresh bill, including
-- alternative recipes. Do not run a second search from an action.validfn.
function Fabrication.Matches(want,line,held)
    if line.recipe~=want.recipe then return end
    if want.kind=="fetch" then
        local n=line.cost[want.prefab] or line.tools[want.prefab]
        if n and n>(held[want.prefab] or 0) then return want end
        return
    end
    for _,t in ipairs({line.cost,line.tools}) do
        for k,n in pairs(t) do if (held[k] or 0)<n then return end end
    end
    if not line.station then return {kind="craft",recipe=line.recipe} end
    for _,v in ipairs(line.stations) do
        if v==want.station then return want end
    end
end

local function expand(h,s,tree,bill,i,held,shelves)
    local bag={}
    for k,n in pairs(held) do bag[k]=n end
    local at="actor:builder"
    for j,line in ipairs(bill) do
        local recipe=line.recipe
        for run=1,line.runs do
            local id=i.."/"..j.."/"..run.."/"..recipe.name
            local use,need={[at]=1},{}
            local step={kind="craft",recipe=recipe}
            for _,materials in ipairs({line.cost,line.tools}) do
                for _,name in ipairs(sorted(materials)) do
                    local n=materials[name]
                    local missing=n-(bag[name] or 0)
                    local item="bag:"..name
                    if missing>0 then
                        local store="store:"..name
                        local _,raw=h.actor.components.inventory:Has(name,n)
                        local fetch={kind="fetch",recipe=recipe,prefab=name,total=raw+missing}
                        local done="flag:withdrawn/"..id.."/"..name
                        if shelves and shelves[name] then
                            for _,copy in ipairs(shelves[name]) do
                                local point=copy.entity:GetPosition()
                                tree:Add(Rule.New("borrow/"..id.."/"..copy.book.GUID,name,"FETCH",{
                                    requires={[at]=1},consume={[store]=1},produce={[item]=1,[done]=1},
                                    once=done,seconds=2+h.actor:GetPosition():Dist(point)/math.max(1,s.speed),
                                    penalty=copy.uses,verify="selected base copy in pack and loan recorded"}),copy)
                            end
                        else
                        tree:Add(Rule.New("withdraw/"..id.."/"..name,name,"FETCH",{
                            requires={[at]=1},consume={[store]=missing},produce={[item]=missing,[done]=1},
                            once=done,seconds=2,moveFrom=store,verify="materials held and source decreased"}),fetch)
                        end
                        need[done]=1
                        bag[name]=n
                    end
                    if materials==line.cost then
                        use[item]=n
                        bag[name]=bag[name]-n
                    else need[item]=n end
                end
            end
            if line.station then
                local ready="site:prototyper/"..id
                for _,v in ipairs(line.stations) do
                    local pre={[at]=1}
                    for k,n in pairs(use) do pre[k]=n end
                    for k,n in pairs(need) do pre[k]=n end
                    tree:Add(Rule.New("walk/"..id.."/"..v.GUID,v.prefab,"WALKTO",{
                        requires=pre,produce={[ready]=1},once=ready,
                        seconds=1+h.actor:GetPosition():Dist(v:GetPosition())/math.max(1,s.speed),
                        verify="current prototyper grants the needed recipe"}),{kind="station",recipe=recipe,station=v,entity=v})
                end
                need[ready]=1
            end
            local product=recipe.product
            local final=j==#bill and run==line.runs
            at=final and "flag:built" or "actor:builder/"..id
            local made={[at]=1}
            if not recipe.placer and not recipe.manufactured then
                made["bag:"..product]=line.output
                bag[product]=(bag[product] or 0)+line.output
            end
            tree:Add(Rule.New("build/"..id,product,"BUILD",{seconds=2,consume=use,requires=need,
                produce=made,verify="native build event for this recipe and product"}),step)
        end
    end
end

function Fabrication.Choose(h,s,name,bills,counts,carried,shelves)
    local o=s.playerOrder
    local origin=h.origin or {source=o and "guide" or "local",order=o and o.id,reason=name,exit="product observed"}
    local q={["actor:builder"]=1}
    for k,n in pairs(counts) do
        local bag=math.min(math.max(0,n),carried[k] or 0)
        q["bag:"..k],q["store:"..k]=bag,math.max(0,n-bag)
    end
    local held={}
    for k in pairs(carried) do held[k]=q["bag:"..k] or 0 end
    local state=T.Project(s.world,s,q)
    local tree=HTN.New(origin,state,{["flag:built"]=1},s.world.reserved)
    local permission=require("wicker_craft_permission")
    local pending,expanded
    for i,bill in ipairs(bills) do
        local locked
        for _,line in ipairs(bill) do
            if permission.Waiting(h,line.recipe.product) then locked=true;break end
        end
        if locked then pending=true
        else
            expand(h,s,tree,bill,i,held,shelves)
            expanded=true
        end
    end
    -- The worker registers for the existing reply. Never ask a new question
    -- while searching or prefetch for an unavailable bill.
    if not expanded and pending then
        h.awaitCraft=TheWorld.components.wicker_survivor._craftQuestion
        return nil,"waiting"
    end
    T.Stacks(state,s.world,tree.rules)
    T.Restrict(state,tree.rules,tree.goal)
    local step,report=Proposal.Solve(h,s,"fabricate/"..name,tree)
    if step then h.proposal=report end
    return step,report.status
end
return Fabrication
