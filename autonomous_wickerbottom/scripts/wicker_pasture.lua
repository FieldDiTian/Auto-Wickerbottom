-- A grazing site is a remembered location, never a live view of a remote herd.
local Pen=require("wicker_beefalo_pen")
local Nav=require("wicker_land_navigation")
local Storage=require("wicker_storage")
local manureGap=require("wicker_farm_nutrients").ManureSupplyGap
local Pasture={}
local SIGHT,LEG,ARRIVAL=21,10,7
local OMIT={"INLIMBO","FX","NOCLICK","outofreach","playerghost"}
local TAGS={"fertilizer","beefalo","_combat","fire"}
local PATH={ignorewalls=false,ignorecreep=true,allowocean=false}

local function clock() return (TheWorld.state.cycles+TheWorld.state.time)*TUNING.TOTAL_DAY_TIME end
local function ledger()
    local state=TheWorld.components.wicker_survivor
    state.pastures=state.pastures or {sites={}}
    return state.pastures
end

local function point(row) return Vector3(row.x,0,row.z) end
local function siteKey(x,z) return math.floor(x/4)..","..math.floor(z/4) end
local function routeKey(home,site) return "pasture/"..siteKey(home.x,home.z).."/"..siteKey(site.x,site.z) end
local function loose(v)
    return v:IsValid() and v.prefab=="poop" and not v:IsInLimbo() and v.components.inventoryitem and not v.components.inventoryitem.owner
end
local function scene(h)
    local actor=h.actor
    local pos=actor:GetPosition()
    local old=h.pastureSight
    if old and GetTime()<old.untilTime and old.from:DistSq(pos)<9 then return old end
    local view={from=pos,untilTime=GetTime()+1.5,droppings={},cows={},dangers={}}
    for _,v in ipairs(TheSim:FindEntities(pos.x,0,pos.z,SIGHT,nil,OMIT,TAGS)) do
        if v~=actor and v:IsValid() then
            local cow=v.prefab=="beefalo"
            if cow then view.cows[#view.cows+1]=v end
            if loose(v) then view.droppings[#view.droppings+1]=v end
            if cow or v:HasTag("hostile") or v:HasTag("werepig") or v:HasTag("fire") or v.components.combat and v.components.combat.target==actor then
                view.dangers[#view.dangers+1]=v
            end
        end
    end
    h.pastureSight=view
    return view
end

-- Check both the destination and the approach to it. Starting within a danger
-- radius still permits a step away from the animal.
local function clearance(h,to,picking)
    local from=h.actor:GetPosition()
    local dx,dz=to.x-from.x,to.z-from.z
    local length=dx*dx+dz*dz
    for _,v in ipairs(scene(h).dangers) do
        if v:IsValid() and (v.prefab~="beefalo" or Pen.UnsafeCow(v)) then
            local p=v:GetPosition()
            local u=length>0 and math.max(0,math.min(1,((p.x-from.x)*dx+(p.z-from.z)*dz)/length)) or 0
            local x,z=from.x+u*dx-p.x,from.z+u*dz-p.z
            local radius=v.prefab=="beefalo" and TUNING.BEEFALO_TARGET_DIST+4 or 9
            local start=from:DistSq(p)
            local finish=to:DistSq(p)
            if x*x+z*z<math.min(start-.01,radius^2) or finish<radius^2 and (picking or finish<=start+.1) then return false end
        end
    end
    return true
end

function Pasture.SafePickup(h,v)
    return loose(v) and h.actor:GetPosition():DistSq(v:GetPosition())<=SIGHT^2 and clearance(h,v:GetPosition(),true)
end

local function penPlan(h,pen,item,leaving)
    local v=leaving and pen.gate or item
    return {kind=leaving and "pen_exit" or "pickup",entity=v,item="poop",pen=pen,penTransit=true,
        urgency=98,seconds=3,distance=math.sqrt(h.actor:GetDistanceSqToInst(v)),
        reason=leaving and "leave the beefalo pen" or "collect manure through the pen gate"}
end

function Pasture.Collect(h,plan)
    local v,pen=plan.entity,plan.pen
    local function needed()
        return Pasture.SafePickup(h,v) and (not pen or Pen.Safe(h,pen))
            and manureGap(h,h:counts())>0 and h.actor.components.inventory:CanAcceptCount(v,1)>0
    end
    if not needed() then return false end
    if pen then
        h.penVisit={pen=pen,target=v}
        local moving=Pen.Enter(h,pen,needed)
        if moving~=nil then return moving end
    end
    return h:pickup(v,needed)
end

function Pasture.LeavePen(h,plan)
    return Pen.Leave(h,plan.pen)
end

local function siteAt(s,pos)
    local nearest,best
    for _,site in ipairs(s.sites) do
        local d=(site.x-pos.x)^2+(site.z-pos.z)^2
        if d<28^2 and (not best or d<best) then nearest,best=site,d end
    end
    if nearest then return nearest end
    if #s.sites>=48 then
        local index
        for i,site in ipairs(s.sites) do
            if (not s.trip or s.trip.key~=site.key) and (not index or site.seen<s.sites[index].seen) then index=i end
        end
        if index then table.remove(s.sites,index) end
    end
    local site={x=pos.x,z=pos.z,key=siteKey(pos.x,pos.z),seen=clock()}
    s.sites[#s.sites+1]=site
    return site
end

local function remember(s,pos,kind)
    local site=siteAt(s,pos)
    site.seen=clock()
    if kind=="herd" then site.herd=true
    elseif kind=="savanna" then site.savanna=true
    elseif kind=="poop" then
        site.droppings=true
        site.poopX,site.poopZ=pos.x,pos.z
        if site.cause=="empty" then site.retry=nil; site.cause=nil end
    end
    return site
end

local function postpone(site,reason)
    site.retry=clock()+TUNING.TOTAL_DAY_TIME*(reason=="unsafe" and .5 or .25)
    site.cause=reason
    if reason=="empty" then site.droppings=false; site.poopX,site.poopZ=nil,nil end
end

local function domestic(cow)
    local c=cow.components
    return cow:HasTag("domesticated") or c.domesticatable and c.domesticatable:GetDomestication()>0
        or c.wicker_beefalo_training and c.wicker_beefalo_training.goal or c.follower and c.follower.leader
        or c.rideable and c.rideable.saddle
end

local function outsidePen(h,v)
    local pen,enclosed=Pen.Find(h,v,function() return true end)
    return not pen and not enclosed
end

local function wildPile(h,store,v)
    if not loose(v) or not outsidePen(h,v) or require("wicker_pig_village").IsFieldStock(v) then return false end
    local pos=v:GetPosition()
    local grazed=TheWorld.Map:GetTileAtPoint(pos:Get())==WORLD_TILES.SAVANNA
    for _,cow in ipairs(scene(h).cows) do
        if cow:IsValid() then
            local distance=pos:DistSq(cow:GetPosition())
            if domestic(cow) then
                -- Native manure appears one unit behind the animal. Exclude a
                -- known domestic animal's feet, including outside its fence.
                if distance<=2^2 then return false end
            elseif distance<=SIGHT^2 and outsidePen(h,cow) then grazed=true end
        end
    end
    if grazed then return true end
    for _,site in ipairs(store.sites) do
        if site.herd and pos:DistSq(point(site))<=28^2 then return true end
    end
    return false
end

local function nextPoint(h,to)
    local from=h.actor:GetPosition()
    local dx,dz=to.x-from.x,to.z-from.z
    local distance=math.sqrt(dx*dx+dz*dz)
    if distance<.1 then return end
    local length=math.min(LEG,distance)
    local bearing=math.atan2(dz,dx)
    for _,offset in ipairs({0,.48,-.48,.9,-.9}) do
        local dir=bearing+offset
        local pt=Vector3(from.x+math.cos(dir)*length,0,from.z+math.sin(dir)*length)
        if clearance(h,pt) and Nav.Leg(h.actor,from,pt) and not require("wicker_land_navigation").NearHole(TheWorld.Map,pt)
            and TheWorld.Pathfinder:IsClear(from.x,0,from.z,pt.x,0,pt.z,PATH) then return pt end
    end
end

-- Several remembered sites can share the same outbound leg. Keep evidence at
-- the place walking failed, scoped to this hearth and direction of travel.
local function sameHome(row,home)
    return (row.homeX-home.x)^2+(row.homeZ-home.z)^2<=1
end

local function blockedApproach(store,home,from,to,key)
    local rows=store.blockedApproaches
    if not rows or #rows==0 then return false end
    local dx,dz=to.x-from.x,to.z-from.z
    local length=math.sqrt(dx*dx+dz*dz)
    if length<1 then return false end
    dx,dz=dx/length,dz/length
    local now=clock()
    local atHome=from:DistSq(home)<=ARRIVAL^2
    for _,row in ipairs(rows) do
        if row.retry>now and sameHome(row,home) and dx*row.dx+dz*row.dz>.8 then
            local x,z=row.x-from.x,row.z-from.z
            local along=x*dx+z*dz
            local across=math.abs(x*dz-z*dx)
            local sameStart=atHome and (row.x-home.x)^2+(row.z-home.z)^2<=ARRIVAL^2
            if (along>=-1 or sameStart) and along<length and (across<=LEG*1.4 or key==row.key and atHome) then
                return true
            end
        end
    end
    return false
end

local function failApproach(store,trip,from,to,reason)
    -- Return legs and duplicate native failure/timeout callbacks do not
    -- establish that another outbound route is blocked.
    if store.trip~=trip or trip.returning then return end
    trip.returning,trip.reason,trip.interrupted=true,reason,true
    local dx,dz=to.x-from.x,to.z-from.z
    local length=math.sqrt(dx*dx+dz*dz)
    if length<.1 then return end
    dx,dz=dx/length,dz/length
    local rows=store.blockedApproaches or {}
    store.blockedApproaches=rows
    local home=Vector3(trip.homeX,0,trip.homeZ)
    local count=1
    for i=#rows,1,-1 do
        local row=rows[i]
        if sameHome(row,home) and (row.x-from.x)^2+(row.z-from.z)^2<=LEG^2 and dx*row.dx+dz*row.dz>.8 then
            if clock()-row.retry<TUNING.TOTAL_DAY_TIME then count=math.min(3,row.count+1) end
            table.remove(rows,i)
            break
        end
    end
    if #rows>=24 then table.remove(rows,1) end
    local delay=TUNING.TOTAL_DAY_TIME*.5*2^(count-1)
    rows[#rows+1]={key=trip.key,homeX=home.x,homeZ=home.z,x=from.x,z=from.z,dx=dx,dz=dz,
        goalX=to.x,goalZ=to.z,count=count,retry=clock()+delay,reason=reason}
    print(string.format("[Wickerbot] PASTURE_BLOCKED site=%s from=(%.1f,%.1f) towards=(%.1f,%.1f) retry_in=%.0f reason=%s",
        trip.key,from.x,from.z,to.x,to.z,delay,reason))
end

function Pasture.Remember(h,home,danger)
    local s=ledger()
    local trip=s.trip
    if trip then
        local hounds=TheWorld.components.hounded
        local reason=danger or (hounds and (hounds:GetWarning() or hounds:GetAttacking()) and "hound warning")
        if not home or home:DistSq(Vector3(trip.homeX,0,trip.homeZ))>1 then reason=reason or "home anchor changed" end
        if reason then trip.reason=trip.reason or reason; trip.returning,trip.interrupted=true,true end
    end
    local view=scene(h)
    if h.lastPastureView==view then return end
    h.lastPastureView=view
    local ordered=h.playerOrder and h.playerOrder.kind=="pasture_manure"
    local function distant(p) return not home or home:DistSq(p)>30^2 end
    local pos=view.from
    -- Recheck only from the observed obstruction, never from a remote base.
    -- A path rejected by native WALKTO keeps its timeout: a geometric probe
    -- alone already passed there once and is no new evidence.
    if home and not trip then
        local rows=s.blockedApproaches or {}
        for i=#rows,1,-1 do
            local row=rows[i]
            if row.reason=="no clear or safe approach" and sameHome(row,home)
                and (pos.x-row.x)^2+(pos.z-row.z)^2<=1 and nextPoint(h,Vector3(row.goalX,0,row.goalZ)) then
                table.remove(rows,i)
            end
        end
    end
    local terrain=TheWorld.Map:GetTileAtPoint(pos:Get())
    if terrain==WORLD_TILES.SAVANNA and (ordered or distant(pos)) then remember(s,pos,"savanna") end
    for _,v in ipairs(view.cows) do
        local p=v:GetPosition()
        if not domestic(v) and (ordered and outsidePen(h,v) or distant(p)) then
            local site=remember(s,p,"herd")
            if Pen.UnsafeCow(v) then postpone(site,"unsafe") end
        end
    end
    for _,v in ipairs(view.droppings) do
        if loose(v) and (distant(v:GetPosition()) or ordered and wildPile(h,s,v)) and clearance(h,v:GetPosition(),true) then
            remember(s,v:GetPosition(),"poop")
        end
    end
end

local function nearby(h,outsideHome,allowed)
    local best,distance
    for _,v in ipairs(scene(h).droppings) do
        if Pasture.SafePickup(h,v) and (not outsideHome or v:GetPosition():DistSq(outsideHome)>30^2)
            and allowed(v) and h:available(v) and h.actor.components.inventory:CanAcceptCount(v,1)>0 then
            local d=h.actor:GetDistanceSqToInst(v)
            if not distance or d<distance then best,distance=v,d end
        end
    end
    return best
end

local function make(h,s,site,stage,goal,entity,reason)
    local here=h.actor:GetPosition()
    local distance=here:Dist(goal)
    local travel=(distance+goal:Dist(s.home))/math.max(s.speed,1)
    local estimate=travel*1.25+8
    if stage=="travel" and here:DistSq(s.home)<=ARRIVAL^2 then
        local model=TheWorld.components.wicker_experience
        if model then estimate=math.max(travel,model:Predict(routeKey(s.home,site),"seconds",estimate)) end
    end
    return {kind="pasture",stage=stage,site=site,entity=entity,tile=point(site),destination=goal,
        distance=distance,seconds=stage=="pickup" and 2 or 4,roundTrip=estimate,
        urgency=stage=="return" and 74 or stage=="pickup" and 70 or site.droppings and 51 or site.herd and 47 or 36,
        reason=reason,item="poop"}
end

local function destination(site)
    return site.poopX and Vector3(site.poopX,0,site.poopZ) or point(site)
end

local function grassland(site)
    return site.herd or site.savanna or TheWorld.Map:GetTileAtPoint(site.x,0,site.z)==WORLD_TILES.SAVANNA
end

-- An issuer can share the savanna terrain they have mapped. Only the bot's own
-- local sighting can establish that a wild herd or a manure pile is there.
function Pasture.ReadMap(h,order)
    local last=h.pastureMapRead
    if last and last.id==order.id and last.untilTime>GetTime() then return end
    if not last or last.id~=order.id then h.pastureSight=nil end
    h.pastureMapRead={id=order.id,untilTime=GetTime()+30}
    local explorer
    for _,v in ipairs(AllPlayers or {}) do
        if v.userid==order.user and v.CanSeePointOnMiniMap and v.player_classified and v.player_classified.MapExplorer then explorer=v;break end
    end
    if not explorer then return end
    for _,node in ipairs(TheWorld.topology and TheWorld.topology.nodes or {}) do
        local x,z=node.x,node.y
        if x and z and TheWorld.Map:GetTileAtPoint(x,0,z)==WORLD_TILES.SAVANNA
            and explorer:CanSeePointOnMiniMap(x,0,z) then remember(ledger(),Vector3(x,0,z),"savanna") end
    end
end

local function survey(h,s,o)
    local from=h.actor:GetPosition()
    local examined=o.surveyed or {}
    o.surveyed=examined
    local function cell(pos) return math.floor(pos.x/12)..","..math.floor(pos.z/12) end
    examined[cell(from)]=true
    local best,rank
    for i=0,7 do
        local a=((o.heading or 0)+i)*math.pi/4
        local p=Vector3(from.x+16*math.cos(a),0,from.z+16*math.sin(a))
        if not examined[cell(p)] and clearance(h,p) and require("wicker_trade_search").LocalRoute(h,p) then
            local score=(TheWorld.Map:GetTileAtPoint(p:Get())==WORLD_TILES.SAVANNA and 10000 or 0)+p:Dist(s.home)-i/8
            if not rank or score>rank then best,rank=p,score end
        end
    end
    if best then
        local site={x=best.x,z=best.z,key=siteKey(best.x,best.z)}
        local plan=make(h,s,site,"travel",best,nil,"look for grazing herds or savanna")
        plan.survey=true
        return plan
    end
end

function Pasture.Observe(h,s,gap,order)
    local store=ledger()
    local trip=store.trip
    if trip and trip.orderId and not order then
        if h.playerOrder and h.playerOrder.kind=="pasture_manure" and h.playerOrder.id==trip.orderId then return end
        trip.returning,trip.interrupted=true,true
    end
    local here=h.actor:GetPosition()
    if not h.checkedPenOnLoad and s.home then
        h.checkedPenOnLoad=true
        -- A borrowed open gate has no ownership receipt in the save. If the
        -- actor loaded inside it, a safe exit still remains available.
        if not h.openGate then
            local pen=Pen.Find(h,h.actor)
            if pen then h.penVisit={pen=pen,leaving=true} end
        end
    end
    local visit=h.penVisit
    if visit then
        local pen,item=visit.pen,visit.target
        if pen.gate:IsValid() then
            if not order and not visit.leaving and gap>0 and not s.hounds and item and h:available(item) and Pasture.SafePickup(h,item)
                and Pen.Safe(h,pen) and h.actor.components.inventory:CanAcceptCount(item,1)>0 then
                s.pen=false
                return penPlan(h,pen,item)
            end
            visit.leaving=true
            if h.openGate~=pen.gate and (Pen.Inside(h,pen) or here:DistSq(pen.gate:GetPosition())<1.3^2) then
                return penPlan(h,pen,nil,true)
            end
        end
        h.penVisit=nil
        if h.openGate then s.pen=true; return end
    end
    local function reachablePile(v)
        if order and not wildPile(h,store,v) then return false end
        local pos=v:GetPosition()
        return s.home:DistSq(pos)<=30^2 or not blockedApproach(store,s.home,here,pos)
    end
    if trip then
        local site=trip.surveySite
        if not site then for _,v in ipairs(store.sites) do if v.key==trip.key then site=v; break end end end
        if not site then store.trip=nil; return end
        if order and trip.orderId~=order.id then
            -- A routine stock run can already be underway when the Guide is used.
            -- Only pickups after accepting this order count toward its delivery.
            local _,held=h.actor.components.inventory:Has("poop",1)
            trip.orderId,trip.orderStartHeld,trip.orderStartPicked=order.id,held,trip.picked
            if not grassland(site) then trip.returning=true;trip.reason="return from previous collection site" end
        end
        local goal=Vector3(trip.goalX,0,trip.goalZ)
        local why=trip.reason
        -- The normal home collector handles fenced pens. A trip already
        -- underway must not turn back for droppings inside the compound.
        local item=nearby(h,not order and s.home or nil,reachablePile)
        if trip.returning or gap<=0 or s.full and not item or s.hounds or site.retry and site.retry>clock() then
            why=why or (gap<=0 and "stock target met" or s.full and "pack full" or s.hounds and "hound warning" or site.cause)
            return make(h,s,site,"return",s.home,nil,why or "return to hearth")
        end
        if item then return make(h,s,site,"pickup",item:GetPosition(),item,"collect observed manure") end
        if order and trip.picked>(trip.orderStartPicked or 0) then
            return make(h,s,site,"return",s.home,nil,"collected visible pasture manure")
        end
        local inspectRange=trip.sawDroppings and SIGHT-4 or ARRIVAL
        if here:DistSq(goal)<=inspectRange^2 then
            if order and trip.surveySite and trip.picked==0 and not order.cancel then
                local nextLeg=survey(h,s,order)
                if nextLeg then return nextLeg end
            end
            return make(h,s,site,"return",s.home,nil,"empty")
        end
        return make(h,s,site,"travel",goal,nil,"revisit observed grazing site")
    end
    if gap<=0 or s.hounds then return end
    local item=nearby(h,nil,reachablePile)
    if item then
        local pos=item:GetPosition()
        if not order and pos:DistSq(s.home)<=30^2 then
            local pen,blocked=Pen.Find(h,item)
            if blocked then return end
            if pen then
                if not Pen.Safe(h,pen) then return end
                local plan=penPlan(h,pen,item)
                -- Initial entry competes as ordinary housework. Only a visit
                -- already in progress gets priority to clear the doorway.
                plan.penTransit,plan.urgency=false,69
                return plan
            end
            return {kind="pickup",entity=item,item="poop",urgency=69,seconds=2,
                distance=here:Dist(pos),reason="collect nearby manure"}
        end
        return make(h,s,siteAt(store,pos),"pickup",pos,item,"collect observed manure")
    end
    if s.full and (not order or not h:canReceive("poop")) then return end
    local best,score
    for _,site in ipairs(store.sites) do
        local goal=destination(site)
        local wanted=order and grassland(site) or not order and s.home:DistSq(goal)>30^2
        if wanted and (not site.retry or site.retry<=clock()) and here:DistSq(goal)>ARRIVAL^2
            and not blockedApproach(store,s.home,here,goal,site.key) then
            local rank=(site.droppings and 60 or site.herd and 32 or 0)-here:Dist(goal)/12
            if not score or rank>score then best,score=site,rank end
        end
    end
    if best then return make(h,s,best,"travel",destination(best),nil,"revisit observed grazing site") end
    return order and survey(h,s,order)
end

local function bringHome(h,s,store,trip)
    local _,held=h.actor.components.inventory:Has("poop",1)
    local supplied=math.min(trip.picked,math.max(0,held-trip.initial))
    local ordered=math.min(trip.picked-(trip.orderStartPicked or 0),math.max(0,held-(trip.orderStartHeld or trip.initial)))
    store.last={site=trip.key,started=trip.started,finished=clock(),picked=trip.picked,brought=supplied,orderId=trip.orderId,orderBrought=ordered,
        reason=trip.reason or "returned to hearth"}
    store.trip=nil
    local model=TheWorld.components.wicker_experience
    if model and supplied>0 and not trip.interrupted then
        model:RecordMetric(trip.route,"seconds",clock()-trip.started)
        model:RecordMetric(trip.route,"manure",supplied)
    end
    if supplied>0 then return "completed","brought "..supplied.." manure to the hearth" end
    return "failed",store.last.reason
end

function Pasture.Work(h,s,plan,order)
    local store=ledger()
    local site=plan.site
    local trip=store.trip
    if order and (h.playerOrder~=order or trip and trip.orderId~=order.id or order.cancel and plan.stage~="return")
        or not order and h.playerOrder and h.playerOrder.kind=="pasture_manure" then return false,"pasture assignment changed" end
    if not trip then
        local _,held=h.actor.components.inventory:Has("poop",1)
        local goal=plan.stage=="pickup" and plan.destination or destination(site)
        trip={key=site.key,sawDroppings=site.droppings or plan.stage=="pickup",goalX=goal.x,goalZ=goal.z,homeX=s.home.x,homeZ=s.home.z,orderId=order and order.id,
            started=clock(),route=routeKey(s.home,site),picked=0,initial=held}
        store.trip=trip
    end
    if plan.survey then
        trip.surveySite,trip.key,trip.goalX,trip.goalZ=site,site.key,site.x,site.z
    end
    if plan.stage=="pickup" then
        if not plan.entity or not Pasture.SafePickup(h,plan.entity) then return false,"manure no longer available",1 end
        return h:pickup(plan.entity,function()
            local requested=order and h.playerOrder==order and not order.cancel and wildPile(h,store,plan.entity)
            local routine=not order and not trip.orderId and not (h.playerOrder and h.playerOrder.kind=="pasture_manure")
            return store.trip==trip and not trip.returning and Pasture.SafePickup(h,plan.entity) and
                (requested or routine and manureGap(h,h:counts())>0)
                and h.actor.components.inventory:CanAcceptCount(plan.entity,1)>0
        end,function(n) trip.picked=trip.picked+n end)
    end
    if plan.stage=="return" then
        trip.returning=true; trip.reason=trip.reason or plan.reason
        if plan.reason=="empty" then postpone(site,"empty") end
        local homeDistance=h.actor:GetPosition():DistSq(s.home)
        local atStores=order and not order.cancel and trip.picked>(trip.orderStartPicked or 0)
            and h.stores and #h.stores>0 and homeDistance<=Storage.RADIUS^2
        -- Inside the household storage area go straight to the chest. The
        -- command acknowledges delivery only after the native transfer.
        if atStores or homeDistance<=ARRIVAL^2 then return bringHome(h,s,store,trip) end
    end
    local dest=plan.destination
    if plan.stage=="return" then
        local here=h.actor:GetPosition()
        local distance=here:Dist(dest)
        dest=Vector3(dest.x+3.5*(here.x-dest.x)/distance,0,dest.z+3.5*(here.z-dest.z)/distance)
    end
    local from=h.actor:GetPosition()
    local pt=nextPoint(h,dest)
    if not pt and plan.stage=="return" and from:DistSq(s.home)<=18^2 then
        -- The hearth is solid, and a chest or fence can block its nearest face.
        -- Test other arrival points that are still within the home receipt radius.
        for i=0,7 do
            local a=i*math.pi/4
            local edge=Vector3(s.home.x+5*math.cos(a),0,s.home.z+5*math.sin(a))
            pt=nextPoint(h,edge)
            if pt and pt:DistSq(s.home)<from:DistSq(s.home) then break end
            pt=nil
        end
    end
    if not pt then
        failApproach(store,trip,from,dest,"no clear or safe approach")
        return false,"no clear or safe approach",4,"pasture"
    end
    local a=BufferedAction(h.actor,nil,ACTIONS.WALKTO,nil,pt)
    a.wickerStep=plan.stage=="return" and "PASTURE_RETURN" or "PASTURE_OUTBOUND"
    a.validfn=function() return store.trip==trip and (plan.stage=="return" or not order or not order.cancel) and clearance(h,pt) end
    a:AddFailAction(function()
        if not a.wickerCancelled then failApproach(store,trip,from,dest,"pasture path failed") end
    end)
    h.submit(a,function()
        failApproach(store,trip,from,dest,"pasture path timed out")
    end)
    return true
end

return Pasture
