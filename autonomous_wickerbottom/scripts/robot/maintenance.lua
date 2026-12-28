-- These observations are independent tasks. Never let distance to a
-- different task influence which service is admitted by the arbiter.
local HTN=require("robot/htn")
local Proposal=require("robot/proposal")
local Rule=require("robot/rule")
local T=require("robot/transition")
local Maintenance={}

local function choose(h,s,id,field,verb,rows)
    if not rows then return end
    s[field.."Plan"]=nil
    if #rows==0 then s[field]=nil;return end
    local root=s.provenance(s,id,rows[1],field)
    if not root then s[field]=nil;return end
    local state=T.FromWorld(s.world,s,h)
    local tree=HTN.New(root,state,{["flag:serviced"]=1},s.world.reserved)
    local seen={}
    for _,row in ipairs(rows) do
        local v=row.entity or row.target
        local key=v.GUID.."/"..(row.kind or id)
        if v:IsValid() and not seen[key] then
            seen[key]=true
            local action=verb
            local time=1+math.sqrt(h.actor:GetDistanceSqToInst(v))/math.max(1,s.speed)
            local site="site:"..v.GUID
            local consume={[site]=1}
            local penalty=0
            if id=="fertilize_transplant" then
                local item=row.item
                tree:Acquire(item,1,{entity=v})
                consume["bag:"..item]=1
                row.held=(state.q["bag:"..item] or 0)>0
            elseif id=="flingomatic" then
                action=row.kind=="smother" and "SMOTHER" or row.kind=="douse" and "POUR_WATER" or row.kind=="fuel" and "ADDFUEL" or row.kind=="off" and "TURNOFF" or "TURNON"
                penalty=row.kind=="fuel" and v.components.fueled:GetPercent()*12 or 0
            end
            state.q[site]=1
            tree:Add(Rule.New(action.."/"..v.GUID,v.prefab,action,{seconds=time,consume=consume,
                penalty=penalty,produce=tree.goal,verify=root.exit}),{entity=v,row=row})
        end
    end
    T.Restrict(state,tree.rules,tree.goal)
    T.Stacks(state,s.world,tree.rules)
    local step,report,plan=Proposal.Solve(h,s,id,tree)
    s[field]=step and tree.steps[plan.path[#plan.path]].row
    s[field.."Plan"]=step and report
end

function Maintenance.Survey(h,s)
    if not s.world then return end
    choose(h,s,"recover_pot","partialPot","RUMMAGE",s.partialOptions)
    choose(h,s,"recover_stolen","stolen","PICKUP",s.stolenOptions)
    choose(h,s,"flingomatic","flingomatic",nil,s.flingerOptions)
    local transplant=s.resources and s.resources.kind=="feed_transplant"
    choose(h,s,"fertilize_transplant","transplantFeed","FERTILIZE",s.transplantOptions)
    if transplant then s.resources=nil end
end
return Maintenance
