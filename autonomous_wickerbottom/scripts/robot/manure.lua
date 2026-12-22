-- Build the outgoing bill from the same eligible lots as the physical
-- inventory fit calculation. After departure the paid field, never a new
-- village, owns its gifts, droppings and recovery receipts.
local HTN=require("robot/htn")
local Rule=require("robot/rule")
local T=require("robot/transition")
local Proposal=require("robot/proposal")
local Manure={}
local function selectStep(h,s,key,tree)
    local step,report=Proposal.Solve(h,s,key,tree)
    if step then h.proposal=report end
    return step,report.status
end
local function treeFor(h,s,goal)
    local origin=h.origin or {source="local",reason="soil nutrients",exit="manure in storage"}
    return HTN.New(origin,T.Project(s.world,s,{}),goal,s.world.reserved)
end
-- The site is fixed by the nearest-active-pig rule. Compare feasible
-- loads only after checking shared outgoing and return slots for each.
function Manure.Batch(h,s,site,budget,window,pack)
    local o=h.playerOrder
    local ordered=o and o.kind=="manure"
    local sizes=ordered and {math.min(80,o.remaining)} or {80,40}
    local origin={source=ordered and "guide" or "local",reason="manure",order=ordered and o.id or nil,
        quantity=ordered and o.remaining or nil,exit="credited droppings returned"}
    local scene=Proposal.Scene(h,s)
    local state=T.Start({["actor:light"]=s.untilDark or 0,["actor:food"]=s.foodSeconds or 0})
    local tree=HTN.New(origin,state,{["flag:packed"]=1},scene.world.reserved)
    for _,n in ipairs(sizes) do
        local _,eta=budget(h,s,site,n)
        if n>0 and window(s,eta) then
            for _,hunt in ipairs({true,false}) do
                local id=(hunt and "loot/" or "manure/")..n
                local _,count,_,fits=pack(h,s.counts,math.max(12,eta-1.7*n),n,nil,hunt)
                if fits and count>=n then
                    local stock="source:bait/"..id
                    state.q[stock]=count
                    state.q["source:gifts"]=4
                    tree:Add(Rule.New("pack/"..id,"poop","RESERVE",{seconds=eta,
                        consume={[stock]=n,["source:gifts"]=4},
                        requires={["actor:light"]=eta+5,["actor:food"]=eta+6},
                        penalty=(hunt and 0 or 200)+(sizes[1]-n)*3,produce=tree.goal,
                        verify="capacity rechecked before departure, each gift paid separately"}),
                        {batch=n,hunt=hunt})
                end
            end
        end
    end
    if #tree.rules==0 then return 0 end
    local chosen=Proposal.Solve(h,scene,"manure_batch",tree)
    return chosen and chosen.batch or 0,chosen and chosen.hunt
end

function Manure.Pack(h,s,t,lots)
    local tree=treeFor(h,s,{["transit:meat"]=4,["transit:bait"]=t.batch})
    for key,rows in pairs(lots) do
        local target="transit:"..key
        local total=0
        for _,r in ipairs(rows) do if r.held then total=total+r.units end end
        tree.state.q[target]=total
        local remaining=tree.goal[target]-total
        for _,r in ipairs(rows) do
            if remaining>0 and not r.held and r.item:IsValid() then
                local n=math.min(r.units,remaining)
                local box=r.item.components.inventoryitem.owner
                local source="source:"..key.."/"..r.item.GUID
                tree.state.q[source]=n
                tree:Add(Rule.New("load/"..key.."/"..r.item.GUID,r.name,"FETCH",{
                    consume={[source]=n},produce={[target]=n},
                    seconds=1+math.sqrt(h.actor:GetDistanceSqToInst(box))/math.max(s.speed,1),
                    verify="assigned lot received, recompute remaining pack and return slots"}),
                    {row=r,units=n,stage="pack_"..key,entity=box})
            end
        end
    end
    return selectStep(h,s,"pig_pack",tree)
end

-- A gift does not predict digestion. Stop at the handoff, then require
-- the observed trigger amount before proposing a subsequent gift.
function Manure.Payment(h,s,p,rows)
    local tree=treeFor(h,s,{["flag:paid"]=1})
    local isMeat=p.kind=="pig_meat"
    for i,r in ipairs(rows) do
        if r.held and r.units>0 and r.item:IsValid() then
            local item=r.item
            local stock="source:feed/"..item.GUID
            tree.state.q[stock]=r.units
            local stack=item.components.stackable
            local n=not isMeat and stack and stack:StackSize()<=math.min(p.count,r.units) and stack:StackSize() or 1
            local choice={}
            for k,v in pairs(p) do choice[k]=v end
            choice.item,choice.exact,choice.count=r.name,item,math.min(p.count,r.units)
            tree:Add(Rule.New("pay/"..item.GUID,isMeat and p.entity.prefab or r.name,isMeat and "GIVE" or "DROP",{
                consume={[stock]=n},produce=tree.goal,penalty=i-1,seconds=2,
                verify=isMeat and "accepted one meat, await native eating" or "credited ground stack in feeding range"}),choice)
        end
    end
    return selectStep(h,s,"pig_payment",tree)
end

function Manure.Pasture(h,s,choices)
    local tree=treeFor(h,s,{["flag:home"]=1})
    for _,p in ipairs(choices) do
        local v=p.entity
        local id=v and tostring(v.GUID) or p.site.key
        local key=(v and "transit:dropping/" or "site:survey/")..id
        local at=p.destination
        local seconds=math.max(1,p.roundTrip-p.distance/math.max(s.speed,1))
        local stock="source:pasture/"..id
        tree.state.q[stock]=1
        if not tree.byID["pasture/"..id] then
            tree:Route(id,{
                {rule=Rule.New("pasture/"..id,v and v.prefab or "pasture",v and "PICKUP" or "WALKTO",{
                    seconds=seconds,penalty=math.max(0,70-p.urgency),consume={[stock]=1},produce={[key]=1},
                    verify=v and "credit actual pickup delta" or "inspect the site, no speculative stock"}),
                    step={entity=v,point=at,candidate=p}},
                {rule=Rule.New("home/"..id,"hearth","WALKTO",{seconds=at:Dist(s.home)/math.max(1,s.speed),
                    consume={[key]=1},produce=tree.goal,verify="at home, reconcile pickup and held counts"}),
                    step={point=s.home,candidate=p}}
            })
        end
    end
    local step,status=selectStep(h,s,"pasture",tree)
    return step and step.candidate,status
end
-- A trip can stop safely, collect a paid drop or continue interacting
-- with the same observed pig. Price return travel on both sides. Never
-- project an unobserved dropping into the cargo.
function Manure.Trip(h,s,choices,trip)
    local methods={}
    local verbs={watch="WAIT",hunt="ATTACK",collect="PICKUP",select_pig="OBSERVE",
        pack_meat="FETCH",pack_bait="FETCH",pack_gear="FETCH",pig_bait="DROP",
        pig_meat="GIVE",wait_pig="WAIT",prepare="RESERVE",unload="RUMMAGE"}
    local cost={watch=16,hunt=0,collect=3,revisit=5,pack_bait=2,pig_bait=5,pig_meat=5}
    local here=h.actor:GetPosition()
    for _,p in ipairs(choices) do
        local stage=p.stage or p.kind
        local v=p.row and p.row.item or p.entity
        local position=p.point or p.goal or v and v:GetPosition() or here
        local id=stage.."/"..tostring(v and v.GUID or "-")
        local penalty=cost[stage] or 0
        if stage=="return" then
            penalty=trip and trip.back and 0 or 45
        elseif stage=="collect" and p.claimKind=="bait" then penalty=10 end
        local steps={{action=verbs[stage] or "WALKTO",name=v and v.prefab or stage,point=position,
            seconds=stage=="watch" and 2 or 1,verify=p.reason}}
        if stage~="return" and stage~="unload" and stage~="prepare" then
            steps[#steps+1]={action="WALKTO",name="hearth",point=s.home,
                distance=position:Dist(s.home),verify="return window remains open"}
        end
        methods[#methods+1]={id=id,kind=stage,steps=steps,penalty=penalty,plan=p}
    end
    local order=h.playerOrder
    local goal={source=order and "guide" or "local",order=order and order.id,reason="manure",
        exit="return with confirmed cargo or abandon unsafe trip"}
    local row,status,report=require("robot/methods").Select(h,s,"manure_trip",methods,goal,false)
    if row then row.plan.decision=report;return row.plan end
    return nil,status
end
function Manure.Road(h,s,site,paths)
    local methods={}
    for i,path in ipairs(paths) do
        local prev=s.home
        local steps={}
        for _,v in ipairs(path.points) do
            local p=Vector3(v.x,0,v.z)
            steps[#steps+1]={action="WALKTO",point=p,distance=prev:Dist(p),name="pig_route",seconds=0}
            prev=p
        end
        steps[#steps+1]={action="WALKTO",name="pig_site",point=site,distance=prev:Dist(site)}
        methods[#methods+1]={id="road/"..i,kind="road",steps=steps,points=path.points}
    end
    if #methods==0 then return end
    local row,status=require("robot/methods").Select(h,s,"manure_road",methods)
    return row and row.points,status
end
return Manure
