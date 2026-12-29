-- This policy uses only observations. Enumerating candidates never starts a game action.
-- Per-task facts (precedence, Guide admission, interruption) come from robot/tasks.
local Tasks = require("robot/tasks")
local Decision = {}
-- Resource plans that add to the carried haul. Storage waits for the round.
local gathering={pick=true,pickup=true,honey=true,CHOP=true,DIG=true,MINE=true}

-- One priority scale. Rank orders candidates by importance only: tier
-- (robot/tasks `rankTier` may adjust it), then score. Sequence then sorts by
-- precedence, the single scale that decides which class of work goes first
-- (the Guide, danger, needs, cutting in, ordinary work). Precedence is the
-- only place where a Guide order outranks other work.
local function rank(options,active)
    table.sort(options,function(a,b)
        local ap,bp=Tasks.RankTier(a),Tasks.RankTier(b)
        if ap~=bp then return ap>bp end
        local av=a.score+(a.id==active and 5 or 0)
        local bv=b.score+(b.id==active and 5 or 0)
        return av~=bv and av>bv or av==bv and a.id<b.id
    end)
    return options
end

function Decision.Rank(s, active, predict, travelCost, rejected)
    local options = {}
    s.choreObserved=nil
    local tripSupplies={}
    local gardenReady,carriedPriority
    -- This trip budgets the entire descent itself. Retain its packed food
    -- even when a different outing also needs a share of the same stack.
    local packed=s.bulbExpedition and s.bulbExpedition.carried
    s.tripFood=packed
    local r=s.retreat
    if r and s.playerOrder and Tasks.Flag(r.id,"yieldsToOrder") then r=nil end
    local guarding=r and (r.id=="hound_shelter" or r.hold)
    local function add(id, tier, urgency, seconds, cost, goal, reason, target)
        local function skip(why)
            if rejected then rejected[#rejected+1]={id=id,reason=why} end
        end
        -- A parked watch still owns the post. The retreat worker budgets
        -- equipment and food itself. Allow live alarms, startup and orders.
        if guarding and id~=r.id and tier<r.tier and not (id=="flingomatic" and target.kind=="on") then
            return skip("guarding")
        end
        local origin=s.provenance and s.provenance(s,id,target,reason)
        if s.provenance and not origin then return skip("no_goal_source") end
        if s.chore and id==s.chore.id then s.choreObserved=true end
        local travel = target and target.distance or 0
        if s.holdShelter and tier<4 and not Tasks.ShelterExempt(id,target)
            and not (s.rainReturn and id=="return_home")
            and (not target or travel>2) then return skip("shelter") end
        -- In the storm a chore out of the rod's cover waits. A fire does not.
        if s.storm and id~="storm_cover" and (tier<4 or id=="flingomatic" and target and (target.kind=="fuel" or target.kind=="on"))
            and require("wicker_lightning").Exposes(s.storm,require("wicker_lightning").Where(target)) then return skip("lightning") end
        local trading=Tasks.Flag(id,"trade")
        local eta = trading and seconds or seconds + travel / math.max(s.speed, 1)
        local homeward = s.homeDistance / math.max(s.speed, 1)
        local estimateKey,risk,lightUse
        if predict then eta,risk,estimateKey,lightUse=predict(id,target,reason,eta,tier) end
        if tier <= 2 and s.hounds and travel > 8 then return skip("hounds") end
        local returning=target and ((trading and not target.entity and target.stage~="outbound") or target.stage=="return")
        local outbound=not returning and target and (travel>8 or target.roundTrip)
        local outing=outbound and tier>0 and tier<=2
        -- A shortage can promote gathering above chores without shortening
        -- the trip. Keep emergency food, the hearth and immediate transfers free.
        local supply=outbound and tier==3 and s.home and Tasks.Flag(id,"fieldSupply")
            and not (s.foodUrgent or s.hearthDeadline or target.kind=="withdraw")
        local roundTrip=target and target.roundTrip or eta+homeward+travel/math.max(1,s.speed)+8
        -- Bulb expeditions already budget the approach and a failed entry.
        -- Learned trip duration also includes time on another shard.
        if (outing or supply) and s.tripClimate and not Tasks.Flag(id,"surfaceClimateChecked") then
            local risk=s.tripClimate(roundTrip,target)
            if risk then
                -- A conflicting trip is still unsafe. Leave it out while
                -- the job we just dressed for starts moving.
                if not risk.deferGear and Tasks.TripSupplies(id) then
                    tripSupplies[#tripSupplies+1]={id=id,tier=tier,urgency=urgency,climate=risk}
                end
                return skip("climate:"..tostring(risk.direction or "unsafe"))
            end
        end
        if outing and s.lightSeconds and s.untilDark then
            local inDark=math.min(s.nightSeconds,math.max(0,roundTrip-s.untilDark))
            if inDark>0 then
                local needed=math.max(inDark,lightUse or 0)+6
                if s.lightSeconds<needed then
                    if not Tasks.TripSupplies(id) then return skip("light") end
                    tripSupplies[#tripSupplies+1]={id=id,tier=tier,light=needed}
                    return skip("prepare_light")
                end
            end
        end
        if outing and s.rationPlan then
            local plan=s.rationPlan(roundTrip,{id=id,target=target,home=s.home})
            if plan.carried and (not carriedPriority or urgency>carriedPriority) then
                local keep={}
                for name,n in pairs(plan.carried) do keep[name]=n end
                for name,n in pairs(packed or {}) do keep[name]=math.max(keep[name] or 0,n) end
                s.tripFood,carriedPriority=keep,urgency
            end
            if plan.kind~="ready" then
                if not Tasks.TripSupplies(id) then return skip("food") end
                tripSupplies[#tripSupplies+1]={id=id,tier=tier,urgency=urgency,rations=plan}
                return skip("prepare_food")
            end
        elseif tier<=2 and not returning and not Tasks.Flag(id,"foodReserveExempt") and s.foodSeconds<=eta+homeward+8 then
            return skip("food_reserve")
        end
        local option = {id=id, origin=origin, tier=tier, urgency=urgency, eta=eta, cost=cost,risk=risk,
            goal=goal, reason=reason, target=target, estimateKey=estimateKey,score=urgency - math.min(eta/15, 12) - 10*(risk or 0)}
        for k,v in pairs(Tasks.OptionFields(id,s) or {}) do option[k]=v end
        if travelCost and tier<=2 then
            option.travelPenalty=travelCost(option)
            option.score=option.score-option.travelPenalty
        end
        options[#options+1]=option
        if Tasks.Garden(id,target) then gardenReady=true end
    end
    local command=Tasks.Authority(s)
    if s.danger~="ghost" and not s.commandVeto then
        if command=="force_move" then
            add("force_move",4.5,100,1,"walking","reach the marked point","player marked a destination",s.moveOrder)
        elseif command=="player_order" then
            add("player_order",4.5,98,2,"command supplies","perform the Guide order",s.playerOrder.kind,s.playerOrder)
        elseif command=="bulb_expedition" and s.bulbExpedition then
            local trip=s.bulbExpedition
            add("bulb_expedition",4.5,98,trip.seconds,"return light and rations","complete the ordered cave trip",trip.reason,trip)
        elseif command=="standby" then
            add("standby",4.5,97,1,"none","wait at the stand-by post","the Guide holder set a stand-by post",s.standby)
        elseif command=="follow" then
            add("follow",4.5,97,1,"none","walk with the Guide holder","the Guide holder asked her to follow",s.follow)
        end
    end
    if s.danger then
        add("survive_"..s.danger, 5, 100, 2, "survival equipment", "leave immediate danger", s.danger)
        if s.crisisHunger then
            add("emergency_ration",4,95,1,"carried food","avoid starvation","eat from pack while sheltering")
        end
        return rank(options,active)
    end
    -- The raid watch goes on after the giant falls. The corpse cannot wait.
    if s.corpse and (s.corpse.kind=="burn" or not s.raid) then
        add("burn_corpse",4,96,s.corpse.eta,"a torch","keep a fallen giant from rising again",s.corpse.reason,s.corpse)
        if s.raid then return rank(options,active) end
    end
    if s.storm and s.storm.kind then
        add("storm_cover",s.storm.kind=="leave" and 4 or 3,90,3,"walking","keep lightning off the home","lightning can strike outside the rod's cover",s.storm)
    end
    if s.raid then
        add("giant_raid",4,99,2,"safe escape route","keep the raid away from the base",s.raid.reason,s.raid)
        if s.crisisHunger then add("emergency_ration",4,95,1,"carried food","avoid starvation","eat from pack while sheltering") end
        return rank(options,active)
    end
    if s.werepigWithdraw then
        local w=s.werepigWithdraw
        add("werepig_withdraw",4,w.urgency,w.seconds,"walking","stay out of werepig range",w.reason,w)
    end
    local care=s.beefaloCare
    if care and care.mounted and not s.retreat and not s.commandSurvival then
        -- The pen visit is at most one native growth tick. Before another
        -- job starts walking, return the animal to the ground where it lives.
        add("care_beefalo",3,85,1,"riding time","finish the home training session",care.kind,care)
        return rank(options,active)
    end
    if s.flingomatic then
        local rest=s.flingomatic.kind=="off"
        local urgent=s.flingomatic.urgent
        add("flingomatic",urgent and 4 or rest and 2 or 3,urgent and 97 or rest and 72 or 84,3,"fuel or an existing machine","protect home from summer fires",s.flingomatic.kind,s.flingomatic)
    end
    if s.treatment and not s.danger and not s.retreat then
        local p=s.treatment
        add("treat_injury",s.playerOrder and not s.commandSurvival and 3 or 4,p.kind=="use" and 94 or 85,3,"medicine","restore injury health",p.kind.." "..p.name,p)
    end
    -- A waiting shelter worker can yield this frame. Sending her back to
    -- the fridge then pulls the pack into camp. Retreat owns field rations.
    if s.need and (not guarding or r.hold and s.criticalHunger and s.need=="hunger") and not (s.need=="sanity" and s.sanityPassive) then
        local alternate=s.need=="sanity" and s.sanityRecovery and s.sanityRecovery.preferred
        -- At 57% hunger and 16 degrees every step toward the fire ended in a step
        -- toward the icebox, for forty seconds and four torches. The Deerclops
        -- came in the dark and she had no light to draw it off by (SV1).
        local chilled=s.need=="hunger" and not s.foodUrgent and s.preparation=="exposure"
        add("self_meal",(alternate or chilled or s.playerOrder and not s.commandSurvival) and 3 or 4,(alternate or chilled) and 50 or 80,4,"edible food or four ingredients","recover "..s.need,s.need)
    end
    -- Retreat budgets the deployment, post and return, including time to
    -- fetch a kit before the wave. A whole-night shortage must not recall
    -- her between legs. Immediate dangers were handled above.
    if s.prepare and not r then
        local dawn=s.preparation=="day_torch"
        local spare=s.preparation=="provision" and not (s.hearthDeadline or s.thermalDeadline
            or s.holdNightLight or s.holdShelter or s.untilDark and s.untilDark<=8)
        add("prepare_survival",spare and 1 or 3,spare and 30 or dawn and 95 or 75,dawn and 1 or 4,"clothing, light or fuel","secure survival supplies",s.prepare)
    end
    if r then
        add(r.id,r.tier,r.hold and 60 or r.urgency,r.eta,"travel to safety","reach a safe position",r.reason,r)
        -- Urgent personal needs can still be met while sheltering.
        return rank(options,active)
    end
    -- A welcome meal (hunger below the top-up band but not urgent) does not
    -- put off a real sanity deficit. An underfed resident was always a
    -- little hungry and so never tended it (E05 trial 2026-12-18: nine green
    -- caps carried past nine camp fires down to sanity 0). Under a Guide
    -- order the old rule stands.
    local welcomeMeal=s.need=="hunger" and not s.foodUrgent and not s.playerOrder
    if s.sanityRecovery and (not s.need or s.need=="sanity" or s.healParked and not s.playerOrder or welcomeMeal) and not s.sanityPassive then
        local plan=s.sanityRecovery
        add("recover_sanity",plan.mild and 2 or 3,plan.mild and 74 or 68,3,"time or a clothing slot","restore sanity",plan.reason,plan)
    end
    -- The repair route already builds its missing kit and consumes one
    -- free slot in the equipment planner. Recheck after unloading. Do not
    -- let a second proposal for the same kit bypass that prerequisite.
    local repairKit=s.gearRepair and s.gearRepair.kind=="craft_kit" and s.gearRepair.name
    if s.gearRepair and not (repairKit and s.world and s.world.free==0) then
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
        -- Behind every other chore it waited ten days with three tusks in the
        -- chest. The Deerclops came first: with a cane she had beaten it unhurt,
        -- without one it wore her down from full health and killed her (SV1).
        local craft=p.kind=="craft"
        local urgency=p.kind=="equip" and 80 or p.kind=="pickup" and 64 or p.kind=="fetch" and 59 or 84
        add("prepare_walking_cane",craft and 2 or 1,urgency,p.eta or 2,"hand slot or crafting materials",
            "carry a walking cane for travel",p.reason or "free hand for travel",p)
    end
    if s.forage then
        local f=s.forage
        -- Fruit to open at home comes before a walk for berries.
        local stone=s.resources and s.resources.kind=="stone_fruit" and (s.resources.starving or s.resources.larder)
        add("forage_supplies",stone and math.min(f.tier or 3,2) or f.tier or 3,f.urgency or 62,f.eta or 3,
            "time and pack space",s.home and "find food near home" or "secure personal supplies",f.reason,f)
    end
    if not s.home and s.need and s.ripe then
        add("harvest",3,83,3,"inventory space","collect food before establishing home","food needed",s.ripe)
    end
    if s.bulbExpedition and not s.orderedCaveTrip then
        local p=s.bulbExpedition
        add("bulb_expedition",(p.tripActive or p.draft and p.draft.lighting) and 3 or 1,p.tripActive and 83 or p.urgency,p.seconds,
            "return light and rations","bring cave lightbulbs back to the home ice box",p.reason,p)
    elseif s.bulbClimate and not s.bulbClimate.deferGear and not s.playerOrder then
        tripSupplies[#tripSupplies+1]={id="bulb_expedition",tier=1,urgency=66,climate=s.bulbClimate}
    end
    if s.exchange then
        local e=s.exchange
        if e.id=="scout_pig_king" then
            add(e.id,e.tier,e.urgency,e.eta,"daylight and travel rations","locate the Pig King and return home",e.reason,e)
        else add(e.forGold and "gold_trade" or e.id,e.tier,e.urgency,e.eta,"one tradable item","receive "..((e.forGold or e.id=="gold_trade") and "gold" or "an egg"),e.reason,e) end
    end
    -- Frogs knock items out of her pack wherever the fight was, home or not:
    -- her spear and books come back before twigs for a torch (tier 3, 74 > 62).
    if s.stolen then add("recover_stolen",3,74,2,"free inventory space","take back what a creature knocked loose",s.stolen.heap and "a broken chest still holds its contents" or "items knocked out of her pack in a fight lie nearby",s.stolen) end
    if s.home then
        if s.pen and (not s.world or s.gateTarget) then
            add("close_pen", 2, 96, 2, "gate", "secure the open pen", "gate opened by bot",s.gateTarget)
        end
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
        -- A live resupply trip can still see the farm from the road.
        -- Keep planned mounds for the return instead of alternating the
        -- lantern and hoe whenever the expedition yields after a step.
        local field=type(s.field)=="table" and s.field or {}
        local trip=s.bulbExpedition
        if s.field and not (field.action=="sow" and trip and trip.tripActive and trip.lighting) then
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
            if r.kind=="crystal_ice" and r.stage~="mine" then tier=2 end
            if r.opportunity and not s.foodUrgent then tier=2 end
            if r.kind=="feed_transplant" and (r.held or r.wildfire) then tier=2 end
            -- Nothing else in store is edible. Below the ration planner this
            -- waited its turn while she starved beside 262 of them (E05).
            if r.kind=="stone_fruit" and r.starving then tier=4
            elseif r.kind=="stone_fruit" and r.larder then tier=s.foodUrgent and 4 or 3 end
            local urgency=r.kind=="feed_transplant" and r.held and 88 or r.urgency
            -- A configured deficit competes alongside local care. The old
            -- implicit stock thresholds do not carry this authority.
            local have=(s.counts or {})[r.item] or 0
            local stage=s.missionStage
            local mission=stage and stage.targets and stage.targets[r.item] or 0
            local bill=s.resourcePlanFacts
            if r.item and bill and bill.due[r.item] and bill.due[r.item]>(bill.available[r.item] or 0)
                and not s.foodUrgent and not s.hearthDeadline then
                tier,urgency=math.max(2,tier),math.max(56,urgency)
            end
            -- With forty-five trees at hand and none of the wood left she swung an
            -- axe fifteen times in a hundred days: picking and putting away
            -- always came first (SV1).
            if r.woodShort and not s.foodUrgent and not s.hearthDeadline then
                -- A bed of ripe crops is one long task: waiting for its end she
                -- reached the trees at dusk, every day.
                tier,urgency=math.max(3,tier),math.max(90,urgency)
            end
            if r.item and (s.targets and (s.targets[r.item] or 0)>have or mission>have) then
                tier,urgency=math.max(2,tier),math.max(70,urgency)
            end
            add(r.kind=="feed_transplant" and "fertilize_transplant" or "resources",tier,urgency,r.seconds or 4,
                "materials or tool wear","maintain home resources",r.reason,r)
        end
        local feed=s.transplantFeed
        if feed and not (s.resources and s.resources.kind=="feed_transplant") then
            -- With the fertilizer already in hand, feed the plants on the
            -- spot before carrying the harvest home.
            add("fertilize_transplant",(feed.held or feed.wildfire) and 2 or 1,feed.held and 88 or feed.urgency,feed.seconds or 4,
                "fertilizer","maintain home resources",feed.reason,feed)
        end
        if s.fieldExpansionPlan then
            local f=s.fieldExpansionPlan
            add("plow_field",2,58,8,"Garden Digamajig","open a farm tile at home",
                string.format("%d of %d farm tiles",f.have,f.want),f)
        end
        if s.woodlotPlan then
            local w=s.woodlotPlan
            local bed=w.kind=="bed"
            add("plant_trees",2,(bed or w.have<6) and 70 or 56,5,bed and "a stone fruit sprout" or "a pinecone",
                bed and "grow food at home" or "grow firewood near home",
                string.format(bed and "%d of %d stone fruit bushes" or "%d of %d trees near home",w.have,w.want),w)
        end
        if s.settlePlan then
            local b=s.settlePlan
            -- Out at the boulders, the asparagus at home called her back (SV1).
            local out=b.kind~="place" and b.kind~="craft" and s.homeDistance>60
            add("settle_base",2,out and 106 or b.early and 98 or 66,8,"materials and permission",b.name=="lightning_rod" and "guard the chests from lightning" or b.kind=="place" and "build the first base" or "make the opening kit",
                b.name or (b.entity and b.entity.prefab) or b.kind,b)
        end
        if s.explore then
            local e=s.explore
            -- One new cell 170 out, and a ripe crop at home called her back (SV1).
            add("explore_frontier",2,e.trip and s.homeDistance>60 and 106 or e.trip and 98 or e.material and 66 or 44,e.eta,"daylight or light","see new ground",e.reason or "frontier",e)
        end
        if s.missionStep then
            local p=s.missionStep
            add("mission_step",2,60,4,"walking and the step's item","carry out mission node "..p.node,p.reason,p)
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
        if s.spiderHunt then
            local p=s.spiderHunt
            add("spider_hunt",p.going and 4 or 2,p.going and 160 or p.cull and 95 or p.errand and 75 or p.kind=="pickup" and 64 or p.stray and 66 or p.silk and 90 or 52,p.kind=="craft" and 4 or 6,"a weapon and health",
                p.cull and "keep spiders away from the home" or p.stray and "make the trees safe to fell" or "hunt for the pantry deficit",p.reason,p)
        end
        if s.craftGoalPlan and s.craftGoalPlan.name~=repairKit then
            local p=s.craftGoalPlan
            add("craft_goal",2,54,4,"the gathered materials","own "..p.name,p.reason,p)
        end
        if s.dragonpie then
            local pie=s.dragonpie
            add("dragonpie",2,66,5,"dragonfruit, stone fruit and an available pot","cook and refrigerate the dragonfruit harvest",pie.reason,pie)
        end
        if s.kitchen then
            local blocked=s.foodAtRisk and not s.cookAhead
            add("collect_dishes",blocked and 2 or 1,blocked and 100 or 61,4,"a finished pot of hers",
                "collect a finished dish for the ice box",blocked and "free a pot before ingredients spoil" or "her finished dish is waiting in a pot")
        end
        if s.cookAhead then add("cook_ahead",2,s.foodAtRisk and 100 or 60,5,"a free pot and four ingredients","put a dish by in the ice box","cook surplus food before it rots") end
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
            -- A stack with room for one more harvest does not leave a slot
            -- for a tool, another crop, or the torch she is wearing.
            local field=type(s.field)=="table" and s.field or nil
            local canKeepPicking=s.resources and s.resources.surfaceBatch and s.resources.method=="pick"
                or s.ripe or field and field.action=="harvest"
            local spaceNeeded=s.spaceNeeded
            if spaceNeeded==nil then spaceNeeded=s.capacityBlocked and not s.full end
            local bulbBatch=s.resources and s.resources.surfaceBatch and s.resources.method=="pick" or s.thornBatch
            local blocked=p and not p.stoneStaging and p.makesRoom
                and (spaceNeeded or not bulbBatch and (s.full or (s.packSlots or math.huge)<=2))
            if p then
                p.clearPack=blocked or s.unloading and not p.stoneStaging or nil
                p.haulNow=nil
            end
            local tier,urgency,reason=1,44,"pack contains surplus"
            local haul=p and p.haul
            -- A full pack that holds harvest unloads the harvest itself, not
            -- the seeds or tools the next task needs.
            if blocked and haul and haul.units>0 and not spaceNeeded and (p.preserve or p.harvest) then
                p.haulNow=true
                tier,urgency,reason=3,80,"unload the harvest to keep picking"
            elseif blocked then tier,urgency,reason=3,78,"free a slot for a pending task"
            elseif p and p.clearPack then tier,urgency,reason=2,87,"finish putting away the pack"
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
            if s.deliveryPlan and p.item and p.item.prefab=="log" then
                tier,urgency,reason=math.max(tier,2),math.max(urgency,84),"deliver the requested logs"
            end
            add("store",tier,urgency,4,"free storage","deposit surplus",reason,p)
        end
        -- Exploring (E06) already budgets the way back.
        if s.homeDistance>8 and (s.fireReturn or not s.inExtension) and not s.hounds and not (s.resources and s.resources.stayAtSite) and not s.explore and not s.keepDuskLight then
            add("return_home",s.fireReturn and 3 or s.homePlan and 2 or 1,s.fireReturn and 96 or s.homePlan and 84 or 20,
                s.homeDistance/s.speed,"return trip","reach the hearth",s.fireReturn and "move wildfires away from hostile animals" or "outside home")
        end
    end
    if s.backpack and not (s.backpack.mine and s.thornBatch) then
        local kind=s.backpack.kind
        add("equip_backpack",2,(kind=="wear" or kind=="equip") and 88 or 70,2,"body slot",
            kind=="empty" and "move her things into the new backpack" or kind=="swap" and "swap to a roomier backpack" or "wear a spare backpack",
            kind or "empty backpack slot",s.backpack)
    end
    -- Lowest of the chores: pick up loose materials on the home ground.
    if s.litter and (s.litter.wildfire or not s.loot) and not s.full then
        local w=s.litter.wildfire
        -- What the scythe cut lies where it fell. Last of all chores, it was
        -- never picked up: 224 twigs in forty days (SV1).
        local many=not w and #(s.localSites and s.localSites.litter or {})>=12
        add("tidy_ground",(w or many) and 2 or 1,w and 82 or many and 64 or 16,2,"inventory space","put loose materials away",
            w and "wildfire: clear loose tinder" or many and "gather the harvest lying at home" or "loose materials on the home ground",s.litter)
    end
    if s.loot then
        -- Collect the husks before starting another round of routine harvesting.
        local tier=(not s.home or s.need and s.loot.food) and 3 or s.loot.husk and 2 or 1
        add("gather",tier,s.loot.husk and 78 or 47,2,"inventory space","pick up a useful ground item","visible supplies",s.loot)
    end
    -- Preparing for optional foraging is also optional. A dry plot should not
    -- have to wait for us to cook rations for a different, lower-tier outing.
    local tripLight,rations,rationPriority,climatePriority
    local gearTier,rationTier=1,1
    local function neededForJob(need)
        if s.playerOrder or s.moveOrder or s.orderedCaveTrip then
            return Tasks.GuideTrip(need.id,s)
        end
        if s.standby or s.follow then return false end
        return not s.chore or need.id==s.chore.id or s.chore.tripGoal==need.id
            or Tasks.Flag(s.chore.id,"tripGearForAll") and not need.rations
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
        local scouting=Tasks.Flag(rations.trip.id,"optionalRations")
        add("pack_rations",scouting and 1 or rationTier,scouting and 35 or 65,3,"travel food","pack enough food to return",
            "pack food for "..rations.trip.id,rations)
    end
    return rank(options,active)
end

-- A paid, active pig normally eats within the next tick. Keep unrelated
-- jobs visible to reconciliation, and postpone only ordinary departures.
function Decision.MayStart(s,option)
    if s.commandVeto and Tasks.Command(s,option) then return false end
    if Tasks.Authority(s) then
        return Tasks.DuringGuide(s,option)
    end
    if s.wildfire and option.tier<=2 and option.id~="return_home" and Tasks.Precedence(s,option)<=0 then
        local v=option.target
        local p=v and (v.entity and v.entity.IsValid and v.entity:IsValid() and v.entity:GetPosition() or v.point)
        if p and p.DistSq and s.wildfire(p) then return false end
    end
    return not (s.resources and s.resources.observeHere and option.tier==1 and option.id~="resources" and not option.continues)
end

-- Scores select the next chore. Once a worker has issued a native step,
-- only immediate needs and the Guide may take the actor away from it.
-- Each task's precedence rule lives in its robot/tasks entry.
function Decision.Precedence(s,o)
    return Tasks.Precedence(s,o)
end

-- One-trip rule. A chore that just finished a step with a confirmed effect
-- keeps the worker while the same kind of work waits close by: the next
-- tree, bush, pile or chest is done before she walks off to something else,
-- so one job is never split into two trips. Needs, danger, the Guide and
-- any option with its own precedence still come first.
Decision.MOMENTUM_SECONDS=5
Decision.MOMENTUM_RANGE=16
-- topTier: the best tier among this pass's options. Back home after a
-- finished step, a home chore of that tier goes before leaving again, so
-- errands at the chests, pots and lamps are done in one visit.
function Decision.CarriesOn(s,o,momentum,now,topTier)
    if not momentum or (o.priority or 0)~=0 or not Tasks.Momentum(o.id) then return false end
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

-- Precedence-3 work that cuts in between steps (not a need).
function Decision.WorkInterrupt(s,o)
    return Tasks.CutsIn(s,o)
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
    local switch,shelter
    for index,o in ipairs(options) do
        o.priority=Decision.Precedence(s,o)
        if o.id=="hound_shelter" then shelter=o end
        if o.id=="flingomatic" and o.target and o.target.kind=="on" then switch=o end
        -- Armed and at the den she strikes and takes its silk; a full slot or
        -- a dish at home called her off after the first piece (SV1).
        if o.id=="spider_hunt" and o.target and o.target.going then o.priority=math.max(3,o.priority) end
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
    -- Order feasible startup before departure at a step boundary.
    -- Raising its interrupt priority also cancelled armor withdrawals.
    if switch and shelter and switch.priority==shelter.priority and switch.rank>shelter.rank then
        switch.rank,shelter.rank=shelter.rank,switch.rank
    end
    table.sort(options,function(a,b)
        local ap=a.priority>0 and a.priority or a.continues and 2 or 0
        local bp=b.priority>0 and b.priority or b.continues and 2 or 0
        return ap>bp or ap==bp and a.rank<b.rank
    end)
end

-- Survival needs (robot/tasks `urgent`) may stop her mid-walk at
-- precedence 3. Other work with precedence 3 (storing a haul, picking
-- between field steps, fertilizing) waits until the step under way settles,
-- so she does not turn around on the road to one job for another.
function Decision.Preempt(current,nextTask,phase,action,s,house,pending)
    if not current or not nextTask or current.id==nextTask.id then return false end
    local priority=nextTask.priority or Decision.Precedence({},nextTask)
    if not (priority>0 and priority>(current.priority or Decision.Precedence({},current))) then return false end
    if priority>=4 then
        -- Crossing the edge of a cold fire reverses the instantaneous rate.
        -- Recheck one live interaction and its return, never the whole job.
        if nextTask.id=="prepare_survival" and s and s.thermalDeadline
            and not (s.danger or s.retreat or s.hearthDeadline or s.holdNightLight
                or s.requiredLight or s.tripTorch or s.requiredClimate) then
            local Climate=require("wicker_climate")
            if s.preparation=="cooling" and Climate.CanFinishBeforeHeat(house,action,s.untilDark) then return false end
            if s.preparation=="exposure" and not s.hounds and not s.needsCover
                and Climate.ExitingHeat(house,action,s.untilDark,pending) then return false end
        end
        return true
    end
    -- Finish the native interaction before reconsidering routine needs.
    -- A retry has already yielded once, even if it still has a walk left.
    if phase and phase~="travel" or current.inProgress and current.inProgress.retry then return false end
    -- The walk bundled with a targeted interaction belongs to that step.
    if action and action.action~=ACTIONS.WALKTO then return false end
    return Tasks.Urgent(nextTask)
end

return Decision
