-- Turn nearby activity into an observation. A fight already under way
-- keeps its controller until the exchange has ended.
local Health=require("robot/homeostasis").Health
local Encounter={}
function Encounter.Classify(kind,r)
    if kind~="pursuit" and kind~="pond_animals" and kind~="mutant_bird" then return end
    if r.hunting or r.committed or r.engaged or r.epic or r.pressed or r.hit or r.windup
        or r.health<Health.INJURED or r.targeting and r.distance<=r.reach then return "engaged" end
    if kind=="mutant_bird" and not r.working then return "opportunity" end
    return "nearby"
end

local function contactRadius(actor,combat)
    local reach=combat and combat.GetAttackRange and combat:GetAttackRange() or 0
    local radius=actor.GetPhysicsRadius and actor:GetPhysicsRadius(0) or 0
    return math.max(3,reach+radius+1.5)
end

-- Ordinary work can start while a nearby creature has no target. Its
-- first state change may precede the next census. Wake the real arbiter,
-- and hand observation over to the active controller once it is bound.
function Encounter.Track(brain,tracked,nearby)
    local actor=brain.actor
    local live={}
    for _,v in ipairs(nearby) do
        local c=v.components
        if c.combat and c.health and not c.health:IsDead() then
            live[v]=true
            local watch=tracked[v]
            if not watch then
                watch={}
                tracked[v]=watch
                watch.changed=function(source)
                    if not tracked[source] or not source:IsValid() or actor.components.health:IsDead() then return end
                    local fight=brain.house.duel
                    if fight and fight.v==source then return end
                    local combat=source.components.combat
                    if combat and combat.target==actor and source.sg and source.sg:HasStateTag("attack")
                        and actor:IsNear(source,contactRadius(actor,combat)+1.5) then
                        brain:ReflexTick()
                    end
                end
                actor:ListenForEvent("newstate",watch.changed,v)
            end
            local targeting=c.combat.target==actor
            local close=targeting and actor:IsNear(v,contactRadius(actor,c.combat))
            if close and not watch.close then brain:ReflexTick()
            elseif targeting and not watch.targeting then brain:WakeForDecision() end
            watch.close,watch.targeting=close,targeting
        end
    end
    for v,watch in pairs(tracked) do
        if not live[v] then
            if v:IsValid() then actor:RemoveEventCallback("newstate",watch.changed,v) end
            tracked[v]=nil
        end
    end
end

function Encounter.Observe(actor,kind,v,owner,current,cave,pressed)
    if kind~="pursuit" and kind~="pond_animals" and kind~="mutant_bird" then return end
    if not v or not v.IsValid or not v:IsValid() then return end
    local combat=v.components.combat
    local targeting=combat and combat.target==actor
    local order=owner.playerOrder
    local r={health=actor.components.health:GetPercentWithPenalty(),targeting=targeting,
        hunting=order and order.kind=="hunt" and not order.cancel,epic=v:HasTag("epic"),
        committed=require("wicker_commitment_live").Bound(v),
        working=order or cave or owner.standby or owner.follow or current and (current.tier or 0)<5,
        engaged=current and current.tier==5,pressed=pressed,
        hit=actor._wickerLastAttacker==v and GetTime()-(actor._wickerHitTime or 0)<2,
        windup=actor._wickerWindupBy==v and GetTime()-(actor._wickerWindupTime or 0)<1.5,
        distance=math.sqrt(actor:GetDistanceSqToInst(v)),reach=contactRadius(actor,combat)}
    local mode=Encounter.Classify(kind,r)
    local close=targeting and r.distance<=r.reach or r.hit or r.windup or r.pressed
    if mode~="nearby" then return nil,close end
    local p=v:GetPosition()
    return {kind=kind,x=p.x,z=p.z,radius=r.reach,active=targeting or false},false
end

-- A hound 15 away was the pursuer and nothing to fight yet, and with it went
-- the frogs already on her: she took 34 damage picking up twigs between
-- them (SV1). What bites her under a distant pursuer is still the danger.
function Encounter.Beneath(actor,kind)
    local Pond=require("wicker_pond_threat")
    return kind=="pursuit" and Pond.Pressed(actor) and Pond.Observe(actor) or nil
end

function Encounter.Cost(row,a,b)
    if not row or not a or not b or not b.x or not a.x then return 0 end
    local dx,dz=b.x-a.x,b.z-a.z
    local x,z=row.x-a.x,row.z-a.z
    local t=math.min(1,math.max(0,(dx*x+dz*z)/math.max(.01,dx*dx+dz*dz)))
    local d=math.sqrt((x-dx*t)^2+(z-dz*t)^2)
    return (row.active and 2 or 1)*math.max(0,1+row.radius-d)
end
return Encounter
