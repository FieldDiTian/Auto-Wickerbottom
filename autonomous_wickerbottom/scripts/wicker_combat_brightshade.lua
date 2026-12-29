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

-- Let the ordinary escape worker clear the vines while there is still
-- enough time to reach the hearth or light a fire (SV1). A dodge can
-- still finish if the warning arrives during an incoming strike.
local function exposed(h)
    local t=h.actor.components.temperature
    return t:IsFreezing() or t:IsOverheating()
        or t.rate and require("wicker_wetcold").Risk(h.actor,h.currentHome and h.currentHome(),true)
end

local function active(h)
    local c=h.actor.components
    -- Do not start a new lure on entering vine range while a different
    -- enemy is already chasing her. It need not have landed a hit yet.
    local function chasing(other)
        return other and not Access.IsShade(other) and require("wicker_pursuit").Active(h.actor,other)
    end
    if chasing(h.actor._wickerPursuer) or chasing(h.actor._wickerLastAttacker) then return false end
    return not Targets.AtFloor(c.health) and not c.health:IsDead()
        and c.hunger:GetPercent()>Hunger.CRISIS
        and not exposed(h)
        and not (c.rider and c.rider:IsRiding()) and require("wicker_dark").FightLight(h.actor)
        and not (h.shadeRetry and GetTime()<h.shadeRetry)
end

local function blocksMachine(h,home,v)
    return h.blockedFlinger and require("wicker_flingomatic").BlockedBy(home,h.blockedFlinger,v)
end

-- Allow about ten landed body blows per opening after the approach and
-- retreat. Every overlapping plant can send another vine in the next wave,
-- including neighbors outside a Hunt tile. A short-lived blade can spend
-- all its uses on vines without freeing a single crop.
-- The next blade in her pack takes over when this one breaks: with a sword
-- at 36 uses and a sound axe beside it she left one standing in her camp for
-- eight days, and it kept her from her food (E05).
local function enough(h,v,plan,selected,home,spare)
    local uses=Gear.WearLeft(h.actor,plan.weapon)
    if uses<math.huge then uses=uses+(spare or 0)/plan.damage end
    if uses==math.huge then return true end
    local hits,plants=0,0
    Shade.VisitNearby(v:GetPosition(),TUNING.LUNARTHRALL_PLANT_RANGE,function(root)
        if root.prefab~=PLANT or Access.Blocked(h.actor,root) then return end
        plants=plants+1
        if root==v or not selected and (Range.Contains(home,root:GetPosition(),Range.StorageRadius)
            or blocksMachine(h,home,root)) then
            hits=hits+math.ceil(root.components.health.currenthealth/plan.damage)
        end
    end)
    local vineHits=math.ceil(TUNING.LUNARTHRALL_PLANT_VINE_HEALTH/plan.damage)
    return uses>=hits+math.ceil(hits/10)*plants*vineHits
end

-- `begun`: a fight under way is not dropped because the count of blows left no
-- longer covers the whole field. She left and came back six times in a day,
-- the plant healed in between, and the last time the vines had her (E05).
local function kit(h,v,selected,home,why,begun)
    -- At two fifths speed even an armored worker cannot leave the
    -- vine's strike radius. Let the storm gear worker restore vision
    -- before volunteering, and keep the goggles on with body armor.
    local actor=h.actor
    local c=actor.components
    local storms=TheWorld.net and TheWorld.net.components and TheWorld.net.components.moonstorms
    local storm=c.stormwatcher and require("wicker_season_gear").InStorm(actor)
        or storms and storms:IsPointInMoonstorm(v:GetPosition())
    if storm and not selected and not (c.playervision and c.playervision:HasGoggleVision()) then return end
    local items=Gear.Items(h)
    local plan
    local rows,reserve={},0
    for _,item in ipairs(items) do
        if Gear.Melee(item,v) then
            local candidate=Gear.Weapon(h.actor,v,{item},true,true,false,nil,40)
            rows[#rows+1]={item=item,candidate=candidate}
            if candidate and candidate.damage>=20 then reserve=reserve+candidate.damage*Gear.WearLeft(h.actor,item) end
        end
    end
    for _,row in ipairs(rows) do
        local item,candidate=row.item,row.candidate
        do
            if candidate and candidate.damage>=20 and (not plan or candidate.damage>plan.damage)
                and (begun or enough(h,v,candidate,selected,home,reserve-candidate.damage*Gear.WearLeft(h.actor,item))) then plan=candidate end
            if why then why[#why+1]=string.format("%s:%s/%s",tostring(item.prefab),candidate and candidate.damage or "no",tostring(Gear.WearLeft(h.actor,item))) end
        end
    end
    if not plan and not why then return end
    local raw=TUNING.LUNARTHRALL_PLANT_DAMAGE
    local armor=Gear.ArmorBySlot(h.actor,v,items,raw)
    local stopped=0
    for _,slot in ipairs({EQUIPSLOTS.HEAD,EQUIPSLOTS.BODY}) do
        local piece=armor[slot]
        if storm and slot==EQUIPSLOTS.HEAD and piece and not piece.item:HasTag("goggles") then piece=nil end
        if piece and not require("wicker_amulet").Is(piece.item) then
            stopped=math.max(stopped,piece.n)
            if why then why[#why+1]=string.format("%s=%.0f",tostring(piece.item.prefab),piece.n) end
            if piece.n>0 and plan and not plan.equip and not piece.item.components.equippable:IsEquipped() then plan.equip=piece.item end
        end
    end
    if stopped>=raw*.5 and plan then
        -- Closing with the root risks a much heavier blow than a vine.
        -- Physical absorption does not stop the planar part.
        local planar=math.max(0,TUNING.LUNARTHRALL_PLANT_PLANAR_DAMAGE-Gear.WornPlanar(actor,plan.equip))
        if c.health.currenthealth>raw-stopped+planar then return plan end
    end
end

local function atHome(h,home,v)
    return (Range.Contains(home,v:GetPosition(),Range.StorageRadius) or blocksMachine(h,home,v))
        and not Access.Blocked(h.actor,v)
end

local function nearest(h,home,radius)
    local actor=h.actor
    local best,score
    local p=actor:GetPosition()
    local reach=h.blockedFlinger and math.max(radius,require("wicker_flingomatic").Range()) or radius
    Shade.VisitNearby(p,reach,function(v)
        if v.prefab==PLANT then
            local d=v:GetPosition():DistSq(p)
            if (not score or d<score) and (d<=radius*radius or blocksMachine(h,home,v))
                and atHome(h,home,v) then best,score=v,d end
        end
    end)
    return best
end

-- One grew beside the Flingomatic. With no weapon in her pack she would not
-- go near for twenty days, the machine ran dry, and the crops burned (SV1).
-- True while such a plant stands and nothing she carries is enough for it.
function Fight.Unarmed(h,home)
    if not home then return false end
    local best=nearest(h,home,60)
    return best~=nil and kit(h,best,nil,home)==nil
end

Fight.WARM=40
-- The food boxes of the camp stand inside its reach.
function Fight.ShutPantry(home)
    if not home or not Shade.Present() then return false end
    for _,v in ipairs(TheSim:FindEntities(home.x,0,home.z,Range.StorageRadius,nil,{"INLIMBO","burnt"})) do
        local c=(v.prefab=="saltbox" or v.prefab=="icebox") and v.components.container
        if c and not c:IsEmpty() and Shade.Near(v:GetPosition(),"box") then return true end
    end
    return false
end

-- A field may be completely fenced off by the avoidance radius. Notice
-- the plants before asking a chore to find a route through that radius.
function Fight.AtHome(h,home,working)
    -- Entry into reach, including an advancing vine, is checked before
    -- this voluntary sortie. Let a safe native action finish first.
    if working then return end
    local s=TheWorld.components.wicker_survivor
    if not s or s.moveOrder or s.playerOrder or s.standby or s.follow or not home then return end
    local best=nearest(h,home,30)
    if best then
        local survival=require("wicker_survival")
        if survival.ShadeTorch(h,home) then return end
        -- Only defer a voluntary sortie. Being inside the attack radius
        -- already went through the immediate danger check. A blocked
        -- machine or an empty pantry must not prevent clearing the root.
        if TheWorld.state.issummer and TheWorld.state.isday then
            local fire=require("wicker_flingomatic")
            if fire.Urgent(h,home) then
                local row=fire.Plan(h,home,survival.UseFuel,{},true)
                if row and row.urgent then return end
            end
        end
    end
    -- The dark sword took her mind from 250 to 0 over two days of this (SV1).
    local mind=h.actor.components.sanity
    if best and mind then
        local left=mind:GetPercent()
        if left<.15 then h.shadeMind=true elseif left>=.4 then h.shadeMind=nil end
        if h.shadeMind then return end
    end
    -- Eat first, unless it is the plant that keeps her from the food: she
    -- waited to be fed before fighting it, and starved (SV1).
    -- And start warm: at a degree a second she went in at 28, was freezing
    -- before the first vine was down, and did it again (SV1).
    local body=h.actor.components.temperature
    if best and body.GetCurrent and body:GetCurrent()<Fight.WARM then
        -- A flame can reverse the cooling rate well before she has enough
        -- heat for another fight. Let recovery finish before volunteering.
        local cold=require("wicker_wetcold")
        if h.rewarming and body:GetCurrent()<cold.Goal(h) then return end
        if not (h.shadeFight and GetTime()-(h.shadeFight.last or 0)<2)
            and (cold.Season() or cold.Goal(h)>=cold.HOLD) then return end
    end
    if best and active(h) and (h.actor.components.hunger:GetPercent()>Hunger.URGENT or Fight.ShutPantry(home))
        and kit(h,best,nil,home) then
        -- Returning to the lamp restores light here, not on the walk
        -- to the root. Reserve the hand for the cane and weapon.
        if not TheWorld.state.isnight or Move.LitApproach(h.actor,{stage="approach",point=best:GetPosition(),target=best}) then
            return best
        end
        return
    end
    -- One stood by her chests for nine days, and her hats, silk and pigskin
    -- stayed shut in there while her mind went to 0 (E05). Say what it waits for.
    if GetTime and GetTime()>=(h.shadeWhy or 0) then
        h.shadeWhy=GetTime()+60
        local c,p=h.actor.components,h.actor:GetPosition()
        local near,d
        Shade.VisitNearby(p,40,function(v)
            local n=v.prefab==PLANT and v:GetPosition():Dist(p)
            if n and (not d or n<d) then near,d=v,n end
        end)
        if near then
            local health=near.components.health
            local why={}
            kit(h,near,nil,home,why)
            print("[Wickerbot] SHADE_KIT "..table.concat(why," "))
            print(string.format("[Wickerbot] SHADE_HOME left why=%s d=%.1f at_home=%s blocked=%s hp=%s hunger=%.2f active=%s kit=%s floor=%s retry=%.0f",Access.Why(h.actor,near),d,
                tostring(Range.Contains(home,near:GetPosition(),Range.StorageRadius)),tostring(Access.Blocked(h.actor,near)),
                tostring(health and health.currenthealth),c.hunger:GetPercent(),tostring(active(h)),tostring(kit(h,near,nil,home)~=nil),
                tostring(Targets.AtFloor(c.health)),math.max(0,(h.shadeRetry or 0)-GetTime())))
        end
    end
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

local function submit(h,a,v,step,valid,cornered)
    a.wickerDuelTarget=v
    a.wickerStep=step
    a.wickerShadeFight=true
    local native=a.validfn
    local order=Targets.Active()
    a.validfn=function(act)
        return (not native or native(act)) and alive(v) and not Shade.Frozen(v) and order==Targets.Active()
            and (cornered or not Targets.AtFloor(h.actor.components.health)
                and (step=="SHADE_DODGE" or not exposed(h) and not Access.Blocked(h.actor,v))) and valid()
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

-- A vine drawn to the survivor can kill a sleeping fire hound. Count
-- the distance at which it starts winding up as well as the splash.
local function fireLane(h,p)
    local home=h.currentHome and h.currentHome()
    if not home then return end
    local radius=TUNING.LUNARTHRALL_PLANT_VINE_INITIATE_ATTACK+TUNING.LUNARTHRALL_PLANT_VINE_ATTACK_RANGE
    local dogs
    for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,TUNING.LUNARTHRALL_PLANT_RANGE+radius,{"hound"},{"INLIMBO"})) do
        if v.prefab=="firehound" and alive(v) and require("wicker_combat_tinder").InHome(v:GetPosition(),nil,home) then
            dogs=dogs or {}
            dogs[#dogs+1]=v:GetPosition()
        end
    end
    if not dogs then return end
    local gap=require("wicker_raid").SegmentGap
    return function(q)
        for _,dog in ipairs(dogs) do
            local start=math.min(radius,p:Dist(dog))
            if gap(p,q,dog)<start or q:DistSq(dog)<radius*radius and q:Dist(dog)<=start then return true end
        end
        return false
    end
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
    local best,score,rough,roughScore
    local hazard=fireLane(h,p)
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
        -- The first swing still has to miss. Preserve the shortest
        -- escape when only the hound side can be reached in time.
        if hazard and (margin<0 or hazard(q)) then cost=cost+20 end
        if (not score or cost<score) and not Keep.Contains(q) and Nav.Leg(actor,p,q,true,nil,true)
            and Nav.Clearance(actor,q) then best,score=q,cost
        elseif (not roughScore or cost<roughScore) and not Keep.Contains(q)
            and TheWorld.Map:IsPassableAtPoint(q.x,0,q.z) and Nav.Clear(p,q,{ignorewalls=false}) then rough,roughScore=q,cost end
    end
    -- A step that left her where she was is not worth a second try there.
    local run=h.shadeFight
    local stuck=run and run.dodgeFrom and GetTime()-run.dodgeAt<1.2 and p:DistSq(run.dodgeFrom)<.3^2
    best=best or rough
    if best and not stuck then
        if run then run.dodgeFrom,run.dodgeAt=p,GetTime() end
        return walk(h,origin,best,"SHADE_DODGE")
    end
end

local function wait(h,run)
    Move.Wait(h,run,"shadeFight",2*FRAMES,true)
    return false,"等藤蔓露头或本体疲软 / Waiting for a vine or opening",2*FRAMES,"combat_cooldown"
end

local function approach(h,run,root,reach,step)
    local actor=h.actor
    local p,q=actor:GetPosition(),root:GetPosition()
    local out=(p-q):GetNormalized()
    local hazard=fireLane(h,p)
    local goal=step=="SHADE_LURE" and q+out*reach or q
    local function safe(point)
        return (not hazard or not hazard(point)) and (not TheWorld.state.isnight
            or Move.LitApproach(actor,{stage="approach",point=point,target=root}))
    end
    if safe(goal) then return walk(h,root,goal,step) end
    if not hazard then return false,"approach outside fight light" end
    local nav=require("wicker_land_navigation")
    local across=Vector3(-out.z,0,out.x)
    for _,turn in ipairs({0,.5,-.5,1,-1,1.5,-1.5}) do
        local pt=q+(out*math.cos(turn)+across*math.sin(turn))*reach
        if safe(pt) and not Keep.Contains(pt) and nav.Leg(actor,p,pt,true,nil,true)
            and nav.Clearance(actor,pt) then return walk(h,root,pt,step) end
    end
    return wait(h,run)
end

local function strike(h,run,v,weapon)
    local actor=h.actor
    local c=actor.components
    if not Move.Equip(h,weapon) and c.combat:GetWeapon()~=weapon then return false,"cannot equip" end
    if c.combat:InCooldown() or Move.SameSwing(actor,v) then return wait(h,run) end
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

-- Hemmed in with no step left and her blades too worn for a whole plant, she
-- stood fourteen seconds under one vine, from 125 health to nothing (E05).
-- The vine has 200: with nowhere to go, hit it. A plant the player protects
-- keeps its vines, whatever it costs her.
function Fight.Cornered(h)
    local actor=h.actor
    local p=actor:GetPosition()
    local vine,score
    local function wild(v)
        local root=plant(v)
        return root and not Shade.Frozen(v) and not Shade.Frozen(root) and not Access.Kept(root)
            and not Keep.ProtectsPlant(v:GetPosition()) and not Keep.ProtectsPlant(root:GetPosition())
    end
    Shade.VisitNearby(p,4.5,function(v)
        if v.prefab~=HEAD or v.components.combat.target~=actor or v:HasTag("noattack")
            or not actor.components.combat:CanTarget(v) then return end
        if not wild(v) then return end
        local n=p:Dist(v:GetPosition())
        if not score or n<score then vine,score=v,n end
    end)
    if not vine then return false end
    local best=Gear.Weapon(actor,vine,Gear.Items(h),true,true,false,nil,40)
    local weapon=best and best.weapon or actor.components.combat:GetWeapon()
    if not weapon then return false end
    if actor.components.combat:GetWeapon()~=weapon and not Move.Equip(h,weapon) then return false end
    if actor.components.combat:InCooldown() or Move.SameSwing(actor,vine) then return wait(h,h.shadeFight or h) end
    local a=BufferedAction(actor,vine,ACTIONS.ATTACK)
    a.wickerEffect=false
    a.wickerCombat={target=vine,weapon=weapon,onConfirmed=function() if h.shadeFight then h.shadeFight.progress=GetTime() end end}
    local start=GetTime()
    return submit(h,a,vine,"SHADE_CORNERED",function()
        return wild(vine) and actor.components.combat:GetWeapon()==weapon and GetTime()-start<1.5 and actor:IsNear(vine,5)
    end,true)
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
        if not root or not atHome(h,home,root) then
            root=home and nearest(h,home,TUNING.LUNARTHRALL_PLANT_RANGE+2)
            if not root then return false,"no accessible plant" end
        end
    end
    local now=GetTime()
    local run=h.shadeFight
    local plan=kit(h,root,selected,home,nil,run and now-run.last<=3 and run.order==order)
    if not plan then return false,"no kit" end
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
            and (selected and v==selected or not selected and atHome(h,home,v)) then
            local n=dist+v.components.health:GetPercent()*20
            if not bscore or n<bscore then body,bscore=v,n end
        end
    end)
    if urgent then return dodge(h,urgent) or Fight.Cornered(h) end
    -- Stay out after a dodge. While drawing a wrecker away from home a
    -- fresh lure walks back into the patch and keeps the spawn at the chests.
    -- The emergency worker tries an escape, then a strike if trapped.
    local raid=h.context and h.context.raid
    if raid and not selected then
        local Raid=require("wicker_raid")
        if Raid.Wrecks(raid.boss) or raid.warning and Raid.Timed(raid.kind) then
            return false,"leave the patch for the raid"
        end
    end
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
        if not actor:IsNear(body,plan.reach+.7) then return approach(h,run,body,plan.reach,"SHADE_CLOSE") end
        return strike(h,run,body,plan.weapon)
    end
    if vine then return strike(h,run,vine,plan.weapon) end
    if not actor:IsNear(root,TUNING.LUNARTHRALL_PLANT_RANGE-2) then
        return approach(h,run,root,8,"SHADE_LURE")
    end
    return wait(h,run)
end

return Fight
