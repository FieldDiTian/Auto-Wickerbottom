local HTN=require("robot/htn")
local Rule=require("robot/rule")
local T=require("robot/transition")
local Proposal=require("robot/proposal")
local Exchange={}

-- The GIVE receipt only proves that the input left the pack. This graph
-- starts at the later observation of a net increase around the trader.
function Exchange.Payout(h,s,trip,product,items,increase)
    local origin={source=trip.forFood and "survival" or "local",reason=trip.id,
        exit="output gained in pack",quantity=trip.expected-trip.received}
    local cargo="bag:"..product
    local state=T.Project(s.world,s,{})
    local tree=HTN.New(origin,state,{[cargo]=1},s.world.reserved)
    for _,v in ipairs(items) do
        if v:IsValid() and h:available(v) and v.components.inventoryitem.canbepickedup~=false then
            local drop="ground:"..product.."/"..v.GUID
            local n=math.min(origin.quantity,increase,v.components.stackable and v.components.stackable:StackSize() or 1)
            if n>0 then
                state.q[drop]=n
                tree:Add(Rule.New("payout/"..v.GUID,product,"PICKUP",{
                    seconds=1+math.sqrt(h.actor:GetDistanceSqToInst(v))/math.max(1,s.speed),
                    consume={[drop]=n},produce={[cargo]=n},verify="receipt limited by net new ground units"}),
                    {entity=v})
            end
        end
    end
    local chosen,report,plan=Proposal.Solve(h,s,"payout",tree)
    if chosen then h.proposal=report;return chosen.entity end
    return nil,plan.status
end

local function scout(tree,list)
    local best=0
    for _,p in ipairs(list) do best=math.max(best,p.target.hint) end
    for _,p in ipairs(list) do
        local id=p.target.from.."/"..p.target.dir
        local here="site:frontier/"..id
        local time=p.roundTrip/2
        tree:Route(id,{
            {rule=Rule.New("survey/"..id,"king_route","WALKTO",{seconds=time,daylight=true,
                penalty=best-p.target.hint,produce={[here]=1},verify="waypoint reached, inspect for village clues"}),
                step={candidate=p,point=p.frontier}},
            {rule=Rule.New("retrace/"..id,"hearth","WALKTO",{seconds=time,daylight=true,
                consume={[here]=1},produce=tree.goal,verify="return to hearth or replan on sighting"}),step={candidate=p}}
        })
    end
end

local function offers(tree,list)
    local seen={}
    for _,p in ipairs(list) do
        local v=p.item
        local recipient=p.entity
        local key=(p.lane and p.lane.key or tostring(recipient and recipient.GUID)).."/"..v.prefab.."/"..tostring(p.carried)
        if not seen[key] and v:IsValid() and (not recipient or recipient:IsValid()) then
            seen[key]=true
            local id=key.."/"..v.GUID
            local edges={}
            local cargo="tool:offer/"..v.GUID
            local from="store:"..v.prefab.."/"..v.GUID
            local function push(r,point) edges[#edges+1]={rule=r,step={candidate=p,point=point}} end
            local q=tree.state.q
            local expiry=v.components.perishable and v.components.perishable.perishremainingtime
            local where=p.carried and cargo or from
            q[where]=1
            if expiry then tree.state.expires[where]=expiry end
            if not p.carried then
                local owner=v.components.inventoryitem.owner
                push(Rule.New("supply/"..id,v.prefab,"FETCH",{consume={[from]=1},produce={[cargo]=1},
                    moveFrom=from,seconds=2,verify="chosen trade input in pack"}),owner and owner:GetPosition())
            end
            if p.stage=="outbound" then
                local lane=p.lane
                push(Rule.New("visit/"..id,"pigking","WALKTO",{requires={[cargo]=1},
                    seconds=p.eta,daylight=true,penalty=p.routePenalty,
                    produce=tree.goal,verify="observed waypoint, recheck trader before GIVE"}),
                    lane and lane.points[lane.next] or p.tile)
            elseif recipient then
                local trader="facility:trader/"..recipient.GUID
                q[trader]=1
                push(Rule.New("offer/"..id,recipient.prefab,"GIVE",{consume={[cargo]=1},reuse={[trader]=1},
                    seconds=p.eta,produce=tree.goal,verify="spent one unit, await separate ground payout"}),recipient:GetPosition())
            end
            tree:Route(id,edges)
        end
    end
end

function Exchange.Survey(h,s)
    local p=s.exchange
    if not p or not s.world or s.playerOrder or s.moveOrder or s.standby or s.follow or s.orderedCaveTrip then return end
    local scouting=p.id=="scout_pig_king" and p.stage=="start"
    local rows=scouting and s.scoutOptions or p.variants or s.tradeChoices
    if not rows or #rows==0 then return end
    local origin=s.provenance(s,p.forGold and "gold_trade" or p.id,p,p.reason)
    if not origin then s.exchange=nil;return end
    local state=T.Project(s.world,s,{})
    local tree=HTN.New(origin,state,{[scouting and "flag:surveyed" or "flag:trade_checkpoint"]=1},s.world.reserved)
    if scouting then scout(tree,rows) else offers(tree,rows) end
    local step,report=Proposal.Solve(h,s,"trade/"..p.id,tree)
    s.exchange,s.exchangePlan=step and step.candidate,report
    if s.exchange then s.exchange.selected=true end
end
return Exchange
