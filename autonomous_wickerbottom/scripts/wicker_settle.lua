-- The opening on a new world (E05): scout, choose a base site, build it.
--
-- She was made to move into a player's base: the Singularity's release
-- point became home. Released on open ground with no base there, she now
-- opens the game the way a player does (see robot/site_survey for the
-- guides it follows):
--   scout  - days 1-3: walk the unseen land around where she arrived
--            (explore_frontier), noting food, materials, herds and dangers
--            per map cell; forage and camp by a fire as on any day.
--   build  - once enough is seen (CHOOSE_DAY and MIN_CELLS, or LATEST_DAY
--            regardless), home moves to the best site and she builds the
--            first base there in the guides' order: fire pit, science
--            machine, chest, crock pot, drying rack. Materials come through
--            the ordinary resource chores (this module raises the stock
--            targets of the next structure's raw materials); each placement
--            asks the Guide holder like any other craft.
--   done   - every structure stands; ordinary home life takes over (the
--            farm can already start once the permanent hearth is placed).
-- A home that already has a base when she first looks (any player
-- structure in BASE within BASE_RADIUS) is done from the start: nothing
-- changes for a summon into a player's base.
--
-- State lives in the shard's atlas (saved with it, reset with a new world):
-- map.settle={stage,spawn,site,chose} and map.survey (robot/site_survey).
local Survey=require("robot/site_survey")
local Kit=require("robot/resource_kit")
local Trip=require("robot/resource_trip")
local Explored=require("robot/explored")
local Settle={}
Settle.CHOOSE_DAY=2   -- earliest day (from her arrival) to settle
Settle.MIN_CELLS=30   -- seen cells wanted before settling early
Settle.LATEST_DAY=5   -- settle on the best seen by then, stone or not
Settle.BASE_RADIUS=20
Settle.CAMP_MOVE=30
Settle.LOOK_PERIOD=2
Settle.PERIOD=5
Settle.REASON="scouting for a base site"
Settle.BASE={firepit=true,coldfirepit=true,researchlab=true,researchlab2=true,cookpot=true,
    treasurechest=true,icebox=true,meatrack=true,dragonflychest=true,saltbox=true,birdcage=true}
Settle.BUILD=Survey.BUILD
-- The opening kit (guides, day 1): flint, twigs and grass picked up on the
-- way, made into an axe and a pickaxe as soon as they allow. Without them
-- no tree or boulder near the new site can be worked; the home resource
-- chores only look around home, so the kit is gathered where she walks.
Settle.KIT={flint=3,twigs=4,cutgrass=6}
Settle.TOOLS={{name="axe",action="CHOP"},{name="pickaxe",action="MINE"}}
Settle.KIT_RADIUS=16
-- A mineral the next structure needs that has not risen for STALL seconds
-- sends her to a boulder field she surveyed (the home resource chore has
-- mined out what it can reach). Each field is tried once a day.
Settle.STALL=240
Settle.TRIP_RANGE=260
Settle.CHORES=72
Settle.MINERAL={rocks="boulder",flint="flint",goldnugget="gold"}
-- Made on the way from raw materials; the rest are gathered.
local Craft=require("robot/craft_goal")

local function owner() return TheWorld and TheWorld.components and TheWorld.components.wicker_survivor end
local function day() return (TheWorld.state.cycles or 0)+(TheWorld.state.time or 0) end
local function map() return require("robot/atlas").Local(TheWorld) end

function Settle.Survey(m)
    m=m or map()
    if not m then return end
    if type(m.survey)~="table" or m.survey.version~=Survey.VERSION then m.survey=Survey.Load(m.survey) end
    return m.survey
end

-- A base is two or more base structures together. A lone worldgen piece
-- (the abandoned crock pot with recipe cards) is not one.
local function baseAt(p,radius)
    local found={}
    for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,radius or Settle.BASE_RADIUS,{"structure"},{"INLIMBO","burnt"})) do
        if Settle.BASE[v.prefab] then found[#found+1]=v.prefab end
    end
    if #found>=2 then return found end
end

-- The opening state for this home, created on first look. Nil in caves
-- and without a home.
function Settle.State(home)
    if not home then return end
    local m=map()
    if not m or TheWorld:HasTag("cave") then return end
    local st=m.settle
    if type(st)~="table" or not st.stage then
        local found=baseAt(home)
        if found then
            st={stage="done",inherited=true}
            print("[Wickerbot] SETTLE done: a base is already here ("..table.concat(found,",")..")")
        else
            st={stage="scout",spawn={x=home.x,z=home.z},arrived=day()}
            print(string.format("[Wickerbot] SETTLE scout: no base at %.0f,%.0f",home.x,home.z))
        end
        m.settle=st
    end
    return st,m
end

local function land(x,z)
    local w=TheWorld.Map
    return w:IsPassableAtPoint(x,0,z) and not w:IsOceanAtPoint(x,0,z,false)
        and require("wicker_long_route").Walkable(x,z)
end

-- Look around (scout stage): tally what can be seen into the survey.
function Settle.Look(h,st,m)
    local now=GetTime()
    if h.settleLook and now-h.settleLook<Settle.LOOK_PERIOD then return end
    h.settleLook=now
    local p=h.actor:GetPosition()
    local seen={}
    for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,Explored.VIEW,nil,{"INLIMBO","FX","NOCLICK","player"})) do
        if Survey.KIND[v.prefab] then
            local q=v:GetPosition()
            local flint=v.components.workable and v.components.workable:GetWorkAction()==ACTIONS.MINE
                and require("wicker_yields").Outputs(v,"MINE").flint
            seen[#seen+1]={prefab=v.prefab,x=q.x,z=q.z,flint=flint}
        end
    end
    Survey.Look(Settle.Survey(m),seen,{x=p.x,z=p.z})
end

-- The placement for a recipe nearest the wanted point, or nil.
local function placeNear(actor,recipe,want,reach)
    local w=TheWorld.Map
    local Nav=require("wicker_land_navigation")
    reach=reach or 4.5
    local fire=require("wicker_flingomatic")
    local area=fire.BuildArea(recipe.name,want,reach)
    for r=0,reach,1.5 do
        for i=0,(r==0 and 0 or 11) do
            local a=i*math.pi/6
            local p=Vector3(want.x+r*math.cos(a),0,want.z+r*math.sin(a))
            if fire.AllowsBuild(recipe.name,p,area) and w:CanDeployRecipeAtPoint(p,recipe,0,actor) and not Nav.NearHole(w,p)
                and require("wicker_keepout").Contains(p)~=true then return p end
        end
    end
end

-- Choose the site: the best surveyed cell whose centre area holds a fire pit.
function Settle.Choose(h,st,m,strict)
    local survey=Settle.Survey(m)
    local grid=require("robot/atlas").Explored(m)
    local recipe=GetValidRecipe("firepit")
    local tried={}
    for _=1,6 do
        local best,why=Survey.Best(survey,{spawn=st.spawn,land=land,strict=strict,
            seen=function(k) return grid.cells[k]~=nil and not tried[k] end})
        if not best then return nil,why end
        tried[Explored.Key(best.cx,best.cz)]=true
        local p=recipe and placeNear(h.actor,recipe,best,12)
        if p then
            best.x,best.z=p.x,p.z
            return best
        end
    end
    return nil,"no open ground for a fire pit at the best sites"
end

local function present(site,name)
    for _,v in ipairs(TheSim:FindEntities(site.x,0,site.z,14,{"structure"},{"INLIMBO","burnt"})) do
        if v.prefab==name then return v end
    end
end

-- A fixed site with an actual permanent hearth can support cultivation.
-- Other construction may still be waiting for scarce inputs.
function Settle.Pioneering(home)
    local st=Settle.State(home)
    if not st or st.stage=="done" then return false end
    if st.stage~="build" or not st.site or (home.x-st.site.x)^2+(home.z-st.site.z)^2>1 then return true end
    return not present(st.site,"firepit") and not present(st.site,"coldfirepit")
end

-- Resolve the already selected build sequence, excluding completed and
-- paid (buffered) placements. A buffered structure still needs placing.
function Settle.Upcoming(h,home)
    local st=Settle.State(home)
    local jobs={}
    if st and st.stage=="done" then
        local name=require("wicker_lightning").NAME
        if require("wicker_lightning").Site(h,home) and not h.actor.components.builder:IsBuildBuffered(name) then jobs[1]={name=name} end
        return jobs
    end
    if not st or st.stage~="build" then return jobs end
    local built={}
    for _,v in ipairs(TheSim:FindEntities(st.site.x,0,st.site.z,14,{"structure"},{"INLIMBO","burnt"})) do
        built[v.prefab]=true
    end
    for _,b in ipairs(Settle.BUILD) do
        if not built[b.name] then
            if not h.actor.components.builder:IsBuildBuffered(b.name) then
                jobs[#jobs+1]=b
            elseif #jobs==0 then
                -- The paid current task only needs placement. Do not make
                -- the next building an active demand until that succeeds.
                return jobs
            end
        end
    end
    return jobs
end

function Settle.Raw(name,counts)
    return Craft.Needs(name,counts,GetValidRecipe) or {}
end

local function say(h,text)
    if text~=h.settleSaid then
        h.settleSaid=text
        print("[Wickerbot] SETTLE "..text)
    end
end

local fieldBoulder,fieldLoot
local function hasTool(h,action)
    local inv=h.actor.components.inventory
    local function can(v)
        return v.components.tool and h:available(v) and require("wicker_knowledge").ToolUsable(h,v,ACTIONS[action])
    end
    for _,v in pairs(inv.equipslots) do if can(v) then return true end end
    return inv:FindItem(can)~=nil
end

-- What of the kit is on the ground or growing near her, nearest first.
local function kitSource(h,counts)
    local a=h.actor
    if TheWorld.state.isnight then return end
    local Field=require("wicker_field_safety")
    local p=a:GetPosition()
    local best,kind,score
    for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,Settle.KIT_RADIUS,nil,{"INLIMBO","FX","NOCLICK","fire","burnt"},{"pickable","_inventoryitem"})) do
        if v:IsValid() and h:available(v) then
            local c,k,name=v.components
            if c.inventoryitem and not c.inventoryitem.owner and c.inventoryitem.canbepickedup and Settle.KIT[v.prefab] then
                k,name="pickup",v.prefab
            elseif c.pickable and c.pickable.caninteractwith and c.pickable:CanBePicked() and Settle.KIT[c.pickable.product] then
                k,name="pick",c.pickable.product
            end
            if k and (counts[name] or 0)<Settle.KIT[name] and Field.SafePoint(a,v:GetPosition()) then
                local d=p:DistSq(v:GetPosition())
                if not score or d<score then best,kind,score=v,k,d end
            end
        end
    end
    if best then return {kind=kind,entity=best} end
end

-- The next kit step: a tool to make, or a kit item to collect.
function Settle.Kit(h)
    local a=h.actor
    local K=require("wicker_knowledge")
    for _,t in ipairs(Settle.TOOLS) do
        if not hasTool(h,t.action) then
            local tool,held,ground=K.FindTool(h,ACTIONS[t.action])
            if tool and not held then
                return {kind=ground and "pickup_tool" or "fetch_tool",entity=tool,name=tool.prefab,action=t.action}
            end
            local step=K.Plan(h,t.name,true)
            if step and step.kind=="craft" then return {kind="craft",name=t.name} end
        end
    end
    local counts=h:counts()
    local need=false
    for _,t in ipairs(Settle.TOOLS) do if not hasTool(h,t.action) then need=true end end
    if not need then return end
    return kitSource(h,counts)
end

local function miningKit(h,target)
    return Kit.Plan(h,ACTIONS.MINE,"pickaxe",target,TUNING.ROCKS_MINE)
end

-- The field planner looks a few dozen steps ahead. Beside the boulders she had
-- walked 240 to, it knew no way back, and she went home without a stone (SV1).
-- Farther than that the long route finds the way; the walk home it found there
-- was an eighth longer than the straight line.
Settle.LONG,Settle.WINDING=48,1.35
local function legLength(field,actor,from,to)
    local length=field.Distance(actor,from,to,false)
    if length then return length end
    local straight=from:Dist(to)
    return straight>Settle.LONG and straight*Settle.WINDING or nil
end
local function fieldBudget(h,s,point,work)
    local field=require("wicker_field_trip")
    local actor=h.actor
    if s.hounds or s.foodUrgent or s.danger or not field.SafeAt(actor,point) then return nil,"unsafe site" end
    local out=legLength(field,actor,actor:GetPosition(),point)
    local distance=point:Dist(s.home)
    local edge=distance>2 and s.home+(point-s.home)*(1.6/distance) or point
    local back=out and legLength(field,actor,point,edge)
    return Trip.Check({source=true,room=true,outward=out,back=back,speed=s.speed,
        work=work,daylight=s.untilDark,food=s.foodSeconds,margin=12,
        climate=s.tripClimate and function(t) return s.tripClimate(t,{point=point,id="settle"}) end})
end

-- A surveyed boulder (or gold vein) field to walk to, or nil.
local function deferField(st,trip,reason)
    if reason=="unsafe site" or reason=="no return route" then
        st.tripBlocked=st.tripBlocked or {}
        st.tripBlocked[trip.cell]=day()+.5
        return true
    end
end

local FIELD_SECONDS,FIELD_RADIUS=120,30
-- The lootdropper flings loose ore past the last boulder. Include one
-- tile for pickup and the walk to that drop, without selecting a new
-- rock in the margin and moving the problem out by another tile.
local function fieldEdge() return FIELD_RADIUS+TILE_SCALE end
local function mineralTrip(h,st,s,targets,counts)
    if TheWorld.state.isnight or TheWorld.state.isdusk then return end
    local now=GetTime()
    local want
    for prefab,feature in pairs(Settle.MINERAL) do
        if (targets[prefab] or 0)>(counts[prefab] or 0) and h:canReceive(prefab) then
            want=want or {}
            want[feature]=want[feature] or {}
            want[feature][prefab]=true
            if prefab=="rocks" then
                want.gold=want.gold or {}
                want.gold.rocks=true
            end
        end
    end
    local progress=h.settleProgress
    local total=0
    -- Progress counts only the minerals still wanted: flint picked up for
    -- tools must not restart the stall clock while rocks stay short.
    for prefab in pairs(Settle.MINERAL) do
        if (targets[prefab] or 0)>(counts[prefab] or 0) then total=total+(counts[prefab] or 0) end
    end
    if not want then h.settleProgress=nil;return end
    local p=h.actor:GetPosition()
    -- The stall delay gives local chores the first chance to supply the
    -- bill. At a mined-out field she is already beyond those chores.
    if not (h.stoneRun and h.scoutTrip and now<h.scoutTrip and p:Dist(s.home)>Settle.CHORES) then
        if not progress or total>progress.total then h.settleProgress={total=total,at=now};return end
        if now-progress.at<Settle.STALL then return end
    end
    local m=map()
    local survey=Settle.Survey(m)
    -- Once the nearby fields are exhausted the next cluster can be
    -- outside the opening survey. A household bill can use the same
    -- outbound time as a known trip. Each candidate must still pass
    -- the full daylight, food and climate checks for getting back.
    local range=Settle.TRIP_RANGE
    if h.stoneRun and st.tripTried and next(st.tripTried) and s.speed then
        range=math.max(range,math.min(FIELD_SECONDS,(s.untilDark or 0)/2)*s.speed/Settle.WINDING)
    end
    st.tripTried=st.tripTried or {}
    local today=math.floor(day())
    local options={}
    for k,c in pairs(survey.cells) do
        local n,products=0,{}
        for feature,items in pairs(want) do
            if (c[feature] or 0)>0 then
                n=n+c[feature]
                for k in pairs(items) do products[k]=true end
            end
        end
        if n>0 and st.tripTried[k]~=today and (st.tripBlocked and st.tripBlocked[k] or 0)<=day() then
            local x,z=Explored.Centre(Explored.Unkey(k))
            local q=Vector3(x,0,z)
            local d=p:Dist(q)
            -- Near home the resource chores mine what is close. Out here
            -- nothing else does: she stood in the boulders' own cell.
            if (d>24 or p:Dist(s.home)>Settle.CHORES) and q:Dist(s.home)<=range then
                local v=d-8*n
                options[#options+1]={kind="trip",point=q,cell=k,products=products,distance=d,name="boulder field",score=v}
            end
        end
    end
    table.sort(options,function(a,b)
        if a.score==b.score then return a.cell<b.cell end
        return a.score<b.score
    end)
    local why
    for i=1,math.min(3,#options) do
        local trip=options[1+((h.fieldOffset or 0)+i-1)%#options]
        trip.roundTrip,why=fieldBudget(h,s,trip.point,TUNING.ROCKS_MINE+5)
        if trip.roundTrip then h.fieldOffset=nil;return trip end
        if not s.danger and not s.foodUrgent and not s.hounds then deferField(st,trip,why) end
    end
    h.fieldOffset=#options>3 and ((h.fieldOffset or 0)+3)%#options or nil
    -- Publish a short-lived request only for a stalled, current need.
    -- The frontier worker checks capacity, tools and the live ledger again.
    if #options<=3 and (not why or why=="unsafe site" or why=="no return route") then
        h.materialScout={world=TheWorld,home=s.home,expires=now+Settle.PERIOD,range=range,products=want}
    end
    return nil,why
end

-- Stone or flint lying at the field (what her mining dropped) that the
-- structure still lacks.
fieldLoot=function(h,targets,counts,at)
    local inv=h.actor.components.inventory
    local best,bestD
    local x,_,z=h.actor.Transform:GetWorldPosition()
    for _,v in ipairs(TheSim:FindEntities(at.x,0,at.z,fieldEdge(),{"_inventoryitem"},{"INLIMBO","FX"})) do
        if Settle.MINERAL[v.prefab] and (targets[v.prefab] or 0)>(counts[v.prefab] or 0)
            and not v.components.inventoryitem.owner and inv:CanAcceptCount(v,1)>0 and h:available(v)
            and not v.components.wicker_harvest_drop and require("wicker_field_safety").SafeAt(h.actor,v:GetPosition()) then
            local d=v:GetDistanceSqToPoint(x,0,z)
            if not bestD or d<bestD then best,bestD=v,d end
        end
    end
    return best
end

-- A boulder within reach of her that still yields a missing mineral.
fieldBoulder=function(h,targets,counts,at)
    local want=false
    for prefab in pairs(Settle.MINERAL) do
        if (targets[prefab] or 0)>(counts[prefab] or 0) then want=true end
    end
    if not want then return nil,"mineral demand met" end
    local x,_,z=h.actor.Transform:GetWorldPosition()
    local best,bestD,product,blocked
    local function need(name)
        if Settle.MINERAL[name] then return (targets[name] or 0)-(counts[name] or 0) end
    end
    -- The whole surveyed cell (32 wide) around the field's centre.
    for _,v in ipairs(TheSim:FindEntities(at.x,0,at.z,FIELD_RADIUS,{"boulder"},{"INLIMBO","burnt"})) do
        local w=v.components.workable
        if w and w:CanBeWorked() and w:GetWorkAction()==ACTIONS.MINE then
            local d=v:GetDistanceSqToPoint(x,0,z)
            if not bestD or d<bestD then
                local name=require("wicker_yields").Product(v,"MINE",need)
                if name and h:available(v) then best,bestD,product=v,d,name
                elseif name then blocked=true end
            end
        end
    end
    if not best then return nil,blocked and "site temporarily unavailable" or "surveyed source exhausted" end
    return best,nil,product
end

-- A trip for stone, from the choice of a surveyed field to the last boulder.
-- Nothing at all means no mineral is wanted or none can be had yet.
local function fieldStep(h,s,st,targets,available,name)
    -- A trip under way holds until she is there (or two minutes pass).
    local going=h.settleTrip
    if going and (going.product~=name or GetTime()>going.until_) then h.settleTrip=nil;going=nil end
    local function reject(reason)
        if not s.danger and not s.foodUrgent and not s.hounds and deferField(st,going,reason) then h.settleTrip=nil end
        return nil,"field: "..reason
    end
    -- At the field: mine its boulders while the structure still lacks
    -- stone (the home resource chore never reaches this far).
    -- Keep the entire pickup area eligible for work even at dusk.
    if going and h.actor:GetPosition():Dist(going.point)<=fieldEdge() then
        local loose=fieldLoot(h,targets,available,going.point)
        if loose then
            local time,reason=fieldBudget(h,s,loose:GetPosition(),3)
            if not time then return reject(reason) end
            going.until_=math.max(going.until_,GetTime()+30)
            return {kind="pickup",entity=loose,name=name,material=loose.prefab,distance=h.actor:GetPosition():Dist(loose:GetPosition())}
        end
        local rock,why,product=fieldBoulder(h,targets,available,going.point)
        say(h,rock and "build: mining "..rock.prefab.." at the boulder field" or "build: "..(why or "no workable boulder at the field"))
        if rock then
            local here,at=h.actor:GetPosition(),rock:GetPosition()
            local d=here:Dist(at)
            local reach=rock:GetPhysicsRadius(1)+1
            local approach=d>reach and at+(here-at)*(reach/d) or here
            local safe,reason=fieldBudget(h,s,approach,TUNING.ROCKS_MINE+5)
            if not safe then return reject(reason) end
            if not h:canReceive(product) then return nil,"field: no capacity" end
            local prep,why=miningKit(h,rock)
            if not prep then return nil,"field: "..why end
            if prep.kind~="ready" then return {kind="prepare_mining",kit=prep,entity=rock,name=prep.name} end
            going.until_=math.max(going.until_,GetTime()+60)
            return {kind="mine",entity=rock,name=name,material=product,
                distance=h.actor:GetPosition():Dist(rock:GetPosition()),roundTrip=safe}
        end
        if why=="site temporarily unavailable" and GetTime()<going.until_ then return nil,why end
        if why=="surveyed source exhausted" then
            st.tripTried=st.tripTried or {}
            st.tripTried[going.cell]=math.floor(day())
            if h.stoneRun then h.scoutTrip=GetTime()+require("wicker_explore").TRIP end
            -- The 30-unit check above covers the entire surveyed cell,
            -- even when the last rock stood too far from its centre for
            -- Survey.Look to refresh it. Don't fund a return to empty land.
            local cell=Settle.Survey(map()).cells[going.cell]
            if cell then
                for k,feature in pairs(Settle.MINERAL) do
                    if (targets[k] or 0)>(available[k] or 0) then
                        cell[feature]=nil
                        if k=="rocks" then cell.gold=nil end
                    end
                end
            end
            require("robot/resource_outcome").Note(h,"settle_base","survey",why)
        end
        h.settleTrip=nil;going=nil
    end
    local needsMineral=false
    for k in pairs(Settle.MINERAL) do
        if (targets[k] or 0)>(available[k] or 0) then
            needsMineral=true
        end
    end
    if going then
        needsMineral=false
        for k in pairs(going.products or {}) do
            if (targets[k] or 0)>(available[k] or 0) and h:canReceive(k) then needsMineral=true end
        end
    end
    if going and (GetTime()>going.until_ or not needsMineral) then
        h.settleTrip=nil;going=nil
    end
    local trip,why
    if going and not s.danger and TheWorld.state.isday then
        trip=going
        trip.roundTrip,why=fieldBudget(h,s,trip.point,TUNING.ROCKS_MINE+5)
    elseif needsMineral and not going then
        trip,why=mineralTrip(h,st,s,targets,available)
    end
    if why then
        if going then return reject(why) end
        return nil,"field: "..why
    end
    if trip then
        local prep,reason=miningKit(h)
        if not prep then return nil,"build: "..reason end
        if prep.kind~="ready" then return {kind="prepare_mining",kit=prep,name=prep.name} end
        if going then return going end
        trip.product=name
        trip.until_=GetTime()+FIELD_SECONDS
        h.settleTrip=trip
        say(h,string.format("build: trip to a boulder field at %.0f,%.0f for %s",trip.point.x,trip.point.z,name))
        return trip
    end
end

-- A home that stands on bare ground: spring's nearest boulder is 210 off, and
-- the resource chores look 72 around. She asked for a heat stone from day 225,
-- never went to look, and froze in the first Deerclops fight (E05).
Settle.LOOK_FROM=60
local function stoneRun(h,s,st,m)
    h.stoneRun=nil
    if h.actor:GetPosition():Dist(s.home)>Settle.LOOK_FROM then Settle.Look(h,st,m) end
    local agenda,facts=h.strategyAgenda,h.resourcePlanFacts
    -- A bolt burned a chest on day 186 while the rod waited nine days for
    -- three stones nobody went to fetch (SV1).
    local product=require("wicker_lightning").Site(h,s.home) and require("wicker_lightning").NAME
    if not product and agenda and (agenda.craft and agenda.craft.heatrock or
        agenda.cooling and facts and require("robot/resource_plan").Owner(facts,"heatrock","prepare_survival")) then
        product="heatrock"
    end
    if not (product and facts and facts.due) or s.playerOrder or s.moveOrder or s.follow then
        h.settleTrip=nil
        return
    end
    local targets,available,short={},{},false
    for k in pairs(Settle.MINERAL) do
        targets[k],available[k]=facts.due[k] or 0,math.max(0,facts.available[k] or 0)
        short=short or targets[k]>available[k]
    end
    if not short then h.settleTrip=nil;return end
    h.stoneRun=true
    local plan,why=fieldStep(h,s,st,targets,available,product)
    -- With no field known yet the frontier worker looks for one, pickaxe in hand.
    if not plan and h.materialScout then
        local prep=miningKit(h)
        if prep and prep.kind~="ready" then plan={kind="prepare_mining",kit=prep,name=prep.name} end
    end
    return plan,why
end

local observe
function Settle.Observe(h,s)
    local now=GetTime()
    local c=h.settleCache
    if c and now-c.at<Settle.PERIOD and c.home==s.home then return c.plan,c.why end
    local plan,why=observe(h,s)
    -- Like a search, a trip that starts after the chores runs out of light.
    if plan and (plan.kind=="trip" or h.stoneRun and plan.kind=="prepare_mining") then
        local Explore=require("wicker_explore")
        plan.early=TheWorld.state.isday and (TheWorld.state.timeinphase or 1)<Explore.EARLY
    end
    h.settleCache={at=now,home=s.home,plan=plan,why=why}
    if why then
        say(h,why)
        require("robot/resource_outcome").Note(h,"settle_base","plan",why)
    end
    return plan,why
end
function Settle.Forget(h) h.settleCache=nil end

observe=function(h,s)
    h.materialScout=nil
    local o=owner()
    local st,m=Settle.State(s.home)
    if not st or st.stage=="done" then
        if st then
            local rod,why=require("wicker_lightning").Plan(h,s,placeNear)
            if rod then return rod,why end
            local plan,said=stoneRun(h,s,st,m)
            return plan,said or why
        end
        if o then o.settleTargets=nil end
        return nil,nil
    end
    local Explore=require("wicker_explore")
    -- While the base is going up she stays near it: exploration waits.
    if o then o.settleBuilding=st.stage=="build" or nil end
    local kit=not s.danger and not s.playerOrder and not s.moveOrder and Settle.Kit(h)
    if st.stage=="scout" then
        Settle.Look(h,st,m)
        -- A scout makes camp where dusk finds her (guides: roam with a
        -- torch, campfire at night) instead of walking back to where she
        -- arrived: tonight's camp is home until the site is chosen.
        local pos=h.actor:GetPosition()
        if TheWorld.state.isdusk and not s.danger and pos:Dist(s.home)>Settle.CAMP_MOVE
            and require("wicker_long_route").Walkable(pos.x,pos.z) then
            TheWorld.components.wicker_hearth:SetHome(Vector3(pos.x,0,pos.z))
            st.camps=(st.camps or 0)+1
            print(string.format("[Wickerbot] SETTLE camp %.0f,%.0f night %d",pos.x,pos.z,st.camps))
            Settle.Forget(h)
        end
        local want=o and o.exploreWant
        if not want then Explore.Want(Settle.REASON) end
        local since=day()-(st.arrived or 0)
        local grid=require("robot/atlas").Explored(m)
        if since<Settle.CHOOSE_DAY or since<Settle.LATEST_DAY and grid.count<Settle.MIN_CELLS then
            if kit then return kit end
            return nil,string.format("scout: %d cells seen, day %.1f",math.floor(grid.count/10)*10,math.floor(since))
        end
        local late=since>=Settle.LATEST_DAY
        local best,why=Settle.Choose(h,st,m,not late)
        if not best then
            if kit then return kit end
            return nil,"scout: "..tostring(why)
        end
        st.stage,st.site,st.chose="build",{x=best.x,z=best.z},day()
        print(string.format("[Wickerbot] BASE_SITE %.0f,%.0f score=%.1f food=%d stone=%d cells=%d day=%.1f %s",
            best.x,best.z,best.score,best.food,best.stone or 0,grid.count,since,Survey.Describe(best.parts)))
        TheWorld.components.wicker_hearth:SetHome(Vector3(best.x,0,best.z))
        if want and want.reason==Settle.REASON then Explore.Done() end
        return nil,"build: home moved to the chosen site"
    end
    -- build
    Settle.Look(h,st,m)
    local site=st.site
    local nextOne
    for _,b in ipairs(Settle.BUILD) do
        if not present(site,b.name) then nextOne=b;break end
    end
    if not nextOne then
        st.stage,st.built="done",day()
        if o then o.settleTargets=nil end
        print(string.format("[Wickerbot] BASE_BUILT %.0f,%.0f day %.1f",site.x,site.z,day()))
        return nil,"done"
    end
    local recipe=GetValidRecipe(nextOne.name)
    if not recipe then return nil,"no recipe for "..nextOne.name end
    if o and not s.resourcePlanFacts then o.settleTargets=Settle.Raw(nextOne.name,h:counts()) end
    if s.playerOrder or s.moveOrder then return nil,"build: a Guide order comes first" end
    if kit and not h.settleTrip then return kit end
    local point=placeNear(h.actor,recipe,{x=site.x+nextOne.dx,z=site.z+nextOne.dz})
    if not point then return nil,"build: no open ground for "..nextOne.name end
    local K=require("wicker_knowledge")
    local step,blocked=K.PlanPlacement(h,recipe,nil,true)
    if not step then
        local available=h:counts()
        for k in pairs(Settle.MINERAL) do available[k]=math.max(0,(available[k] or 0)-h:reserved(k)) end
        local plan,why=fieldStep(h,s,st,o and o.settleTargets or {},available,nextOne.name)
        if plan or why then return plan,why end
        local counts,have=h:counts(),{}
        for prefab,n in pairs(Settle.Raw(nextOne.name,{})) do
            have[#have+1]=string.format("%s %d/%d",prefab,counts[prefab] or 0,n)
        end
        table.sort(have)
        return nil,"build: gathering materials for "..nextOne.name.." ("..table.concat(have,", ").."; "..tostring(blocked)..")"
    end
    h.settleTrip=nil
    return {kind="place",name=nextOne.name,recipe=recipe,point=point,site=site}
end

-- The opening's raw count for a prefab, or nil (wicker_stock).
function Settle.Target(prefab)
    local o=owner()
    local t=o and o.settleTargets
    return t and t[prefab] or nil
end

-- Worker: the kit, or gather, craft and place the next structure.
function Settle.Work(h,plan)
    Settle.Forget(h)
    if plan.kind=="prepare_mining" then
        return Kit.Work(h,plan.kit,function()
            if h.settleTrip or h.stoneRun or owner() and owner().settleTargets then return miningKit(h,plan.entity) end
        end)
    elseif plan.kind=="trip" then
        local act=BufferedAction(h.actor,nil,ACTIONS.WALKTO,nil,plan.point)
        act.wickerStep="SETTLE_TRIP"
        local last,valid=-math.huge,false
        act.validfn=function()
            if not TheWorld.state.isday or h.settleTrip~=plan then return false end
            local now=GetTime()
            if now-last<.5 then return valid end
            last,valid=now,false
            local facts=h.resourcePlanFacts
            if not facts or Kit.Carried(h,ACTIONS.MINE,nil,TUNING.ROCKS_MINE)<1 then return false end
            for k in pairs(plan.products or {}) do
                if (facts.due[k] or 0)>math.max(0,facts.available[k] or 0) and h:canReceive(k) then
                    valid=true
                    break
                end
            end
            return valid
        end
        local stillNeeded=act.validfn
        h.submit(act,function()
            last=-math.huge
            if not stillNeeded() then return end
            -- Only an attempted approach can defer this field.
            local m=map()
            local st=m and m.settle
            if st then
                st.tripBlocked=st.tripBlocked or {}
                st.tripBlocked[plan.cell]=day()+3
            end
            h.settleTrip=nil
        end)
        h.settleProgress=nil
        return true
    elseif plan.kind=="craft" then
        return require("wicker_knowledge").Craft(h,plan.name,true,function() return Settle.Kit(h)~=nil end)
    elseif plan.kind=="pickup_tool" or plan.kind=="fetch_tool" then
        local function missing()
            return not hasTool(h,plan.action) and plan.entity:IsValid()
                and require("wicker_knowledge").ToolUsable(h,plan.entity,ACTIONS[plan.action])
        end
        if plan.kind=="pickup_tool" then
            return h:pickup(plan.entity,function()
                return missing() and require("wicker_spare_gear").Ground(h,plan.entity)
            end,nil,"SETTLE_TOOL")
        end
        local _,held=h.actor.components.inventory:Has(plan.name,1)
        return h:fetch(plan.name,held+1,missing,
            function(item) return item==plan.entity end)
    elseif plan.kind=="pickup" then
        return h:pickup(plan.entity,function()
            if not plan.entity:IsValid() or plan.entity.components.inventoryitem.owner or plan.entity.components.wicker_harvest_drop then return false end
            if not plan.material then return true end
            local facts=h.resourcePlanFacts
            return facts and plan.material==plan.entity.prefab and (facts.due[plan.material] or 0)>(facts.available[plan.material] or 0)
                and require("wicker_field_safety").SafeAt(h.actor,plan.entity:GetPosition())
        end,nil,"SETTLE_KIT")
    elseif plan.kind=="mine" then
        local rock=plan.entity
        return h:work(rock,ACTIONS.MINE,"pickaxe",function()
            local w=rock:IsValid() and rock.components.workable
            if not w or not w:CanBeWorked() or not h.settleTrip or h.settleTrip.product~=plan.name then return false end
            local facts=h.resourcePlanFacts
            return facts and (facts.due[plan.material] or 0)>(facts.available[plan.material] or 0)
                and require("wicker_yields").Outputs(rock,"MINE")[plan.material]~=nil
        end,nil,plan.roundTrip)
    elseif plan.kind=="pick" then
        return h:action(plan.entity,ACTIONS.PICK,nil,function()
            local pk=plan.entity:IsValid() and plan.entity.components.pickable
            return pk and pk:CanBePicked()
        end,nil,"SETTLE_KIT")
    end
    local function needed()
        return not present(plan.site,plan.name)
    end
    h.lightningCache=nil
    return require("wicker_knowledge").Place(h,plan.recipe,plan.point,needed,true)
end

return Settle
