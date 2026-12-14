-- Duel director for profiled creatures (wicker_combat_profiles). The stock
-- attack stategraph, combat component and armor settle every hit; this module
-- only decides when to swing, when to step out and when to leave.
--
-- Reaction: the probe showed a dodge must begin within two frames of the
-- creature entering its attack state (hound, beefalo, deerclops all land at
-- four). The duel therefore listens to the creature's own newstate event and
-- runs the decision immediately through house.reflex, instead of waiting for
-- the next brain tick.
local Profiles=require("wicker_combat_profiles")
local Duel={}

local omit={"INLIMBO","FX","NOCLICK","playerghost"}
local MARGIN=.6         -- clearance past the threat radius at the end of a dodge
local EDGE=.6           -- closer than her reach minus this, she backs off to the edge
local FLOOR=.35         -- leave the fight below this share of health

function Duel.Profile(v)
    return Profiles.Get(v)
end

-- Enemies that are fighting her now, within reach of joining this duel.
local function contacts(actor,target)
    local p=actor:GetPosition()
    local n,others=0,{}
    for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,12,{"_combat"},omit)) do
        local c=v.components
        if v~=actor and c.combat and c.health and not c.health:IsDead() and (v==target or c.combat.target==actor) then
            n=n+1
            if v~=target then others[#others+1]=v end
        end
    end
    return n,others
end

local function passable(map,x,z)
    return map:IsAboveGroundAtPoint(x,0,z) and map:IsPassableAtPoint(x,0,z)
end

local function clearLeg(actor,a,b,avoid)
    local map=TheWorld.Map
    if not TheWorld.Pathfinder:IsClear(a.x,0,a.z,b.x,0,b.z,{ignorewalls=false,ignorecreep=false,allowocean=false}) then return false end
    local distance=a:Dist(b)
    local steps=math.max(1,math.ceil(distance/.75))
    for i=1,steps do
        local x,z=a.x+(b.x-a.x)*i/steps,a.z+(b.z-a.z)*i/steps
        if not passable(map,x,z) then return false end
        for _,o in ipairs(avoid) do
            if (x-o.p.x)^2+(z-o.p.z)^2<o.r^2 then return false end
        end
    end
    return true
end

-- Where to stand when the windup starts: the nearest point outside the
-- creature's threat radius, straight back first (the game tests the plain
-- distance at the damage frame), then fanning out, avoiding other attackers.
function Duel.DodgePoint(actor,v,p,others)
    local here,there=actor:GetPosition(),v:GetPosition()
    local away=here-there
    local d=away:Length()
    local heading=d>.01 and math.atan2(away.z,away.x) or 0
    local clear=Profiles.ThreatRadius(actor,v,p)+MARGIN
    local avoid={}
    for _,o in ipairs(others or {}) do
        avoid[#avoid+1]={p=o:GetPosition(),r=math.sqrt(o.components.combat:CalcHitRangeSq(actor))+.5}
    end
    for _,angle in ipairs({0,.5,-.5,1,-1,1.5,-1.5,2.2,-2.2}) do
        local dir=heading+angle
        local ux,uz=math.cos(dir),math.sin(dir)
        -- Solve |here + t*u - there| = clear for the step length t.
        local bx,bz=away.x,away.z
        local b=bx*ux+bz*uz
        local disc=b*b-(d*d-clear*clear)
        if disc>=0 then
            local t=math.max(.8,-b+math.sqrt(disc))
            local goal=Vector3(here.x+ux*t,0,here.z+uz*t)
            if clearLeg(actor,here,goal,avoid) then return goal end
        end
    end
end

-- Watch the creature's stategraph and decide in the same frame its windup
-- starts. A second wake just after the damage frame starts the counter.
local function watch(h,v,p)
    local run=h.duel
    if run and run.v==v then run.touched=GetTime();return run end
    if run then run.close() end
    run={v=v,p=p,touched=GetTime(),started=GetTime()}
    h.duel=run
    local actor=h.actor
    local function changed()
        if h.duel~=run or not actor:IsValid() or GetTime()-run.touched>6 then run.close();return end
        if not Profiles.Danger(v,p) then return end
        local reach=Profiles.ThreatRadius(actor,v,p)+1.5
        if actor:IsNear(v,reach) then
            run.windups=(run.windups or 0)+1
            if h.reflex then h.reflex() elseif h.wakeForDecision then h.wakeForDecision() end
        end
        if not p.multi and h.wakeForDecision then
            v:DoTaskInTime((p.hit+3)*FRAMES,function()
                if h.duel==run and v:IsValid() and Profiles.Recovering(v,p) then h.wakeForDecision() end
            end)
        end
    end
    function run.close()
        if h.duel~=run then return end
        v:RemoveEventCallback("newstate",changed)
        v:RemoveEventCallback("onremove",run.close)
        h.duel=nil
    end
    v:ListenForEvent("newstate",changed)
    v:ListenForEvent("onremove",run.close)
    return run
end

-- Expected health spent on this fight. Lock-class creatures never get to
-- attack once the swings start; the others leak the measured share of their
-- attacks through the dodge. One extra hit covers the opening approach.
function Duel.Estimate(p,kit,count)
    local hit=kit.armored or kit.hit
    if p.class=="lock" then
        local seconds=kit.hits*.45
        return hit*(1+(count-1)*math.ceil(seconds/3)),kit.hits
    end
    local openings=math.ceil(kit.hits/math.max(1,p.hpw or 1))
    return hit*(1+openings*(p.leak or 0)),openings
end

function Duel.Assess(h,v,p,kit)
    local actor=h.actor
    local health=actor.components.health
    local count,others=contacts(actor,v)
    -- Groups are a later phase. A pair of stun-lockable creatures is fine:
    -- the one being hit cannot attack, the other bites at its own pace.
    if count>(p.class=="lock" and 2 or 1) then return nil,"crowded" end
    local loss=Duel.Estimate(p,kit,count)
    local fighting=h.duel and h.duel.v==v
    local floor=health.maxhealth*FLOOR
    -- The estimate already carries one opening hit as slack. Mid-fight she
    -- leaves while one more leaked hit would still keep her above the floor.
    if health.currenthealth-(kit.armored or kit.hit)<=floor or not fighting and health.currenthealth-loss<floor then return nil,"estimate" end
    local here,there=actor:GetPosition(),v:GetPosition()
    local distance=here:Dist(there)
    local radius=Profiles.ThreatRadius(actor,v,p)
    local danger=Profiles.Danger(v,p) and not Profiles.Recovering(v,p)
    if danger and p.class~="lock" then
        if distance<radius+.4 then
            local goal=Duel.DodgePoint(actor,v,p,others)
            if goal then return {stage="dodge",point=goal} end
            -- No clear ground to step to: trade only if the stun-lock holds.
            return nil,"cornered"
        end
        return {stage="wait",why="outside the attack radius during its windup",delay=.1}
    end
    if danger and p.class=="lock" and distance<radius+.4 and v.sg:GetTimeInState()<p.hit*FRAMES then
        -- Already winding up when she arrives: her hit lands first if she is
        -- in reach and the swing can still finish before its damage frame.
        local left=p.hit*FRAMES-v.sg:GetTimeInState()
        if distance>kit.reach or left<9*FRAMES then
            local goal=Duel.DodgePoint(actor,v,p,others)
            if goal then return {stage="dodge",point=goal} end
        end
    end
    local wanted=kit.armor or (kit.weapon~=actor.components.combat:GetWeapon() and kit.weapon) or nil
    if wanted and (not Profiles.Danger(v,p) or distance>radius+.5) then return {stage="equip",item=wanted} end
    local combat=actor.components.combat
    if combat:InCooldown() then return {stage="wait",why="native attack cooldown",delay=math.max(FRAMES,combat:GetCooldown())} end
    if p.class=="kite" and not Profiles.Danger(v,p) and v.components.combat:InCooldown() and distance>kit.reach+1 then
        -- It is running off while its attack recharges and it outpaces her
        -- (merm 8, pig 5 against her 6). Hold ground; it comes back to her.
        return {stage="wait",why="letting it come back before its next attack",delay=.25}
    end
    if p.class~="lock" and distance<kit.reach-EDGE and not actor.sg:HasStateTag("abouttoattack") then
        -- Fight from the edge of her reach: the step out at the next windup is
        -- then about one metre (probe "space" mode: no hits from tallbirds,
        -- bunnymen or volt goats, against half the attacks from up close).
        local away=here-there
        if away:LengthSq()<.01 then away=Vector3(1,0,0) end
        local goal=there+away:GetNormalized()*(kit.reach-.25)
        if clearLeg(actor,here,goal,{}) then return {stage="space",point=goal} end
    end
    return {stage="attack"}
end

function Duel.Work(h,v,kitFor)
    local p=Profiles.Get(v)
    if not p then return false end
    local kit=kitFor(h,v,p)
    if not kit then
        if h.duel and h.duel.v==v then h.duel.close() end
        return false
    end
    local plan,why=Duel.Assess(h,v,p,kit)
    if not plan then
        if h.duel and h.duel.v==v then
            print(string.format("[Wickerbot] DUEL leave %s reason=%s hp=%.0f",v.prefab,tostring(why),h.actor.components.health.currenthealth))
            h.duel.close()
        elseif h.duelDeclined~=v then
            print(string.format("[Wickerbot] DUEL decline %s reason=%s hp=%.0f",v.prefab,tostring(why),h.actor.components.health.currenthealth))
        end
        h.duelDeclined=v
        return false
    end
    h.duelDeclined=nil
    local run=watch(h,v,p)
    local actor=h.actor
    if plan.stage=="wait" then return false,plan.why,plan.delay,"combat_cooldown" end
    local a
    if plan.stage=="dodge" then
        a=BufferedAction(actor,nil,ACTIONS.WALKTO,nil,plan.point)
        a.wickerStep="DUEL_DODGE"
        run.dodges=(run.dodges or 0)+1
        a.validfn=function()
            return v:IsValid() and Profiles.Danger(v,p) and not Profiles.Recovering(v,p)
        end
    elseif plan.stage=="space" then
        a=BufferedAction(actor,nil,ACTIONS.WALKTO,nil,plan.point)
        a.wickerStep="DUEL_SPACE"
        a.validfn=function()
            return v:IsValid() and not Profiles.Danger(v,p)
        end
    elseif plan.stage=="equip" then
        if require("wicker_amulet").Is(plan.item) then return false end
        local picker=actor.components.playeractionpicker
        a=h.findAction(picker:GetInventoryActions(plan.item,false),ACTIONS.EQUIP)
            or h.findAction(picker:GetInventoryActions(plan.item,true),ACTIONS.EQUIP)
        if not a then return false end
        a.wickerStep="DUEL_EQUIP"
    else
        a=BufferedAction(actor,v,ACTIONS.ATTACK)
        a.wickerStep="DUEL_STRIKE"
        a.wickerEffect=false
        a.wickerCombat={target=v,weapon=kit.weapon}
        local native=a.validfn
        a.validfn=function(act)
            if native and not native(act) then return false end
            if not v:IsValid() or v.components.health:IsDead() then return false end
            -- A windup that starts while she walks in or swings cancels the
            -- strike; the reflex tick then replaces it with the dodge.
            if p.class~="lock" and Profiles.Danger(v,p) and not Profiles.Recovering(v,p) then return false end
            return actor.components.combat:GetWeapon()==kit.weapon
        end
    end
    a.wickerDuelTarget=v
    h.submit(a)
    return true
end

function Duel.Release(h,v)
    if h.duel and (not v or h.duel.v==v) then h.duel.close() end
end

return Duel
