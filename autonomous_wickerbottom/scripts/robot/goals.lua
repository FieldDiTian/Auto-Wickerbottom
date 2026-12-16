-- Provenance is an admission requirement, never a score bonus. Worker
-- thresholds decide how to do a job only after there is a reason to do it.
local Goals={}
local function request(source,reason,untilDone,count,order)
    return {source=source,reason=reason,exit=untilDone,quantity=count or 1,order=order}
end
local function deficit(s,name)
    local target=math.max(s.targets and s.targets[name] or 0,s.reserves and s.reserves[name] or 0)
    return math.max(0,target-((s.counts or {})[name] or 0))
end
function Goals.Stock(s,name)
    local gap=deficit(s,name)
    if gap>0 then return request("local","requested "..name,"stock target met",gap) end
end
function Goals.Authority(owner,cave)
    local o=owner.playerOrder
    if owner.moveOrder then return "force_move",owner.moveOrder end
    if o then return "player_order",o end
    if cave then return "bulb_expedition",cave end
    if owner.standby then return "standby",owner.standby end
    if owner.follow then return "follow",owner.follow end
end
function Goals.Fast(owner,cave,task)
    local id,target=Goals.Authority(owner,cave)
    if not id then return not (task and task.origin and task.origin.source=="guide") end
    if not task or task.id~=id then return false end
    if id=="player_order" then return not target.cancel and require("robot/tasks").MatchesOrder(task,target) end
    return true
end

local danger={emergency_ration=true,werepig_withdraw=true,giant_raid=true,hound_shelter=true,retreat_recover=true}
local needs={self_meal=true,prepare_survival=true,season_gear=true,repair_gear=true,treat_injury=true,
    recover_sanity=true,forage_supplies=true,pack_rations=true,flingomatic=true}
local localJobs={
    close_pen="gate closed",feed_beefalo="animal fed",care_beefalo="training step settled",
    farm="plot serviced",tend="plant tended",fertilize_field="soil deficit resolved",
    fertilize_transplant="plant restored",recover_pot="pot cleared",collect_dishes="cooked dish collected",
    food_storage="food preserved",store="cargo deposited",return_home="within home range",
    recover_stolen="item restored",equip_backpack="pack equipped",timber_cleanup="site cleared",
    harvest_book="book-grown crop collected",tidy_ground="home drop stowed",
    dragonpie="harvest processed",prepare_walking_cane="free hand equipped",
}
local material={CHOP=true,MINE=true,DIG=true,light=true,pick=true,pickup=true}
function Goals.For(s,id,t,reason)
    local o=s.playerOrder
    if id=="player_order" and o then
        return request("guide",o.cancel and "cancel" or o.kind,"worker receipt",o.remaining,o.id)
    end
    if id=="force_move" or id=="standby" or id=="follow" or id=="bulb_expedition" and s.orderedCaveTrip then
        return request("guide",id,"control changed or settled",1,s.orderedCaveTrip)
    end
    if danger[id] or id:sub(1,8)=="survive_" then return request("safety",reason,"danger clear") end
    if needs[id] then return request("survival",reason,"need cleared") end
    if localJobs[id] then return request("local",reason,localJobs[id]) end
    t=t or {}
    if id=="bird_trade" or id=="gold_trade" or id=="scout_pig_king" then
        if t.forFood and s.need then return request("survival",s.need,"meal available") end
        if s.tradeActive or t.stage=="return" or t.stage=="collect" then return request("local","settle trade","payout reconciled") end
        return Goals.Stock(s,"goldnugget") or id=="bird_trade" and Goals.Stock(s,"bird_egg")
    end
    if id=="bulb_expedition" then
        if t.tripActive then return request("local","return cargo","home delivery") end
        return Goals.Stock(s,"lightbulb") or s.requiredLight and request("survival","light","fuel available")
    end
    if id=="resources" then
        if t.kind=="store" or t.kind=="pen_exit" or t.kind=="withdraw" or t.following or t.observeHere or s.resourceTrip then
            return request("local",reason,"trip or transfer settled")
        end
        if t.kind=="light_fuel" and (s.prepare or s.hearthDeadline) then return request("survival",reason,"light restored") end
        if t.item=="poop" or t.kind=="pasture" or t.kind=="pig_village" or t.kind=="werepig_hunt"
            or t.kind=="werepig_loot" or t.kind=="lead_pig" or t.kind=="pig_meat" or t.kind=="pig_bait"
            or t.kind=="pack_pig_bait" or t.kind=="wait_pig" then
            if (s.manureGap or 0)>0 then return request("local","soil or manure reserve","fertilizer available",s.manureGap) end
            return Goals.Stock(s,"poop")
        end
        if material[t.kind] then
            return Goals.Stock(s,t.item) or t.kind=="MINE" and Goals.Stock(s,"flint")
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
            return Goals.Stock(s,"rock_avocado_fruit_ripe") or (s.need or s.dragonpie or s.pigStoneBait or t.stage=="salt")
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
        if not t.growth or s.field then return request("local",reason,"book returned") end
        for _,name in ipairs({"log","cutgrass","twigs","berries","cutreeds"}) do
            local goal=Goals.Stock(s,name)
            if goal then return goal end
        end
    end
end
return Goals
