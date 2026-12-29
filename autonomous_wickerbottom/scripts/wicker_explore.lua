-- Frontier exploration (E06). The seen-cell grid (robot/explored) lives in
-- the shard's atlas and fills as she walks. When something asks for
-- ground she has not seen (Explore.Want: a mission lead, the open-sea
-- search of E07, a Guide request), the explore_frontier task walks to the
-- cheapest frontier cell that still leaves time to get home: daylight on
-- the surface; in caves and ruins the light she carries, since nothing
-- else holds the dark off there. A cell she cannot reach is recorded with
-- its reason and tried again only after a backoff.
local Explored=require("robot/explored")
local Explore={}
Explore.RESERVE=30 -- seconds kept in hand beyond the estimate
Explore.EARLY=.3   -- share of the day in which a search may start ahead of chores
Explore.TRIP=150   -- a search under way goes on ahead of the day's chores
-- In winter a search spends the body heat a fight or the way home needs. She
-- came back from one at 14 degrees and met the Deerclops that had stood 50 from
-- home all day, and froze on the way back from another (E05).
Explore.WINTER_HEAT=30
local function wintry(h,s)
    if not TheWorld.state.iswinter then return end
    local t=h.actor.components.temperature
    if t and t:GetCurrent()<Explore.WINTER_HEAT then return "too cold for a trip" end
    local p=s.home or h.actor:GetPosition()
    for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,160,{"epic","_combat","hostile"},{"INLIMBO"})) do
        if v.components.health and not v.components.health:IsDead() then return "a giant is about" end
    end
end

local function owner() return TheWorld and TheWorld.components and TheWorld.components.wicker_survivor end
local function day() return (TheWorld.state.cycles or 0)+(TheWorld.state.time or 0) end

-- The grid for this shard and session, created on first use. Kept inside
-- the atlas so it is saved with it and reset with it.
function Explore.Grid(world)
    local Atlas=require("robot/atlas")
    local map=Atlas.Local(world or TheWorld)
    return map and Atlas.Explored(map)
end

-- Mark what she can see from where she stands (called by Atlas.Observe).
function Explore.See(world,pos)
    local grid=Explore.Grid(world)
    if grid then return Explored.See(grid,pos.x,pos.z,day()) end
end

-- Seconds she may spend away before she must be home: daylight left above
-- ground (dusk counts as half), carried light below. Nil means no limit
-- is known (a test world); 0 means none.
function Explore.Budget(actor)
    local w=TheWorld
    if w:HasTag("cave") then
        return require("wicker_dark").WornLightSeconds(actor)
    end
    local st=w.state
    if st.isnight then return 0 end
    local seg=TUNING.SEG_TIME or 30
    local left=st.remainingdaytime
    if left==nil and st.timeinphase then
        local segs=st.isday and (st.daysegs or 10)+(st.dusksegs or 4)*.5 or (st.dusksegs or 4)*.5
        left=(1-st.timeinphase)*segs*seg
    end
    return left
end

-- Ask for exploration. reason is shown to the Guide holder; expires in
-- seconds (default: until Done).
function Explore.Want(reason,seconds)
    local o=owner()
    if not o then return end
    o.exploreWant={reason=reason,until_=seconds and GetTime()+seconds or nil}
end
function Explore.Done()
    local o=owner()
    if o then o.exploreWant=nil end
end
local function wanted()
    local o=owner()
    local w=o and o.exploreWant
    if w and w.until_ and GetTime()>w.until_ then o.exploreWant=nil;w=nil end
    return w
end

local function land(x,z)
    local map=TheWorld.Map
    return map:IsPassableAtPoint(x,0,z) and not map:IsOceanAtPoint(x,0,z,false)
        and require("wicker_long_route").Walkable(x,z)
end

-- Observation: the frontier cell to walk to, or nil and why.
-- Observation scans tiles or cells: reuse the result for PERIOD seconds
-- while the plan's target still holds.
Explore.PERIOD=5
local observe
-- Exploring is optional: go only with most of a day's food in stomach and
-- pack together. Fresh trial 2026-12-17: a mission search on day 1 left a
-- new home's survivor starving far from the berry bushes she lived on.
Explore.FOOD_DAYS=.75
function Explore.FoodSecure(actor)
    local hunger=actor.components.hunger
    if not hunger then return true end
    local rate=math.max(.001,hunger.hungerrate*(hunger.burnrate or 1)*(hunger.burnratemodifiers and hunger.burnratemodifiers:Get() or 1))
    local total=hunger.current
    local inv=actor.components.inventory
    if inv and inv.FindItems then
        local Meals=require("wicker_meals")
        for _,v in ipairs(inv:FindItems(function(v) return v.components.edible~=nil and Meals.SafeFood(actor,v) end)) do
            local n=v.components.stackable and v.components.stackable:StackSize() or 1
            total=total+math.max(0,v.components.edible:GetHunger(actor))*n
        end
    end
    return total/rate>=Explore.FOOD_DAYS*TUNING.TOTAL_DAY_TIME
end

-- Silk short and no den on her map: the nearest stood 116 from the spring
-- home and she never learned of it (SV1). Two days in three she stays in.
Explore.DEN_EVERY=3
local function denScout(h,s,now)
    local r=h.denScout
    if not r or r.world~=TheWorld or r.home~=s.home or now>=r.expires or s.settlePlan or s.hounds or s.raid or s.retreat
        or s.foodUrgent or s.thermalDeadline or s.hearthDeadline or s.playerOrder or s.moveOrder or s.danger
        or not TheWorld.state.isday or TheWorld.state.israining or TheWorld.state.iswinter
        or not require("wicker_strategy").WantsRain(h) then return end
    local today=TheWorld.state.cycles or 0
    if h.denScoutDay and today~=h.denScoutDay and today-h.denScoutDay<Explore.DEN_EVERY then return end
    return "silk"
end
local function scoutRange(h,material)
    return material=="silk" and h.denScout.range or material and h.materialScout.range or nil
end

function Explore.Material(h,s,now)
    local request,plan=h.materialScout,s.resourcePlanFacts
    if not request or request.world~=TheWorld or request.home~=s.home or now>=request.expires
        or not plan or s.settlePlan or s.hounds or s.foodUrgent or s.thermalDeadline or s.hearthDeadline
        or s.playerOrder or s.moveOrder or s.danger or not TheWorld.state.isday then return denScout(h,s,now) end
    for _,items in pairs(request.products) do
        for k in pairs(items) do
            if (plan.due[k] or 0)>(plan.available[k] or 0) and h:canReceive(k) then
                return k
            end
        end
    end
    return denScout(h,s,now)
end

function Explore.Observe(h,s)
    local now=GetTime and GetTime() or 0
    local material=Explore.Material(h,s,now)
    local c=h.exploreCache
    -- A cached target cell she has since seen is stale: look again.
    local stale=c and c.plan and Explore.Grid() and Explore.Grid().cells[Explored.Key(c.plan.cx,c.plan.cz)]
    if c and c.material==material and not stale and now-c.at<Explore.PERIOD and c.home==s.home then return c.plan,c.why end
    local plan,why=observe(h,s,material)
    if not plan and h.scoutTrip and now<h.scoutTrip and now>=(h.scoutLog or 0) then
        h.scoutLog=now+5
        print(string.format("[Wickerbot] EXPLORE stop material=%s request=%s why=%s settle=%s day=%s food=%s thermal=%s hearth=%s",
            tostring(material),tostring(h.materialScout and h.materialScout.expires-now),tostring(why),
            tostring(h.settleCache and h.settleCache.why),tostring(TheWorld.state.isday),tostring(s.foodUrgent),
            tostring(s.thermalDeadline),tostring(s.hearthDeadline)))
    end
    h.exploreCache={material=material,at=now,home=s.home,plan=plan,why=why}
    return plan,why
end
-- Drop the cached observation (after work changed the ground).
function Explore.Forget(h) h.exploreCache=nil end
observe=function(h,s,material)
    local want=material and {reason="find another source of "..material} or wanted()
    if not want then return nil,"no exploration wanted" end
    local hearth=TheWorld.components.wicker_hearth
    if hearth and hearth.noExploration then return nil,"the Guide holder turned exploration off" end
    if s.danger or s.playerOrder or s.moveOrder then return nil,"busy" end
    -- With 13 health left she set out at dawn for rocks (E05).
    local life=h.actor.components.health
    if life and life.GetPercentWithPenalty and life:GetPercentWithPenalty()<.5 then return nil,"too hurt to go exploring" end
    local cold=wintry(h,s)
    if cold then return nil,cold end
    -- During construction only an unmet, stalled input can reopen scouting.
    local o=owner()
    if o and o.settleBuilding and not material then return nil,"building the first base" end
    if not Explore.FoodSecure(h.actor) then return nil,"not enough food in hand for a trip" end
    if material and material~="silk" and require("robot/resource_kit").Carried(h,ACTIONS.MINE,nil,TUNING.ROCKS_MINE)<1 then
        return nil,"insufficient mining capacity"
    end
    local grid=Explore.Grid()
    if not grid then return nil,"no atlas" end
    local pos=h.actor:GetPosition()
    if grid.count==0 then Explored.See(grid,pos.x,pos.z,day()) end
    -- A lureplant's garden grew over the nearest unseen cell. She walked to
    -- its edge and was turned back three days running (E05): on to the next.
    local last=h.exploreLast
    if last then
        local why=last.act.wickerRouteReason
        if why then
            Explored.Fail(grid,last.cx,last.cz,why,day())
            print(string.format("[Wickerbot] EXPLORE fail %d,%d %s",last.cx,last.cz,why))
        end
        -- Re-ranking from each bend of a wall alternated two frontiers
        -- and discarded the route before she reached the gate.
        if why or not material or material~=last.material or grid~=last.grid
            or s.home~=last.home or grid.cells[Explored.Key(last.cx,last.cz)]
            or GetTime()>=last.untilTime then h.exploreLast,last=nil,nil end
    end
    local budget=Explore.Budget(h.actor)
    if budget and budget<=Explore.RESERVE then return nil,"no daylight or light to come back by" end
    local home=s.home or pos
    local speed=h.actor.components.locomotor and h.actor.components.locomotor:GetRunSpeed() or 6
    local target,why=Explored.Next(grid,{from=pos,home=home,speed=speed,day=day(),land=land,preferred=last,
        hazard=function(x,z) return require("wicker_route_hazards").At(x,z) end,
        outward=material~=nil,range=scoutRange(h,material),seconds=budget and budget-Explore.RESERVE or nil})
    if not target then return nil,why end
    target.reason=want.reason
    target.point=Vector3(target.x,0,target.z)
    if material then
        target.material=material
        if material=="silk" then h.denScoutDay=TheWorld.state.cycles or 0 end
        -- Chores took the morning, and by the time she set out two cells used
        -- up the light (E05). Leave early or the far ground is never seen.
        target.trip=h.scoutTrip~=nil and GetTime()<h.scoutTrip
            or TheWorld.state.isday and (TheWorld.state.timeinphase or 1)<Explore.EARLY
        if s.foodSeconds and s.foodSeconds<=target.eta+Explore.RESERVE then return nil,"insufficient food" end
        if s.tripClimate and s.tripClimate(target.eta,{point=target.point,id="explore"}) then return nil,"unsafe temperature" end
    end
    return target
end

-- Worker: walk toward the cell. The submitted walk goes through the land
-- navigator, which plans the long leg (wicker_long_route); a walk that
-- fails (no route, unsafe ground) marks the cell failed with its reason.
function Explore.Work(h,t,s)
    Explore.Forget(h)
    local grid=Explore.Grid()
    -- The survey is a moment old: the cell she has just seen was still its
    -- target, the search counted as stuck and she walked the 170 home to the
    -- farm, one cell a day (SV1). Look for the next from where she stands.
    if s and grid and grid.cells[Explored.Key(t.cx,t.cz)] then
        local nextCell=Explore.Observe(h,s)
        Explore.Forget(h)
        if nextCell then t=nextCell end
    end
    local function open() return grid and not grid.cells[Explored.Key(t.cx,t.cz)] end
    if not open() then require("robot/reasons").Block("area_already_seen",nil,{x=t.x,z=t.z}); return false end
    local act=BufferedAction(h.actor,nil,ACTIONS.WALKTO,nil,t.point)
    act.wickerStep,act.validfn="EXPLORE",open
    local prior=h.exploreLast
    local same=prior and prior.cx==t.cx and prior.cz==t.cz and prior.material==t.material and prior.grid==grid
    h.exploreLast={act=act,cx=t.cx,cz=t.cz,grid=grid,home=s and s.home,material=t.material,
        untilTime=same and prior.untilTime or GetTime()+Explore.TRIP}
    if t.material then h.scoutTrip=GetTime()+Explore.TRIP end
    act.wickerFrontierObserved=function()
        if open() then return false end
        if t.material then h.scoutTrip=GetTime()+Explore.TRIP end
        return true
    end
    h.submit(act,function()
        if not open() then return end
        Explored.Fail(grid,t.cx,t.cz,"walk failed",day())
        print(string.format("[Wickerbot] EXPLORE fail %d,%d walk failed",t.cx,t.cz))
    end)
    return true
end

return Explore
