local Autonomy=require("wicker_autonomy")
-- Worker catalog: the execution facts of every scheduled task, one entry per
-- task. Policy facts (precedence, Guide admission, interruption, wake
-- signatures) live in robot/tasks under the same IDs.
--
-- Fields:
--   run(h,option,s)   start or continue the task; returns the worker result
--   completedBy       a confirmed native action ID that completes the task
--   achieved(action,label,native,binding,context,resourceKind)
--                     whether a confirmed native step completes the task
-- A task with neither completedBy nor achieved completes only through its
-- worker's own result or the planner's observed goal.
local Survival = require("wicker_survival")
local Response = require("wicker_combat_response")
local Defense = require("wicker_raid_response")
local Retreat = require("wicker_retreat")
local Meals = require("wicker_meals")
local Rations = require("wicker_rations")
local Feed = require("wicker_beefalo_feed")
local Trade = require("wicker_trade")
local Books = require("wicker_books")
local BookHarvest = require("wicker_book_harvest")
local Resources = require("wicker_resources")
local BulbExpedition=require("wicker_bulb_expedition")
local Farm = require("wicker_farm")
local Dragonpie = require("wicker_dragonpie")
local Water = require("wicker_farm_water")
local Repair = require("wicker_gear_repair")
local Cane = require("wicker_walking_cane")
local SeasonGear = require("wicker_season_gear")
local Hunger=require("robot/homeostasis").Hunger

local Dispatch={}
local workers={}
local FAMILY="survive_"

local function def(id,spec) workers[id]=spec end

---------------------------------------------------------------- Shared runners
-- Any survive_<danger> without its own entry.
local function emergency(h,_,s)
    -- Whichever step answers, once frozen she warms through. Soaked at home the
    -- fire step answered first and this was never set: up to half a degree,
    -- back to the pot, below zero again, for two minutes and 47 health (SV1).
    if s.danger=="cold" and s.home and not s.raid and Survival.UseFuel then h.rewarming=true end
    local warmth=s.danger=="cold" and Survival.FieldWarmth(h,s.home,s.raid)
    if warmth then return warmth end
    local acted,reason,delay,signal=Survival.Emergency(h,s.danger,s.threat,s.home)
    if acted or signal and signal~="dark_light" then return acted,reason,delay,signal end
    local bookAction,bookReason,bookDelay,bookSignal=Books.Emergency(h,s)
    if bookAction or bookSignal then return bookAction,bookReason,bookDelay,bookSignal end
    return false,reason,delay,signal
end

local function raid(h,option,s)
    local actor=h.actor
    -- Body heat comes before every way of fighting it. The home defence has its
    -- own road to the duel and fought on from 20 degrees down to 8 (E05).
    local boss=s.raid.boss
    if boss and boss:IsValid() and Response.ColdBreak(actor,boss) then
        local left,because,pause,wake=Response.Shake(h,boss)
        if left or wake then return left,because,pause,wake end
    end
    if not s.danger and (Defense.AfterFight(h,s.raid) or Survival.RaidKit(h,s.raid) or Survival.RaidGoggles(h,s.raid)) then return true end
    if Survival.RaidLight(h,s.raid) then return true end
    if not s.danger and (Survival.PackRaidTorch(h,s.raid) or require("wicker_medicine").PackForRaid(h,s.raid)) then return true end
    if not s.danger or s.danger=="pursuit" and s.threat==s.raid.boss then
        local acted,why,delay,signal=Defense.Draw(h,s.raid)
        if acted or signal then return acted,why,delay,signal end
    end
    if not s.danger and actor.components.hunger:GetPercent()<Hunger.LOW and
        (not s.raid.boss or not s.raid.boss:IsValid() or not actor:IsNear(s.raid.boss,20))
        and Meals.EatCarriedInDanger(h) then return true end
    -- Spend slots on the actual campfire before optional loose kindling.
    if not s.danger and (Defense.Prepare(h,s.raid) or Survival.RaidFuel(h,s.raid)) then return true end
    if s.raid.tarry and not s.danger and Meals.BeforeRaid(h,s.raid) then return true end
    if s.raid.tarry and not s.danger and actor.components.temperature then
        local moved,resting,source=require("wicker_climate").SeekSource(h,s.home,"cold",function()
            return actor.components.temperature:GetCurrent()<60
        end,require("wicker_fire_fuel").UseFuel)
        if moved then return true end
        if resting and require("wicker_raid").Warming(h,s.raid,source) then
            return false,"warming up before the giant comes",1,"retreat"
        end
    end
    if not s.danger and Defense.Illuminate(h,s.raid) then return true end
    if not s.danger and s.raid.choice=="solo" and s.raid.kind=="deerclops" then
        local acted,why,delay,signal=Survival.RaidPost(h,s.raid)
        if acted or signal then return acted,why,delay,signal end
    end
    local warmth=not s.raid.site and s.danger~="pursuit" and Survival.FieldWarmth(h,s.home,s.raid)
    if warmth then return warmth end
    if not s.danger then
        if s.raid.choice=="follow" then return Defense.Join(h,s.raid) end
        if s.raid.choice=="solo" and s.raid.boss then
            local acted,why,delay,signal=Defense.Engage(h,s.raid)
            if acted or signal then return acted,why,delay,signal end
        end
    end
    -- A giant asleep at the hearth can outlast her travel food (E05).
    if not s.danger and option.id=="giant_raid" and require("wicker_raid_food").Work(h,s.raid) then return true end
    -- A profiled boss that hunts her (bearger, dragonfly) is a duel when her
    -- kit allows it: the duel declines on its own estimate, and a declined
    -- duel falls through to the raid retreat below.
    if s.raid and s.raid.boss and require("wicker_treeguard").Is(s.raid.boss) and require("wicker_treeguard").Calm(h) then return true end
    do
        local acted,why,delay,signal=Response.QueenLead(h)
        if acted or signal then return acted,why,delay,signal end
        acted,why,delay,signal=Response.Beside(h)
        if acted or signal then return acted,why,delay,signal end
    end
    if option.id=="survive_pursuit" then
        local acted,why,delay,signal=Response.Boss(h,s.threat,s.raid.boss)
        if acted or signal then return acted,why,delay,signal end
    end
    local acted,why,delay,signal=Retreat.Work(h,s.raid,Survival.RaidSupplies)
    if not acted and option.id=="survive_pursuit" and s.threat~=s.raid.boss then
        return Survival.Emergency(h,"pursuit",s.threat,s.home)
    end
    return acted,why,delay,signal
end

local function retreat(h,_,s)
    if s.retreat and s.retreat.choice=="follow" then return Defense.Join(h,s.retreat) end
    local shelter=s.retreat and s.retreat.id=="hound_shelter" and s.retreat
    if s.retreat and (shelter or s.retreat.id=="retreat_recover") and not s.danger and not s.raid then
        local function safe()
            local a=h.actor
            local owner=TheWorld.components.wicker_survivor
            local target=a.components.combat.target
            return not (owner.playerOrder or owner.moveOrder or owner.follow or owner.standby)
                and (not target or not target:IsValid() or target.components.health and target.components.health:IsDead())
                and require("wicker_field_safety").SafePoint(a,a:GetPosition())
        end
        if Defense.PackWeapon(h,safe,shelter) then return true end
    end
    return Retreat.Work(h,s.retreat,Survival.RaidSupplies,Survival.ReturnGear)
end
local function trade(h,option,s) return Trade.Work(h,s,option.target) end
local function farm(h,_,s) return Farm.Work(h,s.home,s.field) end
local function resources(h,option,s) return Resources.Work(h,s,option.target) end
local function seasonGear(h,_,s) return SeasonGear.Work(h,s) end

---------------------------------------------------------------- Guide
def("force_move",{run=function(h) return require("wicker_player_orders").Move(h) end})
def("standby",{run=function(h) return require("wicker_player_orders").Standby(h) end})
def("follow",{run=function(h) return require("wicker_player_orders").Follow(h) end})
def("player_order",{run=function(h,option,s)
    if s.preparation=="day_torch" and not option.target.cancel and Survival.StowDayTorch(h) then return true end
    return require("wicker_player_orders").Work(h,s,option.target)
end})
def("bulb_expedition",{run=function(h,option,s) return BulbExpedition.Work(h,s,option.target) end})

---------------------------------------------------------------- Danger
def(FAMILY,{run=emergency})
def("survive_pond_animals",{run=function(h,_,s)
    local animal=s.threat
    return Response.Pond(h,animal,s.home,function() return Survival.RaidLight(h,s.raid) end,
        function() return Water.Intent(h,animal) end)
end})
def("survive_pursuit",{run=function(h,option,s)
    if Meals.EatDuringPursuit(h,s.threat) then return true end
    if require("wicker_commitment_live").Bound(s.threat) then
        local acted,why,delay,signal=Response.Committed(h)
        if acted or signal then return acted,why,delay,signal end
    end
    if s.raid then return raid(h,option,s) end
    return emergency(h,option,s)
end})
def("giant_raid",{run=raid})
def("hound_shelter",{run=retreat})
def("retreat_recover",{run=retreat})
def("werepig_withdraw",{completedBy="WALKTO",run=function(h,option) return Resources.Withdraw(h,option.target) end})
def("emergency_ration",{completedBy="EAT",run=function(h) return Meals.EatCarriedInDanger(h) end})

---------------------------------------------------------------- Needs
def("treat_injury",{run=function(h,option,s) return require("wicker_medicine").Work(h,s,option.target) end})
def("self_meal",{completedBy="EAT",run=function(h,_,s)
    if not s.home then return Meals.EatWithoutHome(h) end
    -- A trip between the fridge and pot is still part of the meal. In
    -- winter she ate the ice after every withdrawal before reaching the pot.
    local job=h.cookJob
    local cooking=job and job.intent=="hunger" and s.need=="hunger"
        and h.actor.components.hunger:GetPercent()>=Hunger.CRITICAL
        and s.homeDistance<=require("wicker_home_range").StorageRadius
    if s.holdShelter and cooking and job.fetched and not job.pots[1].done then
        return false,"keeping meal ingredients under cover",5,"meal_pot"
    end
    if s.holdShelter or not cooking and s.homeDistance>8 and not Meals.UseHomeMenu(h.actor,s.homeDistance) then
        if s.need=="hunger" and not s.foodUrgent and not s.holdShelter then
            local hunger=h.actor.components.hunger
            local acted=require("wicker_roasting").Work(h,"hunger",hunger.max-hunger.current)
            if acted then return acted end
        end
        if Rations.EatCarried(h) then return true end
    end
    return Meals.Work(h)
end})
def("forage_supplies",{run=function(h,option,s) return Survival.Forage(h,s,option.target) end,
    achieved=function(action,_,native)
        return native=="PICK" or native=="PICKUP" or native=="BUILD" and action.recipe=="torch"
    end})
def("recover_sanity",{run=function(h,option,s) return Survival.RecoverSanity(h,s,option.target) end})
def("prepare_survival",{run=function(h,_,s) return Survival.Prepare(h,s.home,s.requiredLight,s.requiredClimate) end})
def("season_gear",{run=seasonGear,achieved=function(_,label) return SeasonGear.Achieved(label) end})
def("repair_gear",{run=function(h,option,s) return Repair.Work(h,s.home,option.target) end,
    achieved=function(action,label) return label=="REPAIR_GEAR" and action.wickerEffect==true end})
def("prepare_walking_cane",{run=function(h,_,s) return Cane.Work(h,s) end,
    achieved=function(_,label) return label=="EQUIP_WALKING_CANE" end})
def("pack_rations",{run=function(h,option) return Rations.Work(h,option.target) end})
def("equip_backpack",{run=function(h,option) return require("wicker_backpack").Work(h,option.target) end,
    achieved=function(action,label)
        return (label=="WEAR_GROUND_BACKPACK" or label=="SWAP_BACKPACK") and action.wickerEffect or label=="EMPTY_OLD_BACKPACK"
            or label=="EQUIP_BACKPACK"
    end})
def("flingomatic",{run=function(h,option,s) return require("wicker_flingomatic").Work(h,s.home,option.target,Survival.UseFuel) end})

---------------------------------------------------------------- Home
def("farm",{run=farm,
    achieved=function(action,_,native,binding)
        if binding and binding.group=="giant" then return action.wickerWorkFinished or native=="PICKUP" end
        return false
    end})
def("fertilize_field",{run=farm})
def("fertilize_transplant",{run=resources})
def("harvest",{completedBy="PICK",run=function(h,option,s)
    local v=option.target.entity
    local product=option.target.product
    local function stillWanted()
        return v:HasTag("pickable") and (not product or h:canReceive(product))
            and (not product or not s.home or option.target.orchard or option.target.garden
            or s.need=="hunger" and option.target.food
            or (h:counts()[product] or 0)<BookHarvest.Goal(h,product))
    end
    local Thorns=require("wicker_thorns")
    local shade=option.target.frost
    if shade and shade:IsValid() then
        local Frost=require("wicker_frost_harvest")
        if Frost.Left(shade)<=0 then return Frost.Freeze(h,shade,v) end
        return Frost.Reap(h,shade,v,function() return stillWanted() and Frost.Left(shade)>1 end)
    end
    if Thorns.Sharp(v) then return Thorns.Work(h,v,stillWanted) end
    -- Bring fertilizer for plants this round leaves barren, once per
    -- round, so feeding them needs no second trip home.
    if s.home and (option.target.garden or option.target.orchard)
        and (not h.fertilizerFetchFailed or GetTime()-h.fertilizerFetchFailed>120) then
        local name,total=Resources.FertilizerToCarry(h,s)
        if name then
            if h:fetch(name,total,stillWanted) then return true end
            h.fertilizerFetchFailed=GetTime()
        end
    end
    return h:action(v,ACTIONS.PICK,nil,stillWanted)
end})
def("tend",{completedBy="INTERACT_WITH",run=function(h,option)
    local v=option.target.entity
    return h:action(v,ACTIONS.INTERACT_WITH,nil,function() return v:HasTag("tendable_farmplant") end,function() return Farm.Tended(h,v) end)
end})
def("gather",{completedBy="PICKUP",run=function(h,option,s)
    local v=option.target.entity
    local name=option.target.stockProduct
    return h:pickup(v,function()
        return require("wicker_materials").LocalDrop(h.actor,s.home,v) and (not name or not s.home
            or s.need=="hunger" and option.target.food or (h:counts()[name] or 0)<BookHarvest.Goal(h,name))
    end)
end})
def("tidy_ground",{run=function(h,option)
    local v=option.target.entity
    local Storage=require("wicker_inventory")
    -- Remember the kind, so the pickup is carried home like a harvest.
    h.tidiedLitter=h.tidiedLitter or {}
    h.tidiedLitter[v.prefab]=true
    return h:pickup(v,function()
        local item=v:IsValid() and v.components.inventoryitem
        return item and not item.owner and item.canbepickedup and (option.target.wildfire and require("wicker_garden").FertilizerSet[v.prefab]
            or Storage.Destination(h,v,1)~=nil)
    end)
end})
def("store",{completedBy="RUMMAGE",
    run=function(h,option) return h:deposit(option.target and option.target.tidy and "tidy" or nil) end})
def("food_storage",{run=function(h,option) return require("wicker_food_storage").Work(h,option.target) end})
def("feed_beefalo",{completedBy="GIVE",run=function(h,option) return Feed.Work(h,option.target.entity) end})
def("care_beefalo",{run=function(h,option,s) return require("wicker_beefalo_care").Work(h,s,option.target) end,
    achieved=function(action,label)
        return (label=="BRUSH_HOME_BEEFALO" or label=="FEED_BEEFALO_TRAINING_BITE") and action.wickerEffect==true
            or label=="DISMOUNT_HOME_BEEFALO" and action.wickerRideAdvanced==true
    end})
def("close_pen",{completedBy="ACTIVATE",run=function(h) return Feed.CloseGate(h) end})
def("recover_stolen",{achieved=function(action,label,native)
    return native=="PICKUP" or label=="RUMMAGE_BROKEN_CHEST" and action.wickerEffect==true
end,run=function(h,option) return require("wicker_stolen").Work(h,option.target) end})
def("burn_corpse",{run=function(h,option,s) return require("wicker_corpse_fire").Work(h,s,option.target) end,
    achieved=function(action,label) return label=="BURN_CORPSE" and action.wickerEffect==true end})
def("storm_cover",{run=function(h,option) return require("wicker_lightning").Shelter(h,option.target) end,
    achieved=function(_,label) return label=="ROD_COVER" end})
def("recover_pot",{run=function(h,option) return require("wicker_partial_pot").Work(h,option.target) end,
    achieved=function(action,label)
        return label=="RETURN_OWN_POT_INGREDIENTS" and action.wickerEffect==true and action.wickerPotReturned==true
    end})
def("collect_dishes",{completedBy="HARVEST",run=function(h) return require("wicker_cooking").CollectLeftovers(h) end})
def("cook_ahead",{achieved=function(_,label) return label=="COOK_AHEAD" end,
    run=function(h,_,s) return require("wicker_cooking").WorkAhead(h,s) end})
def("craft_goal",{achieved=function(action,_,native)
    local bill=action.wickerResourceBill
    return native=="BUILD" and action.wickerBuilt and bill and bill.product==action.wickerExpectedProduct
end,run=function(h,option) return require("wicker_craft_goal").Work(h,option.target) end})
def("spider_hunt",{run=function(h,option,s) return require("wicker_spider_hunt").Work(h,s,option.target) end})
def("dragonpie",{run=function(h,option,s) return Dragonpie.Work(h,s,option.target) end,
    achieved=function(action,label) return label=="STORE_DRAGONPIE" and action.wickerEffect==true end})
def("return_home",{completedBy="WALKTO",run=function(h,_,s) return h:homeward(s.home) end})
local resourceActions={PICK=true,PICKUP=true,FERTILIZE=true,ADVANCE_TREE_GROWTH=true,LIGHT=true}
def("resources",{run=resources,
    achieved=function(action,label,native,binding,context,resourceKind)
        if resourceKind=="pasture" or label=="REVISIT_DROP" then return false end
        -- Opening, collecting, picking and salting stone fruit form one
        -- session. It ends when the fresh observation offers no further step.
        local site=binding and binding.site
        if site and site:match("^crystal_ice/") then return label=="CHILL_CRYSTAL_ICE" and action.wickerEffect==true end
        if site and site:match("^food/") then
            return not require("wicker_stone_fruit").SessionContinues(binding,context and context.resources)
        end
        if label=="SALT_STONE_FRUIT" then return action.wickerEffect==true end
        if label=="PICK_SURFACE_LIGHTBULBS" then return false end
        if label=="CHILL_SURFACE_LIGHTBULBS" then return action.wickerBulbBatchDone==true end
        return resourceActions[native] or action.wickerWorkFinished or label=="HANG_DRYABLE" or label=="COLLECT_DRIED" or label=="COLLECT_HONEY" or
            (action.wickerEffect==true and (label=="HOUSE_CAPTURED_BIRD" or label=="PROCESS_CAPTURED_BIRD" or label=="PROCESS_LANDED_FISH")) or
            (action.wickerStep and action.wickerStep:match("^STORE_")~=nil)
    end})
def("plow_field",{run=function(h,option) return require("wicker_field_expand").Work(h,option.target) end})
def("plant_trees",{run=function(h,option) return require("wicker_woodlot").Work(h,option.target) end})
def("settle_base",{achieved=function(action,_,native)
    -- The kit and intermediates have their own build events.
    return native=="BUILD" and action.wickerBuilt and action.wickerPlacement
end,run=function(h,option) return require("wicker_settle").Work(h,option.target) end})
def("explore_frontier",{run=function(h,option,s) return require("wicker_explore").Work(h,option.target,s) end})
-- E11: a mission step ends on its own confirmed action; the walk to a
-- remembered place and the fetch from a store are approach steps.
def("mission_step",{run=function(h,option)
        if not Autonomy.Work then return false,"autonomous missions disabled" end
        return Autonomy.Work(h,option.target)
    end,
    achieved=function(action,label)
        return label~=nil and label:match("^STEP_")~=nil and label~="STEP_WALK" and action.wickerEffect==true
    end})
def("timber_cleanup",{run=function(h,option) return require("wicker_timber").Work(h,option.target) end})
def("harvest_book",{run=function(h,option,s) return BookHarvest.Work(h,s,option.target) end})
def("read_book",{run=function(h,option,s) return Books.Work(h,s,option.target) end,
    achieved=function(action,label) return label=="SHELVE_BOOK" and action.wickerEffect==true end})

---------------------------------------------------------------- Trips
def("bird_trade",{run=trade})
def("gold_trade",{run=trade})
def("scout_pig_king",{run=trade})

---------------------------------------------------------------- Lookup
function Dispatch.Get(id)
    return id and (workers[id] or id:sub(1,#FAMILY)==FAMILY and workers[FAMILY]) or nil
end

function Dispatch.IDs()
    local ids={}
    for id in pairs(workers) do ids[#ids+1]=id end
    table.sort(ids)
    return ids
end

function Dispatch.Run(h,option,s)
    local w=Dispatch.Get(option.id)
    if w and w.run then
        h.tradeMeal=Trade.Work
        return w.run(h,option,s)
    end
end

-- A confirmed native step does not always finish the enclosing task.
-- Fetching a tool or material is a preparation step for every task.
function Dispatch.Achieved(id,action,binding,context,resourceKind)
    local native=action.action.id
    local label=action.wickerStep
    if label=="GET_TOOL" or label=="PICK_UP_COMBAT_GEAR" or label=="PICK_UP_SPARE_GEAR"
        or label and (label:match("^GET_MATERIAL_") or label:match("^PICK_MATERIAL_")) then return false end
    local w=Dispatch.Get(id)
    if not w then return false end
    if w.achieved then return w.achieved(action,label,native,binding,context,resourceKind) end
    if w.completedBy then return w.completedBy==native end
    return false
end

return Dispatch
