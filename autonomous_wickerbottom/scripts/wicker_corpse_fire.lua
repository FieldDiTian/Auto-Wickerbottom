-- With a lunar rift open a fallen giant's corpse is taken by a gestalt within
-- about six seconds and rises crystallized. She beat a Deerclops at dusk with
-- 69 health left, waited beside the corpse, and the first ice lance of what
-- rose from it killed her (E05). A corpse on fire is never taken
-- (corpses.lua OnIgnited), and its loot lies on the ground already.
local Knowledge=require("wicker_knowledge")
local Corpse={}
local RANGE,CLEAR,AWAY=40,7,45
local SPARE=2
local BESIDE=4
local KINDS={"epiccorpse","largecreaturecorpse","epic","warg"}

local function burning(v)
    local b=v.components.burnable
    return b~=nil and b:IsBurning()
end

local function mutating(v) return v.IsMutating~=nil and v:IsMutating() end

-- A corpse a gestalt is on its way to, or a giant still falling that will
-- leave one.
local function doomed(v)
    if not v:IsValid() or v:HasTag("INLIMBO") then return false end
    if v.HasGestaltArriving then
        return mutating(v) or v:HasGestaltArriving()
            or v.components.timer~=nil and v.components.timer:TimerExists("spawn_gestalt") or false
    end
    local health=v.components.health
    return health~=nil and health:IsDead() and CanLunarRiftMutateFromCorpse~=nil and CanLunarRiftMutateFromCorpse(v) or false
end

local function lighter(h)
    local inv=h.actor.components.inventory
    local Gear=require("wicker_combat_gear")
    local function fits(i) return i.components.lighter~=nil and Gear.Allowed(i.prefab) end
    local hand=inv:GetEquippedItem(EQUIPSLOTS.HANDS)
    return hand and fits(hand) and hand or inv:FindItem(fits)
end

-- A burning corpse reaches seven units. One or two things beside it may burn;
-- what rises in the yard takes more than that, and killed her there (E05).
local function catches(h,v,reach)
    local p=v:GetPosition()
    local n=0
    for _,e in ipairs(TheSim:FindEntities(p.x,0,p.z,reach or CLEAR,{"structure"},{"INLIMBO","FX","burnt"})) do
        if e~=v and e.components.burnable then n=n+1 end
    end
    return n>SPARE
end

-- It takes no flame while it topples. The torch is made in that time.
local function falling(v) return v.HasGestaltArriving==nil end

-- Within reach of home a giant burns whatever stands beside it. One left lying
-- among the chests rose, hunted her for two days and froze her to death (SV1).
-- Put out, by a flinger or by hand, the corpse is gone all the same.
local function atHome(h,v)
    local home=h.materialHome
    return home and (v:HasTag("epiccorpse") or v:HasTag("epic")) and home:Dist(v:GetPosition())<=AWAY
end

local function kindle(h,v)
    return v:IsValid() and (falling(v) or v:HasTag("canlight")) and not burning(v) and not mutating(v)
        and (atHome(h,v) or not catches(h,v))
end

-- The corpse is hers for some eighteen seconds, too few to go home for twigs.
function Corpse.Kit()
    local rifts=TheWorld.components and TheWorld.components.riftspawner
    local s=TheWorld.state
    return rifts~=nil and rifts.IsLunarPortalActive~=nil and rifts:IsLunarPortalActive()
        and (s.iswinter or s.isautumn) or false
end

-- One the gestalt has not reached yet.
function Corpse.Fallen(actor)
    if not TheSim.FindEntities or not TheWorld.components.riftspawner then return end
    local p=actor:GetPosition()
    for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,RANGE,nil,{"INLIMBO","FX"},KINDS)) do
        if doomed(v) and not burning(v) and not mutating(v) then return v end
    end
end

-- What rises is fought when she can beat it and burned when she cannot: her
-- player's rule. The armored Bearger fell unhurt to two real weapons, armor on
-- head and body and an open field in six or seven minutes. The crystal
-- Deerclops falls to those who can light it: with a fire staff (allowed for
-- this one giant) or a torch, and a warm body, she fights it. The Varg never
-- fell without a brightshade sword, so it burns.
Corpse.FIGHT={beargercorpse="MUTATED_BEARGER_HEALTH",bearger="MUTATED_BEARGER_HEALTH",
    deerclopscorpse="MUTATED_DEERCLOPS_HEALTH",deerclops="MUTATED_DEERCLOPS_HEALTH",mutateddeerclops="MUTATED_DEERCLOPS_HEALTH"}
Corpse.LIGHTS,Corpse.TORCH=4,30
Corpse.FIGHT_SECONDS=240
function Corpse.Winnable(h,v)
    local hp=TUNING and TUNING[Corpse.FIGHT[v.prefab] or ""]
    if not hp then return false,"no way to beat it" end
    if catches(h,v) then return false,"buildings" end
    local a=h.actor
    local c=a.components
    if c.health:GetPercent()<.8 then return false,"health" end
    if c.sanity:GetPercent()<.5 then return false,"sanity" end
    if c.hunger:GetPercent()<.35 then return false,"hunger" end
    local t=c.temperature
    local crystal=Corpse.FIGHT[v.prefab]=="MUTATED_DEERCLOPS_HEALTH"
    if t and (t:GetCurrent()<20 or t:GetCurrent()>(t.overheattemp or 70)-15) then return false,"temperature" end
    local clock=TheWorld.net and TheWorld.net.components and TheWorld.net.components.clock
    if TheWorld.state.isnight or not clock or clock:GetTimeUntilPhase("night")<Corpse.FIGHT_SECONDS
        and require("wicker_dark").WornLightSeconds(a)<Corpse.FIGHT_SECONDS then return false,"light" end
    local Gear=require("wicker_combat_gear")
    local blows,plate,lights=0,{},0
    local function count(i)
        local e=i.components.equippable
        if not e or e:IsRestricted(a) then return end
        -- One torch is good for the whole fight: it burns only while in hand.
        if i.prefab=="torch" then
            local f=i.components.fueled
            if f and f.currentfuel>=Corpse.TORCH then lights=lights+Corpse.LIGHTS end
            return
        end
        if i.prefab=="firestaff" then lights=lights+(Gear.Igniter(i) and i.components.finiteuses:GetUses() or 0);return end
        if not i.components.tool and Gear.BossWeapon(a,i,nil,true) and Gear.CanSpend(h,i) then
            local damage=i.components.weapon.damage
            if damage>=(TUNING.SPEAR_DAMAGE or 34) then
                -- A planar body takes (sqrt(4d+64)-8)*4 of a plain blow.
                blows=blows+math.min(Gear.WearLeft(a,i),300)*(math.sqrt(damage*4+64)-8)*4
            end
        elseif i.components.armor and (i.components.armor.condition or 0)>=150 and Gear.PreparationArmor(h,i,100) then
            plate[e.equipslot]=(plate[e.equipslot] or 0)+i.components.armor.condition
        end
    end
    for _,i in pairs(c.inventory.equipslots or {}) do count(i) end
    h:eachStock(function(i,held) if held then count(i) end end)
    if crystal and lights<Corpse.LIGHTS then return false,"no fire for its ice" end
    if blows<hp*1.1 then return false,"weapons" end
    if not plate[EQUIPSLOTS.BODY] or (plate[EQUIPSLOTS.BODY] or 0)+(plate[EQUIPSLOTS.HEAD] or 0)<450 then return false,"armor" end
    return true
end

-- Judged once for each corpse: a worn torch or a passing cloud is no reason to
-- turn from the fight to the fire with the gestalt already there.
local function toFight(h,v)
    local j=h.corpseJudged
    if not j or j.corpse~=v then
        local ok,why=Corpse.Winnable(h,v)
        j={corpse=v,fight=ok};h.corpseJudged=j
        print(string.format("[Wickerbot] CORPSE_JUDGED %s %s why=%s",v.prefab,ok and "fight" or "burn",tostring(why)))
    end
    return j.fight
end

-- Alight is not yet safe. Out of her sight the corpse goes to sleep, and a
-- sleeping corpse whose gestalt is still about is taken without one more look
-- at the flames. She lit a Bearger's, ran 90 off for berries, and what rose
-- broke the kitchen and killed her a minute later (SV1).
Corpse.WATCH,Corpse.STAND=60,12
local function watched(h,v)
    if not (v:HasTag("epiccorpse") or v:HasTag("epic")) or not burning(v) or mutating(v) or not doomed(v) then return false end
    local w=h.corpseWatch
    if not w or w.corpse~=v then w={corpse=v,at=GetTime()};h.corpseWatch=w end
    return GetTime()-w.at<Corpse.WATCH
end

-- With a lantern in the pack she makes no torch for light. This one is not.
local function torchPlan(h)
    h.kindling=GetTime()+4
    return Knowledge.Plan(h,"torch",true)
end

function Corpse.Observe(h,s)
    local a=h.actor
    if not TheSim.FindEntities or not TheWorld.components.riftspawner then return end
    local p=a:GetPosition()
    for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,RANGE,nil,{"INLIMBO","FX"},KINDS)) do
        if watched(h,v) then return {entity=v,kind="watch",reason="watch the giant's corpse burn",eta=3} end
        if doomed(v) and not burning(v) and (v:HasTag("epiccorpse") or v:HasTag("epic")) and not falling(v) and toFight(h,v) then
            return {entity=v,kind="meet",reason="wait for what rises, armed to beat it",eta=3}
        end
        if doomed(v) and not burning(v) then
            local plan,why=lighter(h),nil
            if not plan then plan,why=torchPlan(h) end
            if GetTime()>=(h.corpseLog or 0) then
                h.corpseLog=GetTime()+3
                print(string.format("[Wickerbot] CORPSE %s d=%.0f light=%s near_structure=%s torch=%s danger=%s raid=%s",v.prefab,p:Dist(v:GetPosition()),
                    tostring(v:HasTag("canlight")),tostring(catches(h,v)),tostring(plan and true or why),tostring(s and s.danger),tostring(s and s.raid and s.raid.reason)))
            end
            if kindle(h,v) and plan then
                return {entity=v,kind="burn",reason="a gestalt is coming for the corpse",eta=3}
            end
            local home=s and s.home or h.materialHome
            if home and home:Dist(v:GetPosition())>AWAY and a:GetPosition():Dist(home)>8 then
                return {entity=v,kind="leave",reason="the corpse is about to rise",eta=3}
            end
        end
    end
end

function Corpse.Work(h,s,plan)
    local v=plan and plan.entity
    if not v or not v:IsValid() then return false end
    if plan.kind=="burn" and kindle(h,v) then
        local item=lighter(h)
        if not item and not torchPlan(h) then return false end
        if not item then return Knowledge.Craft(h,"torch",true,function() return doomed(v) and kindle(h,v) end,true) end
        -- She used to turn to a meal or walk home in those seconds, and the
        -- gestalt needs few more to arrive.
        if falling(v) then
            local spot=v:GetPosition()
            if h.actor:GetPosition():Dist(spot)<=BESIDE then return "continue" end
            local act=BufferedAction(h.actor,nil,ACTIONS.WALKTO,nil,spot,nil,BESIDE-1)
            act.wickerStep="STAY_BY_CORPSE"
            act.validfn=function() return v:IsValid() and doomed(v) and falling(v) end
            h.submit(act)
            return true
        end
        return h:action(v,ACTIONS.LIGHT,item,function() return doomed(v) and kindle(h,v) end,
            function() return not v:IsValid() or burning(v) end,"BURN_CORPSE")
    end
    if plan.kind=="watch" or plan.kind=="meet" then
        local function waiting()
            if plan.kind=="watch" then return watched(h,v) end
            return v:IsValid() and doomed(v) and not burning(v) and toFight(h,v)
        end
        if not waiting() then return false end
        local here,at=h.actor:GetPosition(),v:GetPosition()
        local d=here:Dist(at)
        if d>=Corpse.STAND-3 and d<=25 then return "continue" end
        local spot=at+(d>.1 and (here-at)*(Corpse.STAND/d) or Vector3(Corpse.STAND,0,0))
        if not require("wicker_land_navigation").Leg(h.actor,here,spot,true) then return d<=25 and "continue" or false end
        local act=BufferedAction(h.actor,nil,ACTIONS.WALKTO,nil,spot)
        act.wickerStep="WATCH_CORPSE"
        act.validfn=waiting
        h.submit(act)
        return true
    end
    local home=s and s.home or h.materialHome
    if not home then return false end
    local act=BufferedAction(h.actor,nil,ACTIONS.WALKTO,nil,home)
    act.wickerStep="LEAVE_CORPSE"
    act.validfn=function() return h.actor:GetPosition():Dist(home)>6 end
    h.submit(act)
    return true
end

Corpse.Burning,Corpse.Lighter,Corpse.Catches,Corpse.TorchPlan=burning,lighter,catches,torchPlan

return Corpse
