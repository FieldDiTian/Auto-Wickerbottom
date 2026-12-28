-- Small hostile creatures beside her work. She used to leave a spider alone
-- until it had bitten her, and was taken below half by them (SV1). The user's
-- rule: near home, kill the small ones in passing and go back to the chore.
-- The Moonblind birds have had this from the start (Combat.ClearBird).
-- Nothing here makes a trip: what is not beside her is left alone, and so is
-- whatever the estimate says would cost too much.
local Pest={}
Pest.REACH,Pest.LEASH=10,15      -- from her: to start on it, to stay with it
Pest.HOME=40                     -- from the hearth
Pest.LOSS,Pest.HEALTH=.2,.6
Pest.RETRY,Pest.SECONDS=20,15
Pest.MIN_DAMAGE=27
local omit={"INLIMBO","playerghost","FX"}
-- call: who comes with it, from how far. bite and period as in tuning.lua.
local KINDS={
    spider={kin="spider",call=12,bite="SPIDER_DAMAGE",period=3},
    spider_warrior={kin="spider",call=12,bite="SPIDER_WARRIOR_DAMAGE",period=4},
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

-- Everything that would answer the first blow, or nothing when it is no fight
-- to start: a frog rain, a fire hound, somebody else's quarry.
function Pest.Knot(h,v)
    local kind=v and KINDS[v.prefab]
    if not kind or not alive(v) then return end
    local c=v.components
    if not c.combat or c.combat.target and c.combat.target~=h.actor or c.follower and c.follower:GetLeader()
        or c.sleeper and c.sleeper:IsAsleep() then return end
    local Pond=require("wicker_pond_threat")
    local p,n,health=v:GetPosition(),0,0
    local call=kind.spring and SpringCombatMod and SpringCombatMod(kind.call) or kind.call
    for _,o in ipairs(TheSim:FindEntities(p.x,0,p.z,call,{kind.kin},omit)) do
        if alive(o) then
            if not KINDS[o.prefab] or Pond.RainFrog(o) then return end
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
    if not home or TheWorld:HasTag("cave") or not (w.isday or w.isdusk) then return false end
    if owner and (owner.playerOrder or owner.moveOrder or owner.standby or owner.follow or owner.commitment or owner.retreat) then return false end
    if c.rider and c.rider:IsRiding() or c.health:GetPercentWithPenalty()<Pest.HEALTH then return false end
    return not require("wicker_field_trip").HoundWarning()
end

local function within(h,v,home,reach)
    local here,there=h.actor:GetPosition(),v:GetPosition()
    return here:Dist(there)<=reach and there:Dist(home)<=Pest.HOME
end

function Pest.Near(h,home,owner)
    if not allowed(h,home,owner) then h.pest=nil return end
    local now=GetTime()
    local held=h.pest
    if held and held.v:IsValid() and now<held.untilTime and within(h,held.v,home,Pest.LEASH) and Pest.Knot(h,held.v) then return held.v end
    h.pestSkip=h.pestSkip or setmetatable({},{__mode="k"})
    if held then h.pestSkip[held.v]=now+Pest.RETRY h.pest=nil end
    local here=h.actor:GetPosition()
    if here:Dist(home)>Pest.HOME+Pest.REACH then return end
    local best,bd
    for _,v in ipairs(TheSim:FindEntities(here.x,0,here.z,Pest.REACH,{"_combat"},omit)) do
        if KINDS[v.prefab] and now>=(h.pestSkip[v] or 0) and within(h,v,home,Pest.REACH) then
            local d=here:Dist(v:GetPosition())
            if (not bd or d<bd) and h.actor.components.combat:CanTarget(v) and Pest.Knot(h,v)
                and require("wicker_land_navigation").Leg(h.actor,here,v:GetPosition(),true) then best,bd=v,d end
        end
    end
    if not best then return end
    h.pest={v=best,untilTime=now+Pest.SECONDS}
    local n,loss=Pest.Knot(h,best)
    print(string.format("[Wickerbot] PEST %s d=%.0f with=%d loss=%.0f",best.prefab,bd,n,loss))
    return best
end

function Pest.Work(h,v)
    local function guard() return h.pest~=nil and h.pest.v==v and Pest.Knot(h,v)~=nil end
    if not guard() then return false,"pest out of reach",.25,"combat_cooldown" end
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
