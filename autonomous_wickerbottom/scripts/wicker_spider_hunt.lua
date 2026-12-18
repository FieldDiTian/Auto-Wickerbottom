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
Hunt.CROWD=2              -- other spiders allowed within SHARE of the target (in armor)
Hunt.SHARE=12
Hunt.DEN_KEEP=8           -- leave spiders standing on a den
Hunt.MIN_HEALTH=.7
Hunt.MIN_DAMAGE=20        -- a spear (34) or better
Hunt.LOOT_RADIUS=16
Hunt.ASSIST=12            -- seconds a chosen spider stays hers
Hunt.NEAR=32              -- spiders around her as well as around home
Hunt.TRIP_RANGE=140       -- dens farther than this from home are left alone
Hunt.LEAVE_AT=.75         -- share of the day after which she walks to a den

local function weapon(actor)
    local inv=actor.components.inventory
    local function ok(i)
        local w=i and i.components.weapon
        return w and type(w.damage)=="number" and w.damage>=Hunt.MIN_DAMAGE
            and not (i.components.finiteuses and i.components.finiteuses:GetUses()<=1)
    end
    if ok(inv:GetEquippedItem(EQUIPSLOTS.HANDS)) then return true end
    return inv:FindItem(ok)~=nil
end

local function armored(actor)
    local inv=actor.components.inventory
    local function ok(i)
        local a=i and i.components.armor
        return a and (a.absorb_percent or 0)>=.6 and a:GetPercent()>.3
            and i.components.equippable and i.components.equippable.equipslot==EQUIPSLOTS.BODY
    end
    if ok(inv:GetEquippedItem(EQUIPSLOTS.BODY)) then return true end
    return inv:FindItem(ok)~=nil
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
    if not (st.isday and (st.timeinphase or 0)>=Hunt.LEAVE_AT or st.isdusk and (st.timeinphase or 0)<.4) then return end
    if not weapon(h.actor) then
        if require("wicker_knowledge").Plan(h,"spear",false) then
            return {kind="craft",name="spear",reason="make a spear to hunt spiders"}
        end
        return why("no spear and none can be made")
    end
    -- A den sends its spiders together: go in a log suit, making one first.
    if not armored(h.actor) then
        if require("wicker_knowledge").Plan(h,"armorwood",false) then
            return {kind="craft",name="armorwood",reason="make a log suit before the spider den"}
        end
        return why("no log suit and none can be made")
    end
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
    if not s.home or s.danger or s.retreat or s.hounds or s.raid or s.playerOrder or s.moveOrder
        or s.thermalDeadline or not lit() or TheWorld:HasTag("cave") then return end
    local actor=h.actor
    if actor:HasTag("playerghost") or actor.components.health:GetPercentWithPenalty()<Hunt.MIN_HEALTH then return end
    local x,_,z=actor.Transform:GetWorldPosition()
    for _,v in ipairs(TheSim:FindEntities(x,0,z,Hunt.LOOT_RADIUS,{"_inventoryitem"},{"INLIMBO"})) do
        if v.prefab=="monstermeat" and not v.components.inventoryitem.owner and h:available(v)
            and actor.components.inventory:CanAcceptCount(v,1)>0 then
            return {kind="pickup",entity=v,reason="pick up the monster meat"}
        end
    end
    if (s.counts and s.counts.monstermeat or 0)>=(require("wicker_strategy").Target("monstermeat") or 0) then return end
    local Combat=require("wicker_combat")
    local best,bestD
    local function look(cx,cz,r)
        for _,v in ipairs(TheSim:FindEntities(cx,0,cz,r,{"spider"},{"INLIMBO"})) do
            if v.prefab=="spider" and alive(v) and h:available(v) and Combat.Huntable(actor,v)
                and crowd(v)<=crowdMax and (TheWorld.state.isdusk or not nearDen(v)) then
                local d=actor:GetDistanceSqToInst(v)
                if not bestD or d<bestD then best,bestD=v,d end
            end
        end
    end
    -- Without armor only a spider alone; in a log suit a small group.
    local crowdMax=armored(actor) and Hunt.CROWD or 0
    look(s.home.x,s.home.z,Hunt.RADIUS)
    look(x,z,Hunt.NEAR)
    if not best then return Hunt.DenTrip(h,s,why) end
    if not weapon(actor) then
        if require("wicker_knowledge").Plan(h,"spear",false) then
            return {kind="craft",name="spear",reason="make a spear to hunt spiders"}
        end
        return why("a spider in sight but no spear")
    end
    return {kind="hunt",entity=best,reason="hunt a lone spider for monster meat"}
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
    if plan.kind=="craft" then
        local function needed()
            if plan.name=="armorwood" then return not armored(h.actor) end
            return not weapon(h.actor)
        end
        return require("wicker_knowledge").Craft(h,plan.name,false,needed)
    elseif plan.kind=="wait" then
        return false,"waiting for spiders",1
    elseif plan.kind=="trip" then
        local act=BufferedAction(h.actor,nil,ACTIONS.WALKTO,nil,plan.point)
        act.wickerStep="SPIDER_DEN_TRIP"
        act.validfn=function() return not TheWorld.state.isnight end
        h.submit(act)
        return true
    elseif plan.kind=="pickup" then
        local v=plan.entity
        return h:pickup(v,function() return v:IsValid() and not v.components.inventoryitem.owner end,nil,"PICK_UP_MONSTER_MEAT")
    end
    local v=plan.entity
    if not alive(v) then return false end
    require("wicker_combat_targets").Assist(v,Hunt.ASSIST)
    local acted,why,delay,signal=require("wicker_combat").Work(h,v,true)
    if signal then return false,why,{delay=delay,signal=signal} end
    return acted,why
end

return Hunt
