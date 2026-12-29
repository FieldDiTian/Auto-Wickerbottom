-- Task catalog: the policy facts of every scheduled task, one entry per task.
--
-- Pure: it requires nothing. Functions read the observation `s`, the option
-- `o`, a task record, and a context `c` that the caller fills with the
-- actor, house, home, survivor component and the few helpers some rules
-- need (Survival, Retreat, Resources, signature). The ranker, planner,
-- brain, actuator and task machine all read the same entry. Execution facts
-- (which worker runs a task and which confirmed native step completes it)
-- sit beside the workers in wicker_worker_dispatch. Both catalogs use the
-- same task IDs; the architecture scan checks that every scheduled option
-- appears in each.
--
-- Fields, all optional. Absent means the ordinary default. Any field may be
-- a constant in place of a function.
--
-- Ranking and admission (wicker_decision, robot/planning)
--   precedence(s,o)     class of work in Sequence/Preempt (default 0)
--   rankTier(o)         tier ordering candidates of equal precedence (default o.tier)
--   command(s)          a Guide assignment: a safety veto keeps it from starting
--   guide(s,o)          may start while a Guide assignment is active
--   cutsIn(s,o)         precedence-3 work that cuts in between committed steps
--   urgent(o)           a survival need that may stop the worker mid-step
--   momentum=false      never keeps the worker by the one-trip rule
--   prerequisite(s,o,held) may run while another chore holds the worker
-- Building candidates (wicker_decision.Rank)
--   shelterExempt(target) may still be offered while she holds shelter
--   trade=true          eta is the trade's own estimate, without walking time
--   fieldSupply        gathering retains its climate check when promoted to tier 3
--   tripSupplies=false  never asks for light, climate gear or rations for its trip
--   foodReserveExempt=true offered even when her food would not last the trip
--   optionFields(s)     extra fields copied onto the option
--   garden(target)      marks home garden work as ready this pass
--   guideTrip(s)        a Guide job whose trip supplies are needed now
--   tripGearForAll=true while it runs, light and climate gear for any trip are needed
--   optionalRations=true food for its trip is packed only as tier-1 work
--   yieldsToOrder=true  not offered as a retreat while a Guide order is active
--   interruptCause      text recorded when this task preempts another
-- Binding and estimates (robot/planning, wicker_history, wicker_task_state)
--   individual=true     bound to one entity (pot, beefalo, plant, item)
--   boundTarget=true    a saved record without its target is retired on load
--   bind(entry,c)       sets entry.subject and entry.binding
--   estimateFields(s)   extra fields for the history key
--   historyFocus(plan,cell) true and the history key focus when the plan has its own
--   siteWithFocus=true  the history key keeps the plan focus before the target site
--   routeEstimate=true  route planning already estimates the remaining leg
-- Progress (robot/planning, wicker_brain)
--   goal(task,c,id)     reason text once the goal is observed, else nil
--   goalWhenReplaced=true checks goal even while a replacement is offered
--   queued(c)           relevance owned by the Guide queue, before the retreat rule
--   retreating=true     a retreat does not by itself keep the record relevant
--   relevant(record,c,id) whether a record not offered this pass stays relevant
--   absent(record,c)    park spec {reason,delay,signal,key,release} when not offered
--   harvest(order) wake on the next crop after a native pick
--   releaseOnPark(record) a parked record stops holding the worker
--   wakeOnPark(signal,c) re-rank on the next frame after parking
--   onTake(record,o)    copy option facts into the record when taken
--   transferCompletes(o) an instant container transfer completes the task
-- Danger handling (wicker_brain, robot/actuator, wicker_task_state)
--   stallExempt=true    keeps its own failure handling, no livelock hold
--   dangerExempt(s)     danger does not interrupt it
--   pursuitGuard(action) "watch" (back off a contested target) or "drop" (give it up)
--   pursuitDrop(action) a watched step abandoned at once
--   rerouteOnNewAttacker=true a retreat leg is dropped when a new attacker blocks it
--   retreatRetry=true   a failed retreat step is retried without back-off
--   farmScanYields=true a tier-1 trip yields to the due farm scan
--   mode                task machine mode while it runs
-- Wake signatures (robot/task_inputs)
--   inputs(o,s,signal)  wake signature; nil falls back to the shared signals
local Tasks={}
local catalog={}
local FAMILY="survive_"

local function task(id,spec) catalog[id]=spec end

local function value(v,a,b,c)
    if type(v)=="function" then return v(a,b,c) end
    return v
end

-- A critical need with a ready remedy goes ahead of the Guide's order.
local function remedy(s,id)
    return s.urgentRemedies and s.urgentRemedies[id] and not s.moveOrder
end

-- Home garden work (picking what is ripe, then feeding plants left barren
-- or withered) fits between routine field steps. Only a growth deadline
-- about to pass on the field goes first, and a chore that is using food
-- (cooking, a meal) is never interrupted.
-- Scouting and mining share one daylight window. A distant kitchen
-- cannot use the bonus for a quick stop between beds. The live trip
-- proposal disappears on danger, lost capacity or an unsafe return.
local function surveying(p)
    return p and p.trip and p.material and p.material~="silk"
end
local function mineralTrip(s)
    local p=s.settlePlan
    if p and (p.kind=="trip" or p.kind=="mine" or p.kind=="pickup" and p.material or p.kind=="prepare_mining") then
        return p.early or (s.homeDistance or 0)>require("wicker_home_range").StorageRadius
    end
    return surveying(s.explore)
end
-- The last chest can be behind her by the next planning pass. A real
-- departure gives a missing emergency torch the same window as the pick.
function Tasks.PackTripLight(s)
    return s and s.preparation=="provision" and not (s.need or s.retreat
        or s.playerOrder or s.raid or s.hounds or s.spaceNeeded or s.wildfire) and mineralTrip(s)
end
local function betweenFieldSteps(s)
    if mineralTrip(s) then return false end
    local chore=s.chore and s.chore.id
    return s.home and (s.field or chore=="farm") and not (type(s.field)=="table" and s.field.deadlineDue)
        and (not chore or chore=="farm")
end

-- Ripe grass and twigs keep. With 600 twigs in the chests, eighty saplings
-- ripening by turns were picked before every step in the field: 27 of 34
-- mounds lay open, ripe crops waited, and food fell from 112 to 39 (SV1).
-- Weeding, watering and talking to the crops count too: an unhappy one gives
-- back no more seed than it took, and 17 seeds lay beside 40 open mounds.
Tasks.PLENTY=80
local function fieldFirst(s,o)
    local t=o.target
    return t and t.product and not t.food and not t.crop and s.field and s.counts and (s.counts[t.product] or 0)>=Tasks.PLENTY or false
end

local function commandSurvival(s) return s.commandSurvival and true or false end
local function survivalPrecedence(s) return s.commandSurvival and 5 or 3 end
-- Urgent hunger never ranks below ordinary hunger: under commandSurvival
-- both take 5 (before 2026-12 urgent hunger took 4, ordinary hunger 5).
local function urgentHunger(s) return s.commandSurvival and 5 or 4 end

-- Stone fruit to open at home. Without a precedence it stood outside every
-- chore she had begun and behind every search for berries: she starved
-- beside 1318 of them (E05).
local function homeFruit(s)
    local r=s.resources
    return r and r.kind=="stone_fruit" and (r.starving or r.larder) and r or nil
end

local function gearInputs(o,s)
    local p=o.target
    return table.concat({p.kind,p.item and p.item.GUID or 0,p.kit and p.kit.GUID or 0,
        s.stockVersion or "",s.packSlots or 0},"/")
end

-- Pursuit guards. A withdrawal from storage or a pick near a pursuer is
-- watched: a second approach within a minute gives the target up.
local function withdrawing(action)
    return action.action==ACTIONS.RUMMAGE and action.wickerStep and action.wickerStep:match("^WITHDRAW_") and "watch" or nil
end
local function picking(action)
    return (action.action==ACTIONS.PICK or action.action==ACTIONS.PICKUP) and "watch" or nil
end

-- A trade trip stays relevant while the exchange it started is open.
local function tradeRelevant(_,c,id)
    local trip=c.survivor.exchange
    return trip and (trip.id==id or trip.forGold and id=="gold_trade")
end

---------------------------------------------------------------- Guide
task("force_move",{precedence=8,momentum=false,stallExempt=true,guideTrip=true,
    guide=function(s) return s.moveOrder~=nil end})
local function orderSite(order) return "quill/"..order.id end
task("player_order",{precedence=7,command=true,momentum=false,guideTrip=true,
    harvest=function(order) return order and order.kind=="harvest" and not order.cancel end,
    guide=function(s) return not s.moveOrder and s.playerOrder~=nil end,
    queued=function(c) return c.survivor.playerOrder~=nil end,
    bind=function(entry)
        entry.subject=orderSite(entry.target)
        entry.binding={site=entry.subject}
    end,
    inputs=function(o,s,signal)
        local order=o.target
        if signal=="home_access" then
            return table.concat({order.id,order.cancel and "cancel" or "",s.shadeRevision or 0,TheWorld.state.phase},"/")
        end
        return table.concat({order.id,order.cancel and "cancel" or order.remaining or "",s.stockVersion or "",s.potAccess or "",
            s.packSlots or 0,TheWorld.state.phase},"/")
    end})
task("standby",{precedence=7,command=true,momentum=false,stallExempt=true,
    guide=function(s) return not (s.playerOrder or s.moveOrder or s.orderedCaveTrip) end,
    queued=function(c) return c.survivor.standby~=nil end})
-- Following the Guide holder: like stand-by, but the post walks with them.
task("follow",{precedence=7,command=true,momentum=false,stallExempt=true,
    guide=function(s) return not (s.playerOrder or s.moveOrder or s.orderedCaveTrip) end,
    queued=function(c) return c.survivor.follow~=nil end})
task("bulb_expedition",{proposalField="bulbGatePlan",
    surfaceClimateChecked=true,
    precedence=function(s) return s.orderedCaveTrip and 7 or 0 end,
    command=function(s) return s.orderedCaveTrip end,
    guide=function(s) return not s.moveOrder and s.orderedCaveTrip end,
    guideTrip=function(s) return s.orderedCaveTrip end,
    -- Once under way, the trip continues to the cave even while sheltering.
    shelterExempt=function(target) return target.tripActive end})

---------------------------------------------------------------- Danger
-- Every survive_<danger> option. Specific dangers add a member entry that
-- inherits these fields.
-- A committed combat step (a sleep read on an enraged boss) finishes before
-- a switch to another survive task cancels it.
local function committed(s) return s.combatCommitted end
-- A step out of danger that fails is followed by another at once. Among the
-- vines two failed steps each cost her four seconds' rest, and 115 of her 125
-- health (E05). Only a few dangers were spared that rest before.
task(FAMILY,{precedence=6,guide=true,stallExempt=true,retreating=true,retreatRetry=true,
    goal="danger cleared",dangerExempt=committed})
local function member(danger,spec)
    catalog[FAMILY..danger]=setmetatable(spec,{__index=catalog[FAMILY]})
end
member("ghost",{mode="ghost",goal=false})
member("pursuit",{rerouteOnNewAttacker=true})
member("hot",{pursuitGuard=withdrawing})
member("cold",{pursuitGuard=withdrawing})
member("dark",{pursuitGuard=picking})
task("giant_raid",{precedence=5,guide=true,stallExempt=true,retreating=true,retreatRetry=true,dangerExempt=committed,
    goal=function(_,c) if not c.s.raid then return "local warning ended and the raid area stayed clear" end end})
task("hound_shelter",{precedence=5,guide=true,stallExempt=true,retreating=true,interruptCause="hound warning"})
task("emergency_ration",{precedence=5,guide=true,urgent=true,
    dangerExempt=function(s) return s.crisisHunger end})
-- A fed pig turned werepig nearby: step out of its range before it targets her.
task("werepig_withdraw",{precedence=5,guide=true,urgent=true,stallExempt=true,individual=true})
task("retreat_recover",{precedence=3,guide=true,urgent=true,stallExempt=true,retreating=true,yieldsToOrder=true,
    goal=function(_,c)
        if not c.s.retreat and c.Retreat.BackAtCamp(c.house,c.home) then return "reached home after retreat" end
    end})

---------------------------------------------------------------- Needs
task("treat_injury",{urgent=true,guide=commandSurvival,
    precedence=function(s)
        if remedy(s,"treat_injury") then return 7.5 end
        return survivalPrecedence(s)
    end,
    goal=function(_,c)
        if c.actor.components.health:GetPercentWithPenalty()>.55 then return "health recovered above treatment threshold" end
    end})
task("self_meal",{urgent=true,momentum=false,guide=commandSurvival,
    precedence=function(s)
        if remedy(s,"self_meal") and (s.need=="hunger" or s.need=="health") then return 7.5 end
        if s.foodUrgent and s.need=="hunger" then return urgentHunger(s) end
        return survivalPrecedence(s)
    end,
    estimateFields=function(s) return {need=s.need} end,
    relevant=function(_,c) return c.s.need~=nil end,
    pursuitGuard=withdrawing,
    -- A confirmed shortage unlocks foraging: decide again next frame.
    wakeOnPark=function(signal,c)
        return signal=="meal_shortage" and c.home and not c.s.retreat and not c.s.forageChecked
    end})
-- A blind search can take the next step, but finding another empty
-- cell is not evidence of a meal and cannot abort a walk in progress.
local function deferredForage(t)
    return t and t.home and (t.nightReserve or t.kind=="explore" and not t.patch)
end
task("forage_supplies",{fieldSupply=true,urgent=function(o) return not deferredForage(o.target) end,guide=commandSurvival,siteWithFocus=true,
    optionFields=function(s)
        if s.forage and s.forage.pantryMeal and not (s.flingomatic or homeFruit(s)) then
            return {pantryMeal=true}
        end
    end,
    rankTier=function(o) return o.pantryMeal and 3.5 or o.tier end,
    precedence=function(s,o)
        local t=o.target
        if s.need=="hunger" and (deferredForage(t) or s.packMeal) then return homeFruit(s) and 0 or 3 end
        if remedy(s,"forage_supplies") and s.need=="hunger" then return 7.5 end
        if homeFruit(s) then return 0 end
        if t and t.nativeHarvest and s.foodUrgent and not s.thermalDeadline
            and s.untilDark and s.untilDark>(t.roundTrip or 0)+6 then return 5 end
        if t and t.reserveFish then return 3 end
        if s.foodUrgent and s.need=="hunger" then return urgentHunger(s) end
        if s.need=="hunger" then return survivalPrecedence(s) end
        return 0
    end,
    cutsIn=function(s,o) return o.target and o.target.reserveFish and s.need~="hunger" or false end,
    pursuitGuard=function(action)
        return (action.action==ACTIONS.PICK or action.action==ACTIONS.HARVEST) and "drop" or nil
    end})
task("recover_sanity",{urgent=true,
    precedence=function(s)
        local welcomeMeal=s.need=="hunger" and not s.foodUrgent and not s.playerOrder and s.sanityRecovery
        return (s.need=="sanity" or s.healParked and not s.playerOrder and s.sanityRecovery or welcomeMeal) and survivalPrecedence(s) or 0
    end,
    goal=function(_,c) if c.Survival.SanityRecovered(c.actor,c.house) then return "sanity restored" end end})
local function needsCover(s)
    return s.tripTorch or s.holdNightLight or s.holdShelter or s.localExposure
        or s.untilDark and s.untilDark<=8 and (s.lightSeconds or 0)<8
end
task("prepare_survival",{shelterExempt=true,tripGearForAll=true,survivalSupplies=true,
    optionFields=function(s) return {preparation=s.preparation} end,
    precedence=function(s,o)
        if s.hearthDeadline or s.thermalDeadline and not (s.treatment and s.treatment.atHand) then return 5 end
        if o.preparation=="day_torch" or needsCover(s) then return 3 end
        -- Taking off a lamp in daylight or gear she does not need is one
        -- quick step at the next step boundary.
        -- The raid timer already limits this offer to a reachable
        -- daytime loadout. Use the next free boundary, not a combat
        -- interrupt, before routine picking can send her away again.
        if o.preparation=="stow" or o.preparation=="raid_gear" and not (s.need or s.retreat
            or s.playerOrder or s.bulbExpedition and s.bulbExpedition.tripActive) then return 3 end
        return 0
    end,
    guide=function(s)
        return s.requiredLight or s.requiredClimate or s.thermalDeadline or s.holdNightLight or s.localExposure
    end,
    cutsIn=function(s,o)
        return o.preparation=="provision" or o.preparation=="raid_gear" or o.preparation=="stow"
            and not (s.requiredLight or s.requiredClimate or needsCover(s))
    end,
    urgent=function(o) return not (o.preparation=="provision" or o.preparation=="raid_gear" or o.preparation=="stow") end,
    -- Light or climate gear for the committed chore's trip.
    prerequisite=function(s) return s.requiredLight or s.requiredClimate end,
    estimateFields=function(s) return {preparation=s.preparation} end,
    goal=function(_,c)
        if not c.byID.prepare_survival and not c.s.retreat then return "supplies and exposure rechecked" end
    end,
    pursuitGuard=function(action) return withdrawing(action) or picking(action) end,
    -- Grass and twigs for a torch are not worth a second approach.
    pursuitDrop=function(action)
        return action.wickerStep=="WITHDRAW_cutgrass" or action.wickerStep=="WITHDRAW_twigs"
    end})
task("season_gear",{urgent=true,inputs=gearInputs,
    -- In a sandstorm or moon storm, goggles first: she is half blind and slow.
    precedence=function(_,o)
        if o.target and o.target.goal=="storm" then return o.target.kind=="equip" and 4 or 3 end
        return 0
    end})
task("repair_gear",{cutsIn=true,inputs=gearInputs,
    -- A spare for the next cycle waits for the current action to finish.
    precedence=function(s,o)
        local t=o.target
        if t and t.summerStone and not s.foodUrgent and not s.hearthDeadline and not s.thermalDeadline
            and not s.holdShelter and not s.playerOrder and not s.moveOrder then
            return (t.kind=="sew" or not t.packKit and (t.distance or math.huge)<=10) and 4 or 3
        end
        return 0
    end})
task("prepare_walking_cane",{inputs=gearInputs})
task("pack_rations",{momentum=false,
    guide=function(s,o)
        local trip=o.target and o.target.trip
        return trip and (trip.id=="player_order" or trip.id=="bulb_expedition" and s.orderedCaveTrip)
    end,
    -- Food for the committed chore's own trip.
    prerequisite=function(_,o,held) return o.target.trip.id==held.id end,
    onTake=function(record,o) record.tripGoal=o.target.trip.id end,
    goal=function(task,c)
        if not c.byID.pack_rations and c.byID[task.tripGoal or ""] then return "food for the trip and return is ready" end
    end})
-- With her pack off for the spiky bushes she finishes them, and then puts it on,
-- before she fetches supplies: with half her pockets on the ground she took the
-- same flint out and put it back for a minute (SV1). Failing light comes first.
local function packOff(s)
    return (s.holdNightLight or s.holdShelter or s.localExposure or s.untilDark and s.untilDark<=8) and 3 or 3.5
end
task("equip_backpack",{momentum=false,
    precedence=function(s,o) return o.target and o.target.mine and packOff(s) or 0 end,
    cutsIn=function(_,o) return o.target and o.target.mine or false end})
-- A dry machine or one off beside a fire goes ahead of the chore she is on.
task("flingomatic",{proposalField="flingomaticPlan",
    precedence=function(_,o)
        local row=o.target
        -- Smoke can ignite in five seconds. Finish a nearby rescue ahead
        -- of a warning (5), but yield to a real pursuit (6).
        return row and row.urgent and (row.kind=="fuel" and 4 or row.closeSmoke and 5.5 or 5) or 0
    end})

---------------------------------------------------------------- Home
task("farm",{proposalField="fieldPlan",harvest=true,garden=true,
    -- A field round can include several native tasks and a trip to the pond.
    -- Keep other chores in the list in case no action in this round can start.
    rankTier=function(o) return o.target and o.target.continuing and 2.5 or o.tier end,
    -- A ripe crop at home is food. While hungry, picking it ranks with foraging.
    precedence=function(s,o)
        if s.need=="hunger" and o.target and o.target.action=="harvest" then return s.foodUrgent and 4 or 3 end
        return 0
    end,
    bind=function(entry)
        if entry.target.plot then
            entry.subject=entry.target.round or entry.target.plot
            entry.binding={site=entry.target.plot,round=entry.subject}
        elseif entry.target.entity then
            local v=entry.target.entity
            entry.subject="giant/"..v.GUID
            entry.binding={guid=v.GUID,prefab=v.prefab,group="giant"}
        end
    end,
    historyFocus=function(plan)
        if plan.round then return true,"field/"..plan.round end
        if plan.plot then return true,"plot/"..plan.plot end
    end,
    goalWhenReplaced=true,
    goal=function(task,c)
        local s,home,field=c.s,c.home,task.binding
        if not s.retreat and not s.hounds and home and task.start.homeX==home.x and task.start.homeZ==home.z
            and field and field.site and (field.round or field.site)==c.house.farmSubject
            and c.house.farmStatus=="clear" then return "no further work needed in this field now" end
    end,
    relevant=function(_,c) if c.house.farmStatus=="blocked" then return true end end,
    -- Waiting on a blocked plot never holds the worker: other chores (ripe
    -- crops, storing the harvest) run meanwhile and the field resumes when
    -- its inputs return.
    absent=function(_,c)
        if c.house.farmStatus=="blocked" then
            return {reason="plot still needs care but supplies or target are unavailable",delay=3,
                signal="farm_inputs",key=c.signature(nil,c.s,"farm_inputs",c.house)}
        end
    end,
    -- Likewise a field waiting for its pond, rain or growth.
    releaseOnPark=true})
task("fertilize_field",{proposalField="fieldPlan",precedence=function(s)
    return s.field and s.field.action=="fertilize" and 0 or -1 end})
task("fertilize_transplant",{proposalField="transplantFeedPlan",cutsIn=true,
    precedence=function(s,o)
        if betweenFieldSteps(s) or o.target and o.target.held and not s.foodUrgent then return 3 end
        return o.target and o.target.wildfire and 0 or -1
    end})
task("harvest",{fieldSupply=true,proposalField="ripePlan",harvest=true,individual=true,farmScanYields=true,
    garden=function(target) return target and target.staple end,
    precedence=function(s,o) return s.thornBatch and packOff(s) or betweenFieldSteps(s) and not fieldFirst(s,o) and 3 or 0 end,
    cutsIn=function(s,o) return not (s.need=="hunger" and o.target and o.target.food) end})
task("tend",{proposalField="plantPlan",individual=true,whileAccessBlocked=true})
task("gather",{fieldSupply=true,proposalField="lootPlan",individual=true,farmScanYields=true,whileAccessBlocked=true})
task("tidy_ground",{proposalField="litterPlan",whileAccessBlocked=true})
-- The fresh harvest goes into cold storage between field steps; it never
-- interrupts a chore that is using food (cooking, a meal, a pie).
task("store",{proposalField="deliveryPlan",cutsIn=true,retargets=true,transferCompletes=true,
    precedence=function(s,o)
        if mineralTrip(s) and not s.spaceNeeded then
            -- A full pack can still add to the stack she just mined.
            -- Both the scout and miner recheck canReceive before offering.
            local item=o.target and o.target.item
            local product=s.settlePlan and s.settlePlan.material or s.explore and s.explore.material
            if not s.full or item and item.prefab==product then return 0 end
        end
        if o.target and o.target.clearPack and not s.foodUrgent and not s.hounds
            and (s.full or s.spaceNeeded or not (type(s.field)=="table" and s.field.deadlineDue)) then return 3 end
        if o.target and o.target.haulNow and not s.foodUrgent
            and not (type(s.field)=="table" and s.field.deadlineDue)
            and (not s.chore or s.chore.id=="farm") then return 3 end
        return 0
    end,
    guide=function(_,o) return o.tier>=3 and o.target and o.target.makesRoom end,
    -- Making room for the committed chore's haul.
    prerequisite=function(_,o) return o.tier>=3 and o.target and o.target.makesRoom end})
task("food_storage",{tripSupplies=false})
task("feed_beefalo",{proposalField="feedPlan",individual=true,relevant=function(_,c) return c.s.cow~=nil end})
task("care_beefalo",{proposalField="carePlan",individual=true,
    guide=function(_,o) return o.target and o.target.mounted end})
task("close_pen",{proposalField="gatePlan",relevant=function(_,c) return c.house.openGate~=nil end})
task("recover_pot",{proposalField="partialPotPlan",individual=true})
task("burn_corpse",{urgent=true,momentum=false,precedence=function() return 6 end,
    relevant=function(_,c) return c.s.corpse~=nil end})
task("storm_cover",{momentum=false,stallExempt=true,
    precedence=function(s,o)
        if not o.target or o.target.kind~="leave" or s.raid or s.retreat or s.hounds
            or s.playerOrder or s.moveOrder or s.flingomatic and s.flingomatic.urgent
            or require("wicker_lightning").Emergency(s) then return 0 end
        return 5.5
    end,
    relevant=function(_,c) return c.s.storm~=nil and c.s.storm.kind~=nil end})
task("recover_stolen",{proposalField="stolenPlan",individual=true,momentum=false})
-- Between field steps the ripe harvest normally precedes other chores.
-- Let preserving the previous harvest compete on its actual score.
local function preserve(s,o)
    return s.foodAtRisk and (o.id=="cook_ahead" or not s.cookAhead)
        and betweenFieldSteps(s) and 3 or 0
end
task("collect_dishes",{momentum=false,precedence=preserve})
task("cook_ahead",{momentum=false,precedence=preserve})
task("spider_hunt",{trackWorkApproach=true,
    goal=function(_,c)
        if not c.s.spiderHunt then return "food hunt no longer offered" end
    end})
-- Completion comes from the worker's matching build receipt. A hidden
-- plan can mean no supplies or an order taking priority.
task("craft_goal",{})
task("dragonpie",{
    relevant=function(_,c) return c.s.piePending end,
    absent=function(_,c)
        if c.s.piePending then
            return {reason="waiting for dragonpie or access to its pot",delay=3,signal="dragonpie_pot",key=c.s.potAccess}
        end
    end,
    transferCompletes=function(o) return o.target.kind=="deliver" end})
-- A bare tree edge should not turn a safe return into a low-priority
-- walk one tick after departure. The priority belongs to this step only.
task("return_home",{proposalField="homePlan",momentum=false,foodReserveExempt=true,
    precedence=function(s) return s.rainReturn and 3 or 0 end})
-- With the wood under half its mark a tree takes its turn between the beds and the
-- bushes. Behind them she reached the trees at dusk, every day (SV1).
local function woodBare(s,o)
    local t=o and o.target
    return t and t.woodShort and not s.need and not s.hearthDeadline and not mineralTrip(s) or false
end
task("resources",{fieldSupply=true,cutsIn=woodBare,precedence=function(s,o)
        if woodBare(s,o) then return 3 end
        local fruit=homeFruit(s)
        if not fruit then return 0 end
        -- Just ahead of a meal there is nothing to make from.
        if fruit.starving then return urgentHunger(s)+.5 end
        return s.need=="hunger" and survivalPrecedence(s) or 0
    end,
    trackWorkApproach=true,proposalField="resourcePlan",boundTarget=true,farmScanYields=true,siteWithFocus=true,
    bind=function(entry,c)
        local plan=entry.target
        entry.subject=c.Resources.Subject(plan)
        if plan.kind=="pasture" or plan.stockSite then entry.binding={site=entry.subject}
        else
            -- Resources groups several werepig actions under one animal.
            local group=entry.subject:match("^(.+)/%d+$")
            entry.binding={guid=plan.entity.GUID,prefab=plan.entity.prefab,group=group}
        end
    end,
    -- A stone-fruit session holds the worker only while it can act. Its
    -- paused record resumes when the next step is executable.
    releaseOnPark=function(record)
        return record.binding and record.binding.site and record.binding.site:match("^food/")
    end})
task("plow_field",{trackWorkApproach=true,
    goal=function(record)
        local step=record.last
        local p=step and step.trace
        if step and step.action=="PLOW_FIELD" and p and p.x and p.z
            and TheWorld.Map:GetTileAtPoint(p.x,0,p.z)==WORLD_TILES.FARMING_SOIL then
            return "farm tile opened"
        end
    end})
task("plant_trees",{trackWorkApproach=true,
    goal=function(record)
        local step=record.last
        if step and step.action=="PLANT_TREE" and step.trace and step.trace.x then return "tree planted" end
    end})
-- A crop round can span the entire morning. The same departure window
-- must cover retrieving a pick, surveying and walking to the deposit.
-- Hunger, fire, weather and other survival work keep precedence.
local function fieldTripPriority(s,o)
    local p=o.target
    return p and (p.early or surveying(p) or p==s.settlePlan and mineralTrip(s)) and 2.5 or 0
end
task("settle_base",{trackWorkApproach=true,precedence=fieldTripPriority})
task("explore_frontier",{trackWorkApproach=true,
    precedence=fieldTripPriority,
    goal=function(_,c)
        if not c.s.explore then return "frontier reached or no longer wanted" end
    end})
-- E11: one step of the current mission node (robot/steps).
task("mission_step",{trackWorkApproach=true,
    goal=function(_,c)
        if not c.s.missionStep then return "mission step settled or waiting" end
    end})
task("timber_cleanup",{trackWorkApproach=true,proposalField="timberPlan",
    goal=function(_,c)
        if not c.s.timber and not next(c.survivor.timberSites or {}) then return "grove cleared" end
    end})
task("harvest_book",{harvest=true,
    bind=function(entry)
        entry.subject="book_harvest/"..entry.target.id
        entry.binding={site=entry.subject}
    end,
    goal=function(_,c)
        if not c.survivor.bookHarvest then return "book harvest rechecked against stock and ripe targets" end
    end,
    relevant=function(_,c) return c.survivor.bookHarvest~=nil end,
    absent=function(_,c)
        if c.survivor.bookHarvest and not c.s.retreat then
            return {reason="book-grown supplies are pending access or pack space",delay=3,signal="book_stock",key=c.s.stockVersion}
        end
    end})
task("read_book",{proposalField="bookPlan",momentum=false,
    precedence=function(_,o)
        local t=o.target
        return t and t.entity and t.entity.prefab=="book_fire" and t.point and 3 or 0
    end,
    relevant=function(_,c) return c.survivor.reading~=nil end,
    historyFocus=function(plan,cell)
        if plan.name and plan.point then return true,plan.name.."/"..cell(plan.point.x,plan.point.z) end
    end,
    inputs=function(o,s,signal)
        if signal then return nil end
        local b=o.target or {}
        local t=b.entity
        return table.concat({b.phase or "read",b.bookName or t and t.prefab or "",t and t.GUID or 0,
            s.stockVersion or "",s.packSlots or 0}, "/")
    end})

---------------------------------------------------------------- Trips
task("bird_trade",{proposalField="exchangePlan",trade=true,precedence=function(_,o) return o.target and o.target.forFood and 4 or 0 end,
    relevant=tradeRelevant})
task("gold_trade",{proposalField="exchangePlan",trade=true,routeEstimate=true,relevant=tradeRelevant,
    historyFocus=function(plan) if plan.lane then return true,plan.lane.key end end})
task("scout_pig_king",{proposalField="exchangePlan",optionalRations=true})

---------------------------------------------------------------- Lookup
function Tasks.Get(id)
    return id and (catalog[id] or id:sub(1,#FAMILY)==FAMILY and catalog[FAMILY]) or nil
end

function Tasks.IDs()
    local ids={}
    for id in pairs(catalog) do ids[#ids+1]=id end
    table.sort(ids)
    return ids
end

local function field(id,name)
    local t=Tasks.Get(id)
    return t and t[name]
end

function Tasks.Authority(owner,cave)
    local o=owner.playerOrder
    if owner.moveOrder then return "force_move",owner.moveOrder end
    if o then return "player_order",o end
    cave=cave or owner.orderedCaveTrip
    if cave then return "bulb_expedition",cave end
    if owner.standby then return "standby",owner.standby end
    if owner.follow then return "follow",owner.follow end
end
function Tasks.MatchesOrder(record,order)
    return order and record and record.id=="player_order" and record.binding and record.binding.site==orderSite(order)
end

function Tasks.Harvest(record,order)
    return value(field(record.id,"harvest"),Tasks.MatchesOrder(record,order) and order or nil)
end

function Tasks.Precedence(s,o)
    local v=field(o.id,"precedence")
    if v==nil then return 0 end
    return value(v,s,o)
end

function Tasks.Command(s,o) return value(field(o.id,"command"),s,o) or false end
function Tasks.DuringGuide(s,o) return value(field(o.id,"guide"),s,o) or false end
function Tasks.CutsIn(s,o) return value(field(o.id,"cutsIn"),s,o) or false end
function Tasks.Urgent(o) return value(field(o.id,"urgent"),o) or false end
function Tasks.Momentum(id) return field(id,"momentum")~=false end
function Tasks.Individual(id) return field(id,"individual")==true end
function Tasks.BoundTarget(id) return Tasks.Individual(id) or field(id,"boundTarget")==true end
function Tasks.StallExempt(id) return field(id,"stallExempt")==true end
function Tasks.Proposal(s,id) return s[field(id,"proposalField")] end
function Tasks.Flag(id,name) return field(id,name)==true end

-- Use the same night reserve before spending a lamp and before walking.
-- A supply errand can have survival provenance yet still be routine.
function Tasks.ReserveLight(s,task)
    return s and s.needsCover and not s.playerOrder and task and task.tier<4 and (task.priority or 0)<4
end

-- Work sourced by the current mission stage (E02) ranks above ordinary
-- chores (tiers 1-2) and below survival needs, danger and the Guide (3+).
local MISSION_TIER=2.5
function Tasks.RankTier(o)
    local v=field(o.id,"rankTier")
    local tier=o.tier
    if v~=nil then tier=value(v,o) end
    if o.origin and o.origin.source=="mission" and (tier or 0)<MISSION_TIER then return MISSION_TIER end
    return tier
end

function Tasks.Prerequisite(s,o,held)
    local v=field(o.id,"prerequisite")
    return v~=nil and value(v,s,o,held) or false
end

function Tasks.ShelterExempt(id,target) return value(field(id,"shelterExempt"),target) or false end
function Tasks.TripSupplies(id) return field(id,"tripSupplies")~=false end
function Tasks.Garden(id,target) return value(field(id,"garden"),target) or false end
function Tasks.GuideTrip(id,s) return value(field(id,"guideTrip"),s) or false end

function Tasks.OptionFields(id,s)
    local v=field(id,"optionFields")
    return v and v(s) or nil
end

function Tasks.InterruptCause(o) return field(o.id,"interruptCause") or o.reason end

-- Sets entry.subject/binding. Returns true when the entry is bound.
function Tasks.Bind(entry,c)
    local bind=field(entry.id,"bind")
    if bind then bind(entry,c) return true end
    if Tasks.Individual(entry.id) and entry.target then
        local v=entry.target.entity
        entry.subject=v.GUID
        entry.binding={guid=v.GUID,prefab=v.prefab}
        return true
    end
    return false
end

function Tasks.EstimateFields(id,s)
    local v=field(id,"estimateFields")
    return v and v(s) or nil
end

function Tasks.HistoryFocus(id,plan,cell)
    local v=field(id,"historyFocus")
    if not v then return false end
    return v(plan,cell)
end

-- Reason text when the task's goal is observed.
function Tasks.Goal(id,task,c,replaced)
    local t=Tasks.Get(id)
    if not t or not t.goal then return nil end
    if replaced and not t.goalWhenReplaced then return nil end
    return value(t.goal,task,c,id) or nil
end

-- Whether a record not offered this pass stays relevant.
function Tasks.Relevant(id,record,c)
    local t=Tasks.Get(id)
    if t and t.queued then return t.queued(c) end
    if c.s.retreat and not (t and t.retreating) then return true end
    if record==c.s.chore and c.s.choreObserved then return true end
    if t and t.relevant then return t.relevant(record,c,id) end
end

function Tasks.Absent(id,record,c)
    local v=field(id,"absent")
    return v and v(record,c) or nil
end

function Tasks.ReleaseOnPark(id,record)
    return value(field(id,"releaseOnPark"),record) or false
end

function Tasks.WakeOnPark(id,signal,c)
    local v=field(id,"wakeOnPark")
    return v and v(signal,c) or false
end

function Tasks.OnTake(record,o)
    local v=field(o.id,"onTake")
    if v then v(record,o) end
end

function Tasks.TransferCompletes(o) return value(field(o.id,"transferCompletes"),o) or false end
function Tasks.DangerExempt(id,s) return value(field(id,"dangerExempt"),s) or false end
function Tasks.PursuitGuard(id,action) return value(field(id,"pursuitGuard"),action) end
function Tasks.PursuitDrop(id,action) return value(field(id,"pursuitDrop"),action) or false end
function Tasks.Mode(id) return field(id,"mode") end

-- nil when the task has no signature of its own.
function Tasks.Inputs(o,s,signal)
    local v=o and field(o.id,"inputs")
    if not v then return nil end
    return v(o,s,signal)
end

return Tasks
