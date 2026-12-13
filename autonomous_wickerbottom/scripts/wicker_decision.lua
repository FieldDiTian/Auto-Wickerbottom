-- This policy uses only observations. Enumerating candidates never starts a game action.
local Decision = {}
-- Resource plans that add to the carried haul. Storage waits for the round.
local gathering={pick=true,pickup=true,honey=true,CHOP=true,DIG=true,MINE=true}

-- A field round can include several native tasks and a trip to the pond.
-- Keep other chores in the list in case no action in this round can start.
local function priority(option)
    if option.id=="force_move" or option.id=="player_order" or option.id=="bulb_expedition" and option.tier==4.5 then return 7 end
    if option.id=="farm" and option.target and option.target.continuing then return 2.5 end
    return option.tier
end

local function rank(options,active)
    table.sort(options,function(a,b)
        local ap,bp=priority(a),priority(b)
        if ap~=bp then return ap>bp end
        local av=a.score+(a.id==active and 5 or 0)
        local bv=b.score+(b.id==active and 5 or 0)
        return av~=bv and av>bv or av==bv and a.id<b.id
    end)
    return options
end

function Decision.Rank(s, active, predict, travelCost)
    local options = {}
    s.choreObserved=nil
    local tripSupplies={}
    local gardenReady,carriedPriority
    local function add(id, tier, urgency, seconds, cost, goal, reason, target)
        if s.chore and id==s.chore.id then s.choreObserved=true end
        local travel = target and target.distance or 0
        if s.holdShelter and tier<4 and id~="prepare_survival" and not (id=="bulb_expedition" and target.tripActive)
            and (not target or travel>2) then return end
        local trading=id=="bird_trade" or id=="gold_trade"
        local eta = trading and seconds or seconds + travel / math.max(s.speed, 1)
        local homeward = s.homeDistance / math.max(s.speed, 1)
        local estimateKey,risk,lightUse
        if predict then eta,risk,estimateKey,lightUse=predict(id,target,reason,eta) end
        if tier <= 2 and s.hounds and travel > 8 then return end
        local returning=target and ((trading and not target.entity and target.stage~="outbound") or target.stage=="return")
        local outing=tier>0 and tier<=2 and not returning and target and (travel>8 or target.roundTrip)
        local roundTrip=target and target.roundTrip or eta+homeward+travel/math.max(1,s.speed)+8
        if outing and s.tripClimate then
            local risk=s.tripClimate(roundTrip,target)
            if risk then
                if id~="food_storage" then tripSupplies[#tripSupplies+1]={id=id,tier=tier,urgency=urgency,climate=risk} end
                return
            end
        end
        if outing and s.lightSeconds and s.untilDark then
            local inDark=math.min(s.nightSeconds,math.max(0,roundTrip-s.untilDark))
            if inDark>0 then
                local needed=math.max(inDark,lightUse or 0)+6
                if s.lightSeconds<needed then
                    if id=="food_storage" then return end
                    tripSupplies[#tripSupplies+1]={id=id,tier=tier,light=needed}
                    return
                end
            end
        end
        if outing and s.rationPlan then
            local plan=s.rationPlan(roundTrip,{id=id,target=target,home=s.home})
            if plan.carried and (not carriedPriority or urgency>carriedPriority) then
                s.tripFood,carriedPriority=plan.carried,urgency
            end
            if plan.kind~="ready" then
                if id=="food_storage" then return end
                tripSupplies[#tripSupplies+1]={id=id,tier=tier,urgency=urgency,rations=plan}
                return
            end
        elseif tier<=2 and not returning and id~="return_home" and s.foodSeconds<=eta+homeward+8 then
            return
        end
        local option = {id=id, tier=tier, urgency=urgency, eta=eta, cost=cost,risk=risk,
            goal=goal, reason=reason, target=target, estimateKey=estimateKey,score=urgency - math.min(eta/15, 12) - 10*(risk or 0)}
        if travelCost and tier<=2 then
            option.travelPenalty=travelCost(option)
            option.score=option.score-option.travelPenalty
        end
        options[#options+1]=option
        if id=="farm" or id=="harvest" and target and target.staple then gardenReady=true end
    end
    if s.danger~="ghost" then
        if s.moveOrder then
            add("force_move",4.5,100,1,"walking","reach the marked point","player marked a destination",s.moveOrder)
        elseif s.playerOrder then
            add("player_order",4.5,98,2,"command supplies","perform the Guide order",s.playerOrder.kind,s.playerOrder)
        elseif s.orderedCaveTrip and s.bulbExpedition then
            local trip=s.bulbExpedition
            add("bulb_expedition",4.5,98,trip.seconds,"return light and rations","complete the ordered cave trip",trip.reason,trip)
        elseif s.standby then
            add("standby",4.5,97,1,"none","wait at the stand-by post","the Guide holder set a stand-by post",s.standby)
        end
    end
    if s.danger then
        add("survive_"..s.danger, 5, 100, 2, "survival equipment", "leave immediate danger", s.danger)
        if s.crisisHunger then
            add("emergency_ration",4,95,1,"carried food","avoid starvation","eat from pack while sheltering")
        end
        return rank(options,active)
    end
    if s.raid then
        add("giant_raid",4,99,2,"safe escape route","keep the raid away from the base",s.raid.reason,s.raid)
        if s.crisisHunger then add("emergency_ration",4,95,1,"carried food","avoid starvation","eat from pack while sheltering") end
        return rank(options,active)
    end
    local care=s.beefaloCare
    if care and care.mounted and not s.retreat and not s.commandSurvival then
        -- The pen visit is at most one native growth tick. Before another
        -- job starts walking, return the animal to the ground where it lives.
        add("care_beefalo",3,85,1,"riding time","finish the home training session",care.kind,care)
        return rank(options,active)
    end
    if s.flingomatic then
        add("flingomatic",3,84,3,"fuel or an existing machine","protect home from summer fires",s.flingomatic.kind,s.flingomatic)
    end
    if s.treatment and not s.danger and not s.retreat then
        local p=s.treatment
        add("treat_injury",s.playerOrder and not s.commandSurvival and 3 or 4,p.kind=="use" and 94 or 85,3,"medicine","restore injury health",p.kind.." "..p.name,p)
    end
    if s.need and not (s.need=="sanity" and s.sanityPassive) then
        local alternate=s.need=="sanity" and s.sanityRecovery and s.sanityRecovery.preferred
        add("self_meal",(alternate or s.playerOrder and not s.commandSurvival) and 3 or 4,alternate and 50 or 80,4,"edible food or four ingredients","recover "..s.need,s.need)
    end
    if s.prepare then
        add("prepare_survival", 3, 75, 4, "clothing, light or fuel", "secure survival supplies", s.prepare)
    end
    if s.retreat and (s.retreat.id~="retreat_recover" or not s.playerOrder) then
        local r=s.retreat
        add(r.id,r.tier,r.hold and 60 or r.urgency,r.eta,"travel to safety","reach a safe position",r.reason,r)
        -- Urgent personal needs can still be met while sheltering.
        return rank(options,active)
    end
    if s.sanityRecovery and (not s.need or s.need=="sanity") and not s.sanityPassive then
        local plan=s.sanityRecovery
        add("recover_sanity",3,68,3,"time or a clothing slot","restore sanity",plan.reason,plan)
    end
    if s.gearRepair then
        local p=s.gearRepair
        add("repair_gear",p.urgent and 3 or 2,p.urgent and 73 or 67,p.eta or 3,
            "one sewing use","restore durability before the item wears out",p.reason,p)
    end
    if s.seasonGear then
        -- Dressing from home stock is quick: it goes ahead of routine field
        -- work but behind ripe crops and due deadlines.
        local p=s.seasonGear
        local urgency=p.kind=="equip" and 80 or p.kind=="craft" and 62 or 77
        -- Putting on goggles in a storm is one quick step that may cut in.
        local tier=p.goal=="storm" and p.kind=="equip" and 4 or 3
        add("season_gear",tier,urgency,p.eta or 3,"hat, vest, stone, rain cover or goggles",
            "dress for the season before going out",p.reason,p)
    end
    if s.walkingCane then
        local p=s.walkingCane
        local urgency=p.kind=="equip" and 80 or p.kind=="pickup" and 64 or p.kind=="fetch" and 59 or 45
        add("prepare_walking_cane",1,urgency,p.eta or 2,"hand slot or crafting materials",
            "carry a walking cane for travel",p.reason or "free hand for travel",p)
    end
    if s.forage then
        local f=s.forage
        add("forage_supplies",f.tier or 3,f.urgency or 62,f.eta or 3,
            "time and pack space",s.home and "find food near home" or "secure personal supplies",f.reason,f)
    end
    if not s.home and s.need and s.ripe then
        add("harvest",3,83,3,"inventory space","collect food before establishing home","food needed",s.ripe)
    end
    if s.bulbExpedition and not s.orderedCaveTrip then
        local p=s.bulbExpedition
        add("bulb_expedition",p.tripActive and 3 or 1,p.tripActive and 83 or p.urgency,p.seconds,
            "return light and rations","bring cave lightbulbs back to the home ice box",p.reason,p)
    end
    if s.exchange then
        local e=s.exchange
        if e.id=="scout_pig_king" then
            add(e.id,e.tier,e.urgency,e.eta,"daylight and travel rations",e.forManure and
                "locate a pig village and return home" or "locate the Pig King and return home",e.reason,e)
        else add(e.forGold and "gold_trade" or e.id,e.tier,e.urgency,e.eta,"one tradable item","receive "..((e.forGold or e.id=="gold_trade") and "gold" or "an egg"),e.reason,e) end
    end
    if s.home then
        if s.pen then add("close_pen", 2, 96, 2, "gate", "secure the open pen", "gate opened by bot") end
        if s.cow then
            local threshold=s.cow.threshold or .20
            add("feed_beefalo",2,75+15*math.max(0,1-s.cow.hunger/threshold),s.feedSeconds,
                "one portion of steamed twigs","feed the training beefalo",
                string.format("training meal due at %.0f%% hunger",threshold*100),s.cow)
        end
        if care and not care.mounted then add("care_beefalo",1,care.kind=="brush" and 65 or 50,care.kind=="mount" and 12 or 4,
            care.kind=="brush" and "one brush use" or "saddle and training time","advance home beefalo domestication",care.kind,care) end
        if s.plant then add("tend", 2, 72 + (s.plant.stageLeft and 16/(1+s.plant.stageLeft/20) or 0), 2, "time", "tend this growth stage", "plant needs attention", s.plant) end
        if s.ripe then add("harvest", s.need=="hunger" and s.ripe.food and 3 or (s.ripe.crop or s.ripe.staple) and 2 or 1,
            s.ripe.staple and 73 or 69,3,"inventory space","collect a ripe plant","ripe harvest",s.ripe) end
        if s.field then
            local field=type(s.field)=="table" and s.field or {}
            local fertilizing=field.action=="fertilize" or field.action=="fertilizer_supply"
            -- A ripe crop at home is food. While hungry, picking it ranks
            -- with foraging so the crop and its seeds do not rot in the bed.
            local feeding=s.need=="hunger" and field.action=="harvest"
            -- Starved soil stresses every crop, and a highly stressed crop
            -- drops no seed: fertilizing keeps the bed replanting itself.
            -- Spreading fertilizer already at home ranks with field care;
            -- fetching it waits until all other work is done.
            local tier=field.action=="fertilize" and 2 or fertilizing and 0 or feeding and 3 or 2
            add(fertilizing and "fertilize_field" or "farm",tier,field.urgency or (field.urgent and 76 or 57),field.eta or 7,
                "seed, water or fertilizer","advance field care",field.reason or "cultivated field",field)
        end
        if s.resources then
            local r=s.resources
            local tier=r.kind=="withdraw" and 3 or (r.penTransit or r.following or r.observeHere) and 2 or 1
            if r.kind=="feed_transplant" and r.held then tier=2 end
            add(r.kind=="feed_transplant" and "fertilize_transplant" or "resources",tier,r.kind=="feed_transplant" and r.held and 88 or r.urgency,r.seconds or 4,
                "materials or tool wear","maintain home resources",r.reason,r)
        end
        local feed=s.transplantFeed
        if feed and not (s.resources and s.resources.kind=="feed_transplant") then
            -- With the fertilizer already in hand, feed the plants on the
            -- spot before carrying the harvest home.
            add("fertilize_transplant",feed.held and 2 or 1,feed.held and 88 or feed.urgency,feed.seconds or 4,
                "fertilizer","maintain home resources",feed.reason,feed)
        end
        if s.timber then
            add("timber_cleanup",2,s.timber.method=="CHOP" and 54 or 82,4,"tool or pack space","finish clearing the working grove",s.timber.method,s.timber)
        end
        if s.bookHarvest then
            local b=s.bookHarvest
            add("harvest_book",2,b.urgency,b.eta,"time and pack space","collect the needed book-grown supplies",b.reason,b)
        end
        if s.book and not (s.pendingBookHarvest and s.book.growth) then
            local b=s.book
            local tier,urgency=b.tier or 1,b.urgency
            -- The book planner subtracts ripe supplies and charges travel,
            -- reading time and sanity before offering a growth plan.
            if b.growth and (b.growth.secondsSaved or 0)>0 then
                tier=math.max(tier,2)
                urgency=math.max(urgency,71+math.min(8,b.growth.secondsSaved/10))
            end
            add("read_book",tier,urgency,b.eta or 5,b.cost or "sanity and one book use",b.goal or "apply the selected book",b.reason,b)
        end
        if s.partialPot then add("recover_pot",2,70,3,"free inventory space","return my crock pot ingredients","interrupted pot still holds my ingredients",s.partialPot) end
        if s.dragonpie then
            local pie=s.dragonpie
            add("dragonpie",2,66,5,"dragonfruit, stone fruit and an available pot","cook and refrigerate the dragonfruit harvest",pie.reason,pie)
        end
        if s.kitchen then add("collect_dishes", 1, 61, 4, "a finished pot of hers", "collect a finished dish for the ice box", "her finished dish is waiting in a pot") end
        if s.foodStorage then
            local p=s.foodStorage
            local cold=p.mode=="icebox" or p.cold or p.name=="lightbulb"
            -- Raw food sitting in an ordinary chest is spoiling: move it ahead
            -- of other routine chores.
            local spoiling=p.stage=="take" and p.exposed
            add("food_storage",spoiling and 2 or 1,spoiling and 62 or p.stage=="take" and 23 or 29,4,cold and "available ice box" or "available salt box",
                cold and "refrigerate "..p.name or "preserve shared raw ingredients",p.reason,p)
        end
        if s.surplus then
            local p=s.storage
            -- A full pack that still stacks what she is picking keeps
            -- picking: every ripe plant around is taken before the trip home.
            local field=type(s.field)=="table" and s.field or nil
            local canKeepPicking=s.resources and s.resources.surfaceBatch and s.resources.method=="pick"
                or s.ripe or field and field.action=="harvest"
            local spaceNeeded=s.spaceNeeded
            if spaceNeeded==nil then spaceNeeded=s.capacityBlocked and not s.full end
            local blocked=p and not p.stoneStaging and p.makesRoom and (spaceNeeded or s.full and not canKeepPicking)
            local tier,urgency,reason=1,44,"pack contains surplus"
            local haul=p and p.haul
            -- A full pack that holds harvest unloads the harvest itself, not
            -- the seeds or tools the next task needs.
            if blocked and haul and haul.units>0 and not spaceNeeded and (p.preserve or p.harvest) then
                p.haulNow=true
                tier,urgency,reason=3,80,"unload the harvest to keep picking"
            elseif blocked then tier,urgency,reason=3,78,"free a slot for a pending task"
            elseif p and p.tidy then
                -- A cluttered pack is tidied before routine work; a little
                -- clutter waits for a quiet moment.
                local cluttered=(p.haul and p.haul.tidySlots or 0)>=3 or (s.packSlots or math.huge)<=3
                if cluttered then tier,urgency,reason=2,60,"tidy a cluttered pack into home storage"
                else tier,urgency,reason=1,34,"tidy the pack into home storage" end
            elseif haul and haul.units>0 then
                -- Carry the harvest home once the picking round is over, when
                -- the haul is large or the pack nearly full, and keep
                -- unloading while she stands at the home stores.
                local field=type(s.field)=="table" and s.field or nil
                local r=s.resources
                local harvesting=s.ripe or s.loot or s.bookHarvest
                    or field and (field.action=="harvest" or field.action=="collect_giant" or field.action=="open_giant")
                    or r and (gathering[r.kind] or r.kind=="stone_fruit" and r.stage~="salt")
                local unloading=s.unloading and (p.distance or math.huge)<=8
                -- Like a shadow servant clearing a patch, she picks every ripe
                -- plant around while the pack can take it, then goes home once.
                if unloading or not canKeepPicking and (haul.slots>=4 or (s.packSlots or math.huge)<=2) then
                    tier,urgency,reason=2,74,"carry the harvest home"
                elseif not harvesting then
                    tier,urgency,reason=2,66,"carry the harvest home"
                end
                -- Once the picking (in the field and at home) is done, the
                -- harvest goes home before other field care: fresh food into
                -- the salt box or fridge, the rest onto matching stacks.
                -- Only picking that actually comes first holds it: ripe home
                -- plants, a field harvest, or a gathering chore under way. A
                -- stray seed on the ground never keeps the haul in the pack.
                local chore=s.chore and s.chore.id
                local pickingNow=s.ripe or field and (field.action=="harvest" or field.action=="collect_giant" or field.action=="open_giant")
                    or chore=="resources" or chore=="gather" or chore=="harvest_book" or chore=="harvest"
                p.haulNow=(p.preserve or p.harvest) and (not pickingNow or s.ripeBlocked and not s.ripe) or nil
                if p.haulNow then
                    tier,urgency,reason=2,86,p.preserve and "keep the fresh harvest in cold storage" or "put the harvest away at home"
                end
            end
            add("store",tier,urgency,4,"free storage","deposit surplus",reason,p)
        end
        if s.homeDistance>8 and not s.inExtension and not s.hounds and not (s.resources and s.resources.stayAtSite) then add("return_home", 1, 20, s.homeDistance/s.speed, "return trip", "reach the hearth", "outside home") end
    end
    if s.backpack then
        local kind=s.backpack.kind
        add("equip_backpack",2,(kind=="wear" or kind=="equip") and 88 or 70,2,"body slot",
            kind=="empty" and "move her things into the new backpack" or kind=="swap" and "swap to a roomier backpack" or "wear a spare backpack",
            kind or "empty backpack slot",s.backpack)
    end
    -- Lowest of the chores: pick up loose materials on the home ground.
    if s.litter and not s.loot and not s.full then
        add("tidy_ground",1,16,2,"inventory space","put loose materials away","loose materials on the home ground",s.litter)
    end
    if s.loot then add("gather", (not s.home or s.need and s.loot.food) and 3 or 1, 47, 2, "inventory space", "pick up a useful ground item", "visible supplies", s.loot) end
    -- Preparing for optional foraging is also optional. A dry plot should not
    -- have to wait for us to cook rations for a different, lower-tier outing.
    local tripLight,rations,rationPriority,climatePriority
    local gearTier,rationTier=1,1
    local function neededForJob(need)
        if s.playerOrder or s.moveOrder or s.orderedCaveTrip then
            return need.id=="player_order" or need.id=="force_move" or need.id=="bulb_expedition" and s.orderedCaveTrip
        end
        if s.standby then return false end
        return not s.chore or need.id==s.chore.id or s.chore.tripGoal==need.id
            or s.chore.id=="prepare_survival" and not need.rations
    end
    for _,need in ipairs(tripSupplies) do
        if neededForJob(need) and (not gardenReady or need.tier>=2 or s.chore) then
            if need.rations then rationTier=3 else gearTier=3 end
        end
    end
    s.requiredClimate=nil
    for _,need in ipairs(tripSupplies) do
        if neededForJob(need) and (s.chore or not gardenReady or need.tier>=2 or (need.rations and rationTier or gearTier)==1) then
            if need.light then tripLight=math.max(tripLight or 0,need.light) end
            if need.climate and (not climatePriority or need.urgency>climatePriority) then
                s.requiredClimate,climatePriority=need.climate,need.urgency
            end
            if need.rations and (not rationPriority or need.urgency>rationPriority) then
                rations,rationPriority=need.rations,need.urgency
            end
        end
    end
    if s.prepare and gearTier==1 then tripLight,s.requiredClimate=nil,nil end
    s.requiredLight=tripLight
    if not s.prepare and (s.requiredClimate or tripLight) then
        if s.requiredClimate then
            add("prepare_survival",gearTier,75,4,"seasonal equipment","keep a safe temperature until return",s.requiredClimate.reason)
        else
            add("prepare_survival",gearTier,75,4,"portable light","carry light for the task and return","light needed for the planned trip")
        end
    end
    if rations then
        local scouting=rations.trip.id=="scout_pig_king"
        add("pack_rations",scouting and 1 or rationTier,scouting and 35 or 65,3,"travel food","pack enough food to return",
            "pack food for "..rations.trip.id,rations)
    end
    return rank(options,active)
end

-- A paid, active pig normally eats within the next tick. Keep unrelated
-- jobs visible to reconciliation, and postpone only ordinary departures.
function Decision.MayStart(s,option)
    if s.playerOrder or s.moveOrder or s.orderedCaveTrip or s.standby then
        local id=option.id
        if id=="standby" then return not (s.playerOrder or s.moveOrder or s.orderedCaveTrip) end
        if id=="force_move" then return s.moveOrder~=nil end
        if id=="player_order" then return not s.moveOrder and s.playerOrder~=nil end
        if id=="bulb_expedition" then return not s.moveOrder and s.orderedCaveTrip end
        if id:match("^survive_") or id=="emergency_ration" or id=="giant_raid"
            or id=="retreat_recover" or id=="hound_shelter" then return true end
        if s.commandSurvival and (id=="self_meal" or id=="forage_supplies" or id=="treat_injury") then return true end
        if id=="prepare_survival" then
            return s.requiredLight or s.requiredClimate or s.thermalDeadline or s.holdNightLight or s.localExposure
        end
        if id=="pack_rations" then
            local trip=option.target and option.target.trip
            return trip and (trip.id=="player_order" or trip.id=="bulb_expedition" and s.orderedCaveTrip)
        end
        if id=="store" then return option.tier>=3 and option.target and option.target.makesRoom end
        return id=="care_beefalo" and option.target and option.target.mounted
    end
    return not (s.resources and s.resources.observeHere and option.tier==1 and option.id~="resources" and not option.continues)
end

-- Scores select the next chore. Once a worker has issued a native step,
-- only immediate needs and the Guide may take the actor away from it.
-- Home garden work (picking what is ripe, then feeding plants left barren
-- or withered) fits between routine field steps. Only a growth deadline
-- about to pass on the field goes first, and a chore that is using food
-- (cooking, a meal) is never interrupted.
local function betweenFieldSteps(s)
    local chore=s.chore and s.chore.id
    return s.home and (s.field or chore=="farm") and not (type(s.field)=="table" and s.field.deadlineDue)
        and (not chore or chore=="farm")
end

function Decision.Stowing(reason)
    reason=reason or ""
    return reason:find("fuel for nightfall$") or reason=="pack unused rain gear" or reason:find("she does not need now$") or reason:find("^take off worn%-out ")
end

function Decision.Precedence(s,o)
    local id=o.id
    if id=="harvest" and betweenFieldSteps(s) then return 3 end
    if id=="fertilize_transplant" and (betweenFieldSteps(s) or o.target and o.target.held and not s.foodUrgent) then return 3 end
    if id=="fertilize_field" or id=="fertilize_transplant" then return -1 end
    if id:match("^survive_") then return 6 end
    if id=="giant_raid" or id=="hound_shelter" or id=="emergency_ration" then return 5 end
    if id=="force_move" then return 8 end
    if id=="player_order" or id=="bulb_expedition" and s.orderedCaveTrip then return 7 end
    if id=="standby" then return 7 end
    if id=="forage_supplies" and o.target and o.target.nativeHarvest and s.foodUrgent
        and not s.thermalDeadline and s.untilDark and s.untilDark>(o.target.roundTrip or 0)+6 then return 5 end
    if id=="prepare_survival" and (s.thermalDeadline or s.hearthDeadline) then return 5 end
    if id=="repair_gear" and o.target and o.target.summerStone and not s.foodUrgent
        and not s.hearthDeadline and not s.thermalDeadline and not s.holdShelter and not s.playerOrder and not s.moveOrder then
        -- Take a nearby kit when passing its chest on the way to the pond.
        return (o.target.kind=="sew" or (o.target.distance or math.huge)<=10) and 4 or 3
    end
    if id=="retreat_recover" then return 3 end
    -- The fresh harvest goes into cold storage between field steps; it never
    -- interrupts a chore that is using food (cooking, a meal, a pie).
    if id=="store" and o.target and o.target.haulNow and not s.foodUrgent
        and not (type(s.field)=="table" and s.field.deadlineDue)
        and (not s.chore or s.chore.id=="farm") then return 3 end
    if id=="forage_supplies" and o.target and o.target.reserveFish then return 3 end
    if id=="bird_trade" and o.target and o.target.forFood then return 4 end
    if id=="farm" and s.need=="hunger" and o.target and o.target.action=="harvest" then return s.foodUrgent and 4 or 3 end
    if s.foodUrgent and s.need=="hunger" and (id=="self_meal" or id=="forage_supplies") then return 4 end
    if id=="self_meal" or id=="treat_injury" or id=="recover_sanity" and s.need=="sanity"
        or id=="forage_supplies" and s.need=="hunger" then return s.commandSurvival and 5 or 3 end
    if id=="prepare_survival" and (s.holdNightLight or s.holdShelter or s.localExposure
        or s.untilDark and s.untilDark<=8 and (s.lightSeconds or 0)<8) then return 3 end
    if id=="read_book" and o.target and o.target.entity and o.target.entity.prefab=="book_fire" and o.target.point then return 3 end
    -- Taking off a lamp in daylight or gear she does not need is one quick
    -- step: it goes in at the next step boundary instead of waiting for the
    -- chores to run out, so a lantern is not carried lit all day.
    if id=="prepare_survival" and Decision.Stowing(o.reason) then return 3 end
    -- In a sandstorm or moon storm, goggles first: she is half blind and slow.
    if id=="season_gear" and o.target and o.target.goal=="storm" then return o.target.kind=="equip" and 4 or 3 end
    return 0
end

-- One-trip rule. A chore that just finished a step with a confirmed effect
-- keeps the worker while the same kind of work waits close by: the next
-- tree, bush, pile or chest is done before she walks off to something else,
-- so one job is never split into two trips. Needs, danger, the Guide and
-- any option with its own precedence still come first.
Decision.MOMENTUM_SECONDS=5
Decision.MOMENTUM_RANGE=16
local noMomentum={standby=true,self_meal=true,collect_dishes=true,return_home=true,pack_rations=true,
    read_book=true,equip_backpack=true,force_move=true,player_order=true}
-- topTier: the best tier among this pass's options. Back home after a
-- finished step, a home chore of that tier goes before leaving again, so
-- errands at the chests, pots and lamps are done in one visit.
function Decision.CarriesOn(s,o,momentum,now,topTier)
    if not momentum or (o.priority or 0)~=0 or noMomentum[o.id] then return false end
    local errand=momentum.id~=o.id and topTier and o.tier>=topTier and o.tier>=1
        and s.home and (s.homeDistance or math.huge)<=Decision.MOMENTUM_RANGE
    if momentum.id~=o.id and not errand then return false end
    if o.tier>=4 or not now or now<momentum.at or now-momentum.at>Decision.MOMENTUM_SECONDS then return false end
    if s.need or s.foodUrgent or s.retreat or s.raid or s.hounds or s.playerOrder or s.moveOrder then return false end
    -- A resource job watching for an event on the spot (a pig eating) keeps its turn.
    if s.resources and s.resources.observeHere and o.id~="resources" then return false end
    local d=o.target and o.target.distance
    return d~=nil and d<=Decision.MOMENTUM_RANGE
end

-- Commitment. Once she takes up a task she sees it through: for
-- COMMIT_SECONDS after it starts, the task keeps its turn at every step
-- boundary, and routine work that would otherwise cut in between steps
-- (picking, storing, fertilizing, packing for later) waits. Needs, danger,
-- the Guide and anything above precedence 3 still come first. After the
-- window, a long chore (planting a big field) lets ripe crops and the
-- fresh harvest in between steps again so nothing rots.
Decision.COMMIT_SECONDS=60

local function preparatory(reason)
    reason=reason or ""
    return reason:find("^pack ") or reason:find("^carry ") or reason:find("spare torch")
        or reason:find("^prebuild") or reason:find("^save the lit torch")
end
Decision.Preparatory=preparatory

-- Precedence-3 work that cuts in between steps (not a need).
function Decision.WorkInterrupt(s,o)
    local id=o.id
    if id=="harvest" then return not (s.need=="hunger" and o.target and o.target.food) end
    if id=="fertilize_transplant" or id=="store" or id=="repair_gear" then return true end
    if id=="forage_supplies" then return o.target and o.target.reserveFish and s.need~="hunger" or false end
    if id=="prepare_survival" then return preparatory(o.reason) and true or false end
    return false
end

local function bound(record,o)
    return not record.binding or not o.binding or record.binding.guid==o.binding.guid and
        (record.binding.round or record.binding.site)==(o.binding.round or o.binding.site)
end

function Decision.Committed(record,now)
    return record and record.committedAt and now and now>=record.committedAt
        and now-record.committedAt<Decision.COMMIT_SECONDS or false
end

function Decision.Sequence(s,options,chore,momentum,now,incumbent)
    -- Preserve the ranker's ordering among eligible new jobs and emergencies.
    local topTier=options[1] and options[1].tier
    local committed
    if incumbent and Decision.Committed(incumbent,now) and not (s.need or s.retreat or s.raid or s.hounds) then
        for _,o in ipairs(options) do
            if o.id==incumbent.id and bound(incumbent,o) then committed=incumbent break end
        end
    end
    for index,o in ipairs(options) do
        o.priority=Decision.Precedence(s,o)
        o.rank=index
        o.deferred=nil
        if committed and o.id~=committed.id and o.priority==3 and Decision.WorkInterrupt(s,o) then
            o.priority,o.deferred=0,true
        end
        o.continues=chore and chore.id==o.id and bound(chore,o)
            or committed and committed.id==o.id or nil
        -- The caller passes momentum only while no chore holds the worker.
        o.carriesOn=not o.continues and Decision.CarriesOn(s,o,momentum,now,topTier) or nil
        if o.carriesOn then o.continues=true end
    end
    table.sort(options,function(a,b)
        local ap=a.priority>0 and a.priority or a.continues and 2 or 0
        local bp=b.priority>0 and b.priority or b.continues and 2 or 0
        return ap>bp or ap==bp and a.rank<b.rank
    end)
end

-- Survival needs that may stop her mid-walk at precedence 3. Other work
-- with precedence 3 (storing a haul, picking between field steps,
-- fertilizing) waits until the step under way settles, so she does not turn
-- around on the road to one job for another.
Decision.SURVIVAL={self_meal=true,treat_injury=true,recover_sanity=true,prepare_survival=true,
    retreat_recover=true,forage_supplies=true,emergency_ration=true,season_gear=true}

function Decision.Preempt(current,nextTask)
    if not current or not nextTask or current.id==nextTask.id then return false end
    local priority=nextTask.priority or Decision.Precedence({},nextTask)
    if not (priority>0 and priority>(current.priority or Decision.Precedence({},current))) then return false end
    if priority>=4 then return true end
    if not Decision.SURVIVAL[nextTask.id] then return false end
    -- Packing food, wood or a spare torch for later is preparation, not an
    -- emergency: it waits for the step under way like other work.
    if nextTask.id=="prepare_survival" and (preparatory(nextTask.reason) or Decision.Stowing(nextTask.reason)) then return false end
    return true
end

return Decision
