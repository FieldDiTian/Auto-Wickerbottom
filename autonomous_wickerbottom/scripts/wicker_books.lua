-- Knowledge derived from the installed Survival prefabs/books.lua. Book:OnRead,
-- its reader callback and the native SG remain responsible for every effect.
local Reasons=require("robot/reasons")
local Books = {}
local Shelf=require("wicker_book_shelf")
local Growth=require("wicker_book_growth")
local Harvest=require("wicker_book_harvest")
local Birds=require("wicker_bird_harvest")
local Fishing=require("wicker_shore_fishing")
local T = TUNING
local rules = require("wicker_book_catalog").Rules
Books.Rules=rules

function Books.Describe(item,actor)
    local r=rules[type(item)=="string" and item or item.prefab]
    if not r then return end
    local components=type(item)=="table" and item.components
    local book=components and components.book
    local finite=components and components.finiteuses
    local mult=actor and actor.components.reader and actor.components.reader:GetSanityPenaltyMultiplier() or 1
    return {effect=r.effect, condition=r.condition, range=r.range, limit=r.limit,
        sanity=(book and (book.read_sanity or 0) or r.sanity)*mult,
        uses=finite and finite:GetUses() or r.maxUses,maxUses=finite and finite.total or r.maxUses}
end

-- Book:OnRead spends one raw finite use. Bookstations restore fractions;
-- keep an entire further use after a successful read, even at 1.99 uses.
function Books.HasSpareUse(item)
    if not item or not item:IsValid() or not rules[item.prefab] then return false end
    local f=item.components.finiteuses
    if not f or not item.components.book then return false end
    local extra=f.consumption and f.consumption[ACTIONS.READ] or 0
    if extra~=0 and f.modifyuseconsumption then return false end
    return f:GetUses()>=2+math.max(0,extra)
end

function Books.RequiredSanity(item,actor,ordered)
    local stat=actor.components.sanity
    local d=Books.Describe(item,actor)
    if not stat or not d then return end
    local limit=stat:GetMaxWithPenalty()
    -- A requested cast can spend the discretionary reserve. Still allow for
    -- the real reader cost and leave her above DST's sanity recovery line.
    local floor=(stat.max or limit)*(T.SANITY_BECOME_SANE_THRESH or .175)
    if not ordered then floor=math.max(.55*limit,floor) end
    return floor+math.max(0,-d.sanity)
end

function Books.CanRead(item,actor,ordered)
    if not actor.components.reader or not Books.HasSpareUse(item) then return false end
    local needed=Books.RequiredSanity(item,actor,ordered)
    return needed and actor.components.sanity.current>=needed or false
end

local function scan(p,r,must,cant,oneOf)
    return TheSim:FindEntities(p.x,0,p.z,r,must,cant or {"INLIMBO"},oneOf)
end

local function findPrefab(p,r,name,must)
    for _,v in ipairs(scan(p,r,must)) do if v.prefab==name then return v end end
end

local function bookSurplus(house,item)
    local keep=house:reserved(item.prefab)
    if keep<=0 then return true end
    local seen,n={},0
    local function count(v)
        if not seen[v] and v.prefab==item.prefab and v:IsValid() and v.components.finiteuses:GetUses()>0 then
            seen[v],n=true,n+1
        end
    end
    house:eachStock(count)
    for _,v in ipairs(house.nearby or {}) do
        if v.prefab=="bookstation" and v:IsValid() and not v.components.container:IsOpenedByOthers(house.actor) then
            for _,book in pairs(v.components.container.slots) do count(book) end
        elseif v.prefab==item.prefab and not v.components.inventoryitem.owner then count(v) end
    end
    return n>keep
end

local function collectBooks(house,s,carryOnly)
    local loans=Shelf.Loans(house)
    local entries,seen={},{}
    local dark=require("wicker_dark")
    local function include(v,owner)
        if not seen[v] and Books.HasSpareUse(v) and (not loans[v] or not loans[v].used)
            and house:available(v) and Shelf.Unclaimed(house,v,owner) and bookSurplus(house,v)
            and (not owner or house.actor.components.inventory:CanAcceptCount(v,1)>0 and house:available(owner)
                and dark.WorkAccess(house.actor,owner)) then
            seen[v]=true
            table.insert(entries,{item=v,owner=owner})
        end
    end
    if carryOnly then
        for _,v in ipairs(house.actor.components.inventory:FindItems(function(item) return rules[item.prefab]~=nil end)) do
            include(v,nil)
        end
        return entries
    end
    house:eachStock(function(v,held)
        local owner=not held and v.components.inventoryitem.owner or nil
        include(v,owner)
    end)
    for _,v in ipairs(house.nearby or {}) do
        if Shelf.IsHome(house,v,s.home) and v.components.container and not v.components.container:IsOpenedByOthers(house.actor) then
            for _,book in pairs(v.components.container.slots) do include(book,v) end
        elseif rules[v.prefab] and not v.components.inventoryitem.owner then include(v,v) end
    end
    return entries
end

local plantTags={"plant","lichen","oceanvine","kelp","mushroom_farm","tree","winter_tree","silviculture","leif"}
local plantExclude={"stump","barren","withered","INLIMBO","FX"}
local function fireThreat(v)
    return v.components.burnable and not v:HasTag("lighter") and
        (v.components.burnable:IsSmoldering() or v.components.burnable:IsBurning() and not v.components.fueled)
end

local function deficit(house,s,name,default)
    return (s.counts and s.counts[name] or 0)<house:target(name,default)
end

local function dryFields(p)
    local seen, dry={},0
    local map,manager=TheWorld.Map,TheWorld.components.farming_manager
    if not manager then return 0 end
    for _,v in ipairs(scan(p,2*TILE_SCALE,{"farm_plant"})) do
        local x,_,z=v.Transform:GetWorldPosition()
        if math.abs(x-p.x)<=TILE_SCALE and math.abs(z-p.z)<=TILE_SCALE then
            local tx,tz=map:GetTileCoordsAtPoint(x,0,z)
            local key=tx.."/"..tz
            if not seen[key] and not manager:IsSoilMoistAtPoint(x,0,z) then dry=dry+1;seen[key]=true end
        end
    end
    return dry
end

local function ambientDanger(p,range,actor)
    for _,v in ipairs(scan(p,range)) do
        if v~=actor and (v:HasOneOfTags("player","structure","beefalo","companion","farm_plant") or
            v.components.follower and v.components.follower:GetLeader()) then return true end
    end
end

local function asleep(v)
    return v.components.sleeper and v.components.sleeper:IsAsleep()
end

local function canSleep(v)
    return v.components.sleeper and not asleep(v)
        and not (v.components.freezable and v.components.freezable:IsFrozen())
        and not (v.components.pinnable and v.components.pinnable:IsStuck())
        and not (v.components.fossilizable and v.components.fossilizable:IsFossilized())
end

local function prototypeWanted(house,s,recipe)
    local name=recipe.name
    if house:held(name) or (s.counts[name] or 0)>0 then return false end
    local needed=house:target(name,0)>0 or s.field and (name=="farm_hoe" or name=="wateringcan")
        or name=="minerhat" and (TheWorld.state.isdusk or TheWorld.state.isnight) and not require("wicker_dark").BrightNightForecast()
    if not needed then return false end
    local actor=house.actor
    for _,ing in ipairs(recipe.ingredients) do
        local n=math.max(1,RoundBiasedUp(ing.amount*actor.components.builder.ingredientmod))
        if not actor.components.inventory:Has(ing.type,n) or (s.counts[ing.type] or 0)-house:reserved(ing.type)<n then return false end
    end
    return true
end

local function researchNeed(house,s)
    local builder=house.actor.components.builder
    if (builder.temptechbonus_count or 0)>0 then return end
    local tech=shallowcopy(builder.accessible_tech_trees)
    for _,kind in ipairs({"SCIENCE","MAGIC","SEAFARING"}) do tech[kind]=math.max(2,tech[kind] or 0) end
    for _,name in ipairs({"wateringcan","minerhat","shovel","farm_hoe"}) do
        local r=GetValidRecipe(name)
        if r and prototypeWanted(house,s,r) and builder:HasIngredients(r) and not builder:KnowsRecipe(r)
            and builder:CanLearn(name) and not CanPrototypeRecipe(r.level,builder.accessible_tech_trees)
            and CanPrototypeRecipe(r.level,tech) and not require("wicker_knowledge").Plan(house,name) then return name end
    end
end

local function evaluate(house,s,name,p)
    local actor,r=house.actor,rules[name]
    local f=r.family
    if f=="fire" then
        local n=0
        for _,v in ipairs(scan(p,r.range,nil,nil,{"fire","smolder"})) do if fireThreat(v) then n=n+1 end end
        if n>0 then return 98,"extinguish "..n.." threatened objects",4 end
    elseif f=="rain" then
        if TheWorld.state.precipitation=="none" and not TheWorld.state.iswinter and dryFields(p)>=2 then
            return 69,"water dry cultivated tiles",2
        end
        if TheWorld.state.israining and actor.components.moisture:GetMoisturePercent()>.55 then return 72,"stop soaking rain",3 end
    elseif f=="temperature" then
        for _,v in ipairs(FindPlayersInRange(p.x,0,p.z,r.range,true)) do
            local temp=v.components.temperature:GetCurrent()
            if temp<=5 or temp>=TUNING.OVERHEAT_TEMP-5 or v.components.moisture:GetMoisturePercent()>=.65 then
                return 92,"restore exposed survivor temperature and dryness",3
            end
        end
    elseif f=="light" then
        if (TheWorld.state.isdusk or TheWorld.state.isnight or require("wicker_dark").RequiresLight(actor))
            and not findPrefab(p,5,"booklight",{"daylight"})
            and TheSim:GetLightAtPoint(p.x,0,p.z,.1)<=.05 then
            return name=="book_light_upgraded" and 84 or 81,"light the dark work area",3
        end
    elseif f=="sleep" then
        if s.threat and s.threat:IsValid() and s.threat:GetDistanceSqToPoint(p)<r.range^2 and canSleep(s.threat)
            and (not TheNet:GetPVPEnabled() or #FindPlayersInRange(p.x,0,p.z,r.range,true)==1) then
            return 95,"put pursuer to sleep",4
        end
    elseif f=="bees" then
        local cmd=actor.components.commander
        if s.hounds and (not cmd or cmd:GetNumSoldiers("beeguard")==0)
            and T.BOOK_BEES_AMOUNT<=T.BOOK_MAX_GRUMBLE_BEES and #scan(p,16,{"beequeen"})==0 then
            return 83,"raise defenders before hounds arrive",3
        end
    elseif f=="web" then
        if s.hounds and not findPrefab(p,r.range,"book_web_ground") and #scan(p,r.range,{"beefalo"})==0 then
            return 72,"slow approaching ground enemies",2
        end
    elseif f=="birds" then
        if TheWorld.components.birdspawner and not TheWorld.state.islunarhailing
            and not TheWorld.Map:IsPointInWagPunkArenaAndBarrierIsUp(p.x,0,p.z) and #scan(p,10,{"magicalbird"})==0
            and Birds.CanRead(house,s,p,0) then
            return 58,"attract birds to the trapping area",1
        end
    elseif f=="fish" then
        if TheWorld.components.schoolspawner and Fishing.CanRead(house,s,p) then
            return 58,"bring ocean fish within fishing range",1
        end
    elseif f=="moon" then
        if not TheWorld:HasTag("cave") and TheWorld.state.moonphase~="full" and TheWorld.state.isnight
            and deficit(house,s,"glommerflower",0) and findPrefab(p,15,"statueglommer") and not
            TheSim:FindFirstEntityWithTag("glommer") then return 68,"full moon for Glommer's flower",2 end
    elseif f=="science" then
        local name=researchNeed(house,s)
        if name then return 58,"prototype "..name,1,name end
    elseif f=="tentacles" then
        if s.home and s.hounds and p:DistSq(s.home)>45^2 and not ambientDanger(p,18,actor) and
            #scan(p,12,{"tentacle"})==0 and TheWorld.Map:IsAboveGroundAtPoint(p:Get()) then
            return 62,"prepare an isolated hound defense outside home",2
        end
    elseif f=="lightning" then
        if s.home and p:DistSq(s.home)>65^2 and deficit(house,s,"goatmilk",0)
            and TheWorld.net and TheWorld.net.components.weather and not ambientDanger(p,45,actor) then
            local goats=scan(p,12,{"lightninggoat"},{"INLIMBO","charged"})
            if #goats>0 and #scan(p,45,{"lightningrod"})==0 then
                -- Require fireproof surroundings so strikes cannot ignite a neighbouring grove.
                for _,v in ipairs(scan(p,36)) do
                    if v~=actor and v.components.burnable and not v:HasTag("lightninggoat") then return end
                end
                return 56,"charge a remote herd for the requested electric milk",1
            end
        end
    end
end

local function now()
    return (TheWorld.state.cycles+TheWorld.state.time)*T.TOTAL_DAY_TIME
end

local function capture(house,r,p)
    local f=r.family
    local result={count=0, targets={}}
    local function mark(v,status)
        local x,_,z=v.Transform:GetWorldPosition()
        result.targets[string.format("%.2f/%.2f",x,z)]={name=v.prefab,state=status}
    end
    if f=="garden" or f=="crops" or f=="trees" then
        for _,v in ipairs(scan(p,r.range,nil,plantExclude,plantTags)) do
            local c=v.components
            if c.pickable or c.growable or c.harvestable or c.crop then
                mark(v,table.concat({c.growable and c.growable:GetStage() or 0,
                    c.pickable and c.pickable:CanBePicked() and 1 or 0,
                    c.harvestable and c.harvestable.produce or 0,
                    c.crop and (c.crop.matured and 1 or 0) or 0,v.magic_tending and 1 or 0},":"))
            end
        end
    elseif f=="fire" then
        for _,v in ipairs(scan(p,r.range)) do
            if v.components.burnable then mark(v,fireThreat(v) and 1 or 0) end
        end
    elseif f=="light" then result.count=findPrefab(p,1.5,"booklight",{"daylight"}) and 1 or 0
    elseif f=="web" then result.count=findPrefab(p,1.5,"book_web_ground") and 1 or 0
    elseif f=="birds" then result.count=#scan(p,18,{"magicalbird"})
    elseif f=="fish" then result.count=#scan(p,26,{"oceanfish","oceanfishable"})
    elseif f=="tentacles" then result.count=#scan(p,10,{"tentacle"})
    elseif f=="lightning" then result.count=#scan(p,30,{"charged","lightninggoat"})
    elseif f=="bees" then
        local cmd=house.actor.components.commander
        result.count=cmd and cmd:GetNumSoldiers("beeguard") or 0
    elseif f=="moon" then result.count=TheWorld.state.moonphase=="full" and 1 or 0
    elseif f=="rain" then result.count=dryFields(p); result.weather=TheWorld.state.precipitation
    elseif f=="sleep" then
        for _,v in ipairs(scan(p,r.range,{"sleeper"})) do if asleep(v) then result.count=result.count+1 end end
    elseif f=="science" or f=="temperature" then
        for _,v in ipairs(FindPlayersInRange(p.x,0,p.z,r.range,true)) do
            local key=v==house.actor and "wickerbot" or v.userid
            if key then
                if f=="science" then result.targets[key]={name=v.prefab,state=v.components.builder.temptechbonus_count or 0}
                else result.targets[key]={name=v.prefab,state=math.abs(v.components.temperature:GetCurrent()-T.BOOK_TEMPERATURE_AMOUNT)+v.components.moisture:GetMoisture()} end
            end
        end
    end
    return result
end

-- Receipts contain world coordinates and primitive observations so delayed
-- growth can be inspected after loading the world under fresh entity GUIDs.
function Books.Resume(house)
    local world=TheWorld.components.wicker_survivor
    local job=world.reading
    if not job or job.phase=="observed" then return job end
    local time=now()
    if job.nextSample and time<job.nextSample and time<job.due then return job end
    job.nextSample=time+1
    local r=rules[job.name]
    if not r then world.reading=nil;return end
    local point=Vector3(job.x,0,job.z)
    local after=job.growth and Growth.Capture(r,point,job.growth,job.before) or capture(house,r,point)
    local before=job.before
    local affected=after.count-before.count
    if r.family=="rain" then affected=math.max(0,-affected)+(before.weather~=after.weather and 1 or 0) end
    job.changed=job.changed or {}
    for key,prior in pairs(before.targets) do
        local out=after.targets[key]
        if out then
            local changed=prior.state~=out.state or prior.name~=out.name
            if job.growth then changed=Growth.Advanced(prior,out)
            elseif r.family=="temperature" then changed=prior.state>5 and out.state<math.min(5,prior.state)
            elseif r.family=="fire" then changed=prior.state==1 and out.state==0
            elseif r.family=="science" then changed=out.state>prior.state end
            if changed then job.changed[key]=out.name end
        end
    end
    job.maxDelta=math.max(job.maxDelta or 0,affected)
    if time<job.due then return job end
    local observed,products=job.maxDelta,{}
    for _,name in pairs(job.changed) do observed=observed+1; products[name]=(products[name] or 0)+1 end
    local at={day=TheWorld.state.cycles,time=TheWorld.state.time,x=job.x,z=job.z,book=job.name,
        affected=observed,coverage=job.growth and job.growth.coverage,targets=products,harvestBatch=job.harvestBatch,sanityBefore=job.sanityBefore,sanityAfter=job.sanityAfter,
        usesBefore=job.usesBefore,usesAfter=job.usesAfter,weatherBefore=before.weather,weatherAfter=after.weather}
    world:Record("book_result",{id="read_book",goal=job.reason,confirmed=observed>0 and 1 or 0},
        string.format("%s observed=%d uses=%.2f->%.2f sanity=%.1f->%.1f",job.name,observed,
            job.usesBefore,job.usesAfter,job.sanityBefore,job.sanityAfter),at)
    if job.emergency or job.released then
        world.reading=nil
    else
        job.phase,job.observed="observed",observed
        job.before,job.changed=nil,nil
    end
    -- A completed cast with no observed benefit waits before spending another charge.
    if observed==0 then
        house.bookRetry=house.bookRetry or {}
        house.bookChoice=nil
        house.bookRetry[job.name]=GetTime()+60
    end
    return world.reading
end

local function locations(house,s,name,emergency)
    local actor=house.actor
    local result={actor:GetPosition()}
    if emergency or not s.home then return result end
    local tiles={}
    local function add(p)
        if #result>=10 or not TheWorld.Map:IsPassableAtPoint(p:Get()) or require("wicker_land_navigation").NearHole(TheWorld.Map,p) then return end
        local key=math.floor(p.x/5)..":"..math.floor(p.z/5)
        if not tiles[key] then result[#result+1]=p; tiles[key]=true end
    end
    add(s.home)
    local f=rules[name].family
    if f=="birds" or f=="fish" then
        for _,p in ipairs(f=="birds" and Birds.Points(house) or Fishing.Points(house,s)) do add(p) end
        return result
    end
    for _,v in ipairs(house.nearby or {}) do
        if (f=="rain" or f=="crops" or f=="garden") and v:HasTag("farm_plant") or
            (f=="moon" and v.prefab=="statueglommer") then
            local pos=v:GetPosition()
            add(pos+Vector3(1.3,0,0))
        end
    end
    if f=="fire" then
        for _,v in ipairs(scan(s.home,28,nil,nil,{"fire","smolder"})) do
            if fireThreat(v) then
                local offset=actor:GetPosition()-v:GetPosition()
                if offset:LengthSq()>0 then add(v:GetPosition()+offset:GetNormalized()*math.min(rules[name].range*.7,8)) end
            end
        end
    end
    return result
end

local function growthCandidate(house,s,name,entry,sites)
    local r=rules[name]
    local actor=house.actor
    if not r or not Growth.IsFamily(r.family) or not s.home or actor:HasTag("playerghost") or s.danger
        or house.bookRetry and (house.bookRetry[name] or 0)>GetTime() then return end
    local cache=house.growthCandidates
    if not cache or cache.state~=s or cache.time~=GetTime() then
        cache={state=s,time=GetTime(),contexts={}}
        house.growthCandidates=cache
    end
    local ctx=cache.contexts[r.family] or Growth.Context(house,s,r)
    cache.contexts[r.family]=ctx
    if #ctx.points==0 then return end
    local best
    local info=Books.Describe(entry.item,actor)
    for _,p in ipairs(Growth.Points(ctx,r)) do
        local growth=Growth.Plan(ctx,r,p)
        if growth then
            local owner=entry.owner
            local distance=owner and actor:GetPosition():Dist(owner:GetPosition())+owner:GetPosition():Dist(p) or actor:GetPosition():Dist(p)
            growth.uses,growth.sanity=info.uses,info.sanity
            local urgency=49+math.min(18,growth.units*2)+math.min(4,growth.secondsSaved/120)
            local score=urgency-distance*.2-math.abs(info.sanity)/40-1/math.max(1,info.uses)
            local better=not best or score>best.score or score==best.score and distance<best.distance
            if best and growth.coverage then
                -- A small arrival margin matters on the edge of a grove. The
                -- actor's present position needs no such margin to read here.
                local reliable=p:DistSq(actor:GetPosition())<.000001 or growth.clearance>=.3
                local previous=best.point:DistSq(actor:GetPosition())<.000001 or best.growth.clearance>=.3
                if growth.coverage~=best.growth.coverage then better=growth.coverage>best.growth.coverage
                elseif reliable~=previous then better=reliable end
            end
            if better or sites then
                local products={}
                for product,n in pairs(growth.expected) do products[#products+1]=product.." +"..n end
                table.sort(products)
                local reason="accelerate "..table.concat(products,", ")
                if growth.coverage then reason=reason.." across "..growth.coverage.." growable plants" end
                local choice={name=name,entity=entry.item,owner=owner,point=p,growth=growth,
                    score=score,tier=1,urgency=urgency,distance=distance,reason=reason}
                if better then best=choice end
                if sites then sites[#sites+1]=choice end
            end
        end
    end
    return best
end

-- Estimate the effect of an existing physical book before spending a use.
local function useCandidate(house,s,name,entry,emergency,sites)
    local rule=rules[name]
    if not rule or not house.actor.components.reader or not Books.HasSpareUse(entry.item)
        or house.bookRetry and (house.bookRetry[name] or 0)>GetTime() then return end
    if Growth.IsFamily(rule.family) then return growthCandidate(house,s,name,entry,sites) end
    local best
    for _,p in ipairs(locations(house,s,name,emergency)) do
        local urgency,reason,tier,followup=evaluate(house,s,name,p)
        if urgency then
            local origin=house.actor:GetPosition()
            local distance=origin:Dist(p)
            if entry.owner then
                local source=entry.owner:GetPosition()
                distance=math.max(distance,origin:Dist(source)+source:Dist(p))
            end
            local score=urgency-distance*.2
            local choice={entity=entry.item,owner=entry.owner,point=p,urgency=urgency,tier=tier,
                distance=distance,reason=reason,score=score,followup=followup}
            if not best or score>best.score then best=choice end
            if sites then sites[#sites+1]=choice end
        end
    end
    return best
end

local function describeCast(p,actor,order)
    local item=p.entity
    local uses=item.components.finiteuses
    p.costUses=1+math.max(0,uses.consumption and uses.consumption[ACTIONS.READ] or 0)
    p.sanity=Books.RequiredSanity(item,actor,order)
    return p
end

local function choose(house,s,emergency)
    if house.actor:HasTag("playerghost") then return end
    local candidates={}
    if not emergency then s.bookOptions={} end
    local prep,prepRank
    local loans=Shelf.Loans(house)
    local returning
    for _,loan in pairs(loans) do if loan.used then returning=true; break end end
    for _,entry in ipairs(collectBooks(house,s,emergency)) do
        local item=entry.item
        local name=item.prefab
        local family=rules[name].family
        if not emergency or s.danger=="pursuit" and family=="sleep" or s.danger=="dark" and family=="light"
            or (s.danger=="hot" or s.danger=="cold") and family=="temperature" then
            local sites={}
            useCandidate(house,s,name,entry,emergency,sites)
            for _,candidate in ipairs(sites) do
                if candidate and (not returning or emergency or candidate.tier>=3)
                    and not (s.pendingBookHarvest and candidate.growth)
                    and (emergency or house.actor:GetPosition():DistSq(candidate.point)<=2.25
                        or require("wicker_dark").WorkAccess(house.actor,nil,candidate.point)) then
                    -- Urgent life/fire/cold effects outrank routine demand. Of the
                    -- everyday books, prefer harvests we can actually use.
                    local priority=candidate.tier>=3 and 3 or candidate.growth and 2 or 1
                    local score=candidate.score+(loans[item] and 3 or 0)
                    candidate.castScore=score
                    local value=priority*1000+score
                    if Books.CanRead(item,house.actor) then
                        if not emergency then
                            s.bookOptions[#s.bookOptions+1]=describeCast(candidate,house.actor)
                        end
                        local origin=not entry.owner and 3 or entry.owner.prefab=="bookstation" and 2 or 1
                        local other=candidates[name]
                        if not other or origin>other.origin or origin==other.origin and (value>other.value
                            or value==other.value and item.GUID<other.entity.GUID) then
                            candidate.value,candidate.origin=value,origin
                            candidates[name]=candidate
                        end
                    elseif not emergency and (not prep or value>prepRank) then
                        local target=Books.RequiredSanity(item,house.actor)
                        if target and target<=house.actor.components.sanity:GetMaxWithPenalty() then prep,prepRank=target,value end
                    end
                end
            end
        end
    end
    local best
    for _,p in pairs(candidates) do
        if not best or p.value>best.value or p.value==best.value and p.entity.GUID<best.entity.GUID then best=p end
    end
    if not emergency and not best then house.bookSanityTarget=prep end
    return best
end

-- Growth planning scans the home range and tests every reading site. A
-- routine choice changes slowly, and every read re-validates its site,
-- stock and coverage before casting, so reuse it for a few seconds. Danger,
-- a home move, any book use or retry and an invalid book start afresh.
local ROUTINE_TTL=3
local function stillUsable(house,plan)
    local item=plan.entity
    if not item:IsValid() or not Books.CanRead(item,house.actor) then return false end
    local inv=item.components.inventoryitem
    if not inv then return false end
    if plan.owner==nil then return inv:GetGrandOwner()==house.actor end
    if plan.owner==item then return inv.owner==nil end
    return inv.owner==plan.owner
end
local function routineChoice(house,s)
    local now=GetTime()
    local memo=house.bookChoice
    if s.danger then
        house.bookChoice=nil
        return choose(house,s,false)
    end
    if memo and now>=memo.time and now<memo.time+ROUTINE_TTL
        and memo.pending==(s.pendingBookHarvest and true or false)
        and (memo.home==nil)==(s.home==nil) and (not memo.home or memo.home:DistSq(s.home)<.01)
        and (not memo.best or stillUsable(house,memo.best)) then
        s.bookOptions=memo.options
        house.bookSanityTarget=memo.prep
        return memo.best
    end
    local best=choose(house,s,false)
    house.bookChoice={time=now,best=best,options=s.bookOptions,prep=house.bookSanityTarget,home=s.home,
        pending=s.pendingBookHarvest and true or false}
    return best
end

function Books.Observe(house,s)
    house.bookSanityTarget=nil
    local job=Books.Resume(house)
    if job then
        if job.released then return end
        local finished=job.phase=="observed"
        -- Delayed growth is already scheduled in the world. Start repairing
        -- the copy while waiting, without settling or reissuing the spell.
        local loans=TheWorld.components.wicker_survivor.bookLoans
        if not finished and loans and next(loans) then
            local back=Shelf.Observe(house,s)
            if back and loans[back.book] and loans[back.book].used then return back end
        end
        -- Close an observed cast before routine chores so the next book,
        -- including a fire response, can be evaluated on the next tick.
        return {phase="confirm_spell",tier=finished and 4 or 2,urgency=finished and 96 or 50,
            distance=0,eta=math.max(0,job.due-now()),reason=(finished and "settle " or "await ")..job.name}
    end
    if s.playerOrder and s.playerOrder.kind=="read" and not s.playerOrder.cancel then
        -- The order owns its copy and its sanity check, including while walking.
        house.bookChoice=nil
        return
    end
    local chosen=routineChoice(house,s)
    if chosen and chosen.tier>=3 then return chosen end
    local back=Shelf.Observe(house,s,chosen)
    return back or chosen
end

function Books.Work(house,s,plan)
    if not plan then return false end
    house.bookChoice=nil
    if plan.phase=="shelve_book" then return Shelf.Work(house,s,plan) end
    if plan.phase=="confirm_spell" then
        local job=Books.Resume(house)
        if not job then return Reasons.Say("no_reading_to_confirm") end
        if job.phase~="observed" then
            return false,"waiting for "..job.name.." to affect targets",math.max(.25,job.due-now()),"book_effect"
        end
        if job.observed>0 and job.followup and (house.actor.components.builder.temptechbonus_count or 0)>0 then
            local recipe=GetValidRecipe(job.followup)
            local function needed()
                local live=shallowcopy(s)
                live.counts=house:counts()
                return recipe and not s.hounds and not s.need and not s.danger
                    and (house.actor.components.builder.temptechbonus_count or 0)>0 and prototypeWanted(house,live,recipe)
            end
            if needed() and require("wicker_knowledge").Craft(house,job.followup,true,needed) then return true end
        end
        TheWorld.components.wicker_survivor.reading=nil
        if job.observed>0 then
            return "completed",string.format("%s affected %d observed targets or world conditions",job.name,job.observed)
        end
        return "failed",job.name.." spent a use; target effect unconfirmed"
    end
    local actor,item=house.actor,plan.entity
    local function readable()
        if not Books.CanRead(item,actor,plan.order) then
            local sanity=actor.components.sanity
            return Reasons.Say("book_not_readable_now",{book=item,sanity=sanity and sanity.current,
                uses=item:IsValid() and item.components.finiteuses and item.components.finiteuses:GetUses() or nil})
        end
        return bookSurplus(house,item) or Reasons.Say("book_kept_in_reserve",{book=item})
    end
    if not readable() then return false end
    local refreshAt=0
    local lastGrowthPoint,growthOK,growthContext
    -- Native locomotion stops within half a movement step of a point. Only
    -- accept that arrival tolerance for a player-marked reading position.
    local function atMark(p)
        local loco=actor.components.locomotor
        local step=loco and loco:GetRunSpeed()*FRAMES*.5 or 0
        return p:DistSq(plan.point)<=(math.max(.04,step)+.005)^2
    end
    local live=shallowcopy(s)
    local function validAt(p)
        if not readable() then return false end
        if GetTime()>=refreshAt then
            live.counts=house:counts()
            live.hounds=TheWorld.components.hounded and TheWorld.components.hounded:GetWarning()
            refreshAt=GetTime()+.5
            lastGrowthPoint,growthContext=nil,nil
        end
        if plan.order then
            -- The player's mark is the casting site. Stock deficits and the
            -- autonomous choice of a better site do not move an explicit read.
            local ok=atMark(p) and not plan.order.cast and not plan.order.rejected
                and not (item.prefab=="book_birds" and TheWorld.state.islunarhailing)
                and require("wicker_field_safety").SafeAt(actor,p)
            return ok or Reasons.Say("reading_mark_unusable",{book=item,off_mark=math.sqrt(p:DistSq(plan.point)),
                cast=plan.order.cast~=nil,rejected=plan.order.rejected,hail=TheWorld.state.islunarhailing or nil})
        elseif plan.growth then
            if lastGrowthPoint and lastGrowthPoint:DistSq(p)<.01 then
                return growthOK or Reasons.Say("growth_spot_not_good",{book=item,x=p.x,z=p.z})
            end
            local r=rules[item.prefab]
            lastGrowthPoint=p
            growthContext=growthContext or Growth.Context(house,live,r)
            local forecast=Growth.CanStand(actor,p) and Growth.Plan(growthContext,r,p)
            growthOK=forecast and (not live.provenance or require("robot/goals").Growth(live,forecast))
                and (not forecast.coverage or Growth.CoversBest(growthContext,r,forecast)) or false
            return growthOK or Reasons.Say("growth_spot_not_good",{book=item,x=p.x,z=p.z,no_growth=not forecast})
        end
        local value,_,_,followup=evaluate(house,live,item.prefab,p)
        if value==nil then return Reasons.Say("book_no_longer_useful",{book=item,x=p.x,z=p.z}) end
        return not plan.followup or followup==plan.followup
            or Reasons.Say("followup_changed",{book=item,planned=plan.followup,now=followup})
    end
    if plan.owner==item then
        return house:pickup(item,function() return Shelf.Unclaimed(house,item) and validAt(plan.point) end,
            function() if item:IsValid() and item.components.inventoryitem:GetGrandOwner()==actor then
                Shelf.Mark(TheWorld.components.wicker_survivor,item)
            end end)
    end
    if plan.owner then
        local source=plan.owner
        if not source:IsValid() or not source.components.container then return Reasons.Say("container_gone",{container=source,book=item}) end
        local c=source.components.container
        local function canFetch()
            if not item:IsValid() or item.components.inventoryitem.owner~=source then return Reasons.Say("book_moved",{book=item}) end
            if not Shelf.Unclaimed(house,item,source) then return Reasons.Say("book_claimed_by_other",{book=item}) end
            if source.prefab=="bookstation" and not Shelf.IsHome(house,source,s.home) then
                return Reasons.Say("container_not_at_home",{container=source})
            end
            if not validAt(plan.point) then return false end
            return actor.components.inventory:CanAcceptCount(item,1)>0 or Reasons.Say("pack_full",{book=item})
        end
        return house:atContainer(source,function()
            local slot=c:GetItemSlot(item)
            if not slot or not canFetch() then return false end
            c:MoveItemFromCountOfSlot(slot,actor,1,actor)
            if item.components.inventoryitem:GetGrandOwner()~=actor then return false end
            Shelf.Mark(TheWorld.components.wicker_survivor,item,source)
            return true
        end,canFetch,"WITHDRAW_"..item.prefab)
    end
    if item.components.inventoryitem:GetGrandOwner()~=actor then return Reasons.Say("book_not_held",{book=item}) end
    local family=rules[item.prefab].family
    if family=="fish" and not plan.order then
        local prep=Fishing.EquipForRead(house,live,plan.point)
        if prep~=nil then return prep end
    end
    local distance=actor:GetPosition():DistSq(plan.point)
    local forestry=plan.growth and plan.growth.coverage~=nil
    local here=actor:GetPosition()
    local go=distance>2.25 or (family=="fish" or family=="birds") and distance>.09 and not validAt(here)
    if forestry then go=not validAt(here) end
    if plan.order then go=not atMark(here) end
    Reasons.Hear() -- standing elsewhere is no refusal
    if go then
        local move=BufferedAction(actor,nil,ACTIONS.WALKTO,nil,plan.point)
        if forestry or plan.order then move.arrivedist=.04 end
        move.validfn=function()
            if not item:IsValid() or item.components.inventoryitem:GetGrandOwner()~=actor then return Reasons.Say("book_not_held",{book=item}) end
            if not validAt(plan.point) then return Reasons.Else("reading_spot_no_longer_good",{book=item,x=plan.point.x,z=plan.point.z}) end
            local lit,lamp=require("wicker_dark").WorkAccess(actor,nil,plan.point)
            if not lit then
                local here=actor:GetPosition()
                return Reasons.Say("dark_route",{lamp=lamp,distance=here:Dist(plan.point),
                    light_here=TheSim.GetLightAtPoint and TheSim:GetLightAtPoint(here.x,0,here.z) or nil})
            end
            return true
        end
        if not move.validfn() then return false end
        house.submit(move,function() house:failed(item) end)
        return true
    end
    local p=actor:GetPosition()
    if not validAt(p) then return false end
    local picker=actor.components.playeractionpicker
    local act=house.findAction(picker:GetInventoryActions(item,false),ACTIONS.READ)
        or house.findAction(picker:GetInventoryActions(item,true),ACTIONS.READ)
    if not act then return Reasons.Say("game_offers_no_action",{action="READ",book=item}) end
    local name,uses,sanity=item.prefab,item.components.finiteuses:GetUses(),actor.components.sanity.current
    local r=rules[name]
    local prior,castGrowth
    local function tooDark(q)
        return Reasons.Say("dark_route",{book=item,
            light_here=TheSim.GetLightAtPoint and TheSim:GetLightAtPoint(q.x,0,q.z) or nil})
    end
    local nativeValid=act.validfn
    act.validfn=function(a)
        if nativeValid and not nativeValid(a) then return Reasons.Else("game_check",{book=item}) end
        if not Shelf.Unclaimed(house,item) then return Reasons.Say("book_claimed_by_other",{book=item}) end
        if not readable() then return false end
        p=actor:GetPosition()
        if plan.order then
            if not validAt(p) then return false end
            if not require("wicker_dark").WorkAccess(actor,nil,p) then return tooDark(p) end
            if r.family=="trees" then
                castGrowth={coverage=0,targets={}}
                prior=Growth.Capture(r,p,castGrowth)
                for _ in pairs(prior.targets) do castGrowth.coverage=castGrowth.coverage+1 end
            else
                prior=capture(house,r,p)
            end
        elseif plan.growth then
            if not Growth.CanStand(actor,p) then return Reasons.Say("cannot_stand_here",{book=item,x=p.x,z=p.z}) end
            if forestry and not require("wicker_dark").WorkAccess(actor,nil,p) then return tooDark(p) end
            live.counts=house:counts()
            local ctx=Growth.Context(house,live,r)
            castGrowth=Growth.Plan(ctx,r,p)
            if not castGrowth then return Reasons.Say("nothing_to_grow_here",{book=item,x=p.x,z=p.z}) end
            if live.provenance and not require("robot/goals").Growth(live,castGrowth) then
                return Reasons.Say("growth_not_needed",{book=item,coverage=castGrowth.coverage})
            end
            if castGrowth.coverage and not Growth.CoversBest(ctx,r,castGrowth) then
                return Reasons.Say("better_spot_nearby",{book=item,coverage=castGrowth.coverage,x=p.x,z=p.z})
            end
            prior=Growth.Capture(r,p,castGrowth)
        else
            if not validAt(p) then return false end
            if r.family=="fish" and not Fishing.CanRead(house,live,p,true) then
                return Reasons.Say("fishing_spot_not_ready",{book=item,x=p.x,z=p.z})
            end
            prior=capture(house,r,p)
        end
        uses,sanity=item.components.finiteuses:GetUses(),actor.components.sanity.current
        return true
    end
    act:AddSuccessAction(function()
        if act.wickerCancelled then return end
        local after=item:IsValid() and item.components.finiteuses:GetUses() or 0
        act.wickerEffect=after<uses
        if not act.wickerEffect then return end
        local world=TheWorld.components.wicker_survivor
        Shelf.Mark(world,item,nil,true,plan.order and plan.order.id)
        if plan.order then
            plan.order.cast={x=p.x,z=p.z,usesBefore=uses,usesAfter=after}
        end
        world.reading={name=name,growth=castGrowth,order=plan.order and plan.order.id,followup=plan.followup,reason=plan.reason,phase="awaiting_effect",emergency=s.danger~=nil,usesBefore=uses,usesAfter=after,sanityBefore=sanity,
            sanityAfter=actor.components.sanity.current,before=prior,x=p.x,z=p.z,due=now()+r.delay}
        if r.family=="trees" then require("wicker_timber").Note(p,r.range,true,prior.timber) end
        if castGrowth and not plan.order then Harvest.Start(world,castGrowth,p,r.range) end
        if r.family=="birds" or r.family=="fish" then require("wicker_fauna_claims").Read(r.family) end
        Books.Resume(house)
        actor:DoTaskInTime(r.delay+.2,function() Books.Resume(house) end)
    end)
    act:AddFailAction(function()
        if act.wickerCancelled then return end
        -- A stock rejection such as NOHORTICULTURE is an actual result at
        -- this site. Release the order and shelve the loan without recasting.
        if plan.order and act.reason then
            plan.order.rejected=tostring(act.reason)
            Shelf.Mark(TheWorld.components.wicker_survivor,item,nil,true,plan.order.id)
        else
            house:failed(item)
        end
    end)
    house.submit(act,function() house:failed(item) end)
    return true
end

local function declined(reason)
    if reason=="NOHORTICULTURE" then
        return "failed","标记处附近没有可催长的作物 / No eligible crops near the reading mark"
    end
    return "failed","原版读书动作未生效（"..reason.."） / Native READ declined ("..reason..")"
end

-- A busy bookcase, an item cooldown or a full pack can hide a copy from
-- collectBooks. Check for the existing title before asking to craft a new one.
local function existingCopy(h,s,title)
    local copy
    for _,station in ipairs(h.nearby or {}) do
        if Shelf.IsHome(h,station,s.home) and station.components.container then
            for _,item in pairs(station.components.container.slots) do
                if item.prefab==title and item:IsValid() then
                    if Books.HasSpareUse(item) then return item,station end
                    copy=item
                end
            end
        end
    end
    h:eachStock(function(item,held)
        if held and item.prefab==title then copy=item end
    end)
    return copy
end

function Books.Order(h,s,order)
    local world=TheWorld.components.wicker_survivor
    local job=Books.Resume(h)
    if order.cast or order.rejected then
        if job and job.order==order.id then
            if job.phase=="observed" then order.observed=job.observed; world.reading=nil end
        end
        local loans=Shelf.Loans(h)
        for book,loan in pairs(loans) do
            if loan.order==order.id then
                local shelve=Shelf.Observe(h,s,nil,order.id)
                if shelve and Shelf.Work(h,s,shelve) then return true end
                -- With no bookcase she can return it to from here (none free,
                -- none in sight from a stand-by post, or the copy came from
                -- her pack), she keeps the book rather than holding the order.
                if not shelve
                    and not (job and job.order==order.id and job.phase~="observed") then
                    loans[book]=nil
                    if order.rejected then return declined(order.rejected) end
                    return "done","已读完，没有可归还的书架空位，书由奶奶带着 / Read done. No bookcase slot to return it to, so she is carrying the book","skipped"
                end
                return false,"等待家中书架有空位归还 / Waiting for a reachable bookcase with a free slot"
            end
        end
        if order.rejected then return declined(order.rejected) end
        -- The native READ spent a charge and the loan has been returned.
        -- Sample delayed growth in the background without parking the Guide.
        if job and job.order==order.id then job.released=true end
        return "done","已在标记处读书，确认消耗了一次耐久 / Read at the marked position and confirmed a charge was spent"
    end
    if job then
        if job.phase=="observed" then
            if Books.Work(h,s,{phase="confirm_spell"})==true then return true end
        else return false,"waiting for the previous book effect" end
        return false,"settling the previous read"
    end
    local p=Vector3(order.x,0,order.z)
    if not TheWorld.Map:IsPassableAtPoint(p:Get()) or not require("wicker_field_safety").SafeAt(h.actor,p) then
        return false,"阅读点暂时不安全 / Reading position is unsafe"
    end
    local lit,lamp=require("wicker_dark").WorkAccess(h.actor,nil,p)
    if not lit then
        if lamp then return require("wicker_light_control").Equip(h,lamp,nil,p,nil,"EQUIP_QUILL_LIGHT") end
        return false,"等候去阅读点的照明 / Waiting for a lit route to the reading position"
    end
    local best,rank
    local copies={}
    for _,entry in ipairs(collectBooks(h,s)) do
        if entry.item.prefab==order.book and (not entry.owner or Shelf.IsHome(h,entry.owner,s.home)) then
            copies[#copies+1]=describeCast({entity=entry.item,owner=entry.owner,point=p,order=order,
                reason="read at the player's marked position"},h.actor,true)
            local cost=entry.owner and 1+h.actor:GetDistanceSqToInst(entry.owner) or 0
            if not best or cost<rank then best,rank=entry,cost end
        end
    end
    local stat=h.actor.components.sanity
    local need=Books.RequiredSanity(best and best.item or order.book,h.actor,true)
    if h.lastReadOrder~=order.id then
        h.lastReadOrder=order.id
        print(string.format("[Wickerbot] READ_ORDER id=%s book=%s sanity=%.2f needed=%.2f source=%s",
            tostring(order.id),order.book,stat.current,need,best and (best.owner and best.owner.prefab or "inventory") or "unavailable"))
    end
    -- Do not start a meal, a recovery trip or a craft on behalf of this order.
    if stat.current<need then
        return "failed",string.format("理智不足，当前 %.2f，至少需要 %.2f / Not enough sanity (%.2f, need %.2f)",
            stat.current,need,stat.current,need)
    end
    if best then
        order.crafting=nil
        local chosen,status=copies[1]
        if s.world then
            chosen,status=require("robot/reading").Select(h,s,copies,order)
            if not chosen then return status=="budget" and "continue" or false,"rechecking copy and reading point" end
        else
            for _,copy in ipairs(copies) do if copy.entity==best.item then chosen=copy;break end end
        end
        return Books.Work(h,s,chosen)
    end
    local copy,station=existingCopy(h,s,order.book)
    if copy then
        order.crafting=nil
        if station and h:needRoom(copy) then
            if h:deposit("tidy") then return true end
            return false,"腾出一格取书 / Need a free slot for the book"
        end
        local back=Shelf.Observe(h,s)
        if back and back.book.prefab==order.book then return Shelf.Work(h,s,back) end
        if not Books.HasSpareUse(copy) then
            return false,"等待书架恢复耐久，至少需要两次 / Waiting for the book to recharge to two uses"
        end
        return false,"已有这本书，等待可以取用 / Waiting for access to the existing copy"
    end
    local crafting,why=require("wicker_book_craft").ForRead(h,s,order)
    if crafting then return true end
    if not why and not order.made and not require("wicker_book_craft").IsBook(order.book) then
        return "failed","身上和家中书架都没有这本书，也没有可用的制作配方 / No copy in my pack or home bookcase, and no crafting recipe"
    end
    return false,why or "等待身上或家中书架有可取用的书，读后须至少保留一次耐久 / Waiting for an accessible copy with a charge to spare"
end

function Books.Emergency(house,s)
    if Books.Resume(house) then return false end
    local plan=choose(house,s,true)
    return plan and Books.Work(house,s,plan) or false
end

return Books
