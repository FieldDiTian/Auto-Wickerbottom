-- The vine has its own health pool. Cutting it buys time on just its
-- parent. The other plants can still swing, even during the last strike.
local Shade=require("wicker_brightshade")
local Access=require("wicker_brightshade_access")
local Gear=require("wicker_combat_gear")
local Move=require("wicker_combat_movement")
local Targets=require("wicker_combat_targets")
local Range=require("wicker_home_range")
local Keep=require("wicker_keepout")
local Hunger=require("robot/homeostasis").Hunger
local Fight={}
local PLANT="lunarthrall_plant"
local HEAD="lunarthrall_plant_vine_end"

local function alive(v)
    return v and v:IsValid() and v.components.health and not v.components.health:IsDead()
end

local plant=Access.Root

-- The wake task survives the tired_hit animation. Checking the state name
-- alone would let her strike the instant before the four-frame retaliation.
local function left(v)
    if not v.tired then return 0 end
    if v.waketask then return GetTaskRemaining(v.waketask) end
    return v.resttask and GetTaskRemaining(v.resttask)+TUNING.LUNARTHRALL_PLANT_WAKE_TIME or 0
end

local function active(h)
    local c=h.actor.components
    local other=h.actor._wickerLastAttacker
    if other and not plant(other) and require("wicker_pursuit").Active(h.actor,other) then return false end
    return not Targets.AtFloor(c.health) and not c.health:IsDead()
        and c.hunger:GetPercent()>Hunger.CRISIS
        and not c.temperature:IsFreezing() and not c.temperature:IsOverheating()
        and not (c.rider and c.rider:IsRiding()) and not require("wicker_dark").Unsafe(h.actor)
        and not (h.shadeRetry and GetTime()<h.shadeRetry)
end

-- Allow about ten landed body blows per opening after the approach and
-- retreat. Every overlapping plant can send another vine in the next wave,
-- including neighbors outside a Hunt tile. A short-lived blade can spend
-- all its uses on vines without freeing a single crop.
local function enough(h,v,plan,selected,home)
    local uses=Gear.WearLeft(h.actor,plan.weapon)
    if uses==math.huge then return true end
    local hits,plants=0,0
    Shade.VisitNearby(v:GetPosition(),TUNING.LUNARTHRALL_PLANT_RANGE,function(root)
        if root.prefab~=PLANT or Access.Blocked(h.actor,root) then return end
        plants=plants+1
        if root==v or not selected and Range.Contains(home,root:GetPosition(),Range.StorageRadius) then
            hits=hits+math.ceil(root.components.health.currenthealth/plan.damage)
        end
    end)
    local vineHits=math.ceil(TUNING.LUNARTHRALL_PLANT_VINE_HEALTH/plan.damage)
    return uses>=hits+math.ceil(hits/10)*plants*vineHits
end

local function kit(h,v,selected,home)
    local items=Gear.Items(h)
    local plan
    for _,item in ipairs(items) do
        if Gear.Melee(item,v) then
            local candidate=Gear.Weapon(h.actor,v,{item},true,true,false,nil,40)
            if candidate and candidate.damage>=20 and (not plan or candidate.damage>plan.damage)
                and enough(h,v,candidate,selected,home) then plan=candidate end
        end
    end
    if not plan then return end
    local raw=TUNING.LUNARTHRALL_PLANT_END_DAMAGE
    local armor=Gear.ArmorBySlot(h.actor,v,items,raw)
    local stopped=0
    for _,slot in ipairs({EQUIPSLOTS.HEAD,EQUIPSLOTS.BODY}) do
        local piece=armor[slot]
        if piece and not require("wicker_amulet").Is(piece.item) then
            stopped=math.max(stopped,piece.n)
            if piece.n>0 and not plan.equip and not piece.item.components.equippable:IsEquipped() then plan.equip=piece.item end
        end
    end
    if stopped>=raw*.5 then return plan end
end

local function atHome(actor,home,v)
    return Range.Contains(home,v:GetPosition(),Range.StorageRadius) and not Access.Blocked(actor,v)
end

local function nearest(actor,home,radius)
    local best,score
    local p=actor:GetPosition()
    Shade.VisitNearby(p,radius,function(v)
        if v.prefab==PLANT then
            local d=v:GetPosition():DistSq(p)
            if (not score or d<score) and atHome(actor,home,v) then best,score=v,d end
        end
    end)
    return best
end

-- A field may be completely fenced off by the avoidance radius. Notice
-- the plants before asking a chore to find a route through that radius.
function Fight.AtHome(h,home)
    local s=TheWorld.components.wicker_survivor
    if not s or s.moveOrder or s.playerOrder or s.standby or s.follow or not home then return end
    local best=nearest(h.actor,home,30)
    if best and h.actor.components.hunger:GetPercent()>Hunger.URGENT and active(h) and kit(h,best,nil,home) then return best end
end

local function state(v)
    return v.sg and v.sg.currentstate and v.sg.currentstate.name
end

-- Read *all* heads, not just the plant that triggered the danger worker.
-- The stock vine's only damaging frame is 17. A waking plant hits on 4-6.
local function danger(v,actor,dist)
    if v.prefab==HEAD then
        -- With several heads emerging together a committed swing can
        -- consume most of the next head's windup. Leave before it starts.
        -- An already emerged head can also strike straight from idle at
        -- animover. At point blank, waiting for frame one is too late.
        local idle=state(v)=="idle" and v.mode=="attack" and v.components.combat.target==actor
            and dist<TUNING.LUNARTHRALL_PLANT_VINE_INITIATE_ATTACK
        if state(v)=="emerge" or idle then
            local radius=TUNING.LUNARTHRALL_PLANT_VINE_ATTACK_RANGE+.4
            local step=math.max(0,radius-dist)/Move.Speed(actor)
            local lead=math.max(.24,step+14*FRAMES-17*FRAMES)
            local remaining=v.AnimState:GetCurrentAnimationLength()-v.sg:GetTimeInState()
            if remaining<=lead and (not idle or (v.components.timer:GetTimeLeft("attack_cooldown") or 0)<=remaining) then
                return radius
            end
        end
        if state(v)=="attack" and v.sg:GetTimeInState()<=17*FRAMES then
            return TUNING.LUNARTHRALL_PLANT_VINE_ATTACK_RANGE+.4
        end
    elseif v.prefab==PLANT and (v.waketask and left(v)<1.2
        or state(v)=="attack" and v.sg:GetTimeInState()<=6*FRAMES) then
        return 5.2
    end
end

-- A second vine can begin a swing while her next attack is buffered.
-- Invalidate it on that frame instead of waiting for the next heartbeat.
local function watch(v)
    if v._wickerShadeWatcher then return end
    v._wickerShadeWatcher=true
    local function wake()
        local owner=TheWorld.components.wicker_survivor
        local a=owner and owner.actor
        local current=a and a._wickerBrain and a._wickerBrain.house
        if current and current.shadeFight and GetTime()-current.shadeFight.last<2 and a:IsNear(v,7) then
            current.reflex()
        end
    end
    v:ListenForEvent("newstate",function()
        if state(v)=="attack" then wake()
        elseif state(v)=="emerge" or state(v)=="idle" then
            v:DoTaskInTime(math.max(FRAMES,v.AnimState:GetCurrentAnimationLength()-.52),wake)
            v:DoTaskInTime(math.max(FRAMES,v.AnimState:GetCurrentAnimationLength()-.22),wake)
        end
    end)
end

local function threatened(actor)
    local p=actor:GetPosition()
    local hit=false
    Shade.VisitNearby(p,6,function(v)
        local r=danger(v,actor,p:Dist(v:GetPosition()))
        if r and v:GetPosition():DistSq(p)<r*r then hit=true end
    end)
    return hit
end

local function submit(h,a,v,step,valid)
    a.wickerDuelTarget=v
    a.wickerStep=step
    a.wickerShadeFight=true
    local native=a.validfn
    local order=Targets.Active()
    a.validfn=function(act)
        return (not native or native(act)) and alive(v) and not Shade.Frozen(v) and order==Targets.Active()
            and not Targets.AtFloor(h.actor.components.health)
            and (step=="SHADE_DODGE" or not Access.Blocked(h.actor,v)) and valid()
    end
    h.submit(a)
    return true
end

local function walk(h,v,q,step)
    local actor=h.actor
    Move.Equip(h,Gear.Cane(h))
    local untilTime=GetTime()+math.min(.44,actor:GetPosition():Dist(q)/Move.Speed(actor)+.1)
    local a=BufferedAction(actor,nil,ACTIONS.WALKTO,nil,q)
    return submit(h,a,v,step,function()
        return GetTime()<untilTime and (step=="SHADE_DODGE" or not threatened(actor))
    end)
end

-- When two vines come up on opposite sides, stepping straight away from
-- the first may lead right into the second or into a solid plant. Project
-- every swing onto the proposed run, including heads still emerging.
local function dodge(h,origin)
    local actor=h.actor
    local p=actor:GetPosition()
    local Nav=require("wicker_land_navigation")
    Move.Equip(h,Gear.Cane(h))
    local speed=Move.Speed(actor)
    local threats,roots={},{}
    Shade.VisitNearby(p,10,function(v)
        local offset=v:GetPosition()-p
        local radius=danger(v,actor,offset:Length())
        local impact
        if v.prefab==PLANT then
            roots[#roots+1]={p=offset,r=v:GetPhysicsRadius(.8)+actor:GetPhysicsRadius(.5)}
            impact=left(v)+4*FRAMES
        elseif v.prefab==HEAD then
            impact=17*FRAMES-v.sg:GetTimeInState()
            if state(v)=="emerge" or radius and state(v)=="idle" then
                impact=impact+v.AnimState:GetCurrentAnimationLength()
                radius=TUNING.LUNARTHRALL_PLANT_VINE_ATTACK_RANGE+.4
            end
        end
        if radius then threats[#threats+1]={offset=offset,radius=radius,impact=impact} end
    end)
    local best,score
    for i=0,15 do
        local a=i*math.pi/8
        local dx,dz=math.cos(a),math.sin(a)
        local distance,margin=0,math.huge
        for _,threat in ipairs(threats) do
            local d=threat.offset
            local dot=dx*d.x+dz*d.z
            local radius=threat.radius
            local delta=dot*dot+radius*radius-d:LengthSq()
            if delta>=0 then
                local exit=dot+math.sqrt(delta)
                distance=math.max(distance,exit)
                if exit>0 then margin=math.min(margin,threat.impact-exit/speed) end
            end
        end
        local q=p+Vector3(dx,0,dz)*(distance+.45)
        local cost=distance+math.max(0,-margin)*speed
        for _,root in ipairs(roots) do
            local d=root.p
            local t=math.min(distance+.45,dx*d.x+dz*d.z)
            if t>0 and (d.x-t*dx)^2+(d.z-t*dz)^2<root.r^2 then cost=cost+20 end
        end
        if (not score or cost<score) and not Keep.Contains(q) and Nav.Leg(actor,p,q,true,nil,true)
            and Nav.Clearance(actor,q) then best,score=q,cost end
    end
    if best then return walk(h,origin,best,"SHADE_DODGE") end
end

local function wait(h,run)
    Move.Wait(h,run,"shadeFight",2*FRAMES,true)
    return false,"等藤蔓露头或本体疲软 / Waiting for a vine or opening",2*FRAMES,"combat_cooldown"
end

local function strike(h,run,v,weapon)
    local actor=h.actor
    local c=actor.components
    if not Move.Equip(h,weapon) and c.combat:GetWeapon()~=weapon then return false,"cannot equip" end
    if c.combat:InCooldown() then return wait(h,run) end
    local a=BufferedAction(actor,v,ACTIONS.ATTACK)
    a.wickerEffect=false
    a.wickerCombat={target=v,weapon=weapon,onConfirmed=function()
        run.progress=GetTime()
        if v.prefab==PLANT then run.bodyHit=run.progress end
    end}
    local start=GetTime()
    return submit(h,a,v,v.prefab==PLANT and "SHADE_BODY" or "SHADE_VINE",function()
        return c.combat:GetWeapon()==weapon and not threatened(actor) and GetTime()-start<1.5
            and (v.prefab==HEAD and actor:IsNear(v,5) or v.prefab==PLANT and left(v)>1.15)
    end)
end

function Fight.Work(h,threat)
    local actor=h.actor
    local s=TheWorld.components.wicker_survivor
    if not active(h) or s.moveOrder then return false,"avoiding brightshades" end
    local order=Targets.Active()
    local mark=order and Targets.Current(order)
    local selected=plant(mark)
    local home=h.currentHome and h.currentHome()
    local root=selected or plant(threat)
    if selected then
        if Access.Blocked(actor,mark) then return false,"protected plant" end
    else
        if order or s.standby or s.playerOrder or s.follow then return false,"outside assignment" end
        -- The danger scan can return a protected neighbor first. It still
        -- threatens her, but must never become the target of this fight.
        if not root or not atHome(actor,home,root) then
            root=home and nearest(actor,home,TUNING.LUNARTHRALL_PLANT_RANGE+2)
            if not root then return false,"no accessible plant" end
        end
    end
    local plan=kit(h,root,selected,home)
    if not plan then return false,"no kit" end
    local now=GetTime()
    local run=h.shadeFight
    if not run or now-run.last>3 or run.order~=order then
        run={progress=now,bodyHit=now,order=order}
        h.shadeFight=run
    end
    run.last=now
    if now-run.progress>14 or now-run.bodyHit>60 then
        h.shadeFight=nil
        h.shadeRetry=now+15
        return false,"no progress"
    end

    local p=actor:GetPosition()
    local urgent,hold
    local vine,body,vscore,bscore
    Shade.VisitNearby(p,20,function(v)
        local dist=p:Dist(v:GetPosition())
        if v.prefab==HEAD then watch(v) end
        local radius=danger(v,actor,dist)
        if radius then
            if dist<radius then urgent=v
            elseif dist<radius+2 then hold=true end
        end
        if v.prefab==HEAD and dist<4.5 and v.components.combat.target==actor
            and (v.sg:HasStateTag("emerged") or v:HasTag("weakvine"))
            and not v:HasTag("noattack") and actor.components.combat:CanTarget(v) and not Access.Blocked(actor,v) then
            local parent=plant(v)
            local priority=selected and (selected==parent and 0 or 10)
                or parent and parent.components.health:GetPercent()*10 or 10
            local n=priority+dist+v.components.health:GetPercent()*4+(state(v)=="emerge" and -2 or 0)
            if not vscore or n<vscore then vine,vscore=v,n end
        elseif v.prefab==PLANT and left(v)>1.6+math.max(0,dist-plan.reach)/Move.Speed(actor)
            and (selected and v==selected or not selected and atHome(actor,home,v)) then
            local n=dist+v.components.health:GetPercent()*20
            if not bscore or n<bscore then body,bscore=v,n end
        end
    end)
    if urgent then return dodge(h,urgent) end
    -- A second tired plant may be on the far side of one that's waking.
    -- Don't turn back across the radius before the final impact frame.
    if hold then return wait(h,run) end
    if plan.equip then
        local picker=actor.components.playeractionpicker
        local a=h.findAction(picker:GetInventoryActions(plan.equip,false),ACTIONS.EQUIP)
            or h.findAction(picker:GetInventoryActions(plan.equip,true),ACTIONS.EQUIP)
        if not a then return false,"cannot equip" end
        a.wickerStep="SHADE_ARMOR"
        a.wickerDuelTarget=root
        local native=a.validfn
        a.validfn=function(act) return (not native or native(act)) and not Access.Blocked(actor,root) end
        h.submit(a)
        return true
    end
    -- A slow weapon can spend a whole opening on a neighboring vine.
    -- Take the opening first. An incoming swing still cancels the hit.
    if body then
        if not actor:IsNear(body,plan.reach+.7) then return walk(h,body,body:GetPosition(),"SHADE_CLOSE") end
        return strike(h,run,body,plan.weapon)
    end
    if vine then return strike(h,run,vine,plan.weapon) end
    if not actor:IsNear(root,TUNING.LUNARTHRALL_PLANT_RANGE-2) then
        local q=root:GetPosition()
        return walk(h,root,q+(p-q):GetNormalized()*8,"SHADE_LURE")
    end
    return wait(h,run)
end

return Fight
