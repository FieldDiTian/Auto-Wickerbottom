local Autonomy=require("wicker_autonomy")
local Spend=require("robot/resource_spend")
-- One real player travels through a paired sinkhole, follows short observed
-- stretches of walkable ground and returns to the same surface pantry.
local Fuel=require("wicker_light_fuel")
local Routes=require("wicker_survey_routes")
local Rations=require("wicker_rations")
local Storage=require("wicker_inventory")
local Equipped=require("wicker_equipped_light")
local Hunger=require("robot/homeostasis").Hunger
local Trip=require("robot/expedition")
local Exp={}
local Budget=require("robot/resource_trip")
local STEP,SIGHT=11,21
-- E11: a mission travel step can ask for this round trip when no bulbs are
-- wanted. The trip is an ordinary one with at least this load; what she
-- sees underground is recorded by wicker_mission_facts and comes home in
-- the atlas. The request ({line,node,index}) rides on the trip record.
Exp.MISSION_LOAD=40
local function missionTrip() return Autonomy.TripWanted("cave") end
local NEXT_BEARING=4*(3-math.sqrt(5)) -- golden angle in eighths of a turn
local OMIT={"INLIMBO","NOCLICK","FX","burnt","outofreach"}
local LIGHT=setmetatable({},{__index=function(_,prefab) return require("wicker_light_gear").IsPrefab(prefab) end})
local function now() return GetTime() end
local function dayTime() return (TheWorld.state.cycles+TheWorld.state.time)*TUNING.TOTAL_DAY_TIME end
local function xy(pt) return {x=pt.x,z=pt.z} end
local function vec(p) return Vector3(p.x,0,p.z) end
local function key(p) return math.floor(p.x/8+.5).."/"..math.floor(p.z/8+.5) end
local function state() return TheWorld.components.wicker_shard_travel end
local function localState() return TheWorld.components.wicker_survivor end
local function cave() return TheWorld:HasTag("cave") end
local function held(h,name) local _,n=h.actor.components.inventory:Has(name,1);return n end
local function distance(h,pt) return h.actor:GetPosition():Dist(pt) end
local function lampTime(item)
    if not item or not LIGHT[item.prefab] or not item.components.equippable then return 0 end
    local f=item.components.fueled
    return f and not f:IsEmpty() and f.currentfuel/math.max(.01,f.rate*f.rate_modifiers:Get()) or 0
end
local function usableLamp(item,lighting)
    return (not lighting or item.prefab~="torch") and lampTime(item)>0
end
local function lamps(h,lighting)
    local inv=h.actor.components.inventory
    local total,best,active,activeTime=0,nil,nil,0
    for _,item in ipairs(inv:FindItems(function(v) return usableLamp(v,lighting) end)) do
        local t=lampTime(item)
        total=total+t
        if not best or t>lampTime(best) then best=item end
        if Equipped.Active(h.actor,item) and t>activeTime then active,activeTime=item,t end
    end
    return total,best,active,activeTime
end
local function append(points,p)
    if not points[#points] or vec(points[#points]):DistSq(p)>=8^2 then points[#points+1]=xy(p) end
end
local function hazard(h)
    local w=TheWorld.components.hounded
    return w and (w:GetWarning() or w:GetAttacking())
end
local function stoppedByGround(t)
    return t.stop=="no safe unexplored passage" or t.stop=="path to the next observation is blocked"
end
local function surfacePortals(h)
    local at=h.actor:GetPosition()
    local mem=localState()
    mem.bulbPortals=mem.bulbPortals or {}
    local out,seen={},{}
    for _,v in ipairs(TheSim:FindEntities(at.x,0,at.z,SIGHT,nil,OMIT,{"migrator","antlion_sinkhole_blocker"})) do
        if v.prefab=="cave_entrance" or v.prefab=="cave_entrance_open" then
            local pos=v:GetPosition()
            local k=key(pos)
            mem.bulbPortals[k]={x=pos.x,z=pos.z,plugged=v.prefab=="cave_entrance"};seen[k]=true;out[k]=v
        end
    end
    for k,row in pairs(mem.bulbPortals) do
        if not seen[k] and at:DistSq(vec(row))<(SIGHT-3)^2 then
            mem.bulbPortals[k]=nil
            local atlas=require("robot/atlas")
            atlas.Forget(atlas.Local(TheWorld),"portal",row)
        end
    end
    local order=h.playerOrder
    if order and order.kind=="bulbs" then
        -- An issuer can direct her to an entrance already visible on their own map.
        for _,player in ipairs(AllPlayers or {}) do
            if player.userid==order.user and player.CanSeePointOnMiniMap
                and player.player_classified and player.player_classified.MapExplorer then
                for _,v in pairs(ShardPortals or {}) do
                    if v.prefab=="cave_entrance" or v.prefab=="cave_entrance_open" then
                        local pos=v:GetPosition()
                        if at:DistSq(pos)>SIGHT^2 and player:CanSeePointOnMiniMap(pos:Get()) then
                            mem.bulbPortals[key(pos)]={x=pos.x,z=pos.z,plugged=v.prefab=="cave_entrance"}
                        end
                    end
                end
                break
            end
        end
    end
    return out
end
function Exp.Remember(h,home,danger)
    local travel=state()
    if not travel then return end
    local t=travel.trip
    if t and t.kind=="bulbs" and cave() and t.phase=="outbound" and h.bulbArrivalTrip~=t then
        h.bulbArrivalTrip=t
        h.bulbArrivalLightUntil=now()+5
    end
    if t and t.kind=="bulbs" and danger then
        -- A restored miner hat can be in the pack while the native cave
        -- arrival finishes. Darkness still runs Survival's ordinary EQUIP.
        local grace=false
        if danger=="dark" and h.bulbArrivalTrip==t and now()<h.bulbArrivalLightUntil then
            local exit=travel:Portal()
            grace=exit and exit:IsValid() and distance(h,exit:GetPosition())<=8 and lamps(h)>=24
        elseif danger=="dark" and cave() and t.phase=="collect" and not hazard(h) and lamps(h)>=24 then
            -- Survival always takes over in darkness. Allow one brief native
            -- switch to a carried replacement before abandoning this load.
            local hp=h.actor.components.health:GetPercentWithPenalty()
            if h.bulbSwapTrip~=t or not h.bulbSwapUntil then
                h.bulbSwapTrip,h.bulbSwapUntil,h.bulbSwapHealth=t,now()+3,hp
            end
            grace=hp>=.5 and hp>=h.bulbSwapHealth and now()<h.bulbSwapUntil
        end
        if not grace and (not t.stop or stoppedByGround(t)) then t.stop=danger end
    end
    if danger then return end
    if cave() then
        if not t or t.kind~="bulbs" then return end
        Fuel.Remember(h)
        if h.bulbSwapUntil and now()>h.bulbSwapUntil+5 and Equipped.Active(h.actor) then
            h.bulbSwapUntil=nil
        end
        if t.phase=="collect" and not t.stop then append(t.path,h.actor:GetPosition()) end
    elseif home and travel:HasCave() then
        local at=h.actor:GetPosition()
        -- The last MINE replaces the closed entrance with a new entity.
        -- Refresh immediately so the survey does not walk away from it.
        if h.bulbPortalView then
            for _,v in pairs(h.bulbPortalView.list) do
                if not v:IsValid() then h.bulbPortalView=nil;break end
            end
        end
        if not h.bulbPortalView or now()>=h.bulbPortalView.expires or at:DistSq(h.bulbPortalView.p)>9 then
            h.bulbPortalView={p=at,expires=now()+2,list=surfacePortals(h)}
        end
    end
end
local function openLeg(h,point)
    if h.actor:HasTag("playerghost") then
        return require("wicker_ghost_search").Open(h.actor,h.actor:GetPosition(),point)
    end
    return Routes.LocalRoute(h,point)
end
-- Native collision allows a small visual overhang outside a land tile. The
-- pathfinder rejects every path from this starting tile, including the step
-- straight back onto the rock under the player's feet.
local function onEdge(h,pos)
    local m=TheWorld.Map
    return m and not m:IsAboveGroundAtPoint(pos:Get()) and m:IsVisualGroundAtPoint(pos:Get())
        and m:IsPassableAtPoint(pos:Get()) and not h.actor:GetCurrentPlatform()
end
local function edgePath(from,to)
    local m=TheWorld.Map
    local length=from:Dist(to)
    if length>3.1 or not m:IsAboveGroundAtPoint(to:Get()) then return false end
    for _,offset in ipairs({{.5,0},{-.5,0},{0,.5},{0,-.5}}) do
        if not m:IsAboveGroundAtPoint(to.x+offset[1],0,to.z+offset[2]) then return false end
    end
    local n=math.max(1,math.ceil(length/.2))
    local reachedLand=false
    for i=0,n do
        local k=i/n
        local p=Vector3(from.x+(to.x-from.x)*k,0,from.z+(to.z-from.z)*k)
        local land=m:IsAboveGroundAtPoint(p:Get())
        if not land and (reachedLand or not m:IsVisualGroundAtPoint(p:Get()))
            or not m:IsPassableAtPoint(p:Get()) or require("wicker_land_navigation").NearHole(m,p)
            or m:IsGroundTargetBlocked(p) then return false end
        if land then reachedLand=true end
    end
    return true
end
local function edgePoint(h,from,anchor)
    local heading=math.atan2(anchor.z-from.z,anchor.x-from.x)
    for _,radius in ipairs({1.25,2,3}) do
        for i=0,15 do
            local angle=heading+i*math.pi/8
            local p=Vector3(from.x+radius*math.cos(angle),0,from.z+radius*math.sin(angle))
            local id=string.format("%.1f/%.1f",p.x,p.z)
            if (not h.bulbEdgeRetry or (h.bulbEdgeRetry[id] or 0)<=now()) and edgePath(from,p) then return p,id end
        end
    end
end
local function leg(h,goal)
    local from=h.actor:GetPosition()
    local dx,dz=goal.x-from.x,goal.z-from.z
    local d=math.sqrt(dx*dx+dz*dz)
    if d<=1 then return from end
    local len=math.min(STEP,d)
    for _,a in ipairs({0,.5,-.5,1,-1}) do
        local sn,cs=math.sin(a),math.cos(a)
        local q=Vector3(from.x+len*(dx*cs-dz*sn)/d,0,from.z+len*(dx*sn+dz*cs)/d)
        if openLeg(h,q) then return q end
    end
end
-- Underground escape and action margins are shared by departure,
-- the native portal recheck, and every subsequent cave leg.
local EXIT_BUFFER,LEG_BUFFER=16,12
local DEPARTURE=EXIT_BUFFER+LEG_BUFFER+3

local function needsLightingTrip(h,counts)
    return not h.playerOrder and Fuel.LightingBatch(h,counts)>0
end

-- Price a routine outing against the same charge required to depart.
-- Do not reserve a torch, an unattainable trip or fuel already in use
-- by the expedition itself.
function Exp.ProtectCharge(h,work)
    local travel=state()
    if not travel or travel.trip or cave() or not travel:HasCave() then return false end
    local total=lamps(h,true)
    -- Returning to light does not switch the lamp off. The controller
    -- first needs a continuous spell of independent illumination.
    local cost=work+require("wicker_light_control").IDLE
    return total>=DEPARTURE and total-cost<DEPARTURE and needsLightingTrip(h,h.context and h.context.counts)
end
local function harvestTime(goal)
    -- Budget for a patch of single-bulb flowers as well as richer plants.
    return 40+3*goal
end
local function estimate(h,point,home,goal)
    local speed=math.max(1,h.actor.components.locomotor:GetRunSpeed())
    return 1.5*(distance(h,point)+point:Dist(home))/speed+25+harvestTime(goal)
end
local function plan(stage,reason,target,point,t)
    return {stage=stage,reason=reason,entity=target,point=point,seconds=stage=="pick" and 3 or 4,
        urgency=t and 74 or 48,tripActive=t~=nil,lighting=t and t.lighting,
        returning=t and (t.stop~=nil or t.phase=="returning") or false}
end
local function departureLight(h,t,seconds)
    local total,best,active,life=lamps(h,t.lighting)
    local required=t.lighting and DEPARTURE or seconds
    return total>=required and lampTime(best)>=15,best,active,life
end
local function supplies(h,t,seconds,equipForDescent,rows,r)
    r=r or Rations.Plan(h,seconds,{id="bulb_expedition",home=vec(t.home)})
    -- A lighting run cannot fall back to crafting torches. Prove its
    -- charge first, or the very next observation retires the food job.
    if not t.lighting and r.kind~="ready" then return "rations",r end
    local ready,best,active,life=departureLight(h,t,seconds)
    if not ready then
        -- The Crown stops glowing at low sanity. Budget a fuelled light
        -- for the return trip, including loose base lamps and spare fuel.
        local gear=require("wicker_light_gear")
        local fuel=require("wicker_fire_fuel")
        local function short(lamp)
            return gear.Refillable(lamp) and lamp.components.fueled:GetPercent()<.99 and h:available(lamp)
        end
        for _,lamp in ipairs(h.actor.components.inventory:FindItems(gear.Refillable)) do
            if short(lamp) and fuel.UseFuel(h,lamp,true,false,function() return short(lamp) end,true) then
                return "refill_lamp",lamp
            end
        end
        local stored
        h:eachStock(function(v,own)
            if not own and usableLamp(v,t.lighting) and lampTime(v)>=15 and (h:counts()[v.prefab] or 0)>Spend.Hold(h,v.prefab)
                then
                if rows then
                    local box=v.components.inventoryitem.owner
                    if box and box:IsValid() then rows[#rows+1]={item=v,point=box:GetPosition(),life=lampTime(v),stage="fetch_lamp",action="FETCH"} end
                end
                if not stored or lampTime(v)>lampTime(stored) then stored=v end
            end
        end)
        local function rank(v)
            if usableLamp(v,t.lighting) and lampTime(v)>=15 and Spend.Hold(h,v.prefab)==0 then
                return lampTime(v)+(gear.Refillable(v) and seconds or 0)
            end
        end
        local spare=require("wicker_spare_gear")
        local loose
        if rows then
            spare.Each(h,rank,function(v)
                rows[#rows+1]={item=v,point=v:GetPosition(),life=lampTime(v),stage="pick_lamp",action="PICKUP"}
                loose=v
            end,24)
        else loose=spare.Find(h,rank,24) end
        if loose and (not stored or lampTime(loose)>=lampTime(stored)) then return "pick_lamp",loose end
        return stored and "fetch_lamp" or "craft_lamp",stored
    end
    if r.kind~="ready" then return "rations",r end
    if equipForDescent and (not active or life<15) then return "equip_lamp",best end
end
local function atSurfacePortal(h,s,home,daylight)
    local options=h.bulbPortalView and h.bulbPortalView.list or {}
    local rows={}
    local travel=state()
    local atlas=require("robot/atlas")
    local view=atlas.RouteMap(TheWorld)
    local known={}
    for _,p in ipairs(view and view.portal or {}) do known[key(p)]=p.confidence end
    for k,c in pairs(localState().bulbPortals or {}) do
        local v=options[k]
        if not v or v:IsValid() and (travel:CanEnter(v) or v.prefab=="cave_entrance" and travel:CanOpen(v)) then
            local pt=vec(c)
            local dist=distance(h,pt)
            local confidence=v and 1 or known[k] or 0
            if v or dist>SIGHT-3 then
                rows[#rows+1]={id=k,point=pt,entity=v,distance=dist,confidence=confidence}
            end
        end
    end
    if #rows==0 then return end
    local p,status=Trip.Portal(h,s,rows,home,daylight,view)
    return p and p.point,p and p.entity,status
end
local function plugged(point,gate)
    if gate then return gate.prefab=="cave_entrance" end
    local row=point and (localState().bulbPortals or {})[key(point)]
    return row and row.plugged
end

local function prepareGate(h,gate,valid)
    local Kit=require("robot/resource_kit")
    local function planKit()
        if valid() then return Kit.Plan(h,ACTIONS.MINE,"pickaxe",gate,TUNING.ROCKS_MINE) end
    end
    local step,why=planKit()
    if not step then
        require("robot/resource_outcome").Note(h,h.resourceWorker or "bulbs","prepare",why,gate,"pickaxe")
        return false,why or "gate changed",2,"expedition_route"
    end
    if step.kind=="ready" then return nil end
    return Kit.Work(h,step,planKit)
end

local function cacheKey(t) return (t.surfacePortal and key(t.surfacePortal) or "survey") end
local function finish(h,t,reason)
    local mem,tick=localState(),dayTime()
    reason=t.stop or t.returnReason or reason
    if t.mission then Autonomy.TripEnded(h,t.mission,reason) end
    mem.lastBulbTrip={home=t.home,entrance=t.surfacePortal,goal=t.goal,picked=t.picked or 0,chilled=t.chilled or 0,
        reason=reason,time=tick,heading=t.heading,surfaceRadius=t.surfaceRadius,
        untilTime=tick+((t.picked or 0)>0 and TUNING.SEG_TIME or TUNING.TOTAL_DAY_TIME/4),key=cacheKey(t)}
    state().trip=nil
    return "completed",reason
end
local function nearHome(h,t)
    local home=vec(t.home)
    -- A retreat can already have brought the scout to a home chest.
    -- Drop the stale outward trail, never the harvest or a delivery.
    return distance(h,home)<=7 or t.lighting and not t.orderId and not t.mission
        and require("wicker_retreat").BackAtCamp(h,home)
end
local function returning(h,trail,point)
    trail=trail or {}
    local from=h.actor:GetPosition()
    if from:DistSq(point)<=SIGHT^2 and openLeg(h,point) then return point end
    for i=#trail,1,-1 do
        if from:DistSq(vec(trail[i]))<4^2 then for j=#trail,i,-1 do trail[j]=nil end end
    end
    local tail=trail[#trail] and vec(trail[#trail])
    -- A chase can take her past the stairs and off the survey trail.
    -- Rejoin an earlier visible leg if possible. Otherwise route toward
    -- the real exit when even that is closer than the lost waypoint.
    if tail and from:DistSq(tail)>SIGHT^2 then
        for i=1,#trail-1 do
            local p=vec(trail[i])
            if from:DistSq(p)<=SIGHT^2 and openLeg(h,p) then return p end
        end
        if from:DistSq(point)<from:DistSq(tail) then return point end
    end
    return tail or point
end
local function retraceDistance(from,trail,goal)
    local length=0
    for i=#(trail or {}),1,-1 do
        local p=vec(trail[i])
        length,from=length+from:Dist(p),p
    end
    return length+from:Dist(goal)
end
local function returnFuel(h,t,anchor)
    local pos=h.actor:GetPosition()
    local caveLength=pos:Dist(anchor)
    if caveLength>SIGHT or not openLeg(h,anchor) then
        caveLength=retraceDistance(pos,t.path,anchor)
    end
    local surfaceLength=t.surfacePortal and retraceDistance(vec(t.surfacePortal),t.surfacePath,vec(t.home)) or 0
    local speed=math.max(1,h.actor.components.locomotor:GetRunSpeed())
    local retreat=EXIT_BUFFER+1.6*caveLength/speed
    local surface=1.6*surfaceLength/speed
    local lightLeft=t.surfaceDusk and math.max(0,t.surfaceDusk-dayTime()-retreat-LEG_BUFFER) or 0
    return retreat+math.max(0,surface-lightLeft),retreat
end
local function acidExposure(h,t)
    local c=h.actor.components
    return t.lighting and TheWorld.state.isacidraining and c.acidlevel
        and not c.acidlevel.ignoreacidrainticks and not c.rainimmunity
        and not c.inventory:EquipHasTag("acidrainimmune")
        and (c.moisture and c.moisture:_GetMoistureRateAssumingRain() or TheWorld.state.precipitationrate)>0
end
-- Allow one more collection leg only if the return to the stairs is safe.
-- Once committed, keep heading out even if a warmer patch clears the forecast.
local function returnRisk(h,t,anchor,retreat)
    if h.actor.components.health:GetPercentWithPenalty()<.5 then return "low health underground" end
    if not t.lighting then return end
    if acidExposure(h,t) then return "exposed to acid rain underground" end
    local risk=require("wicker_climate").Trip(h,nil,retreat+LEG_BUFFER,{point=anchor})
    if risk then return "return before "..risk.direction.." exposure" end
end
-- Spend a carried charge while the return margin is still intact. Native
-- fuel confirmation, including wet fuel, precedes the next route estimate.
local function topUp(h,t,lamp,inspect)
    local function needed()
        return state().trip==t and not t.stop and not hazard(h) and Equipped.Active(h.actor,lamp)
            and require("wicker_light_gear").Refillable(lamp) and lamp.components.fueled:GetPercent()<.65
            and held(h,"lightbulb")>h:reserved("lightbulb")
    end
    return needed() and require("wicker_fire_fuel").UseFuel(h,lamp,false,false,needed,inspect)
end
-- A remembered patch only gives a bearing. A blocked or harvested
-- approach may have been the last thing she saw before turning around.
local function knownBed(pos,anchor,limit,lighting)
    local beds,now={},dayTime()
    for _,r in pairs(localState().bulbPatches or {}) do
        local q=vec(r)
        if r.ready<=now and q:DistSq(anchor)<limit^2 and pos:DistSq(q)>SIGHT^2 then
            local id=key(q)
            local bed=beds[id] or {point=q,amount=0}
            bed.amount=bed.amount+(r.amount or 1)
            if pos:DistSq(q)<pos:DistSq(bed.point) then bed.point=q end
            beds[id]=bed
        end
    end
    local best,score
    for _,bed in pairs(beds) do
        local value=(lighting and bed.amount or 1)/pos:Dist(bed.point)
        if not score or value>score then best,score=bed.point,value end
    end
    return best
end

local function fieldPenalty(q)
    -- Inspect only the reachable endpoint of this short visible leg.
    local map=TheWorld.Map
    local room=map.GetTopologyIDAtPoint and map:GetTopologyIDAtPoint(q:Get())
    if room and room:find("LightPlantField",1,true) then return 0 end
    if map.GetTileAtPoint and map:GetTileAtPoint(q:Get())==WORLD_TILES.MUD then return STEP end
    return 2*STEP
end

local function nextSurvey(h,t,anchor,options)
    local pos=h.actor:GetPosition()
    local k=key(pos)
    local visited=t.visited or {}
    local offset=t.heading or 0
    local below=cave()
    local limit=below and (60+t.goal) or t.surfaceRadius or 65
    local bed=below and knownBed(pos,anchor,limit,t.lighting)
    local atlas=require("robot/atlas")
    local map=t.lighting and not below and atlas.Local(TheWorld)
    local grid=map and atlas.Explored(map)
    local explored=require("robot/explored")
    local best,score
    local function candidate(q,i)
        local cell=key(q)
        if cell==k or visited[cell] or q:DistSq(anchor)>limit^2 then return end
        -- A completed pick can move the actor without a survey receipt.
        -- Also cover grid boundaries and the native arrival tolerance.
        if below then
            for _,p in ipairs(t.path or {}) do
                if (q.x-p.x)^2+(q.z-p.z)^2<4^2 then return end
            end
        end
        if not Routes.LocalRoute(h,q) then return end
        local penalty=(limit-q:Dist(anchor))/4+i*.1
        if below then
            if bed then penalty=penalty+STEP+q:Dist(bed)-pos:Dist(bed) end
            if t.lighting then penalty=penalty+fieldPenalty(q) end
        elseif t.lighting then
            -- Score the facing edge of the next view using only cells she
            -- has already seen. Prefer short trips to new ground. Rotate
            -- the bearing between outings only to break equivalent ties.
            local facing=math.atan2(q.z-pos.z,q.x-pos.x)
            local seen=0
            if grid then
                for j=-1,1 do
                    local angle=facing+j*math.pi/4
                    if explored.Seen(grid,q.x+SIGHT*math.cos(angle),q.z+SIGHT*math.sin(angle)) then
                        seen=seen+1
                    end
                end
            end
            penalty=seen*explored.CELL+q:Dist(anchor)-STEP*math.cos(facing-offset*math.pi/4)
        end
        if options then options[#options+1]={point=q,penalty=penalty} end
        if not score or penalty<score then best,score=q,penalty end
    end
    -- Compare every approach under the same coverage and safety checks.
    -- Probe a shorter step when walls block all the full strides.
    local bearing=bed and math.atan2(bed.z-pos.z,bed.x-pos.x) or offset*math.pi/4
    for pass=1,(below or t.lighting) and 2 or 1 do
        for i=0,7 do
            local angle=bearing+i*math.pi/4
            candidate(Vector3(pos.x+STEP/pass*math.cos(angle),0,pos.z+STEP/pass*math.sin(angle)),i)
        end
        if best then break end
    end
    return best
end
local function chooseFlower(h,t,options)
    local best,rank,tooLarge
    local room=Fuel.BulbPackRoom(h)
    for _,v in ipairs(Fuel.Remember(h)) do
        if Fuel.IsBulbPlant(v) and v.components.pickable:CanBePicked() and h:available(v) then
            local yield=v.components.pickable.numtoharvest or 1
            if yield>room or t.picked+yield>80 then
                tooLarge=tooLarge or Routes.LocalRoute(h,v:GetPosition())
            else
                local value=-Trip.PickPenalty(t,yield)-distance(h,v:GetPosition())/math.max(1,h.actor.components.locomotor:GetRunSpeed())
                if Routes.LocalRoute(h,v:GetPosition()) then
                    options[#options+1]={entity=v,point=v:GetPosition(),count=yield}
                    if not rank or value>rank then best,rank=v,value end
                end
            end
        end
    end
    return best,tooLarge
end
local function cargo(h)
    local free,rows=Storage.PackSurplus(h,"lightbulb")
    if free<=0 then return end
    for _,r in ipairs(rows) do
        if r.id=="lightbulb" and r.n>r.keep then
            local dest,room=Storage.Destination(h,r.item,r.n-r.keep,"icebox")
            if dest then return r,dest,room end
        end
    end
end
-- Budget food and light for both shards. Surface weather only follows us
-- as far as the sinkhole. Keep time to walk back if the entrance fails,
-- and recheck each new survey leg rather than forecasting the whole search.
local function surfaceRisk(h,s,home,point,gate)
    if not s.tripClimate then return end
    local speed=math.max(1,h.actor.components.locomotor:GetRunSpeed())
    local walk=point and distance(h,point)+point:Dist(home) or 2*STEP+distance(h,home)
    local margin=gate and gate.prefab=="cave_entrance_open" and 4 or 9
    local seconds=math.ceil(1.6*walk/speed+margin)
    local risk=s.tripClimate(seconds,{id="bulb_expedition",point=point,entity=gate})
    if not risk then return end
    if type(risk)~="table" then return risk,"地表路段体温风险 / Unsafe surface temperature" end
    return risk,risk.direction=="hot" and "去洞口途中有过热风险，需先降温 / Cool down before reaching the sinkhole"
        or "去洞口途中有失温风险，需先取暖 / Warm up before reaching the sinkhole"
end
local function daylight(s)
    if not TheWorld.state.isday then return 0 end
    local clock=TheWorld.net and TheWorld.net.components.clock
    return clock and clock:GetTimeUntilPhase("dusk") or s.untilDark or TUNING.TOTAL_DAY_TIME
end
-- Only a lighting outing can extend surface work beyond dusk. Reserve
-- the exit before spending lamp time, and never borrow from future picks.
local function visibility(s,lighting,seconds)
    return daylight(s)+(lighting and math.max(0,seconds-EXIT_BUFFER-LEG_BUFFER) or 0)
end
local function batchFor(h,counts,lighting)
    if lighting then return Fuel.LightingBatch(h,counts) end
    return Fuel.ExpeditionBatch(h,counts)
end
local function readyAtHome(h,s,mission,lighting)
    if lighting and (h.playerOrder or s.playerOrder or s.moveOrder) then return end
    local function waiting(reason) return nil,reason end
    if not s.home then return waiting("等候家园火堆 / Waiting for a home hearth") end
    if not state():HasCave() then
        return waiting("没有可用的地表荧光花，洞穴分片未连接 / No accessible surface light flowers and no connected cave shard")
    end
    if s.hounds or hazard(h) or s.retreat then return waiting("威胁解除后再出发 / Waiting for the danger to pass") end
    local commanded=h.playerOrder and h.playerOrder.kind=="bulbs"
    -- Armed, with a Deerclops 80 from the hearth, she went down for bulbs. It
    -- was among the iceboxes when she came back, cold, two minutes later (SV1).
    if not commanded and require("wicker_raid").Parked(s.home) then
        return waiting("巨鹿在家附近，先守家 / A Deerclops is near the home")
    end
    -- Optional travel competes with the first settlement for food and
    -- replacement tools. This gate applies only before a new journey.
    if mission and not commanded then
        if s.playerOrder or s.moveOrder or require("wicker_settle").Pioneering(s.home) then
            return waiting("安顿后再远行 / Waiting for a permanent home before optional travel")
        end
        if s.foodUrgent or s.hearthDeadline or s.thermalDeadline or require("wicker_sanity_need").Deficit(h.actor,h)>0 then
            return waiting("先恢复生存状态 / Recovering before optional travel")
        end
    end
    -- A cold or hot resident may need the very gear checked below.
    -- Let the Guide worker prepare it before applying the departure veto.
    if s.commandVeto or s.commandSurvival and (not commanded or s.urgentRemedies)
        or s.need and (not commanded or h.actor.components.hunger:GetPercent()<Hunger.LOW
        or h.actor.components.health:GetPercentWithPenalty()<.5) then
        return waiting("需先补足自身状态 / Recovering before the cave trip")
    end
    local goal,pack,cold=batchFor(h,s.counts,lighting)
    if mission then
        -- The journey is the point: go without a bulb shortage or a fridge.
        if not h:canReceive("lightbulb") then return waiting("背包没有荧光果的位置 / No pack space for bulbs") end
        goal=math.max(goal,Exp.MISSION_LOAD)
    else
        if cold==0 then return waiting("家中冰箱缺少可用空间 / No available home fridge space") end
        if pack==0 or not h:canReceive("lightbulb") then return waiting("背包没有荧光果的位置 / No pack space for bulbs") end
        if goal==0 then return end
        if s.resources and s.resources.kind=="light_fuel" and s.resources.item=="lightbulb" or Fuel.NearbyBulbs(h,s) then return end
    end
    local last=localState().lastBulbTrip
    if last and last.home and vec(last.home):DistSq(s.home)<1 and dayTime()<last.untilTime then
        return waiting("上一趟已返家，稍后重试 / Retrying after the last return: "..tostring(last.reason))
    end
    -- The day flag precedes the light field at dawn. Packing rations
    -- during that fade can consume the lamp reserved for descent.
    if not TheWorld.state.isday or lighting and not require("wicker_dark").AmbientLit(h.actor) then
        return waiting("等到白天再走地表路段 / Waiting for daylight on the surface")
    end
    local fuel=lamps(h,lighting)
    local window=visibility(s,lighting,fuel)
    local pt,entrance,status=atSurfacePortal(h,s,s.home,window)
    if status=="budget" then return waiting("正在计算洞口路线 / Comparing gate routes") end
    local previous=last and last.home and vec(last.home):DistSq(s.home)<1 and not last.entrance and last.surfaceRadius
    local radius
    if lighting then
        -- Limit the search to the returnable distance. A nearby entrance
        -- still gets its own exact travel check, independent of this radius.
        local speed=h.actor.components.locomotor:GetRunSpeed()
        local remaining=window-LEG_BUFFER
        if remaining*speed<3*STEP then return waiting("等下个白天探路 / Waiting for survey daylight") end
        radius=remaining*speed/3
    elseif commanded then
        -- A cave mouth can lie beyond several home work areas. Widen a failed
        -- search while preserving a full return leg within the daylight budget.
        local safeDistance=math.max(0,daylight(s)*h.actor.components.locomotor:GetRunSpeed()/3)
        radius=math.min(safeDistance,previous and previous+32 or 96)
    else
        radius=math.min(140,(previous or 45)+16)
    end
    local seconds=pt and estimate(h,pt,s.home,goal) or harvestTime(goal)+40+radius/3
    if lighting and not pt then
        seconds=harvestTime(goal)+25+window
    end
    if status and not pt or pt and not Budget.Check({source=true,room=true,outward=1.6*distance(h,pt),
        back=1.6*pt:Dist(s.home),speed=math.max(1,h.actor.components.locomotor:GetRunSpeed()),
        daylight=window,margin=12,work=plugged(pt,entrance) and TUNING.ROCKS_MINE or 0}) then
        return waiting("白天剩余时间不够走完地表路段，等天亮再去洞口 / Waiting for enough daylight to reach the sinkhole and return")
    end
    local risk,why=surfaceRisk(h,s,s.home,pt,entrance)
    if risk then
        if type(risk)=="table" then s.bulbClimate=risk end
        return waiting(why)
    end
    if s.commandSurvival then return waiting("需先补足自身状态 / Recovering before the cave trip") end
    if goal==80 then
        local oneStack=seconds-harvestTime(80)+harvestTime(40)
        if fuel<seconds and (lighting or fuel>=oneStack) then
            goal,seconds=40,oneStack
        end
    end
    if mission and not commanded then
        local r=Rations.Plan(h,seconds,{id="bulb_expedition",home=s.home})
        if r.kind=="wait" or r.kind=="cook" and h.strategyAgenda and h.strategyAgenda.foodAlert then
            return waiting("先补充往返口粮 / Waiting for a viable round-trip food supply")
        end
    end
    return goal,seconds,radius,pt,entrance
end
function Exp.Observe(h,s)
    h.bulbNeedsPick=nil
    s.bulbWait,s.bulbClimate=nil,nil
    local travel=state()
    if not travel then return end
    local t=travel.trip
    if t and t.kind~="bulbs" then return end
    -- Keep the return leg for an old autonomous trip after a config change.
    if t and not t.lighting and not t.orderId and not Autonomy.enabled then t.stop=t.stop or "optional travel disabled" end
    if not t then
        if cave() then return end
        local mission=not h.playerOrder and missionTrip()
        local lighting=not mission and not s.playerOrder and not s.moveOrder
            and s.home and TheWorld.state.isday and needsLightingTrip(h,s.counts)
        if not lighting and not Autonomy.CaveOrder(h.playerOrder) then return end
        local goal,seconds,radius,pt,v=readyAtHome(h,s,mission,lighting)
        h.missionTripWait=mission and not goal and seconds or nil
        if not goal then s.bulbWait=seconds;return end
        h.bulbNeedsPick=not v or v.prefab=="cave_entrance"
        local home=s.home
        local last=localState().lastBulbTrip
        local draft={kind="bulbs",lighting=lighting or nil,phase="outbound",home=xy(home),surfacePortal=pt and xy(pt),
            orderId=h.playerOrder and h.playerOrder.kind=="bulbs" and h.playerOrder.id or nil,
            batchVersion=1,goal=goal,baseBulbs=held(h,"lightbulb"),picked=0,chilled=0,
            heading=last and ((last.heading or 0)+NEXT_BEARING)%8 or 0,visited={},path={},surfacePath={xy(h.actor:GetPosition())}}
        draft.surfaceRadius=radius
        if mission then draft.mission={line=mission.line,node=mission.node,index=mission.index} end
        local food=Rations.Plan(h,seconds,{id="bulb_expedition",home=vec(draft.home)})
        local prep,item=supplies(h,draft,seconds,nil,nil,food)
        if lighting and prep=="craft_lamp" then
            s.bulbWait="灯具续航不足以往返 / Insufficient lamp fuel for the round trip"
            return
        end
        local p=plan(prep or "start",prep and "pack food and light for a cave round trip" or "seek lightbulbs in the connected caves",v,pt)
        p.draft,p.item,p.budget,p.carried=draft,item,seconds,food.carried
        local stocked=(s.counts and s.counts.lightbulb or 0)-h:reserved("lightbulb")
        if stocked<=0 then p.urgency=pt and 82 or 72
        elseif (s.counts and s.counts.lightbulb or 0)<Fuel.BulbReserve(h) then p.urgency=pt and 73 or 66 end
        p.distance=pt and distance(h,pt) or 0
        return p
    end
    local step,reason,ent,pt,options
    local pos=h.actor:GetPosition()
    if not t.batchVersion or t.lighting and t.goal<40 then
        if not t.stop and t.phase~="returning" then
            if cave() then t.goal=math.min(80,math.max(40,t.goal or 0))
            else t.goal=batchFor(h,s.counts,t.lighting) end
        end
        t.batchVersion=1
    end
    if cave() then
        local exit=travel:Portal()
        if not exit or not exit:IsValid() then return plan("wait","waiting for the paired cave exit",nil,nil,t) end
        local anchor=exit:GetPosition()
        if t.phase=="outbound" then return plan("arrived","observe arrival at the paired cave stairs",exit,anchor,t) end
        if onEdge(h,pos) then
            local p,id=edgePoint(h,pos,anchor)
            if not p then return plan("wait","waiting for a continuous walkable cave edge",nil,nil,t) end
            local option=plan("edge_step","step from the walkable cave edge onto firm ground",nil,p,t)
            option.edgeID=id
            return option
        end
        local total,lamp,active,life=lamps(h,t.lighting)
        local food=h.actor.components.hunger
        local reserve,retreat=returnFuel(h,t,anchor)
        local leave=t.stop or t.returnReason
        if not leave and t.phase=="collect" then
            leave=returnRisk(h,t,anchor,retreat)
            if leave and t.lighting then t.stop=leave end
        end
        if not leave then
            if hazard(h) then leave="hound warning or attack"
            elseif t.picked>=t.goal then leave="reached the planned bulb load"
            elseif food:GetPercent()<.32 then leave="low hunger underground"
            elseif t.lighting and active and total>reserve and topUp(h,t,active,true) then
                return plan("refill_lamp","refuel before extending the survey",active,nil,t)
            elseif total<reserve+LEG_BUFFER then leave="remaining light needed for the return route"
            elseif not h:canReceive("lightbulb") then leave="no space for more bulbs"
            elseif (t.steps or 0)>=12+t.goal/4 or dayTime()-(t.caveSince or dayTime())>harvestTime(t.goal) then
                leave="finished the safe search window"
            end
        end
        if leave or t.phase=="returning" then
            if not active and lamp and total>2 then step,ent="equip_lamp",lamp
            elseif distance(h,anchor)<=5 then step,ent="ascend",exit
            else step,pt="return_path",returning(h,t.path,anchor) end
            reason=leave or "return to the surface"
        elseif not active or life<12 and lamp~=active then step,ent,reason="equip_lamp",lamp,"keep a working native light underground"
        else
            options={}
            local flower,tooLarge=chooseFlower(h,t,options)
            if flower then step,ent,reason="pick",flower,"pick ripe lightbulbs on the way back to the hearth"
            elseif tooLarge and t.picked>=40 then
                step,reason="turn_back","return with a full stack before the next plant exceeds the load"
            else
                pt=nextSurvey(h,t,anchor,options)
                step,reason=pt and "survey" or "turn_back",pt and "look for cave light flowers along a safe short leg" or "no safe unexplored passage"
            end
        end
    elseif t.phase~="outbound" or t.stop then
        if s.home then t.home=xy(s.home) end
        if not nearHome(h,t) then step,pt,reason="home",vec(t.home),"bring the cave harvest home"
        elseif h.playerOrder and h.playerOrder.kind=="bulbs" and h.playerOrder.remaining<=0 then
            step,reason="finish","completed the requested cold delivery"
        elseif (t.picked or 0)>(t.chilled or 0) then
            local row,fridge=cargo(h)
            if row then step,ent,reason="chill",fridge,"put the harvested lightbulbs in the home icebox"
            else step,reason="finish","back at home; remaining bulbs are carried reserves or await an available icebox" end
        else step,reason="finish",t.stop or "returned to the hearth" end
    else
        local total,lamp,active=lamps(h,t.lighting)
        local window=visibility(s,t.lighting,total)
        local ptSeen,v,status=atSurfacePortal(h,s,vec(t.home),window)
        h.bulbNeedsPick=not v or v.prefab=="cave_entrance"
        local currentBatch=batchFor(h,s.counts,t.lighting)
        if not t.mission then t.goal=math.min(t.goal,currentBatch) end
        local home=vec(t.home)
        local homeDist=retraceDistance(pos,t.surfacePath,home)
        local cost=1.6/math.max(1,h.actor.components.locomotor:GetRunSpeed())
        local homeETA=homeDist*cost
        local margin=LEG_BUFFER+(v and distance(h,v:GetPosition())<=5 and EXIT_BUFFER or 0)
        local surveySteps=(t.orderId or t.lighting) and math.ceil((t.surfaceRadius or 96)/STEP)+8 or 15
        if hazard(h) then step,reason="turn_back","猎犬来袭，先返家 / Hound alert on the surface"
        elseif h.actor.components.hunger:GetPercent()<Hunger.LOW then step,reason="turn_back","饥饿过低，先返家 / Too hungry to continue to the sinkhole"
        elseif total<(t.lighting and EXIT_BUFFER+LEG_BUFFER or 60+homeETA) then step,reason="turn_back","照明只够返程 / Saving remaining light for the trip home"
        -- A survey shares the clothing worker's clock to night. An
        -- actual descent below still requires its own light in daylight.
        elseif t.lighting and not active and not require("wicker_dark").BeforeNight(s.untilDark or daylight(s)) then
            step,ent,reason="equip_lamp",lamp,"secure light before continuing the survey"
        elseif t.lighting and window<homeETA+margin and window>=cost*pos:Dist(home)+margin
            and TheWorld.Map.GetTileCenterPoint and t.pricedStep~=(t.surfaceSteps or 0) then
            step,reason="check_return","核对可走的回家路线 / Check the walk home"
        elseif window<homeETA+LEG_BUFFER then
            step,reason="turn_back","回程照明不足，先返家 / Saving light for the walk home"
        elseif status=="budget" then step,reason="wait","comparing gate routes"
        elseif status and not ptSeen then step,reason="turn_back","no gate within the daylight budget"
        elseif not ptSeen and (t.surfaceSteps or 0)>=surveySteps then
            step,reason="turn_back","搜索范围内没有可用洞口 / No usable sinkhole in the search area"
        elseif t.goal<=0 then step,reason="turn_back","不再需要采集或储物空间不足 / No remaining demand or storage space"
        elseif v and distance(h,v:GetPosition())<=5 then
            local at=v:GetPosition()
            local prep,item=supplies(h,t,estimate(h,at,vec(t.home),t.goal),v.prefab=="cave_entrance_open")
            if t.lighting and window<homeETA+EXIT_BUFFER+LEG_BUFFER then
                step,reason="turn_back","record the gate and preserve light for the return"
            elseif prep=="equip_lamp" then step,ent,reason=prep,item,"equip light before entering the cave"
            elseif prep then step,reason="turn_back","replenish expedition supplies at the surface home"
            else step,ent,pt,reason=v.prefab=="cave_entrance" and "open" or "descend",v,at,"reach the paired surface sinkhole" end
        elseif ptSeen then step,ent,pt,reason="toward",v,ptSeen,"approach the observed sinkhole"
        else
            pt=nextSurvey(h,t,vec(t.home))
            step,reason=pt and "survey" or "turn_back",pt and "survey a safe surface path for a sinkhole" or "no new safe path from home"
        end
        if step~="turn_back" then
            local risk,why=surfaceRisk(h,s,vec(t.home),ptSeen or pt,v)
            if risk then step,reason,ent,pt="turn_back",why,nil,nil end
        end
    end
    local p=plan(step,reason,ent,pt,t)
    p.options=options
    p.item=step=="equip_lamp" and ent or nil
    p.distance=pt and distance(h,pt) or ent and distance(h,ent:GetPosition()) or 0
    return p
end
-- An observed sinkhole may be on the other side of a bay. Choosing only
-- steps toward it gets stuck at the water's edge. Keep the A* in the local
-- worker, never in the trip that is saved and transferred across shards.
-- Both shorelines and cave rims can clip the next grid edge. Check
-- continuous footing as well as local hazards, then shorten the stride.
-- Share the actuator's raid constraint while choosing a waypoint. A
-- rejected return leg cost six seconds per retry while a queen closed in.
local function groundLeg(h,q)
    local from=h.actor:GetPosition()
    local raid=h.context and h.context.raid
    return (not raid or require("wicker_raid").AllowsApproach(raid,from,q))
        and require("wicker_land_navigation").Leg(h.actor,from,q,true)
end
local function solidLeg(h,q)
    return groundLeg(h,q) and openLeg(h,q)
end
-- A spider hole sat three paces off her only way back to the stairs. No leg
-- past it was ever safe, and in winter she stood there 150 s and froze (SV1).
-- A walk back held up this long, or in the cold, runs past what lives there.
Exp.HELD_UP=8
local function pressOn(h,t,goal)
    local held=h.bulbHeld
    local distance=h.actor:GetPosition():Dist(goal)
    -- Measure progress toward this waypoint, not the number of accepted
    -- walks. Returning to the same bend is not progress (SV1).
    if not held or held.trip~=t or held.goal:DistSq(goal)>1 then
        held={trip=t,goal=goal,best=distance,since=now()}
        h.bulbHeld=held
    elseif distance<=held.best-1 then
        held.best,held.since=distance,now()
    elseif now()-held.since>=Exp.HELD_UP and now()>=(held.untilTime or 0) then
        held.untilTime,held.since=now()+20,now()
        print("[Wickerbot] BULB_PRESS_ON past whatever blocks the way back to the stairs")
    end
    local body=h.actor.components.temperature
    local on=now()<(held.untilTime or 0) or body~=nil and body.IsFreezing~=nil and body:IsFreezing()
    if on then require("wicker_route_hazards").Press(h.actor,2) end
    return on
end
local function shortStep(h,goal,closer,clear)
    clear=clear or solidLeg
    local actor=h.actor
    local from=actor:GetPosition()
    local theta=math.atan2(goal.z-from.z,goal.x-from.x)
    local length0=from:Dist(goal)
    local length=math.min(STEP,length0)
    for _,radius in ipairs({length,length*.63,length*.36}) do
        for _,angle in ipairs({0,.5,-.5,1,-1,1.4,-1.4}) do
            local q=Vector3(from.x+radius*math.cos(theta+angle),0,from.z+radius*math.sin(theta+angle))
            if (not closer or q:Dist(goal)<=length0-1) and clear(h,q) then return q end
        end
    end
end
local function surfaceStep(h,t,goal,pricing,forced)
    local actor=h.actor
    if not TheWorld.Map.GetTileCenterPoint or actor:HasTag("playerghost") then return end
    local route=require("wicker_long_route")
    local cache=h.bulbRoute
    if not cache or cache.trip~=t or not cache.goal or cache.goal:DistSq(goal)>.5^2 then
        if cache and cache.longRoute then route.Kill(cache.longRoute) end
        cache={trip=t,goal=goal}
        h.bulbRoute=cache
    end
    local status=route.Status(actor,cache,goal)
    if status=="searching" then return nil,true end
    if status~="found" then return end
    local clear=forced and groundLeg or solidLeg
    local point=route.Next(actor,cache,function(_,from,to)
        return from:DistSq(to)<=SIGHT^2 and clear(h,to)
    end)
    if point and actor:GetPosition():DistSq(point)>1 then return point,false,cache.longRoute end
    -- Next records unreachable nodes on the holder. Discard just the
    -- path, so Status can check the next first step and exclude those
    -- nodes. A greedy fallback here used to undo the last turn each time.
    if cache.longRoute then route.Kill(cache.longRoute);cache.longRoute=nil end
    if cave() and cache.avoid and #cache.avoid>0 and #cache.avoid<route.MAX_MISSES then return nil,true end
    -- Underground, let the return worker apply its closer-only fallback.
    if not pricing and not cave() then return shortStep(h,goal) end
end
-- Replace a winding survey trail only after the same planner used to
-- walk home has a complete land route and a reachable first waypoint.
-- Store only coordinates, home first, so the descent check and cave
-- retreat both price the same path after migration or a restart.
local function priceReturn(h,t)
    local home=vec(t.home)
    local pos=h.actor:GetPosition()
    local path
    if pos:DistSq(home)<=SIGHT^2 and solidLeg(h,home) then
        path={xy(home),xy(pos)}
    else
        local point,searching,route=surfaceStep(h,t,home,true)
        if searching then return "continue" end
        if point and route and route.steps then
            path={}
            for i=#route.steps,1,-1 do
                path[#path+1]=xy(route.steps[i])
                if route.steps[i]==point then break end
            end
            path[#path+1]=xy(pos)
        end
    end
    t.pricedStep=t.surfaceSteps or 0
    if path and retraceDistance(pos,path,home)<retraceDistance(pos,t.surfacePath,home) then
        -- A shorter estimate may include ground she has never walked.
        -- Preserve the confirmed way back when pricing a shortcut.
        t.walked=t.walked or t.surfacePath
        t.surfacePath=path
    end
    return "continue"
end
-- A native route can have widely spaced nodes. Keep the same heading
-- over short visible steps without claiming arrival at the distant node.
local function surfaceReturn(h,pos,path)
    local nextPoint,index
    for i,entry in ipairs(path) do
        local q=vec(entry)
        local d=pos:DistSq(q)
        if d>=3^2 then
            nextPoint,index=q,i
            if d<=SIGHT^2 and solidLeg(h,q) then return q,i end
        end
    end
    if nextPoint and pos:DistSq(nextPoint)>SIGHT^2 then
        local q=pos+(nextPoint-pos)*(STEP/pos:Dist(nextPoint))
        if solidLeg(h,q) then return q,index+1 end
    end
end

local function walk(h,t,stage,goal,stillNeeded)
    if not goal then return false,"waiting for a confirmed destination",2,"expedition_route" end
    local pos=h.actor:GetPosition()
    local point,searching
    local destination=stage=="home" and vec(t.home) or stage=="toward" and goal
    local trail,reached
    if stage=="home" and (t.surfacePath or t.walked) and (pos:DistSq(destination)>SIGHT^2 or not solidLeg(h,destination)) then
        -- Try the path priced for the trip first, then the observed way
        -- back. On either path, prefer the safe visible point nearest home
        -- in path order. Search for a detour only if those paths closed.
        for _,path in ipairs({t.surfacePath,t.walked}) do
            point,reached=surfaceReturn(h,pos,path)
            if point then trail=path;break end
        end
    end
    if not point and destination and not cave() and pos:DistSq(destination)>SIGHT^2 then
        point,searching=surfaceStep(h,t,destination)
        if searching then
            local why=stage=="home" and "正在寻找回家的陆路 / Finding a land route home"
                or "正在寻找通往洞口的陆路 / Finding a land route to the sinkhole"
            return false,why,.25,"expedition_route"
        end
    end
    local forced
    local returningOnFoot=stage=="return_path" and not h.actor:HasTag("playerghost")
    if returningOnFoot then
        -- The trail bends round pits, so a straight stride toward its next
        -- point can be blocked. Greedy sidesteps then pace between the same
        -- two spots until the lamp and the warmth run out. Plan the bend, and
        -- without a plan take only steps that end nearer.
        forced=pressOn(h,t,goal)
        local clear=forced and groundLeg or solidLeg
        if pos:Dist(goal)<=STEP and clear(h,goal) then point=goal
        else
            point,searching=surfaceStep(h,t,goal,nil,forced)
            if searching then return false,"finding a land route back to the stairs",.25,"expedition_route" end
            point=point or shortStep(h,goal,true,clear)
        end
    elseif not point then point=stage=="survey" and goal or leg(h,goal) end
    if not point or pos:DistSq(point)<.5 then
        if stage~="home" and stage~="return_path" then t.stop="path to the next observation is blocked" end
        return false,"waiting for a safe route back or a clear walking leg",4,"expedition_route"
    end
    local action=BufferedAction(h.actor,nil,ACTIONS.WALKTO,nil,point)
    action.wickerStep="BULB_"..string.upper(stage)
    if forced and returningOnFoot and cave() then
        -- A blocked return already chose the walkable leg past a hazard.
        -- A routine work check would reject the same hazard again. Only
        -- count an active worn light with time for the remaining walk.
        action.wickerReturnLit=function()
            local speed=math.max(.01,h.actor.components.locomotor:GetRunSpeed())
            local seconds=h.actor:GetPosition():Dist(point)/speed
            return state().trip==t and groundLeg(h,point)
                and require("wicker_dark").WornLightSeconds(h.actor)>seconds+2
        end
    end
    action.validfn=function()
        local clear=forced and groundLeg or (returningOnFoot or trail) and solidLeg or openLeg
        if state().trip~=t or not clear(h,point) or stillNeeded and not stillNeeded() then return false end
        if stage=="survey" or stage=="toward" then
            if t.stop or hazard(h) then return false end
            if cave() and (not Equipped.Active(h.actor) or acidExposure(h,t)) then return false end
        end
        return true
    end
    action:AddSuccessAction(function()
        if action.wickerCancelled or state().trip~=t then return end
        local actual=h.actor:GetPosition()
        action.wickerEffect=actual:DistSq(point)<3^2
        if not action.wickerEffect then return end
        if trail then
            for i=#trail,reached,-1 do trail[i]=nil end
            if trail==t.walked then t.surfacePath,t.walked=trail,nil end
        elseif stage=="survey" or stage=="toward" then
            t.visited[key(actual)]=true
            if cave() then
                t.steps=(t.steps or 0)+1
                append(t.path,actual)
            else
                -- Leaving the priced start invalidates the route cursor.
                if t.pricedStep==(t.surfaceSteps or 0) then h.bulbRoute=nil end
                t.surfaceSteps=(t.surfaceSteps or 0)+1
                t.surfacePath=t.surfacePath or {}
                append(t.surfacePath,actual)
                if t.walked then append(t.walked,actual) end
            end
        end
    end)
    local function failed()
        if state().trip==t and not action.wickerCancelled and action.wickerReselect==nil
            and (stage=="survey" or stage=="toward") then
            -- A survey excludes this cell on the next observation. A walk
            -- to a known gate can still have the same endpoint, so keep
            -- ordinary route backoff there. Count a refusal only once.
            action.wickerReselect=stage=="survey"
            t.visited[key(point)]=true
            t.blocks=(t.blocks or 0)+1
            if t.blocks>=3 then t.stop="three blocked survey legs" end
        end
    end
    action:AddFailAction(failed)
    h.submit(action,failed)
    return true
end
local function portal(h,t,v,descending,stillNeeded)
    local travel=state()
    local function allowed()
        if travel.trip~=t or not v:IsValid() or not v:HasTag("migrator") or not travel:CanEnter(v)
            or stillNeeded and not stillNeeded() then return false end
        if not descending then return travel:Portal()==v end
        local goal=batchFor(h,nil,t.lighting)
        if not t.mission and goal<t.goal or t.goal<(t.orderId and 1 or 40) then return false end
        if t.lighting then
            local remaining=daylight({})
            local walkBack=1.6*retraceDistance(h.actor:GetPosition(),t.surfacePath,vec(t.home))/h.actor.components.locomotor:GetRunSpeed()
            if visibility({},true,lamps(h,true))<walkBack+EXIT_BUFFER+LEG_BUFFER then return false end
            t.surfaceDusk=dayTime()+remaining
        end
        local reason=supplies(h,t,estimate(h,v:GetPosition(),vec(t.home),t.goal),true)
        return not reason and not t.stop and not hazard(h)
    end
    if not allowed() then return false,"waiting for the paired portal or safe supplies",3,"expedition_portal" end
    local picker=h.actor.components.playeractionpicker
    local a=h.findAction(picker:GetSceneActions(v,false),ACTIONS.MIGRATE) or h.findAction(picker:GetSceneActions(v,true),ACTIONS.MIGRATE)
    if not a then return false,"no native migration action at this portal",3,"expedition_portal" end
    if descending then
        t.surfacePortal=xy(v:GetPosition());t.surfacePortal.id=v.components.worldmigrator.id
        t.baseBulbs=held(h,"lightbulb")
    end
    a.wickerExpedition=t
    a.wickerStep=descending and "MIGRATE_TO_LIGHT_FLOWERS" or "RETURN_FROM_LIGHT_FLOWERS"
    local valid=a.validfn
    a.validfn=function(action) return (not valid or valid(action)) and allowed() end
    h.submit(a)
    return true
end

function Exp.GhostReturn(h,foundReviver)
    local travel=state()
    local t=travel and travel.trip
    if not t or t.kind~="bulbs" or not cave() or not h.actor:HasTag("playerghost") then return end
    t.phase,t.stop="returning","died during the cave expedition"
    local exit=travel:Portal()
    if not exit or not exit:IsValid() then return false,"waiting for the paired cave exit",3,"ghost_recovery" end
    local check=now()+1
    local found=false
    local function seeking()
        if not h.actor:HasTag("playerghost") or h.actor:HasTag("reviving") then return false end
        if not found and now()>=check then
            check=now()+2
            found=foundReviver()
        end
        return not found
    end
    if distance(h,exit:GetPosition())<=5 then return portal(h,t,exit,false,seeking) end
    return walk(h,t,"return_path",returning(h,t.path,exit:GetPosition()),seeking)
end
-- Retreat can finish the lighting trip even if the pursuer is still
-- nearby. Only the original paired stairs can end this leg.
function Exp.ReturnExit()
    local travel=state()
    local trip=travel and travel.trip
    if not trip or trip.kind~="bulbs" or not trip.lighting or not cave()
        or not (trip.phase=="returning" or trip.stop) then return end
    local v=travel:Portal()
    if v and v:IsValid() and travel:CanEnter(v) then return v end
end

function Exp.AtExit(h,exit,approach)
    if not exit or h.actor:HasTag("playerghost") then return end
    local p,here=exit:GetPosition(),h.actor:GetPosition()
    local d=here:Dist(p)
    if d<=5 then
        return portal(h,state().trip,exit,false,function() return Exp.ReturnExit()==exit end)
    end
    -- One clear stride can finish the escape when a stale raid warning
    -- would send her away from the stairs. Only ENTER at native range.
    if approach and d<=STEP then
        local q=p+(here-p)*(3/d)
        local function clear()
            return Exp.ReturnExit()==exit and approach(q) and solidLeg(h,q)
        end
        if clear() then return walk(h,state().trip,"return_path",q,clear) end
    end
end
-- Freezing underground with nothing to burn: the way to warmth is up.
function Exp.ColdReturn(h)
    local travel=state()
    local t=travel and travel.trip
    if not t or t.kind~="bulbs" or not cave() or h.actor:HasTag("playerghost") then return end
    t.phase,t.stop="returning",t.stop or "freezing underground"
    local exit=travel:Portal()
    if not exit or not exit:IsValid() then return end
    if distance(h,exit:GetPosition())<=5 then return portal(h,t,exit,false,function() return true end) end
    return walk(h,t,"return_path",returning(h,t.path,exit:GetPosition()))
end
function Exp.Work(h,s,p)
    if not p or not state() then return false end
    local travel=state()
    local t=travel.trip
    if p.draft and not p.draft.lighting and not Autonomy.CaveOrder(h.playerOrder) then return false end
    local stage=p.stage
    -- Use packed food before a low-hunger turn-back becomes final. Do not
    -- delay retreat, a light change or migration for an optional meal.
    if not s.danger and not hazard(h) and h.actor.components.hunger:GetPercent()<Hunger.URGENT
        and (p.draft or t and not t.stop and not t.returnReason
            and (not cave() and t.phase=="outbound" and TheWorld.state.isday
                or cave() and t.phase=="collect" and Equipped.Active(h.actor)
                    and (stage=="pick" or stage=="survey" or p.reason=="low hunger underground")))
        and Rations.EatCarried(h,{id="bulb_expedition"}) then return true end
    if p.draft then
        if t then return false end
        local goal,budget,radius,gate,entrance=readyAtHome(h,s,p.draft.mission and missionTrip(),p.draft.lighting)
        if not goal then return false end
        p.draft.goal,p.budget=goal,budget
        p.draft.surfacePortal,p.draft.surfaceRadius=gate and xy(gate),radius
        local rows=s.world and {}
        local prep,item=supplies(h,p.draft,p.budget,false,rows)
        if rows and (prep=="pick_lamp" or prep=="fetch_lamp") then
            local r,status=Trip.Lamps(h,s,p.draft,rows,p.budget,lamps(h,p.draft.lighting))
            if not r then
                if status=="budget" then return "continue" end
                if item then h:needRoom(item) end
                return false,"等待照明装备位置 / Waiting for pack space",2,"storage"
            end
            prep,item=r.stage,r.item
        end
        if prep=="rations" then
            return Rations.Work(h,item,p.draft.lighting and function()
                return not travel.trip and departureLight(h,p.draft,p.budget)
            end)
        end
        if prep=="pick_lamp" then
            return require("wicker_spare_gear").Work(h,item,function()
                return not travel.trip and lampTime(item)>=15 and lamps(h,p.draft.lighting)<p.budget
            end,"PICK_UP_EXPEDITION_LAMP",24)
        end
        if prep=="refill_lamp" then
            return require("wicker_fire_fuel").UseFuel(h,item,true,false,function()
                return not travel.trip and item.components.inventoryitem:GetGrandOwner()==h.actor
                    and item.components.fueled:GetPercent()<.99 and lamps(h,p.draft.lighting)<p.budget
            end)
        end
        if prep=="fetch_lamp" then
            local function needed()
                local fresh={}
                supplies(h,p.draft,p.budget,false,fresh)
                for _,r in ipairs(fresh) do if r.stage=="fetch_lamp" and r.item==item then return not travel.trip end end
                return false
            end
            return h:fetch(item.prefab,held(h,item.prefab)+1,needed,function(v) return v==item end)
        end
        if prep=="craft_lamp" then return not p.draft.lighting and h:craft("torch",function() return readyAtHome(h,s) and supplies(h,p.draft,p.budget)=="craft_lamp" end) end
        if prep=="equip_lamp" then return h:inventoryAction(item,ACTIONS.EQUIP) end
        if plugged(gate,entrance) then
            local acted,why,delay,signal=prepareGate(h,entrance,function()
                return not travel.trip and not hazard(h) and plugged(gate,entrance)
                    and (not entrance or entrance:IsValid() and travel:CanOpen(entrance))
            end)
            if acted~=nil then return acted,why,delay,signal end
        end
        t=p.draft;travel.trip=t
        t.visited[key(h.actor:GetPosition())]=true
        p=Exp.Observe(h,s)
        if not p then travel.trip=nil;return false end
        stage=p.stage
    end
    if not t or t.kind~="bulbs" then return false end
    if stage=="check_return" then
        if cave() or t.stop or not t.lighting or t.phase~="outbound" or hazard(h) then return false end
        return priceReturn(h,t)
    end
    if stage=="arrived" then
        t.phase="collect";t.path={xy(p.entity:GetPosition())};t.visited={};t.steps=0;t.caveSince=dayTime()
        t.visited[key(p.entity:GetPosition())]=true
        p=Exp.Observe(h,s);stage=p.stage
    end
    if s.world and p.options and (stage=="pick" or stage=="survey") then
        local exit=travel:Portal()
        if not exit or not exit:IsValid() then return false,"waiting for the paired cave exit",2,"expedition_portal" end
        local reserve=returnFuel(h,t,exit:GetPosition())
        local remaining=harvestTime(t.goal)-(dayTime()-(t.caveSince or dayTime()))
        if t.surfaceDusk and not t.lighting then
            local back=1.6*retraceDistance(vec(t.surfacePortal),t.surfacePath,vec(t.home))/h.actor.components.locomotor:GetRunSpeed()
            remaining=math.min(remaining,t.surfaceDusk-dayTime()-back)
        end
        local r,status=Trip.Leg(h,s,t,exit,p.options,lamps(h,t.lighting),reserve,remaining,math.min(80-t.picked,Fuel.BulbPackRoom(h)))
        if r then p.entity,p.point=r.entity,r.point
        elseif status=="budget" then return "continue"
        else stage,p.reason="turn_back","保留照明返程 / No safe leg within the return budget" end
    end
    if stage=="turn_back" then
        t.stop=t.stop or p.reason
        p=Exp.Observe(h,s);stage=p.stage
    end
    if stage=="refill_lamp" then
        return topUp(h,t,p.entity,false)
    end
    if stage=="equip_lamp" then
        if not cave() then t.atDescent=xy(h.actor:GetPosition()) end
        return p.item and h:inventoryAction(p.item,ACTIONS.EQUIP)
    end
    if stage=="wait" then return false,p.reason,4,"expedition_portal" end
    if stage=="finish" then return finish(h,t,p.reason) end
    if stage=="edge_step" then
        local a=BufferedAction(h.actor,nil,ACTIONS.WALKTO,nil,p.point)
        a.wickerStep,a.arrivedist="BULB_STEP_ONTO_GROUND",.12
        a.validfn=function()
            return state().trip==t and cave() and not h.actor:GetCurrentPlatform() and edgePath(h.actor:GetPosition(),p.point)
        end
        a:AddSuccessAction(function()
            if a.wickerCancelled or state().trip~=t then return end
            a.wickerEffect=TheWorld.Map:IsAboveGroundAtPoint(h.actor:GetPosition():Get())
            if a.wickerEffect then
                h.bulbEdgeRetry=nil
                if stoppedByGround(t) then
                    t.stop,t.returnReason,t.phase=nil,nil,"collect"
                end
            end
        end)
        local function failed()
            if not a.wickerCancelled then
                h.bulbEdgeRetry=h.bulbEdgeRetry or {}
                h.bulbEdgeRetry[p.edgeID]=now()+15
            end
        end
        a:AddFailAction(failed)
        h.submit(a,failed)
        return true
    end
    -- A survey for an unknown gate can discover an open entrance.
    -- Recheck a known obstruction and its remaining work on arrival.
    if (stage=="toward" or stage=="open") and plugged(p.point,p.entity) then
        local gate=p.entity
        local acted,why,delay,signal=prepareGate(h,gate,function()
            return state().trip==t and not t.stop and not hazard(h)
                and (not gate or gate:IsValid() and travel:CanOpen(gate))
        end)
        if acted==false and not t.orderId then t.stop=why or "mining kit unavailable" end
        if acted~=nil then return acted,why,delay,signal end
    end
    if stage=="open" then
        local entrance=p.entity
        local acted,reason,delay,signal=h:work(entrance,ACTIONS.MINE,"pickaxe",function()
            return state().trip==t and not t.stop and not hazard(h) and entrance:IsValid() and state():CanOpen(entrance)
        end)
        if not acted and not reason and not t.orderId then
            t.stop="cannot open the sinkhole with the current tools"
            return false,t.stop,1,"expedition_route"
        end
        return acted,reason,delay,signal
    end
    if stage=="ascend" or stage=="descend" then
        if stage=="ascend" then t.phase,t.returnReason="returning",p.reason end
        return portal(h,t,p.entity,stage=="descend")
    end
    if stage=="pick" then
        local plant=p.entity
        local before=held(h,"lightbulb")
        local beforePlant=plant.components.pickable.numtoharvest or 1
        local counted=false
        local function needed()
            local exit=travel:Portal()
            local total=lamps(h,t.lighting)
            return state().trip==t and not t.stop and t.picked<t.goal and not hazard(h)
                and not acidExposure(h,t) and h:canReceive("lightbulb")
                and beforePlant<=Fuel.BulbPackRoom(h) and t.picked+beforePlant<=80
                and exit and exit:IsValid() and total>returnFuel(h,t,exit:GetPosition())+10
                and Equipped.Active(h.actor) and Fuel.IsBulbPlant(plant) and plant.components.pickable:CanBePicked()
                and Routes.LocalRoute(h,plant:GetPosition())
        end
        return h:action(plant,ACTIONS.PICK,nil,needed,function(a)
            if counted or travel.trip~=t then return false end
            local gained=math.min(beforePlant,math.max(0,held(h,"lightbulb")-before))
            if gained<=0 or not a.wickerPicked or plant:IsValid() and plant.components.pickable:CanBePicked() then return false end
            t.picked=t.picked+gained
            counted=true
            h.bulbSight=nil
            return true
        end,"EXPEDITION_PICK_LIGHTBULB")
    end
    if stage=="chill" then
        local row,dest,n=cargo(h)
        if not row or dest~=p.entity then return false end
        return h:atContainer(dest,function()
            local r,c,room=cargo(h)
            if not r or r.item~=row.item or c~=dest then return false end
            local moved=Storage.Put(h,r.src,r.slot,r.item,c,math.min(room,t.picked-t.chilled))
            if moved<=0 then return false end
            t.chilled=t.chilled+moved
            return true
        end,function() return state().trip==t and Storage.Usable(h,dest)~=nil end,"CHILL_EXPEDITION_LIGHTBULBS")
    end
    if stage=="return_path" then t.phase="returning";t.stop=t.stop or p.reason end
    return walk(h,t,stage,p.point)
end
return Exp
