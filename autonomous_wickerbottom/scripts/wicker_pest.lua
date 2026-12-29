-- Small hostile creatures beside her work. She used to leave a spider alone
-- until it had bitten her, and was taken below half by them (SV1). The user's
-- rule: near home, kill the small ones in passing and go back to the chore.
-- The Moonblind birds have had this from the start (Combat.ClearBird).
-- A spider returning through a wall has to be met before it gets there.
-- Keep the same limits on equipment, allies and expected loss.
local Pest={}
Pest.REACH,Pest.LEASH=10,15      -- from her: to start on it, to stay with it
Pest.HOME=40                     -- from the hearth
Pest.LOSS,Pest.HEALTH=.2,.6
Pest.RETRY,Pest.SECONDS=20,15
Pest.MIN_DAMAGE=27
local omit={"INLIMBO","playerghost","FX"}
-- call: who comes with it, from how far. bite and period as in tuning.lua.
local KINDS={
    spider={kin="spider",call=30,spring=true,bite="SPIDER_DAMAGE",period=3},
    spider_warrior={kin="spider",call=30,spring=true,bite="SPIDER_WARRIOR_DAMAGE",period=4},
    frog={kin="frog",call=30,spring=true,bite="FROG_DAMAGE",period=1},
    lunarfrog={kin="frog",call=30,spring=true,bite="LUNARFROG_DAMAGE",period=1},
    hound={kin="hound",call=20,bite="HOUND_DAMAGE",period=2},
    killerbee={kin="killer",call=12,bite="BEE_DAMAGE",period=2},
}
Pest.KINDS=KINDS
local CREEP,WAKES={5,9,9},{1,2,3}   -- SPIDERDEN_CREEP_RADIUS, spiders a step on the web calls out

local function alive(v)
    return v and v:IsValid() and v.components.health and not v.components.health:IsDead()
end

function Pest.Stage(v) return v.data and v.data.stage or 1 end

-- Her best carried blade and what her carried armor stops.
function Pest.Kit(h)
    local damage,stops=0,0
    for _,i in ipairs(require("wicker_combat_gear").Items(h)) do
        local w,a,eq=i.components.weapon,i.components.armor,i.components.equippable
        if w and not i.components.tool and type(w.damage)=="number" and not w.projectile
            and (not w.attackrange or w.attackrange<=2) then damage=math.max(damage,w.damage) end
        if a and eq and (eq.equipslot==EQUIPSLOTS.BODY or eq.equipslot==EQUIPSLOTS.HEAD) then stops=math.max(stops,a.absorb_percent or 0) end
    end
    return damage,stops
end

-- Two blows a second. On average half of them are still up to bite back.
function Pest.Loss(n,health,bite,period,damage,stops)
    local seconds=math.ceil(health/math.max(1,damage))*.5+n*.5
    return n*bite*(1-stops)*(.5+seconds/period/2)
end

-- AttackWall can run before GoHome or pursuit. Check the corridor to
-- the actual destination, including the approach of an alerted helper.
local function wallGap(v,home,q,heading)
    if v.bedazzled then return end
    local p=v:GetPosition()
    local len=p:Dist(q)
    if len<1 then return end
    local dx,dz=(q.x-p.x)/len,(q.z-p.z)/len
    local reach=math.min(len,24)
    local radius=1.5+v:GetPhysicsRadius(0)
    local first
    for _,wall in ipairs(TheSim:FindEntities(p.x,0,p.z,reach+radius,{"wall"},omit)) do
        local w=wall:GetPosition()
        local x,z=w.x-p.x,w.z-p.z
        local along=x*dx+z*dz
        if along>0 and along<=reach and (not first or along<first)
            and math.abs(x*dz-z*dx)<=(heading and radius*.5 or radius) and w:Dist(home)<=Pest.HOME
            and v.components.combat:CanTarget(wall) then first=along end
    end
    return first
end

-- AttackWall runs even on a night wander. Only a moving spider on
-- a collision course is an interception. A den forecast justifies
-- staging nearby, never drawing helpers across the wall.
local function approaching(v,home,actor)
    if not v.sg or v.bedazzled then return end
    local moving=v.sg:HasStateTag("moving")
    if not moving and not v.sg:HasStateTag("attack") then return end
    local pos=v:GetPosition()
    local rot=math.rad(v.Transform:GetRotation())
    local reach=1.5+v:GetPhysicsRadius(0)
    -- In the native 30 degree cone the lateral miss at contact is
    -- at most half the reach. A stationary attacker must be in range.
    local horizon=reach+(moving and 3*(v.components.locomotor and v.components.locomotor.walkspeed or TUNING.SPIDER_WALK_SPEED) or 0)
    local gap=wallGap(v,home,pos+Vector3(math.cos(rot),0,-math.sin(rot))*horizon,true)
    if not gap then return end
    local dark=require("wicker_dark")
    local here=actor:GetPosition()
    if dark.CoveredLeg(actor,here,pos,math.min(Pest.SECONDS,TheWorld.net.components.clock:GetTimeUntilPhase("day")),EQUIPSLOTS.HANDS)
        and dark.StrikeAccess(actor,v,false) then return gap end
end

local function crossing(v,home,actor,dawn)
    if dawn then
        -- A spider can start home before a defender across camp can
        -- reach it. A remembered wander point is not necessarily its den.
        local c=v.components
        local den=c.homeseeker and c.homeseeker.home
        if v.summoned or c.combat.target or not den or not den:IsValid() then return end
        local d=den.components
        if d.childspawner and not (d.health and d.health:IsDead() or d.burnable and d.burnable:IsBurning()
            or d.freezable and d.freezable:IsFrozen()) then return wallGap(v,home,den:GetPosition()) end
        return
    end
    if v.components.combat.target==actor then return wallGap(v,home,actor:GetPosition()) end
    local a=v.GetBufferedAction and v:GetBufferedAction()
    if a and a.action==ACTIONS.GOHOME and a.target and a.target:IsValid() then
        return wallGap(v,home,a.target:GetPosition())
    end
end

local function responds(o,actor)
    local c=o.components
    if c.follower and c.follower:GetLeader() then return false end
    local combat=c.combat
    return combat and (combat.target==actor or not combat.target
        and (not combat.cansuggesttargetfn or combat.cansuggesttargetfn(o,actor)))
end

-- Everything that would answer the first blow, or nothing when it is no fight
-- to start: a frog rain, a fire hound, somebody else's quarry.
function Pest.Knot(h,v,home)
    local kind=v and KINDS[v.prefab]
    if not kind or not alive(v) then return end
    local c=v.components
    if not c.combat or c.combat.target and c.combat.target~=h.actor or c.follower and c.follower:GetLeader()
        or c.sleeper and c.sleeper:IsAsleep() then return end
    local Pond=require("wicker_pond_threat")
    local p,n,health=v:GetPosition(),0,0
    local call=kind.spring and SpringCombatMod and SpringCombatMod(kind.call) or kind.call
    for _,o in ipairs(TheSim:FindEntities(p.x,0,p.z,call,{kind.kin},omit)) do
        if alive(o) and (kind.kin~="spider" or o==v or responds(o,h.actor)) then
            if not KINDS[o.prefab] or Pond.RainFrog(o) then return end
            -- The first voluntary hit can call a spider through a fence.
            -- Leave it alone until the approach clears. A live attacker or
            -- an imminent wall hit still needs an immediate response.
            if home and kind.kin=="spider" and o~=v and not c.combat.target and not o.components.combat.target
                and wallGap(o,home,p) then return end
            n,health=n+1,health+o.components.health.currenthealth
        end
    end
    if kind.kin=="spider" then
        for _,d in ipairs(TheSim:FindEntities(p.x,0,p.z,CREEP[3]+3,{"spiderden"},omit)) do
            local stage=Pest.Stage(d)
            if p:Dist(d:GetPosition())<=(CREEP[stage] or 9)+3 then
                n,health=n+(WAKES[stage] or 3),health+(WAKES[stage] or 3)*TUNING.SPIDER_HEALTH
            end
        end
    elseif kind.kin=="killer" and #TheSim:FindEntities(p.x,0,p.z,call,{"hive"},omit)>0 then return end
    if n==0 then return end
    local damage,stops=Pest.Kit(h)
    if damage<Pest.MIN_DAMAGE then return end
    local loss=Pest.Loss(n,health,TUNING[kind.bite] or 20,kind.period,damage,stops)
    if loss>h.actor.components.health.maxhealth*Pest.LOSS then return end
    return n,loss
end

local function allowed(h,home,owner)
    local w,c=TheWorld.state,h.actor.components
    if not home or TheWorld:HasTag("cave") then return false end
    if not (w.isday or w.isdusk) then
        local clock=w.isnight and TheWorld.net and TheWorld.net.components.clock
        if not clock then return false end
    end
    if owner and (owner.playerOrder or owner.moveOrder or owner.standby or owner.follow or owner.commitment or owner.retreat) then return false end
    if c.rider and c.rider:IsRiding() or c.health:GetPercentWithPenalty()<Pest.HEALTH then return false end
    return not require("wicker_field_trip").HoundWarning()
end

local function within(h,v,home,reach)
    local here,there=h.actor:GetPosition(),v:GetPosition()
    return here:Dist(there)<=reach and there:Dist(home)<=Pest.HOME
end

local function incoming(h,home,here,now,dawn)
    local night=TheWorld.state.isnight
    if not (TheWorld.state.isday or night) or now<(h.pestWatch or 0) then return end
    h.pestWatch=now+.5
    local best,bd,left,forecast
    for _,v in ipairs(TheSim:FindEntities(here.x,0,here.z,30,{"spider","_combat"},omit)) do
        if KINDS[v.prefab] and now>=(h.pestSkip[v] or 0) and alive(v) then
            local moving=night and approaching(v,home,h.actor)
            local gap=moving or (not night or dawn) and crossing(v,home,h.actor,dawn)
            local predicted=night and not moving
            if gap and (not left or forecast and not predicted or forecast==predicted and gap<left)
                and h.actor.components.combat:CanTarget(v) and Pest.Knot(h,v,moving and home) then
                local nav,p=require("wicker_land_navigation"),v:GetPosition()
                if nav.Leg(h.actor,here,p,true) or nav.Itinerary(h.actor,here,p,true) then
                    best,bd,left,forecast=v,here:Dist(p),gap,predicted
                end
            end
        end
    end
    return best,bd,left,forecast
end

function Pest.Near(h,home,owner)
    if not allowed(h,home,owner) then h.pest=nil return end
    local now=GetTime()
    local here=h.actor:GetPosition()
    local night=TheWorld.state.isnight
    local held=h.pest
    if held and held.night~=night then
        h.pest,h.pestWatch,held=nil,nil,nil
    end
    if night and not held and now<(h.pestWatch or 0) then return end
    local left=night and TheWorld.net.components.clock:GetTimeUntilPhase("day")
    local dawn=night and left<=Pest.SECONDS and require("wicker_dark").CoveredLeg(h.actor,here,here,left)
    if held and held.v:IsValid() and now<held.untilTime then
        local v=held.v
        local close=here:Dist(v:GetPosition())<=30
        if night then
            if close and approaching(v,home,h.actor) and Pest.Knot(h,v,home) then
                held.dawn=false
                return v
            end
            if close and dawn and held.dawn and crossing(v,home,h.actor,true) and Pest.Knot(h,v) then return v end
        elseif (within(h,v,home,Pest.LEASH) or held.wall and close and crossing(v,home,h.actor,false))
            and Pest.Knot(h,v,not held.wall and home) then return v end
    end
    h.pestSkip=h.pestSkip or setmetatable({},{__mode="k"})
    if held then
        if not held.night then h.pestSkip[held.v]=now+Pest.RETRY end
        h.pest=nil
    end
    if here:Dist(home)>Pest.HOME+Pest.REACH then return end
    local best,bd,wall,forecast=incoming(h,home,here,now,dawn)
    if night and not best then return end
    for _,v in ipairs(best and {} or TheSim:FindEntities(here.x,0,here.z,Pest.REACH,{"_combat"},omit)) do
        if KINDS[v.prefab] and now>=(h.pestSkip[v] or 0) and within(h,v,home,Pest.REACH) then
            local d=here:Dist(v:GetPosition())
            if (not bd or d<bd) and h.actor.components.combat:CanTarget(v) and Pest.Knot(h,v,home)
                and require("wicker_land_navigation").Leg(h.actor,here,v:GetPosition(),true) then best,bd=v,d end
        end
    end
    if not best then return end
    h.pest={v=best,untilTime=now+Pest.SECONDS,wall=wall,home=home,dawn=forecast,night=night}
    local n,loss=Pest.Knot(h,best)
    print(string.format("[Wickerbot] PEST %s d=%.0f with=%d loss=%.0f%s",best.prefab,bd,n,loss,
        wall and string.format(" wall=%.1f guid=%d",wall,best.GUID) or ""))
    return best
end

-- Stay on the lit side until daylight. Do not pull the spider or its
-- helpers through the fence by starting combat on a prediction.
local function stage(h,v,guard)
    local actor,home=h.actor,h.pest.home
    local here,there=actor:GetPosition(),v:GetPosition()
    local d=here:Dist(there)
    local dark=require("wicker_dark")
    local field=require("wicker_field_safety")
    local function safe(point)
        local from=actor:GetPosition()
        return dark.CoveredLeg(actor,from,point,TheWorld.net.components.clock:GetTimeUntilPhase("day"))
            and field.SafeLeg(actor,from,point,false)
    end
    local step=math.min(Pest.LEASH,d-Pest.REACH)
    while step>=1 do
        local p=here+(there-here)*(step/d)
        if safe(p) then
            local walk=BufferedAction(actor,nil,ACTIONS.WALKTO,nil,p)
            walk.wickerStep="WATCH_FENCE"
            walk.validfn=function()
                return TheWorld.state.isnight and guard() and crossing(v,home,actor,true)~=nil and safe(p)
            end
            h.submit(walk)
            return true
        end
        step=step/2
    end
    return false,"holding the lit side of the fence",.5,"combat_cooldown"
end

function Pest.Work(h,v)
    local function guard()
        local watch=h.pest
        if not watch or watch.v~=v or not alive(v) then return false end
        local intercept=watch.night and not watch.dawn
        return (not intercept or TheWorld.state.isnight and approaching(v,watch.home,h.actor)~=nil)
            and Pest.Knot(h,v,(intercept or not watch.wall) and watch.home)~=nil
    end
    if not guard() then return false,"pest out of reach",.25,"combat_cooldown" end
    if h.pest.dawn then return stage(h,v,guard) end
    require("wicker_combat_targets").Assist(v,Pest.SECONDS,"generic",guard)
    local acted,why,delay,signal=require("wicker_combat").Work(h,v)
    if not acted and not signal then
        -- No footing for it: back to the chore at once.
        h.pestSkip[v],h.pest=GetTime()+Pest.RETRY,nil
        return false,why,.25,"combat_cooldown"
    end
    return acted,why,delay,signal
end

return Pest
