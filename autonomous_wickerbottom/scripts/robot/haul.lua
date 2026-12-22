-- One transfer per receipt. The accessible surplus, item identity and
-- admissible destination come from the storage adapter on this pass.
local HTN=require("robot/htn")
local Rule=require("robot/rule")
local T=require("robot/transition")
local Proposal=require("robot/proposal")
local Haul={}

local function choose(h,s,key,tree)
    local step,report=Proposal.Solve(h,s,key,tree)
    if step then h.proposal=report end
    return step,report.status
end
-- Cold-chain class is a preservation constraint. Within the class
-- grouping is a finite preference, so travel and repeated failures matter.
function Haul.Preference(row)
    return (row.stack>0 and 0 or row.same>0 and 2 or row.kin>0 and 3 or 4)
        +math.min(8,(row.handling or 0)*.25)+1/row.count
end
function Haul.Destination(h,s,item,rows)
    local choices,rank={},-1
    for _,r in ipairs(rows) do rank=math.max(rank,r.rank) end
    for _,r in ipairs(rows) do
        if r.rank==rank then
            choices[#choices+1]={kind="put",action="RUMMAGE",entity=r.entity,slot=r,
                penalty=Haul.Preference(r),verify="stock increased in selected container"}
        end
    end
    local selected=require("robot/methods").Select(h,s,"store_"..item.prefab,choices,nil,false)
    return selected and selected.slot
end
function Haul.Store(h,s,rows)
    local state=T.Project(s.world,s,{})
    local origin=h.origin or {source="local",reason="pack surplus",exit="deposit confirmed"}
    local tree=HTN.New(origin,state,{["flag:stored"]=1},s.world.reserved)
    local top=0
    for _,p in ipairs(rows) do top=math.max(top,p.priority) end
    for _,p in ipairs(rows) do
        local v,item=p.entity,p.item
        if p.priority==top and item:IsValid() and v:IsValid() then
            local id=item.GUID.."/"..v.GUID
            local pack,room="source:pack/"..item.GUID,"facility:room/"..id
            state.q[pack],state.q[room]=p.count,p.count
            tree:Add(Rule.New("put/"..id,v.prefab,"RUMMAGE",{consume={[pack]=p.count,[room]=p.count},
                produce={["store:"..item.prefab]=p.count,["flag:stored"]=1},release=p.freesSlot and 1 or 0,
                seconds=2+p.distance/math.max(s.speed,1),penalty=(p.freesSlot and 0 or 1)+(p.preference or 0),
                verify="matched decrease in pack and increase in chosen store"}),p)
        end
    end
    return choose(h,s,"deposit",tree)
end

function Haul.Preserve(h,s,rows)
    local state=T.Project(s.world,s,{})
    local origin=h.origin or {source="local",reason="perishable food",exit="salted or chilled"}
    local tree=HTN.New(origin,state,{["flag:preserved"]=1},s.world.reserved)
    local exposed=false
    for _,r in ipairs(rows) do exposed=exposed or r.exposed end
    for _,p in ipairs(rows) do
        if not exposed or p.exposed then
            local dest=p.destination
            local id=p.item.GUID.."/"..dest.GUID
            local source,pack,room="source:pantry/"..id,"bag:"..p.name,"facility:room/"..id
            state.q[source],state.q[room]=p.take,p.count
            local first=math.sqrt(h.actor:GetDistanceSqToInst(p.entity))/math.max(s.speed,1)
            tree:Route(id,{
                {rule=Rule.New("withdraw/"..id,p.name,"FETCH",{consume={[source]=p.take},
                    produce={[pack]=p.take},seconds=1+first,penalty=8*p.freshness,
                    verify="source loss and new unreserved units in inventory"}),step=p},
                {rule=Rule.New("cool/"..id,dest.prefab,"RUMMAGE",{consume={[pack]=p.count,[room]=p.count},
                    seconds=1+math.max(0,p.cost-first),produce=tree.goal,
                    verify="credit only the moved units or reroute on reservation change"}),step={entity=dest}}
            })
        end
    end
    T.Stacks(state,s.world,tree.rules)
    return choose(h,s,"preservation",tree)
end
return Haul
