-- Provenance is an admission requirement, never a score bonus. Worker
-- thresholds decide how to do a job only after there is a reason to do it.
local Goals={}
local function request(source,reason,untilDone,count,order)
    return {source=source,reason=reason,exit=untilDone,quantity=count or 1,order=order}
end
local function deficit(s,name)
    local target=math.max(s.targets and s.targets[name] or 0,s.reserves and s.reserves[name] or 0)
    local have=(s.counts or {})[name] or 0
    local stage=s.missionStage
    local mission=stage and stage.targets and stage.targets[name] or 0
    -- E05: raw materials for a Garden Digamajig while a field is wanted.
    local field=s.fieldExpansion and s.fieldExpansion.targets and s.fieldExpansion.targets[name] or 0
    -- E05 opening: raw materials for the next structure of the first base.
    local settle=s.settleTargets and s.settleTargets[name] or 0
    -- S2: the strategy agenda's materials plus the craft goal's on top.
    local agenda=(s.strategyTargets and s.strategyTargets[name] or 0)+(s.craftGoal and s.craftGoal.needs[name] or 0)
    return math.max(0,target-have),math.max(0,mission-have),math.max(0,field-have),math.max(0,settle-have),math.max(0,agenda-have)
end
-- The current mission stage's materials come first (E02): the mission
-- source ranks above chores and below the Guide and survival.
function Goals.Stock(s,name)
    local gap,mission,field,settle,agenda=deficit(s,name)
    if mission>0 then
        return request("mission","stage "..tostring(s.missionStage.node).." needs "..name,"stage materials met",math.max(gap,mission))
    end
    if gap>0 then return request("local","requested "..name,"stock target met",gap) end
    local plan=s.resourcePlanFacts
    local planned=plan and plan.due[name]
    if planned then
        local stock=plan.available[name] or -(s.reserves and s.reserves[name] or 0)
        if planned>stock then
            return request("local","committed work needs "..name,"bills covered or cancelled",planned-stock)
        end
    end
    if settle>0 then return request("local","the new base needs "..name,"base materials met",settle) end
    if agenda>0 then return request("local","the agenda needs "..name,"agenda materials met",agenda) end
    if field>0 then return request("local","a new farm tile needs "..name,"plow materials met",field) end
end
local Tasks=require("robot/tasks")
Goals.Authority=Tasks.Authority
local function controlKey(id,order)
    if type(order)~="table" then return order end
    if id=="player_order" then return order.id end
    return table.concat({id,tostring(order.user),tostring(order.x),tostring(order.z),tostring(order.defend)},"/")
end
function Goals.Scope(owner,cave)
    local id,order=Goals.Authority(owner,cave)
    local c=owner.commitment
    local scope=id and id.."/"..tostring(controlKey(id,order))..(type(order)=="table" and order.cancel and "/cancel" or "") or "free"
    -- Opening, advancing or closing a boss commitment replans, and so
    -- does a new mission stage.
    local m=owner.missionStage
    if m and m.status=="active" then scope="mission/"..tostring(m.focus or m.node).."/"..scope end
    return c and "commit/"..tostring(c.key).."/"..tostring(c.stage).."/"..scope or scope
end
function Goals.Fast(owner,cave,task)
    local id,target=Goals.Authority(owner,cave)
    if not id then return not (task and task.origin and task.origin.source=="guide") end
    if not task or task.id~=id then return false end
    if id=="player_order" then return not target.cancel and Tasks.MatchesOrder(task,target) end
    return task.origin and task.origin.order==controlKey(id,target)
end

local danger={emergency_ration=true,werepig_withdraw=true,giant_raid=true,hound_shelter=true,retreat_recover=true}
local needs={self_meal=true,prepare_survival=true,season_gear=true,repair_gear=true,treat_injury=true,
    recover_sanity=true,forage_supplies=true,pack_rations=true,flingomatic=true}
local localJobs={
    close_pen="gate closed",feed_beefalo="animal fed",care_beefalo="training step settled",
    farm="plot serviced",tend="plant tended",fertilize_field="soil deficit resolved",
    fertilize_transplant="plant restored",recover_pot="pot cleared",collect_dishes="cooked dish collected",cook_ahead="dish started for the ice box",
    food_storage="food preserved",store="cargo deposited",return_home="within home range",
    recover_stolen="item restored",burn_corpse="corpse burned",storm_cover="under the rod",equip_backpack="pack equipped",timber_cleanup="site cleared",
    plow_field="farm tile opened",plant_trees="tree planted",explore_frontier="new ground seen",settle_base="base structure placed",
    harvest_book="book-grown crop collected",tidy_ground="home drop stowed",
    dragonpie="harvest processed",prepare_walking_cane="free hand equipped",spider_hunt="hunting supplies collected",craft_goal="goal item made",
}
local observed={close_pen="pen",feed_beefalo="cow",care_beefalo="beefaloCare",farm="field",
    tend="plant",fertilize_field="field",fertilize_transplant="transplantFeed",recover_pot="partialPot",
    collect_dishes="kitchen",cook_ahead="cookAhead",food_storage="foodStorage",store="surplus",recover_stolen="stolen",burn_corpse="corpse",storm_cover="storm",
    equip_backpack="backpack",timber_cleanup="timber",plow_field="fieldExpansionPlan",plant_trees="woodlotPlan",settle_base="settlePlan",explore_frontier="explore",harvest_book="bookHarvest",tidy_ground="litter",
    dragonpie="dragonpie",prepare_walking_cane="walkingCane",spider_hunt="spiderHunt",craft_goal="craftGoalPlan"}
local material={resume_drop=true,CHOP=true,MINE=true,DIG=true,light=true,pick=true,pickup=true}
-- A forecast may serve only a deficit it actually covers. A nearby
-- unrelated field or inventory target never grants permission to read.
function Goals.Growth(s,forecast)
    local products={}
    for product,n in pairs(forecast.expected or {}) do
        if n>0 then products[#products+1]=product end
    end
    table.sort(products)
    for _,product in ipairs(products) do
        local stock=Goals.Stock(s,product)
        if stock then return stock end
    end
    if s.need=="hunger" then
        local food=require("cooking").ingredients
        for _,product in ipairs(products) do
            local tags=food[product] and food[product].tags
            if tags and (tags.fruit or tags.veggie) then
                return request("survival","grow food for hunger","edible crop available")
            end
        end
    end
    local bed=type(s.field)=="table" and s.field.tile
    for _,target in ipairs(forecast.targets or {}) do
        if bed and bed.x and target.x and math.abs(target.x-bed.x)<2 and math.abs(target.z-bed.z)<2
            and target.prefab:match("^farm_plant_") and (forecast.expected[target.product] or 0)>0 then
            return request("local","crop on the active plot","reinspect the same plot")
        end
    end
end

function Goals.For(s,id,t,reason)
    local o=s.playerOrder
    if id=="player_order" and o then
        return request("guide",o.cancel and "cancel" or o.kind,"worker receipt",o.remaining,o.id)
    end
    if id=="force_move" or id=="standby" or id=="follow" or id=="bulb_expedition" and s.orderedCaveTrip then
        local current,control=Goals.Authority(s)
        if current==id then return request("guide",id,"control changed or settled",1,controlKey(id,control)) end
        return
    end
    if id=="pack_rations" and t and t.trip and Tasks.GuideTrip(t.trip.id,s)
        or id=="prepare_survival" and (s.requiredLight or s.requiredClimate) then
        local current,control=Goals.Authority(s)
        if current then return request("guide",reason,"trip supplied",1,controlKey(current,control)) end
    end
    if danger[id] or id:sub(1,8)=="survive_" then return request("safety",reason,"danger clear") end
    if needs[id] then return request("survival",reason,"need cleared") end
    -- E11: a step of the current mission node, with the mission source.
    if id=="mission_step" then
        return s.missionStep and request("mission",reason,"step criterion met") or nil
    end
    if localJobs[id] then
        if observed[id] and s[observed[id]] or id=="return_home" and s.home and (s.homeDistance or 0)>8
            or id=="fertilize_transplant" and t and t.kind=="feed_transplant" then
            return request("local",reason,localJobs[id])
        end
        return
    end
    t=t or {}
    if id=="bird_trade" or id=="gold_trade" or id=="scout_pig_king" then
        if t.forFood and s.need then return request("survival",s.need,"meal available") end
        if s.tradeActive or t.stage=="return" or t.stage=="collect" then return request("local","settle trade","payout reconciled") end
        return Goals.Stock(s,"goldnugget") or id=="bird_trade" and Goals.Stock(s,"bird_egg")
    end
    if id=="bulb_expedition" then
        if t.tripActive then return request("local","return cargo","home delivery") end
        if t.draft and t.draft.lighting then return request("survival","light","refill stock restored",t.draft.goal) end
        -- E11: a round trip a mission travel step asked for.
        if t.draft and t.draft.mission then return request("mission",reason,"cave trip returned") end
        return Goals.Stock(s,"lightbulb") or s.requiredLight and request("survival","light","fuel available")
    end
    if id=="resources" then
        if t.kind=="store" or t.kind=="pen_exit" or t.kind=="withdraw" or t.following or t.observeHere or s.resourceTrip then
            return request("local",reason,"trip or transfer settled")
        end
        if t.kind=="light_fuel" and (s.prepare or s.hearthDeadline) then return request("survival",reason,"light restored") end
        if t.kind=="werepig_loot" and t.receipt then return request("local",reason,"credited loot recovered") end
        if t.kind=="werepig_hunt" then
            return Goals.Stock(s,"pigskin") or Goals.Stock(s,"meat") or Goals.Stock(s,"preparedfood")
        end
        if t.item=="poop" or t.kind=="pasture" or t.kind=="pig_village"
            or t.kind=="lead_pig" or t.kind=="pig_meat" or t.kind=="pig_bait"
            or t.kind=="pack_pig_bait" or t.kind=="wait_pig" then
            if (s.manureGap or 0)>0 then return request("local","soil or manure reserve","fertilizer available",s.manureGap) end
            return Goals.Stock(s,"poop")
        end
        if t.kind=="pickup" and t.opportunity then
            if not s.foodUrgent and not s.hearthDeadline and not s.thermalDeadline and not s.hounds
                and not s.danger and not s.retreat and not s.playerOrder and not s.moveOrder
                and s.resourcePlanFacts and t.forecast==s.resourcePlanFacts.signature then
                return request("local",t.reason,"nearby item collected or demand changed",t.opportunity)
            end
            return
        end
        if material[t.kind] then
            return Goals.Stock(s,t.item)
        end
        if t.kind=="light_fuel" or t.surfaceBatch then
            return Goals.Stock(s,t.item) or Goals.Stock(s,"lightbulb")
        end
        if t.kind=="crystal_ice" then
            if t.ward or t.stage=="chill" then return request("local",reason,"crystalizer ice refrigerated") end
            return Goals.Stock(s,"ice") or s.need and request("survival",s.need,"meal available")
        end
        if t.kind=="shore_fishing" then
            if t.fishingHere or t.stage=="pickup" or t.stage=="process" then
                return request("local",reason,"line and catch settled")
            end
            return Goals.Stock(s,t.item) or s.fishFoodShort and request("survival",reason,"kitchen meat available")
        end
        if t.kind=="stone_fruit" then
            return Goals.Stock(s,"rock_avocado_fruit_ripe") or (s.need or s.dragonpie or (s.pigStoneBait or 0)>0 or t.stage=="salt")
                and request("local",reason,"kitchen need met")
        end
        if t.kind=="water_tree" or t.kind=="bird_harvest" or t.kind=="drying_rack" or t.kind=="honey" then
            return request("local",reason,"observed site serviced")
        end
    end
    if id=="gather" or id=="harvest" then
        if s.need and t.food then return request("survival",s.need,"food available") end
        if t.crop or t.garden or t.orchard or t.husk or not s.home then return request("local",reason,"site harvested") end
        local plant=t.entity
        if id=="harvest" and plant and plant.GetPosition and plant:IsValid()
            and require("wicker_garden").Plants[plant.prefab]
            and require("wicker_home_range").GardenPlant(s.home,plant) then
            return request("local",reason,"home plant picked")
        end
        return Goals.Stock(s,t.product or t.stockProduct or t.entity and t.entity.prefab)
    end
    if id=="read_book" then
        if not t.growth then return request("local",reason,"book returned") end
        return Goals.Growth(s,t.growth)
    end
end
return Goals
