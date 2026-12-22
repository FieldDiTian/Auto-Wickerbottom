-- Wickerbottom's response to the Possessed Varg. Combat remains
-- bound to the same target through the ordinary pursuit/raid worker.
local Profiles=require("wicker_combat_profiles")
local Gear=require("wicker_combat_gear")
local Cave=require("wicker_combat_cave")
local Varg={}

-- SGwarg snaps its breath to a 45-degree heading on entry.
-- A staff cast takes eight frames. The first sweep starts at f20.
function Varg.BreathWindow(name,t)
    return name=="flamethrower_pre" and t<=9*FRAMES
end

local function safe(a,pt,clearLeg)
    return TheWorld.Map:IsPassableAtPoint(pt:Get()) and not TheWorld.Map:IsGroundTargetBlocked(pt)
        and not require("wicker_keepout").Contains(pt) and clearLeg(a,pt,pt,{})
end

local function blink(h,v,goal,clearLeg,step)
    local a=h.actor
    if GetTime()<(h.blinkAfter or 0) or a.components.sanity.current<35 then return end
    local staff=Cave.find(h,function(i)
        return i.prefab=="orangestaff" and i.components.blinkstaff and i.components.finiteuses:GetUses()>0
    end)
    if not staff or not Cave.equip(h,staff) then return end
    local act=h.findAction(a.components.playeractionpicker:GetPointActions(goal,staff,true),ACTIONS.BLINK)
    if not act then return end
    local window,native=v.sg.statemem,act.validfn
    act.wickerStep,act.wickerDuelTarget,act.wickerLanding=step,v,goal
    act.validfn=function(action)
        return v:IsValid() and not v.components.health:IsDead() and v.sg.statemem==window
            and a.components.inventory:GetEquippedItem(EQUIPSLOTS.HANDS)==staff and Gear.CanSpend(h,staff)
            and safe(a,goal,clearLeg) and (not native or native(action))
    end
    -- SGwilson hides the actor in transit. Keep the same fight through
    -- that brief target loss, only after BLINK actually goes through.
    if v.components.combat.target==a then
        act:AddSuccessAction(function()
            local spaced=step=="DUEL_VARG_SPACE"
            a._wickerVargLanding={boss=v,spaced=spaced,expires=GetTime()+(spaced and 2.5 or 1.1)}
        end)
    end
    h.blinkAfter=GetTime()+.6
    h.submit(act)
    return true
end

-- A howl reading position is 13.6 units out. If quicktele breaks
-- aggro there, the native one-second retarget scan only reaches 10.
-- Walk inside the scan once. Never set a target on either character.
function Varg.Refocus(h,v,clearLeg)
    local a=h.actor
    local leg=a._wickerVargLanding
    local radius=TUNING.WARG_TARGETRANGE or 10
    local function eligible()
        return leg and leg.spaced and leg.boss==v and leg==a._wickerVargLanding
            and GetTime()<leg.expires and v:IsValid() and not v.components.health:IsDead()
            and not v.components.combat.target and a:IsNear(v,15) and not a:IsNear(v,radius-.5)
            and a.components.health:GetPercent()>.62
    end
    -- Leaving quicktele can cancel the first WALKTO before any motion.
    -- Only a completed step counts. Retry during the original expiry
    -- window without extending it or changing the selected Varg.
    if not eligible() or leg.approached or GetTime()<(leg.retry or 0) or a.sg:HasStateTag("busy")
        or a.sg.currentstate and a.sg.currentstate.name=="quicktele" then return false end
    local here,there=a:GetPosition(),v:GetPosition()
    local goal=there+(here-there)*((radius-1.5)/here:Dist(there))
    if not clearLeg(a,here,goal) then return false end
    local walk=BufferedAction(a,nil,ACTIONS.WALKTO,nil,goal)
    walk.wickerStep,walk.wickerDuelTarget="DUEL_VARG_REFOCUS",v
    walk.validfn=function()
        return eligible() and clearLeg(a,a:GetPosition(),goal)
    end
    leg.retry=GetTime()+.2
    walk:AddSuccessAction(function() leg.approached=true end)
    if TheWorld._wickerDuelTrace then
        print(string.format("[Wickerbot] VARG refocus dist=%.1f remaining=%.2f",here:Dist(there),leg.expires-GetTime()))
    end
    h.submit(walk)
    return true
end

function Varg.Dodge(h,v,clearLeg)
    local a=h.actor
    if v.prefab~="mutatedwarg" or a.sg:HasStateTag("busy") or not a:IsNear(v,12)
        or not Varg.BreathWindow(v.sg.currentstate.name,Profiles.TimeInState(v)) then return end
    local move=Profiles.Move(v,Profiles.Get(v))
    if Profiles.OutsideArc(a,v,move) and not a:IsNear(v,2.6) then return end
    local b=v:GetPosition()
    for _,turn in ipairs({180,155,-155,130,-130}) do
        local angle=-(v.Transform:GetRotation()+turn)*DEGREES
        local pt=b+Vector3(math.cos(angle),0,math.sin(angle))*3
        if safe(a,pt,clearLeg) then return blink(h,v,pt,clearLeg,"DUEL_VARG_BLINK") end
    end
end

-- Frame ten of howl calls hounds. The Varg can bite again around
-- frame 58, just as the book takes effect. Leave room for the chase.
function Varg.CanRead(t,d,speed)
    return t<1.35 and d>=11 and 1.5-t+(d-4.5)/math.max(1,speed)+11*FRAMES>62*FRAMES
end

local function alone(a,pt)
    for _,other in ipairs(AllPlayers) do
        if other~=a and other:IsValid() and pt:DistSq(other:GetPosition())<31^2 then return false end
    end
    return true
end

-- Aim across the pack's approach. A dog in line with the
-- chase can be hit by the breath and immediately bite its leader.
function Varg.Space(b,pt,pack,ok)
    if #pack==0 then return end
    local best,score
    local theta=math.atan2(pt.z-b.z,pt.x-b.x)
    for i=0,15 do
        local angle=theta+i*math.pi/8
        local dir=Vector3(math.cos(angle),0,math.sin(angle))
        local goal=b+dir*13.6
        local cost=.05*pt:Dist(goal)
        local nearest=math.huge
        for _,q in ipairs(pack) do
            local d=q:Dist(goal)
            nearest=math.min(nearest,d)
            cost=cost+math.abs(d-33)+math.max(0,(q-b):Dot(dir)-6)*2
        end
        if nearest>=23 and nearest<37 and (not score or cost<score) and ok(goal) then
            best,score=goal,cost
        end
    end
    return best
end

-- Keep the landing inside the retarget radius, on the far side of
-- the pack. Quick food still needs twelve uninterrupted frames.
function Varg.MealPoint(b,here,pack,clear)
    local best,score
    for k=0,15 do
        local angle=k*math.pi/8
        local pt=b+Vector3(math.cos(angle),0,math.sin(angle))*9.3
        local gap=math.huge
        for _,pos in ipairs(pack) do gap=math.min(gap,pt:Dist(pos)) end
        local travel=pt:Dist(here)
        if gap>=8 and gap<math.huge and travel>=6 and travel<32 and (not best or gap>score) and clear(pt) then
            best,score=pt,gap
        end
    end
    return best
end

function Varg.MealExit(h,v,clearLeg)
    local a=h.actor
    local p=a:GetPosition()
    local pack,urgent={},false
    for _,o in ipairs(TheSim:FindEntities(p.x,0,p.z,23,{"_combat"},{"INLIMBO","playerghost"})) do
        local c=o.components
        if o~=v and o~=a and c.combat and c.combat.target==a and c.health and not c.health:IsDead() then
            pack[#pack+1]=o:GetPosition()
            if a:IsNear(o,6) and not (c.combat:InCooldown() and c.combat:GetCooldown()>.65) then urgent=true end
        end
    end
    if not urgent then return false end
    if v.components.combat.target==a and a:IsNear(v,12) and GetTime()>=(h.vargMealAfter or 0) then
        local pt=Varg.MealPoint(v:GetPosition(),p,pack,function(goal)
            return safe(a,goal,clearLeg) and alone(a,goal)
        end)
        if pt and blink(h,v,pt,clearLeg,"DUEL_VARG_MEAL") then
            h.vargMealAfter=GetTime()+2.5
            return true
        end
    end
    return false,true
end

function Varg.Howl(h,v,clearLeg)
    local a=h.actor
    if v.prefab~="mutatedwarg" or v.sg.currentstate.name~="howl" or a.sg:HasStateTag("busy")
        or h.readHowl==v.sg.statemem or v.components.combat.target~=a then return end
    local t=Profiles.TimeInState(v)
    local book=t<1.35 and Gear.SleepBook(h)
    if not book then return end
    local b,pt=v:GetPosition(),a:GetPosition()
    if not alone(a,pt) then return end
    local pack={}
    for e in pairs(v.components.leader.followers) do
        if e:IsValid() and e.components.sleeper and not e.components.sleeper:IsAsleep()
            and not e.components.health:IsDead() and not e:IsInLimbo() and e.entity:IsVisible() and a:IsNear(e,38) then
            pack[#pack+1]=e:GetPosition()
        end
    end
    if Varg.CanRead(t,pt:Dist(b),v.components.locomotor:GetRunSpeed()) then
        local near=false
        for _,q in ipairs(pack) do if q:DistSq(pt)<=35^2 then near=true break end end
        if not near then return end
        for _,e in ipairs(TheSim:FindEntities(pt.x,0,pt.z,13,{"_combat"},{"INLIMBO","playerghost"})) do
            if e~=v and e.components.combat and e.components.combat.target==a then return end
        end
        local started=h:inventoryAction(book,ACTIONS.READ,function()
            return v:IsValid() and not v.components.health:IsDead() and Gear.CanSpend(h,book) and alone(a,a:GetPosition())
        end,"DUEL_VARG_READ")
        if started then
            h.readHowl=v.sg.statemem
            h.duelCalm={v=v,untilTime=GetTime()+58*FRAMES+.3}
            return true
        end
    elseif t<.7 and a:IsNear(v,10) and h.howlJump~=v.sg.statemem then
        -- A later howl can overlap a pending flame or an earlier wave.
        -- Keep the staff ready for that flame instead.
        local cd=v.components.timer and v.components.timer:GetTimeLeft("flamethrower_cd")
        if not cd or cd<2.9 then return end
        if t<11*FRAMES then
            return false,"waiting for howl",math.max(FRAMES,11*FRAMES-t),"combat_cooldown"
        end
        local goal=Varg.Space(b,pt,pack,function(q) return safe(a,q,clearLeg) and alone(a,q) end)
        if goal and blink(h,v,goal,clearLeg,"DUEL_VARG_SPACE") then
            h.howlJump=v.sg.statemem
            return true
        end
    end
end

-- Before the breath locks, let it face a clear lane. A straight retreat
-- draws the whole pack through the sweep. Use a short chord of the ring,
-- never a path through the Varg, then observe the approaching dogs again.
function Varg.Turn(b,pt,pack,radius,clear)
    local off=pt-b
    if #pack==0 or off:LengthSq()<1 or off:LengthSq()>8^2 then return end
    local function exposure(dir)
        local risk=0
        -- SGwarg rounds to the nearest eighth turn. At close range
        -- the sweep also reaches dogs just beyond the edge of the cone.
        local step=math.pi/4
        local angle=math.floor(math.atan2(dir.z,dir.x)/step+.5)*step
        local facing=Vector3(math.cos(angle),0,math.sin(angle))
        for _,q in ipairs(pack) do
            local delta=q-b
            local d=delta:Length()
            if d>1 and d<28 then
                -- The sweep turns 45 degrees either side. Keep a small
                -- continuous term to move out of a dangerous heading
                -- even when the first step stays in the same sector.
                local projected=delta:Dot(facing)/d
                local direct=delta:Dot(dir)/d
                risk=risk+math.max(0,projected+.1)*(28-d)+math.max(0,direct)*2
            end
        end
        return risk
    end
    local start=exposure(off:GetNormalized())
    if start<=0 then return end
    local theta=math.atan2(off.z,off.x)
    local best,cost=nil,start
    for _,turn in ipairs({70,-70,45,-45}) do
        local angle=theta+turn*math.pi/180
        local dir=Vector3(math.cos(angle),0,math.sin(angle))
        local goal=b+dir*radius
        local score=exposure(dir)+pt:Dist(goal)*.18
        local leg=goal-pt
        local u=math.max(0,math.min(1,-off:Dot(leg)/leg:LengthSq()))
        if score<cost and (off+leg*u):LengthSq()>=2^2 and clear(goal) then
            best,cost=goal,score
        end
    end
    return best
end

-- Give the faster hounds a short head start on their leader.
-- Minion gets first refusal on dogs already in sword range.
function Varg.Draw(b,pt,pack,clear)
    local off=pt-b
    if off:LengthSq()<1 or off:LengthSq()>=7^2 then return end
    local theta=math.atan2(off.z,off.x)
    local best,cost
    for _,turn in ipairs({0,35,-35,65,-65}) do
        local angle=theta+turn*math.pi/180
        local dir=Vector3(math.cos(angle),0,math.sin(angle))
        local goal=pt+dir*3.4
        local nearest=math.huge
        for _,q in ipairs(pack) do
            if q:DistSq(pt)<22^2 then nearest=math.min(nearest,q:Dist(goal)) end
        end
        -- Exit slightly across their path, without turning back through
        -- the boss or walking into a dog that is already next to us.
        local score=math.abs(nearest-8)+math.abs(turn)*.016
        if nearest>=4 and nearest<math.huge and (not cost or score<cost) and clear(goal) then
            best,cost=goal,score
        end
    end
    return best
end

-- She stands three units behind the Varg when the sweep hits dogs
-- outside her range. Keep the next attack free as one runs back into
-- range. Stop waiting after one swing even if it gets stuck.
function Varg.Hold(h,v,dog)
    if not dog then return false end
    local last=h.vargHold
    local now=GetTime()
    if not last or last.boss~=v or last.dog~=dog and now-last.since>=1.5 then
        last={boss=v,dog=dog,since=now}
        h.vargHold=last
    end
    return now-last.since<.45
end

-- The first wave can already be in the flame before the usual
-- 1.5-second flank warning. Move early only while it is closing.
function Varg.LeadWindow(a,v)
    if v.prefab~="mutatedwarg" or v.components.combat.target~=a or v.sg:HasStateTag("attack")
        or v.sg:HasStateTag("staggered") then return false end
    local left=v.components.timer and v.components.timer:GetTimeLeft("flamethrower_cd")
    return left and left>1.5 and left<=3.1
end

function Varg.Steer(h,v,radius,clearLeg)
    local a=h.actor
    if a.sg:HasStateTag("busy") or not a:IsNear(v,8) then return end
    local pack,seen={},{}
    for _,e in ipairs(Profiles.Minions(v,a)) do
        if not seen[e] and e:IsValid() and not e:IsInLimbo() and e.entity:IsVisible()
            and e.components.health and not e.components.health:IsDead() and Profiles.VargHound(a,v,e) then
            pack[#pack+1]=e:GetPosition()
            seen[e]=true
        end
    end
    local pt=a:GetPosition()
    if #pack==0 then return end
    local function clear(goal) return clearLeg(a,pt,goal,{}) end
    local early=radius==nil
    local b=v:GetPosition()
    -- Keep moving sideways in the lead window too. A nil radius used
    -- to disable the entire early reaction. A short leg is enough to
    -- check the pack again before the Varg fixes its heading.
    local q=Varg.Turn(b,pt,pack,radius or 4.5,clear)
    if not q then return end
    local issued=GetTime()
    local act=BufferedAction(a,nil,ACTIONS.WALKTO,nil,q)
    act.wickerStep,act.wickerDuelTarget=early and "DUEL_VARG_LEAD" or "DUEL_VARG_TURN",v
    act.validfn=function()
        return v:IsValid() and not v.components.health:IsDead() and v.components.combat.target==a
            and not v.sg:HasStateTag("attack") and not v.sg:HasStateTag("staggered")
            and (not early or GetTime()-issued<.55 and Varg.LeadWindow(a,v))
            and clearLeg(a,a:GetPosition(),q,{})
    end
    h.submit(act)
    return true
end

return Varg
