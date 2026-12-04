-- This policy uses only observations. Enumerating candidates never starts a game action.
local Decision = {}

-- A field round can include several native tasks and a trip to the pond.
-- Keep other chores in the list in case no action in this round can start.
local function priority(option)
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
    local tripSupplies={}
    local gardenReady,carriedPriority
    local function add(id, tier, urgency, seconds, cost, goal, reason, target)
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
        local outing=tier<=2 and not returning and target and (travel>8 or target.roundTrip)
        local roundTrip=target and target.roundTrip or eta+homeward+travel/math.max(1,s.speed)+8
        if outing and s.tripClimate then
            local risk=s.tripClimate(roundTrip,target)
            if risk then
                if id~="food_storage" then tripSupplies[#tripSupplies+1]={tier=tier,urgency=urgency,climate=risk} end
                return
            end
        end
        if outing and s.lightSeconds and s.untilDark then
            local inDark=math.min(s.nightSeconds,math.max(0,roundTrip-s.untilDark))
            if inDark>0 then
                local needed=math.max(inDark,lightUse or 0)+6
                if s.lightSeconds<needed then
                    if id=="food_storage" then return end
                    tripSupplies[#tripSupplies+1]={tier=tier,light=needed}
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
                tripSupplies[#tripSupplies+1]={tier=tier,urgency=urgency,rations=plan}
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
    if care and care.mounted then
        -- The pen visit is at most one native growth tick. Before another
        -- job starts walking, return the animal to the ground where it lives.
        add("care_beefalo",3,85,1,"riding time","finish the home training session",care.kind,care)
        return rank(options,active)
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
    if s.retreat then
        local r=s.retreat
        add(r.id,r.tier,r.hold and 60 or r.urgency,r.eta,"travel to safety","reach a safe position",r.reason,r)
        -- Urgent personal needs can still be met while sheltering.
        return rank(options,active)
    end
    if s.playerOrder and not s.commandSurvival then
        add("player_order",3.5,98,2,"command supplies","perform the player's quill order",
            s.playerOrder.kind,s.playerOrder)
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
    if s.bulbExpedition then
        local p=s.bulbExpedition
        add("bulb_expedition",s.orderedCaveTrip and 3.5 or p.tripActive and 3 or 1,p.tripActive and 83 or p.urgency,p.seconds,
            "return light and rations","bring cave lightbulbs back to the home ice box",p.reason,p)
    end
    if s.exchange then
        local e=s.exchange
        if e.id=="scout_pig_king" then
            add(e.id,e.tier,e.urgency,e.eta,"daylight and travel rations",e.forManure and
                "locate a pig village and return home" or "locate the Pig King and return home",e.reason,e)
        else add(e.id,e.tier,e.urgency,e.eta,"one tradable item","receive "..(e.id=="gold_trade" and "gold" or "an egg"),e.reason,e) end
    end
    if s.home then
        if s.pen then add("close_pen", 2, 96, 2, "gate", "secure the open pen", "gate opened by bot") end
        if s.cow then
            local threshold=s.cow.threshold or .20
            add("feed_beefalo",2,75+15*math.max(0,1-s.cow.hunger/threshold),s.feedSeconds,
                "one portion of steamed twigs","feed the training beefalo",
                string.format("training meal due at %.0f%% hunger",threshold*100),s.cow)
        end
        if care then add("care_beefalo",1,care.kind=="brush" and 65 or 50,care.kind=="mount" and 12 or 4,
            care.kind=="brush" and "one brush use" or "saddle and training time","advance home beefalo domestication",care.kind,care) end
        if s.plant then add("tend", 2, 72 + (s.plant.stageLeft and 16/(1+s.plant.stageLeft/20) or 0), 2, "time", "tend this growth stage", "plant needs attention", s.plant) end
        if s.ripe then add("harvest", s.need=="hunger" and s.ripe.food and 3 or (s.ripe.crop or s.ripe.staple) and 2 or 1,
            s.ripe.staple and 73 or 69,3,"inventory space","collect a ripe plant","ripe harvest",s.ripe) end
        if s.field then
            local field=type(s.field)=="table" and s.field or {}
            add("farm",2,field.urgency or (field.urgent and 76 or 57),field.eta or 7,
                "seed, water or fertilizer","advance field care",field.reason or "cultivated field",field)
        end
        if s.resources then
            local r=s.resources
            local tier=r.kind=="withdraw" and 3 or (r.penTransit or r.following or r.observeHere) and 2 or 1
            add("resources",tier,r.urgency,r.seconds or 4,
                "materials or tool wear","maintain home resources",r.reason,r)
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
        if s.kitchen then add("team_meal", 1, 61, 12, "four ingredients or prepared meal", "replenish team meals", "kitchen stock below target or dish ready") end
        if s.foodStorage then
            local p=s.foodStorage
            local cold=p.mode=="icebox" or p.cold or p.name=="lightbulb"
            add("food_storage",1,p.stage=="take" and 23 or 29,4,cold and "available ice box" or "available salt box",
                cold and "refrigerate "..p.name or "preserve shared raw ingredients",p.reason,p)
        end
        if s.surplus then
            local canKeepPicking=s.resources and s.resources.surfaceBatch and s.resources.method=="pick"
            local blocked=s.storage and not s.storage.stoneStaging and s.storage.makesRoom and (s.capacityBlocked or s.full and not canKeepPicking)
            add("store",blocked and 3 or 1,blocked and 78 or 44,4,"free storage","deposit surplus",
                blocked and "free a slot for a pending task" or "pack contains surplus",s.storage)
        end
        if s.homeDistance>8 and not s.hounds and not (s.resources and s.resources.stayAtSite) then add("return_home", 1, 20, s.homeDistance/s.speed, "return trip", "reach the hearth", "outside home") end
    end
    if s.loot then add("gather", (not s.home or s.need and s.loot.food) and 3 or 1, 47, 2, "inventory space", "pick up a useful ground item", "visible supplies", s.loot) end
    -- Preparing for optional foraging is also optional. A dry plot should not
    -- have to wait for us to cook rations for a different, lower-tier outing.
    local tripLight,rations,rationPriority,climatePriority
    local gearTier,rationTier=1,1
    for _,need in ipairs(tripSupplies) do
        if not gardenReady or need.tier>=2 then
            if need.rations then rationTier=3 else gearTier=3 end
        end
    end
    s.requiredClimate=nil
    for _,need in ipairs(tripSupplies) do
        if not gardenReady or need.tier>=2 or (need.rations and rationTier or gearTier)==1 then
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
    if s.playerOrder and (s.playerOrder.material or s.playerOrder.kind=="read") then
        -- A parked order still owns its seeds/bait or borrowed volume. Let
        -- survival and inventory maintenance proceed without ordinary planting,
        -- cooking, or pig trips spending the same handover.
        if option.tier<3.5 and option.id~="prepare_survival" and option.id~="recover_sanity"
            and option.id~="forage_supplies" and option.id~="pack_rations" and option.id~="self_meal"
            and option.id~="care_beefalo" and option.id~="store" and option.id~="return_home"
            and option.id~="retreat_recover" and option.id~="hound_shelter" then return false end
    end
    return not (s.resources and s.resources.observeHere and option.tier==1 and option.id~="resources")
end

-- An action already animating can finish before ordinary work gets reconsidered.
-- Danger and newly urgent survival needs interrupt immediately.
function Decision.Preempt(current, nextTask, phase)
    if not current or not nextTask then return false end
    -- A native growth deadline can interrupt a long household approach.
    -- Give an interaction already within reach its chance to settle.
    if phase=="travel" and current.tier<=2 and nextTask.id=="farm" and nextTask.target and nextTask.target.deadlineDue then
        if current.id~="farm" or current.binding and current.binding.site~=nextTask.target.plot then return true end
    end
    if current.id==nextTask.id then return false end
    if phase=="travel" and current.tier==1 and (current.id=="gather" or current.id=="harvest" or current.id=="resources")
        and (nextTask.id=="farm" or nextTask.id=="harvest" and nextTask.target and nextTask.target.staple) then return true end
    if current.id=="food_storage" and phase=="travel" and (nextTask.tier>=2 or nextTask.id=="farm") then return true end
    return nextTask.tier==5 or nextTask.id=="hound_shelter" or nextTask.id=="giant_raid" or nextTask.tier>=3 and nextTask.tier>current.tier
end

return Decision
