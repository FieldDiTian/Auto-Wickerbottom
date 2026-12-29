local Spend=require("robot/resource_spend")
local Trade = {}
local History=require("wicker_history")
local Rations=require("wicker_rations")
local Search=require("wicker_trade_search")
local Routes=require("wicker_trade_routes")
local EXCLUDE = {"INLIMBO","FX","NOCLICK"}
local KINDS = {
    bird_trade={target="birdcage",output="bird_egg"},
    gold_trade={target="pigking",input="bird_egg",output="goldnugget"},
}
local MEAT = {monstermeat=true,cookedmonstermeat=true}
local SIGHT = 24

local function time()
    return (TheWorld.state.cycles+TheWorld.state.time)*TUNING.TOTAL_DAY_TIME
end

-- Pig Kings are stationary. Save the place, never a live reference across
-- loads. Reacquire the trader through the actor's senses on a later visit.
function Trade.Remember(h)
    local at=h.actor:GetPosition()
    local view=h.kingSight
    if view and GetTime()<view.untilTime and at:DistSq(view.at)<9
        and (not view.king or view.king:IsValid() and h.actor:IsNear(view.king,SIGHT)) then return view.king end
    local home=h.currentHome and h.currentHome() or h.materialHome
    if home then Trade.FoodCage(h,home) end
    local king,distance
    for _,v in ipairs(TheSim:FindEntities(at.x,0,at.z,SIGHT,{"king"},EXCLUDE)) do
        if v.prefab=="pigking" and v:IsValid() then
            local d=at:DistSq(v:GetPosition())
            if not distance or d<distance then king,distance=v,d end
        end
    end
    h.kingSight={at=at,untilTime=GetTime()+2,king=king}
    local state=TheWorld.components.wicker_survivor
    if king then
        local p=king:GetPosition()
        local known=state.pigKing
        if not known or known.x~=p.x or known.z~=p.z or not known.visitX
            or distance+4<(known.visitX-p.x)^2+(known.visitZ-p.z)^2 then
            state.pigKing={x=p.x,z=p.z,visitX=at.x,visitZ=at.z}
        end
        Search.SawTrader(h,h.currentHome and h.currentHome() or h.materialHome,p)
    elseif state.pigKing and at:DistSq(Vector3(state.pigKing.x,0,state.pigKing.z))<=(SIGHT-4)^2 then
        state.pigKing=nil
    end
    return king
end

local function bag(h,name)
    local _,n=h.actor.components.inventory:Has(name,1)
    return n
end

local function loose(name,x,z)
    local total,items=0,{}
    for _,v in ipairs(TheSim:FindEntities(x,0,z,12,{"_inventoryitem"},EXCLUDE)) do
        if v.prefab==name and not v.components.inventoryitem.owner then
            total=total+(v.components.stackable and v.components.stackable:StackSize() or 1)
            items[#items+1]=v
        end
    end
    return total,items
end

local function enoughTime(actor,item,eta)
    local p=item.components.perishable
    if not p or not p.perishremainingtime then return false end
    local ii=item.components.inventoryitem
    local owner=ii:GetGrandOwner()==actor and ii.owner or actor
    local rate=Rations.PerishRate(actor,item,owner)
    return p.perishremainingtime>math.max(.01,rate)*(eta+6)
end

local function canGive(h,recipient,item)
    if not item or not item:IsValid() or not item.components.tradable or not recipient or not recipient:IsValid() then return false end
    local trader=recipient.components.trader
    return trader and trader:AbleToAccept(item,h.actor,1) and trader:WantsToAccept(item,h.actor,1)
end

local function safeJourney(h,home,destination,lane)
    local eta,total=Routes.Estimate(h,home,destination,lane)
    return Routes.Daylight(total),eta,total
end

local function offer(h,s,recipient,id,place,outing,forFood,choices)
    local kind=KINDS[id]
    local destination=place or recipient:GetPosition()
    local dist=h.actor:GetPosition():Dist(destination)
    local options
    if id=="bird_trade" then
        -- A cage holding a dead bird on its shelf has no occupiable at all.
        if require("robot/causes").Bird(recipient)~="bird_egg" then return end
        options={{eta=dist/s.speed*1.4}}
    else
        options=Routes.Options(h,s.home,destination,outing)
        if #options==0 then return end
    end
    local lots={}
    h:eachStock(function(v,own)
        if outing and not own then return end
        local food=v.components.perishable
        if not food then return end
        if kind.input then
            if v.prefab~=kind.input then return end
        elseif not MEAT[v.prefab] or not forFood and food:GetPercent()>.5 then return end
        if recipient then
            if not canGive(h,recipient,v) then return end
        elseif not v.components.tradable or (v.components.tradable.goldvalue or 0)<=0 then return end
        local keep=Spend.Hold(h,v.prefab)
        if id=="gold_trade" then keep=math.max(keep,h:target("bird_egg",2)) end
        if (s.counts[v.prefab] or 0)<=keep then return end
        local rank=kind.input and 1 or require("robot/knowledge").InputRank("side_play_bird_egg",v.prefab)
        lots[#lots+1]={item=v,carried=own==true,fresh=food:GetPercent(),rank=rank}
    end)
    table.sort(lots,function(a,b)
        if a.carried~=b.carried then return a.carried end
        if a.fresh~=b.fresh then return a.fresh<b.fresh end
        if a.rank~=b.rank then return a.rank<b.rank end
        return a.item.GUID<b.item.GUID
    end)
    local prep,ready
    for _,o in ipairs(options) do
        if not o.lane or Routes.Daylight(o.total) then
            local eta=o.eta+2
            for _,lot in ipairs(lots) do
                if not kind.input or enoughTime(h.actor,lot.item,eta) then
                    local waypoints=o.lane and o.lane.points[o.lane.next] and
                        (not recipient or not h.actor:IsNear(recipient,5))
                    local plan={id=id,entity=recipient,tile=place,stage=(not recipient or waypoints) and "outbound" or nil,
                        distance=dist,item=lot.item,carried=lot.carried,eta=eta,roundTrip=o.total,lane=o.lane,
                        reason=id=="bird_trade" and "perishable monster meat for eggs" or "surplus eggs for needed gold",
                        urgency=id=="bird_trade" and 72+(1-lot.fresh)*12 or 58,tier=id=="bird_trade" and 2 or 1}
                    local provisions=o.lane and s.rationPlan and s.rationPlan(o.total,plan)
                    if not provisions or provisions.kind=="ready" then
                        if not choices then return plan,lots end
                        plan.routePenalty=math.max(0,(o.score or 0)-(o.total or eta))
                        choices[#choices+1]=plan
                        ready=ready or plan
                        -- The first viable lot of this prefab/carriage class
                        -- has the least freshness. Do not exchange fresher
                        -- units of the same stack type for a cheaper route.
                    elseif not prep and (provisions.kind=="fetch" or provisions.kind=="cook") then prep=plan end
                end
            end
        end
    end
    return ready or prep,lots
end

-- Use the same destination veto as land navigation, including when
-- recovering a meal across frames. No reservation or egg exists yet.
function Trade.MealCage(h,v)
    if not v or not v:IsValid() or v.prefab~="birdcage" or not h:available(v)
        or require("robot/causes").Bird(v)~="bird_egg" then return false end
    local p=v:GetPosition()
    return not require("wicker_route_hazards").At(p.x,p.z)
        and require("wicker_dark").WorkAccess(h.actor,v)
end

-- Remember a live caged bird while working around the camp. Only meat the
-- native trader actually accepts can be counted as a source of meals.
local function cages(h,home)
    local a=h.actor
    local p=a:GetPosition()
    local rows,known={},{}
    local function add(v)
        if v and not known[v] and Trade.MealCage(h,v) and v:GetPosition():DistSq(home)<=72^2 then
            rows[#rows+1]=v
            known[v]=true
        end
    end
    add(h.foodCage)
    for _,v in ipairs(h.nearby or {}) do if v.prefab=="birdcage" then add(v) end end
    for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,48,{"cage"},EXCLUDE)) do add(v) end
    return rows
end

function Trade.FoodCage(h,home)
    -- A discovery hint only. Never constrain the next census to this cage.
    h.foodCage=cages(h,home)[1]
    return h.foodCage
end

-- A withdrawal changes the kitchen signature. Revalidate the live offer
-- before that change can retire the exchange and send the meat back.
function Trade.AfterWithdrawal(h,s,record)
    local step=record and not record.wait and record.last
    local plan=s.mealExchange
    if not step or not plan or s.need~="hunger" or s.hounds or s.playerOrder or s.moveOrder
        or s.commandVeto or s.tradeActive or not record.origin or record.origin.source~="survival" then return end
    local valid={}
    for _,v in ipairs(plan.variants) do
        if v.carried and step.action=="WITHDRAW_"..v.item.prefab then
            valid[#valid+1]=v
        end
    end
    if #valid==0 or require("wicker_meals").ReadyServings(h)>h:reserved("preparedfood") then return end
    local nextOffer={}
    for k,v in pairs(valid[1]) do nextOffer[k]=v end
    nextOffer.variants=valid
    return nextOffer
end

function Trade.FoodExchange(h,s)
    local retry=TheWorld.components.wicker_survivor.exchangeRetry
    if retry and (retry.bird_trade or 0)>time() then return end
    local variants={}
    for _,cage in ipairs(cages(h,s.home)) do
        offer(h,s,cage,"bird_trade",nil,nil,true,variants)
    end
    if #variants==0 then return end
    for _,v in ipairs(variants) do
        v.forFood,v.tier,v.urgency,v.reason=true,4,92,"feed the caged bird for a personal meal"
    end
    local plan={}
    for k,v in pairs(variants[1]) do plan[k]=v end
    plan.variants=variants
    return plan
end

function Trade.FoodInput(h,home,item)
    if not MEAT[item.prefab] then return false end
    for _,v in ipairs(cages(h,home)) do if canGive(h,v,item) then return true end end
    return false
end

function Trade.Observe(h,s)
    local state=TheWorld.components.wicker_survivor
    local trip=state.exchange
    s.tradeChoices={}
    local king=Trade.Remember(h)
    local wantsGold=s.home and (s.counts.goldnugget or 0)<h:target("goldnugget",6)
    local scouting=state.kingSurvey and state.kingSurvey.trip
    local function survey() return Search.Observe(h,s,wantsGold) end
    if trip and trip.phase=="outbound" then
        local p=Vector3(trip.x,0,trip.z)
        local known=state.pigKing
        local why
        if not s.home or History.Route(s.home,p)~=trip.route
            or trip.homeX and (trip.homeX~=s.home.x or trip.homeZ~=s.home.z) then why="home anchor changed"
        elseif not known or known.x~=trip.x or known.z~=trip.z then why="king absent from remembered site"
        elseif (s.counts.goldnugget or 0)>=h:target("goldnugget",6) then why="gold target already met"
        elseif trip.cancelCause then why=trip.cancelCause
        else
            local nextStep=offer(h,s,king,"gold_trade",p,trip,nil,s.tradeChoices)
            if nextStep and nextStep.carried then return nextStep end
            why="trade, travel time or cargo no longer viable"
        end
        trip.phase,trip.cancelCause="return",why
        Routes.StartReturn(trip)
    end
    if trip then
        local p=trip.phase=="return" and s.home or Vector3(trip.x,0,trip.z)
        local dist=p and h.actor:GetPosition():Dist(p) or 0
        local eta=2
        if trip.phase=="return" and s.home then
            eta=trip.lane and Routes.Estimate(h,s.home,Vector3(trip.x,0,trip.z),trip.lane,true)
                or dist/math.max(1,h.actor.components.locomotor:GetRunSpeed())
        end
        return {id=trip.id,forGold=trip.forGold,forFood=trip.forFood,reason=trip.phase,stage=trip.phase,distance=dist,lane=trip.lane,
            tier=trip.forFood and 4 or trip.phase=="return" and 2 or 3,urgency=trip.forFood and 94 or 87,eta=eta,
            signal=trip.phase.."/"..(trip.phase=="await_reward" and dist<=SIGHT and loose(KINDS[trip.id].output,trip.x,trip.z) or 0)}
    end
    if not s.home or s.need then
        if scouting then return survey() end
        return
    end
    local eggs=s.counts.bird_egg or 0
    local keep=math.max(Spend.Hold(h,"bird_egg"),h:target("bird_egg",2))
    local wantsEggs=eggs<h:target("bird_egg",2)
    local delays=state.exchangeRetry or {}
    local known=state.pigKing
    if not scouting and wantsGold and eggs>keep and known and (not king or h:available(king)) and (delays.gold_trade or 0)<=time() then
        local nextLeg=offer(h,s,king,"gold_trade",Vector3(known.x,0,known.z),nil,nil,s.tradeChoices)
        if nextLeg then return nextLeg end
    end
    if (wantsEggs or wantsGold and eggs<=keep) and (delays.bird_trade or 0)<=time()
        and ((s.counts.monstermeat or 0)>0 or (s.counts.cookedmonstermeat or 0)>0) then
        local preview
        for _,v in ipairs(h.nearby) do
            if v.prefab=="birdcage" and h:available(v) then
                local plan=offer(h,s,v,"bird_trade",nil,nil,nil,s.tradeChoices)
                preview=preview or plan
            end
        end
        if preview then
            for _,plan in ipairs(s.tradeChoices) do plan.forGold=wantsGold and known~=nil and eggs>=keep and not scouting end
            return preview
        end
    end
    return survey()
end

local function finish(state,trip,ok,reason)
    print(string.format("[Wickerbot] EXCHANGE %s %s input=%s spent=%d received=%d reason=%s",
        trip.id,ok and "completed" or "unresolved",trip.input,trip.spent or 0,trip.received or 0,reason))
    state.exchangeRetry=state.exchangeRetry or {}
    state.exchangeRetry[trip.id]=time()+(ok and (trip.forFood and 0 or 1) or 60)
    if trip.lane then
        local model=TheWorld.components.wicker_experience
        if ok and not trip.disrupted and trip.leftHome and Routes.TookPath(trip.lane) then
            model:RecordMetric(trip.lane.key,"roundtrip",time()-trip.startedAt)
            model:RecordMetric(trip.lane.key,"received",trip.received)
            model:RecordMetric(trip.lane.key,"blocked",0)
        end
    end
    state.lastExchange=trip
    trip.outcome=reason
    state.exchange=nil
    if ok and trip.forGold then return "continue",reason end
    return ok and "completed" or "failed",reason
end

-- Stop within sight on this side of the remembered village. The native
-- pathfinder chooses the route; the King is not used as a remote action target.
local function villageApproach(h,trip)
    local p=Vector3(trip.x,0,trip.z)
    local at=h.actor:GetPosition()
    local visited=trip.visitX and Vector3(trip.visitX,0,trip.visitZ)
    local toward=at-p
    if visited and at:DistSq(visited)>4 then p=visited
    elseif toward:LengthSq()>0 then p=p+toward:GetNormalized()*10 end
    return p
end

local function departure(h,plan)
    local p=h.actor:GetPosition()
    local food=plan.item.components.perishable
    return {at=time(),x=p.x,z=p.z,route=plan.lane.key,outbound=plan.eta,roundTrip=plan.roundTrip,
        freshness=food:GetPercent(),lifeRemaining=food.perishremainingtime}
end

local function collect(h,s,state,trip)
    local kind=KINDS[trip.id]
    if trip.phase=="return" then
        if bag(h,kind.output)<trip.received then return finish(state,trip,false,"collected reward no longer carried") end
        if not s.home then return finish(state,trip,false,"home anchor lost") end
        if trip.homeX and (trip.homeX~=s.home.x or trip.homeZ~=s.home.z) then trip.disrupted=true end
        if s.homeDistance<=8 then return finish(state,trip,not trip.cancelCause,trip.cancelCause or "reward brought home") end
        local dest=Vector3(trip.x,0,trip.z)
        local lanes=Routes.Options(h,s.home,dest,trip,true)
        local route=lanes[1]
        if s.world then
            local rows={}
            for _,v in ipairs(lanes) do
                local point=v.lane.points[v.lane.back or 0] or s.home
                rows[#rows+1]={id=v.lane.key,kind="return",action="WALKTO",name="hearth",point=point,
                    distance=0,seconds=v.eta,penalty=math.max(0,v.score-v.eta),route=v}
            end
            local chosen,status=require("robot/methods").Select(h,s,"trade_home",rows)
            if status=="budget" then return "continue" end
            route=chosen and chosen.route
        end
        if not route then return false,"waiting for a safe route home from the Pig King",4 end
        trip.lane=route.lane
        return Routes.Walk(h,trip,true,s.home)
    end
    if trip.phase=="offering" then
        local missing=trip.beforeInput-bag(h,trip.input)
        if missing<=0 then
            state.exchange=nil
            return false,"offer not taken",1
        end
        if missing==1 then trip.spent=1 end
        trip.phase="await_reward"
    end
    -- Native or modded traders can deliver into the bag, or a save can
    -- fall between the pickup and its callback. A prior stack is not a payout.
    if trip.spent==1 and trip.beforeOutput~=nil then
        local gained=math.max(0,bag(h,kind.output)-trip.beforeOutput)
        trip.received=math.max(trip.received,math.min(trip.expected,gained))
    end
    if trip.received>=trip.expected then
        if trip.id=="gold_trade" and s.home and s.homeDistance>8 then
            trip.phase="return"
            Routes.StartReturn(trip)
            return collect(h,s,state,trip)
        end
        return finish(state,trip,true,"reward in inventory")
    end
    if h.actor:GetPosition():DistSq(Vector3(trip.x,0,trip.z))>SIGHT^2 then
        if trip.id=="gold_trade" then
            local dest=Vector3(trip.x,0,trip.z)
            local routes=s.home and Routes.Options(h,s.home,dest,trip) or {}
            for _,route in ipairs(routes) do
                if Routes.Daylight(route.total) then
                    trip.lane,trip.disrupted=route.lane,true
                    return Routes.Walk(h,trip,false,s.home,villageApproach(h,trip),function() return state.exchange==trip end)
                end
            end
            trip.phase,trip.cancelCause="return","cannot safely revisit payout"
            Routes.StartReturn(trip)
            return collect(h,s,state,trip)
        end
        local action=BufferedAction(h.actor,nil,ACTIONS.WALKTO,nil,villageApproach(h,trip))
        action.wickerStep="REVISIT_TRADE_PAYOUT"
        action.validfn=function() return state.exchange==trip end
        h.submit(action)
        return true
    end
    local total,items=loose(kind.output,trip.x,trip.z)
    if total>trip.beforeGround then
        if s.world then
            local choice,status=require("robot/exchange").Payout(h,s,trip,kind.output,items,total-trip.beforeGround)
            if status=="budget" then return "continue" end
            items=choice and {choice} or {}
        end
        for _,v in ipairs(items) do
            local before=bag(h,kind.output)
            local function stillOwed()
                return state.exchange==trip and trip.received<trip.expected
                    and loose(kind.output,trip.x,trip.z)>trip.beforeGround
            end
            if h:pickup(v,stillOwed,function(gained)
                -- A merged ground pile can contain gold that was already there.
                trip.received=trip.received+math.min(gained,trip.expected-trip.received,total-trip.beforeGround)
                print(string.format("[Wickerbot] EXCHANGE_COLLECT %s before=%d gained=%d",kind.output,before,gained))
            end) then return true end
        end
    end
    if total>trip.beforeGround and time()-trip.offeredAt>=45 then
        return finish(state,trip,false,"reward present but could not collect")
    end
    if time()-trip.offeredAt>12 and total<=trip.beforeGround then
        return finish(state,trip,false,"input gone, reward unavailable")
    end
    return false,"waiting for tradable reward",math.max(1,12-(time()-trip.offeredAt)),"exchange_reward"
end

function Trade.Work(h,s,plan)
    if plan.id=="scout_pig_king" then return Search.Work(h,s,plan) end
    local state=TheWorld.components.wicker_survivor
    local outing=state.exchange
    if outing and outing.phase~="outbound" then return collect(h,s,state,outing) end
    local v,item=plan.entity,plan.item
    if not item or not item:IsValid() then return false end
    if plan.forFood and not Trade.MealCage(h,v) then return false,"meal exchange inaccessible" end
    if not plan.carried then
        local function eligible(x)
            if plan.selected and x~=item or v and not canGive(h,v,x) then return false end
            return plan.id=="bird_trade" and (plan.forFood or x.components.perishable:GetPercent()<=.5)
                or plan.id=="gold_trade" and x.components.tradable and (x.components.tradable.goldvalue or 0)>0 and enoughTime(h.actor,x,plan.eta)
        end
        local function needed()
            if plan.forFood and not Trade.MealCage(h,v) then return false end
            local totals=h:counts()
            local keep=Spend.Hold(h,item.prefab)
            if plan.id=="gold_trade" then keep=math.max(keep,h:target("bird_egg",2)) end
            return (totals[item.prefab] or 0)>keep and not h.actor.components.inventory:FindItem(function(x)
                return x.prefab==item.prefab and eligible(x)
            end)
        end
        return h:fetch(item.prefab,bag(h,item.prefab)+1,needed,eligible)
    end
    local kind=KINDS[plan.id]
    if plan.stage=="outbound" then
        local p=plan.tile
        local trip=outing or {id=plan.id,x=p.x,z=p.z,input=item.prefab,phase="outbound",route=History.Route(s.home,p),
            startedAt=time(),leftHome=s.homeDistance<=8,homeX=s.home.x,homeZ=s.home.z,received=0,spent=0}
        local function valid()
            local known=state.pigKing
            if not known or known.x~=p.x or known.z~=p.z or trip.cancelCause or not item:IsValid()
                or item.components.inventoryitem:GetGrandOwner()~=h.actor then return false end
            local safe,eta=safeJourney(h,s.home,p,plan.lane)
            return safe and enoughTime(h.actor,item,eta)
        end
        if not valid() or Rations.Plan(h,plan.roundTrip,{id=plan.id,target=plan}).kind~="ready" then return false end
        trip.visitX,trip.visitZ=state.pigKing.visitX,state.pigKing.visitZ
        if trip.lane and trip.lane.key~=plan.lane.key then trip.disrupted=true end
        trip.lane=plan.lane
        trip.departure=trip.departure or departure(h,plan)
        state.exchange=trip
        return Routes.Walk(h,trip,false,s.home,villageApproach(h,trip),valid)
    end
    local p=v:GetPosition()
    local trip={id=plan.id,forGold=plan.forGold,forFood=plan.forFood,x=p.x,z=p.z,input=item.prefab,expected=kind.output=="goldnugget" and item.components.tradable.goldvalue or 1,
        beforeInput=bag(h,item.prefab),beforeOutput=bag(h,kind.output),beforeGround=loose(kind.output,p.x,p.z),received=0,spent=0,
        leftHome=s.homeDistance<=8,freshness=item.components.perishable:GetPercent(),
        lifeRemaining=item.components.perishable.perishremainingtime,startedAt=time(),offeredAt=time(),phase="offering"}
    if plan.id=="gold_trade" then
        trip.route,trip.lane=History.Route(s.home,p),plan.lane
        trip.homeX,trip.homeZ=s.home.x,s.home.z
        trip.departure=outing and outing.departure or departure(h,plan)
    end
    if state.pigKing and plan.id=="gold_trade" then trip.visitX,trip.visitZ=state.pigKing.visitX,state.pigKing.visitZ end
    if outing then
        trip.leftHome,trip.startedAt,trip.disrupted=outing.leftHome,outing.startedAt,outing.disrupted
        trip.routeEvents=outing.routeEvents
    end
    if outing and outing.lane and trip.lane and outing.lane.key~=trip.lane.key then trip.disrupted=true end
    local function eligible()
        if not item:IsValid() or item.components.inventoryitem:GetGrandOwner()~=h.actor then return false end
        if plan.id=="bird_trade" and ((h:counts()[item.prefab] or 0)<=Spend.Hold(h,item.prefab)
            or require("robot/causes").Bird(v)~="bird_egg") then return false end
        if plan.forFood and not Trade.MealCage(h,v) then return false end
        if plan.needsMeal and require("wicker_food_policy").NeedsFood(h.actor,h)~=plan.needsMeal then return false end
        if plan.mealStock then
            local counts=h:counts()
            for name,n in pairs(plan.mealStock) do
                if (counts[name] or 0)-Spend.Hold(h,name)~=n then return false end
            end
        end
        if not canGive(h,v,item) then return false end
        if plan.id=="gold_trade" then
            local safe,eta,total=safeJourney(h,s.home,p,trip.lane)
            if not safe or not enoughTime(h.actor,item,eta) then return false end
            local counts=h:counts()
            if (counts.bird_egg or 0)<=math.max(Spend.Hold(h,"bird_egg"),h:target("bird_egg",2))
                or (counts.goldnugget or 0)>=h:target("goldnugget",6) then return false end
            return not h.actor:IsNear(v,5) or Rations.Plan(h,total,plan).kind=="ready"
        end
        return true
    end
    local function submitted()
        state.exchange=trip
    end
    local sent=h:action(v,ACTIONS.GIVE,item,eligible,function()
        submitted()
        trip.spent=trip.beforeInput-bag(h,trip.input)
        -- Keep the pre-GIVE ground baseline even when payout spawns in the
        -- same native callback or immediately merges with another stack.
        trip.offeredAt=time()
        trip.phase="await_reward"
        if Routes.TookPath(trip.lane) and trip.spent==1 and not trip.disrupted and trip.leftHome then
            state.inst.components.wicker_experience:RecordMetric(trip.lane.key,"outbound",trip.offeredAt-trip.startedAt)
        end
        print(string.format("[Wickerbot] EXCHANGE_GIVE %s %s spent=%d",trip.id,trip.input,trip.spent))
        return trip.spent==1
    end,"GIVE_"..item.prefab,nil,submitted)
    if not sent then state.exchange=outing end
    return sent
end

return Trade
