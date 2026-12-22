-- Strategy S2 food: hunt lone spiders near home for monster meat when the
-- agenda says the wild cannot feed her (robot/investment `hunt`). The crock
-- pot then turns one monster meat and three fillers into meatballs
-- (wicker_cooking picks the dish). She fights only with a weapon, by day
-- or dusk, healthy, and only a spider with at most CROWD others close by:
-- spiders share their target. By day spiders sleep in their dens, so dusk,
-- when they come out one by one, is the hunting time; by day she leaves a
-- spider standing on its den alone (a hit den sends all its spiders).
-- The duel itself is the combat module's (wicker_combat.Work); this file
-- only chooses the spider and marks it as hers (Targets.Assist).
local Hunt={}
Hunt.RADIUS=64            -- around home
Hunt.CROWD=0              -- match the combat planner’s isolation requirement
Hunt.SHARE=12
Hunt.DEN_KEEP=8           -- leave spiders standing on a den
Hunt.MIN_HEALTH=.7
Hunt.MIN_DAMAGE=20        -- a spear (34) or better
Hunt.LOOT_RADIUS=16
Hunt.ASSIST=12            -- seconds a chosen spider stays hers
Hunt.NEAR=32              -- spiders around her as well as around home
Hunt.TRIP_RANGE=140       -- dens farther than this from home are left alone
Hunt.LEAVE_AT=.75
Hunt.WAIT=12 -- seconds at a den without a safe target
local function hungry(h,s)
    return s.foodUrgent or h.actor.components.hunger:GetPercent()<require("robot/homeostasis").Hunger.URGENT
end

-- Arrive at dusk. Never occupy the rest of a daylight shift waiting
-- for a spawn. Both the walk and the wait share a deadline.
function Hunt.Window(st,distance,speed,duskIn,food,untilDark,homeDistance)
    if not speed or speed<=0 then return false end
    local travel=distance/speed
    if st.isday and (not duskIn or duskIn>travel+3) then return false end
    local budget=math.max(travel,duskIn or 0)+Hunt.WAIT+(homeDistance or distance)/speed+12
    return (not food or food>budget) and (not untilDark or untilDark>budget)
end

-- The agenda requests equipment for a fight, so another serviceable
-- weapon or suit can satisfy it. Use the combat worker's wear calculation.
function Hunt.Supply(h,name,health)
    if name~="spear" and name~="armorwood" then return end
    local Gear=require("wicker_combat_gear")
    local inv=h.actor.components.inventory
    local found,held
    local function check(v,carried)
        local c=v.components
        if held or not c.equippable or not c.inventoryitem or c.inventoryitem.islockedinslot
            or not h:available(v) or c.perishable and c.perishable:IsSpoiled() then return end
        if name=="spear" then
            -- A gathering tool or the crossing oar has an independent
            -- workload. It cannot also guarantee the hunt's attack budget.
            if c.tool or c.oar then return end
            local damage=Gear.PreparationWeapon(h,v,health or TUNING.SPIDER_HEALTH,1)
            if not damage or damage<Hunt.MIN_DAMAGE then return end
        else
            local a=c.armor
            if not a or (a.absorb_percent or 0)<.6 or a:GetPercent()<=.3
                or c.equippable.equipslot~=EQUIPSLOTS.BODY or not Gear.PreparationArmor(h,v,TUNING.SPIDER_DAMAGE) then return end
        end
        if carried or not found and inv:CanAcceptCount(v,1)>0 then found,held=v,carried end
    end
    for _,v in pairs(inv.equipslots or {}) do check(v,true) end
    if not held then h:eachStock(check,true) end
    return found,held
end

local function carried(h,name,health)
    local _,held=Hunt.Supply(h,name,health)
    return held
end

local function prepare(h,name,reason,why,health)
    local item,held=Hunt.Supply(h,name,health)
    if held then return end
    if item then return {kind="fetch",name=name,item=item,health=health,reason="retrieve hunting gear"} end
    if require("wicker_knowledge").Plan(h,name,false) then
        return {kind="craft",name=name,health=health,reason=reason}
    end
    return why("no usable hunting gear: "..name)
end

local function alive(v)
    return v and v:IsValid() and v.components.health and not v.components.health:IsDead()
end

local function crowd(v)
    local x,_,z=v.Transform:GetWorldPosition()
    local n=0
    for _,o in ipairs(TheSim:FindEntities(x,0,z,Hunt.SHARE,{"spider"},{"INLIMBO"})) do
        if o~=v and alive(o) then n=n+1 end
    end
    return n
end

local function nearDen(v)
    local x,_,z=v.Transform:GetWorldPosition()
    return #TheSim:FindEntities(x,0,z,Hunt.DEN_KEEP,{"spiderden"})>0
end

local function lit()
    local st=TheWorld.state
    return st.isday or st.isdusk
end

-- Spiders come out of their dens at dusk. Late in the day, with none near
-- home, she walks to the nearest den she has surveyed (robot/site_survey
-- `spiders`) to be there when they do.
function Hunt.DenTrip(h,s,why)
    why=why or function() end
    local st=TheWorld.state
    if not (st.isday and (st.timeinphase or 0)>=Hunt.LEAVE_AT or st.isdusk and (st.timeinphase or 0)<.4) then
        return why("no spider in view; den trips are for late day ("..tostring(st.phase)..")")
    end
    if hungry(h,s) or s.hearthDeadline then return why("food or light needed before a den trip") end
    if h.denWaitDay==st.cycles and h.denWaitUntil and GetTime()>=h.denWaitUntil then
        return why("no safe spider during the wait window")
    end
    if not carried(h,"spear") then return prepare(h,"spear","make a spear to hunt spiders",why) end
    if not carried(h,"armorwood") then return prepare(h,"armorwood","make a log suit before the spider den",why) end
    local m=require("robot/atlas").Local(TheWorld)
    local survey=m and require("wicker_settle").Survey(m)
    if not survey or not survey.cells then return why("no survey") end
    local Explored=require("robot/explored")
    local p=h.actor:GetPosition()
    local best,bestD
    for k,c in pairs(survey.cells) do
        if (c.spiders or 0)>=1 then
            local cx,cz=Explored.Centre(Explored.Unkey(k))
            local q=Vector3(cx,0,cz)
            local home=q:Dist(s.home)
            local d=p:Dist(q)
            if home<=Hunt.TRIP_RANGE and (not bestD or d<bestD) then best,bestD=q,d end
        end
    end
    if not best then return why("no spider den known within range") end
    local clock=TheWorld.net and TheWorld.net.components.clock
    local duskIn=st.isday and clock and clock:GetTimeUntilPhase("dusk") or nil
    if not Hunt.Window(st,bestD,s.speed,duskIn,s.foodSeconds,s.untilDark,best:Dist(s.home)) then return why("outside den travel window") end
    if bestD<=Hunt.NEAR*.5 then return {kind="wait",reason="wait at the den for its spiders"} end
    return {kind="trip",point=best,reason="walk to a spider den for dusk"}
end

-- The plan for this tick: craft a spear, pick up the meat, or a spider.
local function observe(h,s,why)
    -- Keep the survey's tally of what she sees (dens included) after the
    -- opening too; Look itself is throttled.
    if s.home and TheWorld.HasTag and not TheWorld:HasTag("cave") and h.actor and TheSim then
        local Settle=require("wicker_settle")
        local m=require("robot/atlas").Local(TheWorld)
        if m and Settle.Survey(m) then Settle.Look(h,nil,m) end
    end
    if not require("wicker_strategy").WantsHunt(h) then return end
    if not s.home or TheWorld:HasTag("cave") then return end
    if not lit() then return why("night") end
    local gate=s.danger and "danger" or s.retreat and "retreat" or s.hounds and "hounds" or s.raid and "raid"
        or (s.playerOrder or s.moveOrder) and "an order" or s.thermalDeadline and "temperature"
    if gate then return why("held back: "..gate) end
    local actor=h.actor
    if actor:HasTag("playerghost") then return end
    local hp=actor.components.health:GetPercentWithPenalty()
    if hp<Hunt.MIN_HEALTH then return why(string.format("health %.0f%% below %.0f%%",hp*100,Hunt.MIN_HEALTH*100)) end
    local x,_,z=actor.Transform:GetWorldPosition()
    local targets=h.strategyAgenda and h.strategyAgenda.targets or {}
    local counts=s.counts or {}
    local function missing(k)
        return (targets[k] or 0)>0 and (counts[k] or 0)-h:reserved(k)<targets[k]
            and (k~="silk" or not h:held("tophat") and (counts.tophat or 0)==0)
    end
    local meat,silk=missing("monstermeat"),missing("silk")
    if not meat and not silk then return why("hunt supplies stocked") end
    local spare
    for _,v in ipairs(TheSim:FindEntities(x,0,z,Hunt.LOOT_RADIUS,{"_inventoryitem"},{"INLIMBO"})) do
        if (meat and v.prefab=="monstermeat" or silk and v.prefab=="silk")
            and not v.components.inventoryitem.owner and h:available(v)
            and actor.components.inventory:CanAcceptCount(v,1)>0 then
            local pickup={kind="pickup",entity=v,item=v.prefab,reason="pick up "..v.prefab}
            if v.prefab=="monstermeat" then return pickup end
            spare=pickup
        end
    end
    if spare then return spare end
    if hungry(h,s) or s.hearthDeadline then return why("seek food or shelter before hunting") end
    local Combat=require("wicker_combat")
    local best,bestD
    -- Reject groups before committing a walk to a fight Combat.Plan
    -- will decline even in armor.
    local crowdMax=Hunt.CROWD
    -- Why spiders in view were passed over, for the HUNT line.
    local seen,skip={},{}
    local function look(cx,cz,r)
        for _,v in ipairs(TheSim:FindEntities(cx,0,cz,r,{"spider"},{"INLIMBO"})) do
            if not seen[v] then
                seen[v]=true
                local ok,why=v.prefab=="spider" and alive(v),"kind"
                if ok and not h:available(v) then ok,why=false,"unavailable" end
                if ok then
                    local fit,reason=Combat.Huntable(actor,v)
                    if not fit then ok,why=false,reason or "unhuntable" end
                end
                if ok and crowd(v)>crowdMax then ok,why=false,"crowd" end
                if ok and not TheWorld.state.isdusk and nearDen(v) then ok,why=false,"on den" end
                if ok then
                    local d=actor:GetDistanceSqToInst(v)
                    if not bestD or d<bestD then best,bestD=v,d end
                else
                    skip[why]=(skip[why] or 0)+1
                end
            end
        end
    end
    look(s.home.x,s.home.z,Hunt.RADIUS)
    look(x,z,Hunt.NEAR)
    if not best then
        local plan=Hunt.DenTrip(h,s,why)
        if plan and plan.kind=="wait" then
            local parts={}
            for k,n in pairs(skip) do parts[#parts+1]=k.."="..n end
            table.sort(parts)
            plan.reason=plan.reason..(#parts>0 and " (passed over "..table.concat(parts," ")..")" or " (none in view)")
            -- The den itself: spiders inside, out, and whether it releases now.
            local den=FindEntity(actor,Hunt.NEAR,nil,{"spiderden"})
            local cs=den and den.components.childspawner
            plan.reason=plan.reason..(cs and string.format(" den %s inside=%d out=%d releasing=%s asleep=%s",
                den.prefab,cs.childreninside or 0,cs.numchildrenoutside or 0,tostring(cs.spawning),tostring(den:IsAsleep()))
                or den and " den "..den.prefab.." without spawner" or " no den within "..Hunt.NEAR)
        end
        return plan
    end
    local health=best.components.health.currenthealth
    if not carried(h,"spear",health) then return prepare(h,"spear","make a spear to hunt spiders",why,health) end
    return {kind="hunt",entity=best,reason=meat and "hunt a lone spider for monster meat" or "hunt a lone spider for silk"}
end

-- One HUNT line each time the reason for not hunting changes.
function Hunt.Observe(h,s)
    local reason
    local plan=observe(h,s,function(r) reason=r end)
    local said=plan and plan.reason or reason
    if said and said~=h.huntSaid then
        h.huntSaid=said
        print("[Wickerbot] HUNT "..said)
    end
    return plan
end

function Hunt.Work(h,s,plan)
    if not plan then return false end
    if plan.kind=="craft" or plan.kind=="fetch" then
        local function needed()
            if not require("wicker_strategy").WantsHunt(h) then return false end
            local item,held=Hunt.Supply(h,plan.name,plan.health)
            return not held and item==plan.item
        end
        if plan.item then
            local item=plan.item
            local _,have=h.actor.components.inventory:Has(item.prefab,1)
            return h:fetch(item.prefab,have+1,needed,function(v) return v==item end)
        end
        return require("wicker_knowledge").Craft(h,plan.name,false,needed)
    elseif plan.kind=="wait" then
        -- Hold the job at the den: a parked hunt let chores walk her off
        -- before the spiders came out. The window closes the plan itself.
        local day=TheWorld.state.cycles
        if hungry(h,s) then return false,"food needed before waiting" end
        if h.denWaitDay~=day or not h.denWaitUntil then
            h.denWaitDay,h.denWaitUntil=day,GetTime()+Hunt.WAIT
        end
        if GetTime()>=h.denWaitUntil then return false,"den wait ended" end
        return "continue"
    elseif plan.kind=="trip" then
        local act=BufferedAction(h.actor,nil,ACTIONS.WALKTO,nil,plan.point)
        act.wickerStep="SPIDER_DEN_TRIP"
        act.validfn=function() return not TheWorld.state.isnight and not hungry(h,s) end
        act:AddSuccessAction(function()
            -- The observer may immediately switch from walking to hunting.
            -- Start the same wait clock even if no wait job was dispatched.
            local day=TheWorld.state.cycles
            if h.actor:GetPosition():Dist(plan.point)<=Hunt.NEAR*.5 and h.denWaitDay~=day then
                h.denWaitDay,h.denWaitUntil=day,GetTime()+Hunt.WAIT
            end
        end)
        h.submit(act)
        return true
    elseif plan.kind=="pickup" then
        local v=plan.entity
        return h:pickup(v,function() local targets=h.strategyAgenda and h.strategyAgenda.targets or {}
            return v:IsValid() and not v.components.inventoryitem.owner and h:available(v)
                and (targets[v.prefab] or 0)>math.max(0,(h:counts()[v.prefab] or 0)-h:reserved(v.prefab))
        end,nil,v.prefab=="silk" and "PICK_UP_SILK" or "PICK_UP_MONSTER_MEAT")
    end
    local v=plan.entity
    if not alive(v) then return false end
    require("wicker_combat_targets").Assist(v,Hunt.ASSIST)
    -- The guard keeps the duel only while it is still a hunt she chose:
    -- the spider alive, light enough, and her health above the floor.
    local function guard()
        return alive(v) and lit() and h.actor.components.health:GetPercentWithPenalty()>=Hunt.MIN_HEALTH*.6
    end
    local acted,why,delay,signal=require("wicker_combat").Work(h,v,guard)
    if signal then return false,why,{delay=delay,signal=signal} end
    return acted,why
end

return Hunt
