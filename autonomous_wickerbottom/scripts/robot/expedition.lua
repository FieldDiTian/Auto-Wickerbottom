-- The exit is a hard constraint on every optional leg. Even when the
-- destination is visible, budget a retreat via the last safe breadcrumb.
local T=require("robot/transition")
local HTN=require("robot/htn")
local Rule=require("robot/rule")
local Proposal=require("robot/proposal")
local Trip={}

local function origin(t)
    return {source=t.orderId and "guide" or "local",order=t.orderId,quantity=t.goal-t.picked,
        reason="lightbulb",exit="fresh cargo in home icebox or safe return"}
end
local function choose(h,s,key,tree)
    local step,report=Proposal.Solve(h,s,key,tree)
    if step then h.proposal=report end
    return step,report.status
end

-- Land navigation has already exhausted routes to the mark. Rebind a
-- live deck at each approach. Sailing remains a native feedback loop.
function Trip.Crossing(h,s,trip,decks)
    local scene=Proposal.Scene(h,s)
    local goal=h.origin or {source="guide",reason="move",exit="reach the marked shore"}
    local tree=HTN.New(goal,T.Start({["tool:oar"]=1}),{["flag:aboard"]=1},scene.world.reserved)
    local actor=h.actor:GetPosition()
    for i,row in ipairs(decks) do
        local boat=row.boat
        local id=tostring(boat.GUID or i)
        local shore="site:shore/"..id
        local deck="site:deck/"..id
        tree.state.q[deck]=1
        local point=boat:GetPosition()
        tree:Route(id,{
            {rule=Rule.New("shore/"..id,"shore","WALKTO",{seconds=actor:Dist(row.shore)/math.max(1,scene.speed),
                produce={[shore]=1},verify="walkable shore within hop range"}),step={boat=boat,point=row.shore}},
            {rule=Rule.New("board/"..id,boat.prefab or "boat","WALKTO",{seconds=1,
                requires={["tool:oar"]=1},consume={[shore]=1,[deck]=1},produce=tree.goal,
                penalty=point:Dist(trip.landing)/math.max(1,TUNING.BOAT.MAX_FORCE_VELOCITY),
                verify="platform is the selected boat before ROW"}),step=row}
        })
    end
    return choose(h,scene,"crossing",tree)
end

-- Land and water methods compete on the same destination. Only actual
-- inventory or a validated build bill supplies an oar or a launch kit.
function Trip.Journey(h,s,dest,land,legs,oars)
    local options={}
    if land then
        options[#options+1]={kind="land",name="land",point=dest,distance=land,action="WALKTO"}
    end
    local speed=math.max(1,TUNING.BOAT.MAX_FORCE_VELOCITY)
    for _,leg in ipairs(legs) do
        for _,oar in ipairs(leg.oars or oars) do
            local kit=leg.kit
            local at=leg.shore
            local id=leg.id.."/"..oar.id
            local row={id=id,kind="cross",leg=leg,oar=oar,steps={},facts={},penalty=oar.penalty or 0}
            local function add(action,name,entity,point,distance,seconds,use,make,slots)
                row.steps[#row.steps+1]={action=action,name=name,entity=entity,point=point,
                    distance=distance,seconds=seconds,consume=use,produce=make,slots=slots}
            end
            local function obtain(r,k)
                if r.held then row.facts[k]=1;return end
                local stock="source:"..r.id
                row.facts[stock]=1
                add(r.craft and "BUILD" or "FETCH",r.name,r.source,nil,nil,r.craft and 5 or 2,
                    {[stock]=1},{[k]=1},1)
            end
            obtain(oar,"tool:oar/"..id)
            if kit then obtain(kit,"tool:kit/"..id) end
            add("WALKTO","shore",nil,at)
            if kit then
                add("DEPLOY",kit.name,nil,leg.spot,0,4,{["tool:kit/"..id]=1})
                row.penalty=row.penalty+12
            end
            add("WALKTO","boat",leg.boat,nil,0,1)
            add("ROW","oar",nil,leg.landing,0,leg.seconds or at:Dist(leg.landing)/speed,{["tool:oar/"..id]=1})
            add("WALKTO","landing",nil,dest,leg.landing:Dist(dest))
            options[#options+1]=row
        end
    end
    return require("robot/methods").Select(h,s,"journey",options,
        h.origin or {source="guide",reason="move",exit="marked destination reached"})
end

-- Prefer full plants over a nearer single within sight. In both the
-- local picker and the planner, a plant that completes the load exactly
-- beats an indivisible overshoot. Return feasibility is checked separately.
function Trip.PickPenalty(t,gain)
    if t.picked+gain>t.goal then return 100 end
    return math.max(0,3-gain)*(t.lighting and 16 or 3)
end

-- Compare the whole surface leg. A remembered gate only authorizes a
-- survey. Live travel and tool checks still guard every actual crossing.
function Trip.Portal(h,s,rows,home,visibility,routes)
    local scene=Proposal.Scene(h,s,routes)
    local order=h.playerOrder and h.playerOrder.kind=="bulbs" and h.playerOrder.id or nil
    local goal={source=order and "guide" or "local",order=order,reason="lightbulb",
        exit="gate confirmed with light left to return"}
    local tree=HTN.New(goal,T.Start({["actor:daylight"]=math.max(0,visibility)}),
        {["flag:approach"]=1},scene.world.reserved)
    local speed=math.max(1,scene.speed)
    for _,p in ipairs(rows) do
        local returnTime=p.point:Dist(home)/speed
        local travel=p.distance/speed
        local plugged=p.entity and p.entity.prefab=="cave_entrance"
        local key="site:gate/"..p.id
        tree.state.q[key]=1
        tree:Add(Rule.New("gate/"..p.id,p.entity and p.entity.prefab or "sinkhole","WALKTO",{
            seconds=travel,requires={["actor:daylight"]=12+1.6*(travel+returnTime)},
            consume={[key]=1},penalty=returnTime+6*(1-p.confidence)+(plugged and 3 or 0),
            produce=tree.goal,verify="live sinkhole seen before opening or entering"}),p)
    end
    local p,report=Proposal.Solve(h,scene,"surface_gate",tree)
    s.bulbGatePlan=report
    return p,report.status
end

-- Reaching a remembered bed is an observation, not a harvested bulb.
function Trip.Surface(h,s,current,rows)
    local tree=HTN.New(h.origin,T.Project(s.world,s,{}),{["flag:surface"]=1},s.world.reserved)
    local seen={}
    local function add(p)
        if p.item~="lightbulb" or not p.entity:IsValid() or p.gear and not p.gear:IsValid() then return end
        local point=p.point or p.entity:GetPosition()
        local id=p.method.."/"..p.entity.GUID.."/"..string.format("%.2f,%.2f",point.x,point.z)
        if seen[id] then return end
        seen[id]=true
        local edges={}
        local form={visit="WALKTO",pick="PICK",pickup="PICKUP",chill="RUMMAGE"}
        if not form[p.method] then return end
        if p.gear then
            edges[1]={rule=Rule.New("light/"..id,p.gear.prefab,"EQUIP",{seconds=1,verify="light equipped"}),step=p}
        end
        local plant="site:bulb/"..id
        tree.state.q[plant]=1
        edges[#edges+1]={rule=Rule.New(id,p.entity.prefab,form[p.method],{consume={[plant]=1},
            seconds=2+h.actor:GetPosition():Dist(point)/math.max(1,s.speed),produce=tree.goal,
            verify=p.method=="visit" and "observe live bed" or "check picked or chilled quantity"}),
            step={point=point,option=p}}
        tree:Route(id,edges)
    end
    add(current)
    for _,p in ipairs(rows or {}) do add(p) end
    local step,status=choose(h,s,"surface_bulbs",tree)
    return step and (step.option or step),status
end

function Trip.Lamps(h,s,t,rows,budget,total)
    local state=T.Project(s.world,s,{["actor:light"]=math.floor(total)})
    local tree=HTN.New(origin(t),state,{["flag:spare_light"]=1},s.world.reserved)
    for _,r in ipairs(rows) do
        local id=tostring(r.item.GUID)
        local at="source:lamp/"..id
        state.q[at]=1
        local gap=math.max(0,budget-total-r.life)
        tree:Add(Rule.New("supply/"..id,r.item.prefab,r.action,{
            consume={[at]=1},produce={["actor:light"]=r.life,["flag:spare_light"]=1},
            slots=1,seconds=1+h.actor:GetPosition():Dist(r.point)/math.max(1,s.speed),
            penalty=gap/5,verify="same fuelled lamp in pack, recount before descent"}),r)
    end
    return choose(h,s,"cave_light",tree)
end

function Trip.Leg(h,s,t,exit,options,seconds,retreat,window,room)
    local state=T.Project(s.world,s,{["actor:leg"]=1,["actor:room"]=room,
        ["actor:light"]=math.floor(seconds),["facility:stairs"]=1,["actor:search"]=1})
    state.expires["actor:search"]=math.max(0,window)
    local tree=HTN.New(origin(t),state,{["flag:at_exit"]=1},s.world.reserved)
    local from=h.actor:GetPosition()
    for _,r in ipairs(options) do
        local id=r.entity and tostring(r.entity.GUID) or string.format("%.2f/%.2f",r.point.x,r.point.z)
        local spent=math.ceil(1.6*from:Dist(r.point)/math.max(1,s.speed))
        local gain=r.count or 0
        local work=spent+(r.entity and 3 or 1)
        local back=math.max(1,math.ceil(retreat)+spent)
        local where="site:leg/"..id
        local use={["actor:leg"]=1,["actor:light"]=work}
        local produced={[where]=1}
        if gain>0 then
            use["actor:room"]=gain
            produced["transit:lightbulb"]=gain
            local plant="source:plant/"..id
            state.q[plant],use[plant]=1,1
        end
        local penalty=gain>0 and Trip.PickPenalty(t,gain)
            or r.penalty or 0
        local leg=Rule.New("leg/"..id,r.entity and r.entity.prefab or "passage",r.entity and "PICK" or "WALKTO",{
            seconds=work,consume=use,requires={["actor:search"]=1},produce=produced,penalty=penalty,
            verify=r.entity and "plant depleted and fresh pack delta" or "position reached, resurvey"})
        -- This is a feasibility witness, never a saved queue of actions.
        -- The next observation may permit another pick or force an ascent.
        local escape=Rule.New("escape/"..id,exit.prefab,"WALKTO",{seconds=back,
            consume={[where]=1,["actor:light"]=back},reuse={["facility:stairs"]=1},
            produce={["flag:at_exit"]=1},verify="paired stairs still reachable with return reserve"})
        local budget=require("robot/resource_trip").Check({source=not r.entity or r.entity:IsValid(),
            room=gain<=room,daylight=0,light=seconds,speed=1,outward=spent,back=back,
            work=work-spent,margin=0,expires=window,food=s.foodSeconds})
        if budget then tree:Route(id,{{rule=leg,step=r},{rule=escape,step={entity=exit}}}) end
    end
    return choose(h,s,"cave_leg",tree)
end
return Trip
