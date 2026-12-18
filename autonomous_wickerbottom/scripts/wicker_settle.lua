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
--            field opening of wicker_field_expand waits for this).
-- A home that already has a base when she first looks (any player
-- structure in BASE within BASE_RADIUS) is done from the start: nothing
-- changes for a summon into a player's base.
--
-- State lives in the shard's atlas (saved with it, reset with a new world):
-- map.settle={stage,spawn,site,chose} and map.survey (robot/site_survey).
local Survey=require("robot/site_survey")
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
Settle.MINERAL={rocks="boulder",flint="boulder",goldnugget="gold"}
-- Made on the way from raw materials; the rest are gathered.
local INTERMEDIATE={boards=true,cutstone=true,rope=true}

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

-- True while she has no base of her own yet.
function Settle.Pioneering(home)
    local st=Settle.State(home)
    return st~=nil and st.stage~="done"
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
            seen[#seen+1]={prefab=v.prefab,x=q.x,z=q.z}
        end
    end
    Survey.Look(Settle.Survey(m),seen,{x=p.x,z=p.z})
end

-- The placement for a recipe nearest the wanted point, or nil.
local function placeNear(actor,recipe,want,reach)
    local w=TheWorld.Map
    local Nav=require("wicker_land_navigation")
    for r=0,reach or 4.5,1.5 do
        for i=0,(r==0 and 0 or 11) do
            local a=i*math.pi/6
            local p=Vector3(want.x+r*math.cos(a),0,want.z+r*math.sin(a))
            if w:CanDeployRecipeAtPoint(p,recipe,0,actor) and not Nav.NearHole(w,p)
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

-- Raw materials still missing for a structure, after what is held or
-- stored (counts) and intermediates already made.
function Settle.Raw(name,counts)
    local out={}
    local function add(prefab,n)
        local recipe=GetValidRecipe(prefab)
        for _,ing in ipairs(recipe and recipe.ingredients or {}) do
            local need=ing.amount*n
            if INTERMEDIATE[ing.type] then
                local missing=math.max(0,need-(counts[ing.type] or 0))
                if missing>0 then
                    local r=GetValidRecipe(ing.type)
                    add(ing.type,math.ceil(missing/((r and r.numtogive) or 1)))
                end
            else
                out[ing.type]=(out[ing.type] or 0)+need
            end
        end
    end
    add(name,1)
    return out
end

local function say(h,text)
    if text~=h.settleSaid then
        h.settleSaid=text
        print("[Wickerbot] SETTLE "..text)
    end
end

local fieldBoulder,fieldLoot
local function hasTool(actor,action)
    local inv=actor.components.inventory
    local function can(v) return v.components.tool and v.components.tool:CanDoAction(ACTIONS[action]) end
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
        if not hasTool(a,t.action) then
            local step=K.Plan(h,t.name,true)
            if step and step.kind=="craft" then return {kind="craft",name=t.name} end
        end
    end
    local counts=h:counts()
    local need=false
    for _,t in ipairs(Settle.TOOLS) do if not hasTool(a,t.action) then need=true end end
    if not need then return end
    return kitSource(h,counts)
end

-- A surveyed boulder (or gold vein) field to walk to, or nil.
local function mineralTrip(h,st,s,targets,counts)
    if TheWorld.state.isnight or TheWorld.state.isdusk then return end
    local now=GetTime()
    local want
    for prefab,feature in pairs(Settle.MINERAL) do
        if (targets[prefab] or 0)>(counts[prefab] or 0) then want=want or {};want[feature]=true end
    end
    local progress=h.settleProgress
    local total=0
    -- Progress counts only the minerals still wanted: flint picked up for
    -- tools must not restart the stall clock while rocks stay short.
    for prefab in pairs(Settle.MINERAL) do
        if (targets[prefab] or 0)>(counts[prefab] or 0) then total=total+(counts[prefab] or 0) end
    end
    if not want then h.settleProgress=nil;return end
    if not progress or total>progress.total then h.settleProgress={total=total,at=now};return end
    if now-progress.at<Settle.STALL then return end
    local m=map()
    local survey=Settle.Survey(m)
    local p=h.actor:GetPosition()
    st.tripTried=st.tripTried or {}
    local today=math.floor(day())
    local best,score
    for k,c in pairs(survey.cells) do
        local n=0
        for feature in pairs(want) do n=n+(c[feature] or 0) end
        if n>0 and st.tripTried[k]~=today and (st.tripBlocked and st.tripBlocked[k] or 0)<=day() then
            local x,z=Explored.Centre(Explored.Unkey(k))
            local q=Vector3(x,0,z)
            local d=p:Dist(q)
            if d>24 and q:Dist(s.home)<=Settle.TRIP_RANGE then
                local v=d-8*n
                if not score or v<score then best,score={k=k,point=q,distance=d,n=n},v end
            end
        end
    end
    if not best then return end
    return {kind="trip",point=best.point,cell=best.k,distance=best.distance,name="boulder field"}
end

-- Stone or flint lying at the field (what her mining dropped) that the
-- structure still lacks.
fieldLoot=function(h,targets,counts,at)
    local inv=h.actor.components.inventory
    local best,bestD
    local x,_,z=h.actor.Transform:GetWorldPosition()
    for _,v in ipairs(TheSim:FindEntities(at.x,0,at.z,30,{"_inventoryitem"},{"INLIMBO","FX"})) do
        if Settle.MINERAL[v.prefab] and (targets[v.prefab] or 0)>(counts[v.prefab] or 0)
            and not v.components.inventoryitem.owner and inv:CanAcceptCount(v,1)>0 and h:available(v) then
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
    if not want or not hasTool(h.actor,"MINE") then return end
    local x,_,z=h.actor.Transform:GetWorldPosition()
    local best,bestD
    -- The whole surveyed cell (32 wide) around the field's centre.
    for _,v in ipairs(TheSim:FindEntities(at.x,0,at.z,30,{"boulder"},{"INLIMBO","burnt"})) do
        local w=v.components.workable
        if w and w:CanBeWorked() and w:GetWorkAction()==ACTIONS.MINE and h:available(v) then
            local d=v:GetDistanceSqToPoint(x,0,z)
            if not bestD or d<bestD then best,bestD=v,d end
        end
    end
    return best
end

local observe
function Settle.Observe(h,s)
    local now=GetTime()
    local c=h.settleCache
    if c and now-c.at<Settle.PERIOD and c.home==s.home then return c.plan,c.why end
    local plan,why=observe(h,s)
    h.settleCache={at=now,home=s.home,plan=plan,why=why}
    if why then say(h,why) end
    return plan,why
end
function Settle.Forget(h) h.settleCache=nil end

observe=function(h,s)
    local o=owner()
    local st,m=Settle.State(s.home)
    if not st or st.stage=="done" then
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
    if o then o.settleTargets=Settle.Raw(nextOne.name,h:counts()) end
    if s.playerOrder or s.moveOrder then return nil,"build: a Guide order comes first" end
    if kit then return kit end
    local point=placeNear(h.actor,recipe,{x=site.x+nextOne.dx,z=site.z+nextOne.dz})
    if not point then return nil,"build: no open ground for "..nextOne.name end
    local K=require("wicker_knowledge")
    local step,blocked=K.PlanPlacement(h,recipe,nil,true)
    if not step then
        -- A trip under way holds until she is there (or two minutes pass).
        local going=h.settleTrip
        -- At the field: mine its boulders while the structure still lacks
        -- stone (the home resource chore never reaches this far).
        if going and h.actor:GetPosition():Dist(going.point)<=20 then
            local loose=fieldLoot(h,o and o.settleTargets or {},h:counts(),going.point)
            if loose then
                going.until_=math.max(going.until_,GetTime()+30)
                return {kind="pickup",entity=loose,name=nextOne.name}
            end
            local rock=fieldBoulder(h,o and o.settleTargets or {},h:counts(),going.point)
            say(h,rock and "build: mining "..rock.prefab.." at the boulder field" or "build: no workable boulder at the field")
            if rock then
                going.until_=math.max(going.until_,GetTime()+60)
                return {kind="mine",entity=rock,name=nextOne.name}
            end
            h.settleTrip=nil;going=nil
        end
        if going and GetTime()>going.until_ then h.settleTrip=nil;going=nil end
        if going and not s.danger and not TheWorld.state.isnight then return going end
        local trip=not s.danger and mineralTrip(h,st,s,o and o.settleTargets or {},h:counts())
        if trip then
            trip.until_=GetTime()+120
            h.settleTrip=trip
            st.tripTried=st.tripTried or {}
            st.tripTried[trip.cell]=math.floor(day())
            say(h,string.format("build: trip to a boulder field at %.0f,%.0f for %s",trip.point.x,trip.point.z,nextOne.name))
            return trip
        end
        local counts,have=h:counts(),{}
        for prefab,n in pairs(Settle.Raw(nextOne.name,{})) do
            have[#have+1]=string.format("%s %d/%d",prefab,counts[prefab] or 0,n)
        end
        table.sort(have)
        return nil,"build: gathering materials for "..nextOne.name.." ("..table.concat(have,", ").."; "..tostring(blocked)..")"
    end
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
    if plan.kind=="trip" then
        local act=BufferedAction(h.actor,nil,ACTIONS.WALKTO,nil,plan.point)
        act.wickerStep="SETTLE_TRIP"
        act.validfn=function() return not TheWorld.state.isnight end
        h.submit(act,function()
            -- No way there (water, cliffs): leave that field for three days.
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
    elseif plan.kind=="pickup" then
        return h:pickup(plan.entity,function() return plan.entity:IsValid() and not plan.entity.components.inventoryitem.owner end,nil,"SETTLE_KIT")
    elseif plan.kind=="mine" then
        local rock=plan.entity
        return h:work(rock,ACTIONS.MINE,"pickaxe",function()
            local w=rock:IsValid() and rock.components.workable
            return w and w:CanBeWorked() and h.settleTrip~=nil
        end)
    elseif plan.kind=="pick" then
        return h:action(plan.entity,ACTIONS.PICK,nil,function()
            local pk=plan.entity:IsValid() and plan.entity.components.pickable
            return pk and pk:CanBePicked()
        end,nil,"SETTLE_KIT")
    end
    local function needed()
        return not present(plan.site,plan.name)
    end
    return require("wicker_knowledge").Place(h,plan.recipe,plan.point,needed,true)
end

return Settle
