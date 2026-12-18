-- Native mining has a random outcome. Only spend the hit budget here.
-- The working event and newly observed loot are the sole production receipt.
local Proposal=require("robot/proposal")
local HTN=require("robot/htn")
local Rule=require("robot/rule")
local T=require("robot/transition")
local Stone={}

function Stone.Limit(total,extra,gap,loose,rolls,pantry,batch)
    if batch then
        if not pantry.active then
            gap=math.min(gap,require("wicker_stone_pantry").Budget(total,extra))
        end
        return math.min(gap,pantry.stack,total)
    end
    return math.min(gap-loose,rolls or math.huge,total)
end

function Stone.Choose(h,s,action,rows,limit)
    if #rows==0 then return end
    local scene=Proposal.Scene(h,s)
    local goal={source="local",reason="stone fruit",exit="observed change in pile or pack"}
    local tree=HTN.New(goal,T.Start({["actor:allowance"]=limit}),{["flag:handled"]=1},scene.world.reserved)
    local committed
    for _,row in ipairs(rows) do
        if action=="MINE" and row.entity==h.stonePile and row.units<=limit then committed=row end
    end
    local seen={}
    for i,row in ipairs(rows) do
        if not committed or row==committed then
            local v=row.entity
            local id=(v.GUID or i).."/"..row.units
            if not seen[id] then
                seen[id]=true
                local source="source:pile/"..id
                tree.state.q[source]=row.units
                local distance=action=="DROP" and 0 or math.sqrt(h.actor:GetDistanceSqToInst(v))
                local bill={[source]=row.units}
                if limit then bill["actor:allowance"]=row.units end
                tree:Add(Rule.New(action.."/"..id,action=="FETCH" and "rock_avocado_fruit" or v.prefab,action,{
                    seconds=1+distance/math.max(1,scene.speed),consume=bill,produce=tree.goal,
                    penalty=(action=="FETCH" or action=="DROP") and (limit-row.units)*2 or 0,
                    verify=goal.exit}),row)
            end
        end
    end
    local selected,report=Proposal.Solve(h,scene,"stone/"..action,tree)
    if selected then selected.plan=report end
    return selected,report.status
end
-- Different verbs compete for the same next verified milestone. Never
-- predict flesh from a random roll or charge a second hit before observation.
function Stone.Strategy(h,s,plans,exact)
    local verbs={mine="MINE",pickup="PICKUP",take="PICKUP",drop="DROP",fetch="FETCH",
        salt="RUMMAGE",move_raw="FETCH",pick="PICK",store="PICKUP"}
    local handling={mine=2,take=5,drop=3,fetch=6,pick=5,store=10,move_raw=1}
    local options={}
    local ready,existing,more=false,false,false
    for _,p in ipairs(plans) do
        if p.stage=="salt" and p.urgency>=78 then ready=true end
        if p.stage=="move_raw" then existing=true end
        if p.batch and (p.stage=="mine" or p.stage=="fetch" or p.stage=="drop") then more=true end
    end
    for _,p in ipairs(plans) do
        local v=p.entity
        if exact and exact.stage==p.stage and exact.entity==v and exact.batch==p.batch and exact.lot==p.lot then return p end
        local penalty=(handling[p.stage] or 0)+math.max(0,78-p.urgency)*.45
        if p.stage=="mine" and v==h.stonePile then penalty=0 end
        if not ready and more and p.stage=="salt" then penalty=penalty+18 end
        if ready and p.stage~="salt" or not ready and existing and p.stage~="move_raw" then penalty=penalty+12 end
        if p.stage=="drop" or p.stage=="fetch" then penalty=penalty+math.max(0,p.limit-p.count)*.5 end
        local id=p.stage.."/"..v.GUID.."/"..tostring(p.count or 1)..(p.lot and "/"..p.lot.GUID or "")
        local units=p.stage=="mine" and p.hits or p.count or 1
        local fact="source:stone/"..id
        local row={id=id,kind=p.stage,plan=p,action=verbs[p.stage],entity=v,
            penalty=penalty,facts={[fact]=units},consume={[fact]=units},verify=p.reason}
        if p.stage=="mine" then
            row.facts["actor:allowance"]=p.limit
            row.consume["actor:allowance"]=p.hits
        elseif p.stage=="drop" then row.distance=0 end
        options[#options+1]=row
    end
    if exact then return end
    local row,status,report=require("robot/methods").Select(h,s,"stone_processing",options,
        h.origin or {source="local",reason="stone fruit",exit="pile or pantry change confirmed"},false)
    if row then row.plan.decision=report;return row.plan end
    return nil,status
end
return Stone
