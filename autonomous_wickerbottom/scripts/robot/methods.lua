-- A method is a sequence of observed prerequisites ending at the next
-- verifiable milestone. Never retain native closures across search frames.
local HTN=require("robot/htn")
local Rule=require("robot/rule")
local T=require("robot/transition")
local Proposal=require("robot/proposal")
local Methods={}

function Methods.Select(h,context,key,options,origin,bind)
    if #options==0 then return nil,"unavailable" end
    local s=Proposal.Scene(h,context)
    local goal=origin or h.origin or {source="local",reason=key,exit="confirmed "..key}
    local tree=HTN.New(goal,T.Project(s.world,s,{}),{["flag:"..key]=1},s.world.reserved)
    local seen={}
    for _,row in ipairs(options) do
        local id=row.id or row.kind.."/"..tostring(row.entity and row.entity.GUID or row.name or "-")
        if not seen[id] then
            seen[id]=true
            local edges={}
            for k,n in pairs(row.facts or {}) do tree.state.q[k]=n end
            local route=row.steps or {row}
            for i,a in ipairs(route) do
                local v=a.entity
                local name=a.name or v and v.prefab or row.kind
                local p=a.point or v and v.GetPosition and v:GetPosition()
                local distance=a.distance
                if not distance and p and h.actor and h.actor.GetPosition then
                    local here=h.actor:GetPosition()
                    distance=math.sqrt((here.x-p.x)^2+(here.z-p.z)^2)
                end
                local last=i==#route
                local fields={consume=a.consume,requires=a.requires,slots=a.slots,release=a.release,
                    seconds=(a.seconds or 1)+(distance or 0)/math.max(1,s.speed or 1),
                    penalty=last and (row.penalty or 0) or 0,produce=last and tree.goal or a.produce,
                    verify=a.verify or row.verify or goal.exit}
                local rule=Rule.New(key.."/"..id.."/"..i,name,a.action,fields)
                edges[i]={rule=rule,step={point=p,choice=row}}
            end
            tree:Route(id,edges)
        end
    end
    local step,report=Proposal.Solve(h,s,key,tree)
    if bind~=false and step then h.proposal=report end
    return step and step.choice,report.status,report
end
return Methods
