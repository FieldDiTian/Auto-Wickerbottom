-- Arena-only decisions. The duel still owns gear, action submission,
-- interruption and outcome checks. Walks use Duel.ClearLeg. Blinks use the stock point picker.
local Shadow={}

local function centre(v)
    if not (v.IsInArena and v:IsInArena()) then return end
    local x,z=TheWorld.Map:GetCharlieBossArenaCenterXZ()
    if x then return Vector3(x,0,z) end
end

-- Cross behind the origin of all three lanes. A radial retreat would
-- keep her in the middle lane. At long range, leave the outer lane.
function Shadow.QueenExit(actor,v,clear)
    local here,there=actor:GetPosition(),v:GetPosition()
    local rot=v.sg.statemem and v.sg.statemem.rot or v.Transform:GetRotation()
    local angle=-rot*math.pi/180
    local dir=Vector3(math.cos(angle),0,math.sin(angle))
    local side=Vector3(-dir.z,0,dir.x)
    local delta=here-there
    if delta:Dot(side)<0 then side=-side end
    local forward=delta:Dot(dir)
    -- At f37 the side minion hits a 2.4 radius around (2, +/-4).
    -- Once her aim is fixed, cut back along the casting axis. A wider
    -- diagonal runs right through the near side spawn.
    local locked=forward<5 and v.sg.currentstate.name=="attack"
        and require("wicker_combat_profiles").TimeInState(v)>=22*FRAMES
    for _,sign in ipairs({1,-1}) do
        if locked and math.abs(delta:Dot(side))>1.5 then
            local pt=there-dir*3.5+side*(sign*1.7)
            if clear(actor,here,pt,{{p=there,r=1.4}}) then return pt end
        end
        for _,pair in ipairs({{-2.2,3.2},{-2.2,3.8},{0,5},{forward,7.5}}) do
            local pt=there+dir*pair[1]+side*(sign*pair[2])
            if (forward<5 or pair[2]>7) and clear(actor,here,pt) then return pt end
        end
    end
end

-- At the boundary SGshrouden uses a fixed point toward the room,
-- even during teleportcd. There is no pursuit in that branch. Leave
-- the landing and the path of the underground gel clear on foot.
function Shadow.FixedLane(actor,v,clear)
    local mem=v.sg and v.sg.statemem
    if not mem then return end
    local state=v.sg.currentstate.name
    local pt=state=="teleport_loop" and mem.targetpos or state=="teleport_pre" and mem.target_or_pos
    if not pt or not pt.x or not pt.z then return end
    local home=centre(v)
    if not home then return end
    local here,there=actor:GetPosition(),v:GetPosition()
    local path=pt-there
    local len=math.max(.01,path:LengthSq())
    local best,score
    for i=0,15 do
        local t=i*math.pi/8
        local dir=Vector3(math.cos(t),0,math.sin(t))
        for _,length in ipairs({7,4}) do
            local goal=here+dir*length
            local gap=goal:Dist(pt)
            if gap>=7 and (gap>=here:Dist(pt) or gap>10) then
                local margin=8
                for step=1,4 do
                    local offset=here+dir*(step*.25*length)-there
                    local along=math.max(0,math.min(1,offset:Dot(path)/len))
                    margin=math.min(margin,(offset-path*along):Length())
                end
                local value=margin-.35*math.abs(gap-10)-.2*goal:Dist(home)
                if (not score or value>score) and clear(actor,here,goal) then best,score=goal,value end
            end
        end
    end
    return best
end

-- Allow for the throw animation and a 15-unit/s complex projectile.
-- A bomb is aimed at the old position. Decline an imminent disappearance
-- instead of throwing into the empty spot, including the edge override.
function Shadow.DiveDue(actor,v)
    if not (v.canteleport and centre(v) and v.components.combat.target==actor)
        or v.sg:HasStateTag("busy") then return false end
    local here=v:GetPosition()
    local horizon=.38+here:Dist(actor:GetPosition())/15
    if v.components.combat:GetCooldown()>horizon then return false end
    local timer=v.components.timer
    if (timer:GetTimeLeft("teleportcd") or 0)<=horizon
        or v.canopticblast and (timer:GetTimeLeft("opticblastcd") or 0)<=horizon then return true end
    local theta=v.Transform:GetRotation()*DEGREES
    return not TheWorld.Map:IsValidTileAtPoint(here.x+10*math.cos(theta),0,here.z-10*math.sin(theta))
end

-- During a pursuit the submerged boss turns by at most ten degrees per
-- frame. Continue through the room without reversing into the emergence.
-- SGshrouden brakes for 0.3 s, then hits at frames 6 through 27.
function Shadow.BurrowLane(actor,v,clear)
    local home=centre(v)
    if not home or not v.sg or v.sg.currentstate.name~="teleport_loop" then return end
    local mem=v.sg.statemem
    if mem and mem.targetpos then return end
    local here=actor:GetPosition()
    local away=here-v:GetPosition()
    local length=away:Length()
    local heading=-actor.Transform:GetRotation()*math.pi/180
    local best,score
    for i=0,15 do
        local theta=heading+i*math.pi/8
        local dir=Vector3(math.cos(theta),0,math.sin(theta))
        local gain=length>.2 and dir:Dot(away)/length or 0
        for _,d in ipairs({12,9,6,4}) do
            local pt=here+dir*d
            local rel=pt-home
            local room=math.max(math.abs(rel.x),math.abs(rel.z))
            local value=math.min(d,9)+4*math.cos(theta-heading)+3*gain-.28*room
            if room<=14 and (not score or value>score) and clear(actor,here,pt) then
                best,score=pt,value
                break
            end
        end
    end
    return best
end

-- Reserve roughly two casts per 900 HP of sustained melee damage.
-- Only spend the surplus to escape a chase. Ignore broken or locked
-- spares and avoid counting the equipped staff twice.
function Shadow.SpareBlink(actor,v,reserve)
    local inv=actor.components.inventory
    local left=0
    local seen={}
    local function add(item)
        if not item or item.prefab~="orangestaff" or seen[item] then return end
        seen[item]=true
        local c=item.components
        if c.blinkstaff and c.finiteuses and c.equippable and not c.equippable:IsRestricted(actor)
            and c.inventoryitem and not c.inventoryitem.islockedinslot then
            left=left+c.finiteuses:GetUses()
        end
    end
    add(inv:GetEquippedItem(EQUIPSLOTS.HANDS))
    for _,item in ipairs(inv:FindItems(function(i) return i.prefab=="orangestaff" end)) do add(item) end
    return left>(reserve or math.max(5,math.ceil(v.components.health.currenthealth/450)))
end

-- The optic blast follows for 75 frames (120 with the wide pulse).
-- Prefer room to continue over running into the wall at full speed.
function Shadow.Lane(actor,v,clear)
    local home=centre(v)
    if not home then return end
    local here=actor:GetPosition()
    local delta=here-v:GetPosition()
    local d=delta:Length()
    local state=v.sg.currentstate.name
    local fixed=Shadow.FixedLane(actor,v,clear)
    if fixed then return fixed end
    local aim=home-here
    if state=="optic_blast_pre" then
        -- Let it land off centre, keeping the long diagonal available.
        if aim:LengthSq()<81 then aim=-aim end
    elseif d>1 then
        aim=delta
    end
    local angle=math.atan2(aim.z,aim.x)
    local best,score
    for i=0,15 do
        local t=angle+math.pi/8*i
        local dir=Vector3(math.cos(t),0,math.sin(t))
        local gain=d>.01 and dir:Dot(delta)/d or 0
        local pre=state=="optic_blast_pre" or state=="optic_blast_appear" or state=="teleport_pre"
        if pre or gain>=-.05 or d>7 and gain>-.6 then
            for _,length in ipairs({15,11,7,4,2.5}) do
                local pt=here+dir*length
                local r=pt-home
                local room=math.max(math.abs(r.x),math.abs(r.z))
                local value=length-.5*room+gain*(pre and 0 or d>7 and 3 or 9)
                if state=="optic_blast_pre" then value=length-2*math.abs(room-11) end
                if state=="optic_blast_loop" then
                    -- A long inward diagonal from the landing corner can
                    -- give back most of the distance won by the cast.
                    local step=math.min(length,5)
                    local gainAtStep=(delta+dir*step):Length()-d
                    value=4*gainAtStep+math.min(length,7)*.3
                end
                if state=="teleport_pre" then
                    -- Gel contact within 3.2 + player radius slows even a
                    -- cane sprint. Score the entire line, not just its end.
                    local near=math.max(0,math.min(length,-delta:Dot(dir)))
                    local margin=(delta+dir*near):Length()
                    value=math.min(length,11)-.48*room+6*gain-8*math.max(0,4-margin)
                end
                if room<=14 and (not score or value>score) and clear(actor,here,pt) then
                    best,score=pt,value
                    break
                end
            end
        end
    end
    if best then return best end
    -- No outward lane at a wall. A short inward turn beats a dead stop.
    for _,length in ipairs({8,5,3}) do
        for _,turn in ipairs({0,.7,-.7,1.3,-1.3}) do
            local t=math.atan2(home.z-here.z,home.x-here.x)+turn
            local pt=here+Vector3(math.cos(t),0,math.sin(t))*length
            if clear(actor,here,pt) then return pt end
        end
    end
end

-- Appearance has no moving hitbox yet. Continue toward an open edge
-- so the beam starts moving away from the intended landing. It can
-- then turn only ten degrees per frame. Never wait beside a pillar.
function Shadow.BeamRun(actor,v,clear)
    if not centre(v) or v.sg.currentstate.name~="optic_blast_appear" then return end
    local speed=actor.components.locomotor:GetRunSpeed()
    local here,origin=actor:GetPosition(),v:GetPosition()
    local step=math.max(0,20*FRAMES-v.sg:GetTimeInState())*speed
    if speed<5 or here:Dist(origin)+step<3.6 then return end
    local home=centre(v)
    local best,score
    for i=0,15 do
        local theta=i*math.pi/8
        local dir=Vector3(math.cos(theta),0,math.sin(theta))
        local pt=here+dir*6
        local gap=(here+dir*step):Dist(origin)
        -- Preserve the line already taken when a walk is replanned.
        local value=gap*4+pt:Dist(home)
        if gap>3.5 and (not score or value>score) and clear(actor,here,pt) then
            best,score=pt,value
        end
    end
    return best
end

-- Only blink if the sweep can reach her by the next decision plus
-- quicktele's eight-frame windup. Use the speed cap even if the beam
-- is currently turning. At f75 it widens, at f84 speedmult resets.
local function inSweep(actor,v)
    local elapsed=v.sg:GetTimeInState()
    local wide=v.canwideblast
    local finish=math.min((wide and 120 or 75)*FRAMES,elapsed+19*FRAMES)
    local mem=v.sg.statemem
    local mult=mem and mem.speedmult or 1
    local function travel(first,last,speed,decay)
        local dt=math.min(math.max(0,last-first),speed*decay)
        return dt*(speed-.5*dt/decay)
    end
    local reset=84*FRAMES
    local length
    if wide and elapsed<reset+FRAMES and finish>=reset then
        -- Bound the first part with the gentler pre-wide deceleration.
        length=travel(elapsed,reset,mult,6)+travel(reset,finish,1,2)
    else
        length=travel(elapsed,finish,mult,mem and mem.wide and 2 or 6)
    end
    local margin=wide and finish>=75*FRAMES and 6.5 or 4
    return actor:IsNear(v,math.min(13,margin+12*length))
end

-- In a chase the stock state jumps its own clock straight to 2.7 on
-- contact. It can do so long before 2.7 seconds of real state time.
function Shadow.Braking(actor,v)
    if v.sg.currentstate.name~="teleport_loop" then return false end
    local mem=v.sg.statemem
    return mem and not mem.targetpos and mem.target==actor and (mem.t or 0)>=2.7 and actor:IsNear(v,3.8)
end

-- A WALKTO issued on appearance can last longer than the safe cast
-- window. Reconsider the walk when the sweep starts, or as the beam
-- closes in after a crossing. Never cancel the BLINK action itself.
function Shadow.RecheckWalk(h,v,moves,original,issued)
    if not v.sg then return false end
    local state=v.sg.currentstate.name
    if state=="teleport_pst" and original==moves.teleport_loop then return true end
    if state=="teleport_loop" and Shadow.Braking(h.actor,v) and issued<(h.brakeAt or 0) then return true end
    if state=="attack_loop" and GetTime()>=(h.blinkAfter or 0) and Shadow.MouthVolley(h.actor,v) then
        return original~=moves.attack_loop or issued<GetTime()-v.sg:GetTimeInState()+FRAMES
    end
    if state~="optic_blast_appear" and state~="optic_blast_loop" then return false end
    if moves[state]~=original then return true end
    local now=GetTime()
    return now-issued>=5*FRAMES and now>=(h.blinkAfter or 0)
        and not h.actor.sg:HasStateTag("busy") and inSweep(h.actor,v)
end

-- A mouth wave can lock her in knockback through the entire beam
-- warning. Cross behind the portal before the first bite, while the
-- attack is still facing the old lane. Do not spend a charge on every
-- wave or blink into the punch when already close to the boss.
function Shadow.MouthVolley(actor,v)
    if not v.canopticblast or not centre(v) or v.sg.currentstate.name~="attack_loop"
        or not v.sg.statemem or v.sg.statemem.summonprefab~="shadowthrall_mouth"
        or actor:IsNear(v,9) or not actor:IsNear(v,17.7) then return false end
    return (v.components.timer:GetTimeLeft("opticblastcd") or 0)<4
end

-- Only an erupting or exploding spike has an active hitbox. A quiet
-- pillar still needs clearance for her body and a way to start moving.
local function openLanding(pt,arena)
    for _,o in ipairs(TheSim:FindEntities(pt.x,0,pt.z,arena and 4 or 3,nil,{"INLIMBO"},{"groundspike","shadowthrall","player"})) do
        if not arena then return false end
        local radius=3
        if o.prefab=="charliearena_spike" then
            radius=(o.flash or o.explosion_task) and 4 or (o.task or o.spawn_task) and 2.3 or 1.9
        end
        if pt:DistSq(o:GetPosition())<radius*radius then return false end
    end
    return true
end

local standard={-12,12,-8,8,0}
local extended={-13,13,-11,11,-9,9,-7,7,-5,5,-3,3,-1,1}

-- Use the Lazy Explorer only after the beam has acquired its position.
-- The native picker checks room boundaries and magic restrictions.
function Shadow.Blink(h,v,equip,burrow,edge,mouth,landing)
    local actor=h.actor
    local home=centre(v)
    -- During the long sweep the beam can cover the last nine units
    -- before quicktele lands. Start the second crossing earlier.
    local sweeping=v.sg and v.sg.currentstate.name=="optic_blast_loop"
    if not home or not edge and not actor:IsNear(v,sweeping and 13 or 9) then return false end
    if sweeping and not edge and not inSweep(actor,v) then return false end
    local function declined(reason)
        if TheWorld._wickerDuelTrace and (burrow or sweeping or v.sg and v.sg.currentstate.name=="optic_blast_appear") then
            print(string.format("[Wickerbot] BLINK skipped %s state=%s d=%.1f t=%.2f",
                reason,v.sg.currentstate.name,actor:GetPosition():Dist(v:GetPosition()),GetTime()))
        end
        return false
    end
    if GetTime()<(h.blinkAfter or 0) then return declined("spacing") end
    if actor.sg:HasStateTag("busy") then return declined("busy") end
    if h:reserved("orangestaff")>0 then return declined("reserved") end
    local c=actor.components
    if c.sanity.current<TUNING.SANITY_MED+35 then return declined("sanity") end
    local inv=c.inventory
    local staff=inv:GetEquippedItem(EQUIPSLOTS.HANDS)
    if not staff or staff.prefab~="orangestaff" then
        staff=inv:FindItem(function(i) return i.prefab=="orangestaff" end)
    end
    if not staff or not staff.components.blinkstaff then return declined("staff") end
    -- Save the last five usable casts across both staves. Reserving
    -- five on each stranded her at a wall with a full spare in the bag.
    local left=staff.components.finiteuses:GetUses()
    if left<=0 then return declined("charges") end
    if (burrow or mouth) and left<=5 then
        local spare=inv:FindItem(function(i)
            local c=i.components
            return i~=staff and i.prefab=="orangestaff" and c.blinkstaff and c.finiteuses
                and c.finiteuses:GetUses()>5-left and c.equippable and not c.equippable:IsRestricted(actor)
                and not c.inventoryitem.islockedinslot
        end)
        if not spare then return declined("charges") end
    end
    local here=actor:GetPosition()
    local map=TheWorld.Map
    local goal,score
    local arena=v.prefab=="shrouden"
    local function safe(pt)
        return map:IsPointInCharlieBossArena(pt:Get()) and map:IsAboveGroundAtPoint(pt:Get())
            and map:IsPassableAtPoint(pt:Get()) and not map:IsGroundTargetBlocked(pt)
            and not require("wicker_keepout").Contains(pt)
            and (not landing or landing(pt)) and openLanding(pt,arena)
    end
    -- Braking leaves at most .3 s at an average of half the 12/s
    -- speed cap. A 7.5-unit landing clears even the final 3.9 pulse.
    -- Prefer the open side of the room, keeping a way back into melee.
    if arena and burrow and Shadow.Braking(actor,v) then
        local pos=v:GetPosition()
        local theta=math.atan2(home.z-pos.z,home.x-pos.x)
        for i=0,15 do
            local t=theta+math.floor((i+1)/2)*(i%2==0 and -1 or 1)*math.pi/8
            local pt=pos+Vector3(math.cos(t),0,math.sin(t))*7.5
            if pt:Dist(here)>=6 and safe(pt) then goal=pt break end
        end
    end
    -- Once the punch is locked, the entire back of the portal is open.
    -- Stay outside the gel and the five-unit close guard, but close
    -- enough to swing during recovery. Keep the far grid as a fallback.
    if arena and landing and v.sg.currentstate.name=="attack" and v.sg:GetTimeInState()>=4*FRAMES then
        local angle=math.pi-v.Transform:GetRotation()*math.pi/180
        for _,offset in ipairs({0,.45,-.45,.9,-.9,1.2,-1.2}) do
            local t=angle+offset
            local pt=v:GetPosition()+Vector3(math.cos(t),0,math.sin(t))*6
            if pt:Dist(here)>=5 and safe(pt) then goal=pt break end
        end
    end
    local function search(grid)
        for _,x in ipairs(grid) do
            for _,z in ipairs(grid) do
                local pt=home+Vector3(x,0,z)
                local length=pt:Dist(here)
                local gap=pt:Dist(v:GetPosition())
                local value=edge and -math.abs(gap-11)-.4*pt:Dist(home) or gap+length*.15
                if mouth then
                    local crossing=(here-v:GetPosition()):Dot(pt-v:GetPosition())
                    if crossing>=0 then value=nil else value=value+length*.3 end
                end
                if value and length>=12 and length<34 and (not edge or gap>8) and (not score or value>score)
                    and safe(pt) then
                    goal,score=pt,value
                end
            end
        end
    end
    if not goal then search(standard) end
    if arena and not goal then search(extended) end
    if not goal then return declined("landing") end
    equip(h,staff)
    if inv:GetEquippedItem(EQUIPSLOTS.HANDS)~=staff then return declined("equip") end
    local act=h.findAction(c.playeractionpicker:GetPointActions(goal,staff,true),ACTIONS.BLINK)
    if not act then return declined("picker") end
    act.wickerStep=landing and (v.prefab=="shrouden" and "DUEL_PUNCH_BLINK" or "DUEL_VINE_BLINK") or mouth and "DUEL_MOUTH_BLINK" or edge and (Shadow.AtEdge(actor,v) and "DUEL_EDGE_BLINK" or "DUEL_GRAB_BLINK") or burrow and "DUEL_BURROW_BLINK" or "DUEL_BEAM_BLINK"
    act.wickerDuelTarget=v
    act.wickerLanding=goal
    local native=act.validfn
    act.validfn=function(a)
        return v:IsValid() and h:reserved("orangestaff")==0 and (not native or native(a))
            and inv:GetEquippedItem(EQUIPSLOTS.HANDS)==staff and not map:IsGroundTargetBlocked(goal)
            and (not arena or openLanding(goal,true))
    end
    local beam=sweeping or v.sg and v.sg.currentstate.name=="optic_blast_appear"
    -- A bite can cancel quicktele before SGwilson performs the action
    -- at f8. Only a performed cast pays the full spacing between casts.
    -- Landing is verified independently by the actuator.
    local issued=GetTime()
    h.blinkAfter=issued+.45
    act:AddSuccessAction(function()
        h.blinkAfter=math.max(h.blinkAfter or 0,issued+(beam and 1.45 or mouth and 1.1 or 2.25))
    end)
    h.submit(act)
    return true
end

-- The portal stops tracking at f4. At f18 a knockback can carry her
-- straight down the fan of hands. Compare the shortest way out of the
-- clipped rectangle with her remaining walk, leaving f8 for quicktele.
function Shadow.PunchRisk(actor,v)
    if not centre(v) or v.sg.currentstate.name~="attack" then return false end
    local frame=v.sg:GetTimeInState()/FRAMES
    if frame<4 or frame>8 then return false end
    local angle=-v.Transform:GetRotation()*math.pi/180
    local delta=actor:GetPosition()-v:GetPosition()
    local front=delta.x*math.cos(angle)+delta.z*math.sin(angle)
    local side=math.abs(delta.z*math.cos(angle)-delta.x*math.sin(angle))
    local need=math.min(4.05-side,8.15-delta:Length(),front+.55)
    return need>(18-frame)*FRAMES*actor.components.locomotor:GetRunSpeed()
end

function Shadow.PunchBlink(h,v,equip,trapped)
    local actor=h.actor
    if not centre(v) or v.sg.currentstate.name~="attack" or v.sg:GetTimeInState()>8*FRAMES then return false end
    if not trapped and (not Shadow.PunchRisk(actor,v) or not Shadow.SpareBlink(actor,v)) then return false end
    local angle=-v.Transform:GetRotation()*math.pi/180
    local dir=Vector3(math.cos(angle),0,math.sin(angle))
    -- Near a wall the half-plane behind the boss may be outside the
    -- room. Also accept a clear flank after its direction has locked.
    local locked=v.sg:GetTimeInState()>=4*FRAMES
    return Shadow.Blink(h,v,equip,false,true,false,function(pt)
        local rel=pt-v:GetPosition()
        return rel:Dot(dir)<(locked and .24 or -.55)*rel:Length()
    end)
end

-- Portal hands have NOCLICK and no combat target. During shrouden_run
-- their motor is straight ahead, even for the last stride after a pillar
-- collision. Cover the f11-13 hit centres (.5 to 1.5 ahead) together.
local function hands(actor,v)
    if v.prefab~="shrouden" or not centre(v) then return end
    local here=actor:GetPosition()
    local list
    for _,o in ipairs(TheSim:FindEntities(here.x,0,here.z,14,nil,{"INLIMBO"})) do
        if o.prefab=="shadowthrall_hands" and o.sg and o.sg.currentstate.name=="shrouden_run" then
            local angle=-o.Transform:GetRotation()*math.pi/180
            local dir=Vector3(math.cos(angle),0,math.sin(angle))
            list=list or {}
            list[#list+1]={offset=o:GetPosition()+dir-here,velocity=dir*TUNING.SHADOWTHRALL_HANDS_RUNSPEED}
        end
    end
    return list
end

local function clearance(list,velocity,duration)
    local worst=math.huge
    for _,hand in ipairs(list) do
        local speed=hand.velocity-velocity
        local t=math.max(0,math.min(duration,-hand.offset:Dot(speed)/math.max(.001,speed:LengthSq())))
        local gap=(hand.offset+speed*t):Length()
        -- When already inside the envelope, prefer leaving it quickly.
        if gap<2.8 then gap=gap+.25*math.min(4,(hand.offset+speed*.24):Length()) end
        worst=math.min(worst,gap)
    end
    return worst
end

function Shadow.HandDanger(actor,v,duration)
    local list=hands(actor,v)
    if list then
        for _,hand in ipairs(list) do
            local t=math.max(0,math.min(duration,-hand.offset:Dot(hand.velocity)/hand.velocity:LengthSq()))
            if (hand.offset+hand.velocity*t):LengthSq()<2.8*2.8 then return list end
        end
    end
end

function Shadow.HandEscape(h,v,clear,equip,cane)
    local actor=h.actor
    local list=Shadow.HandDanger(actor,v,.75)
    if not list then return false end
    local here=actor:GetPosition()
    local speed=actor.components.locomotor:GetRunSpeed()
    local goal,score
    for i=0,15 do
        local angle=i*math.pi/8
        local dir=Vector3(math.cos(angle),0,math.sin(angle))
        local pt=here+dir*5
        local value=clearance(list,dir*speed,.65)-math.max(0,5-pt:Dist(v:GetPosition()))
        if (not score or value>score) and clear(actor,here,pt) then goal,score=pt,value end
    end
    if not goal then return false end
    equip(h,cane)
    local issued,state=GetTime(),v.sg.currentstate
    local a=BufferedAction(actor,nil,ACTIONS.WALKTO,nil,goal)
    a.wickerStep="DUEL_HAND_ESCAPE"
    a.wickerDuelTarget=v
    a.validfn=function()
        return v:IsValid() and v.sg.currentstate==state and GetTime()-issued<.36
    end
    h.submit(a)
    return true
end

-- Knockback can cross the outermost walkable tile. A clear walking
-- segment can no longer start there. Use the same legal room cast to
-- return instead of repeatedly testing the blocked line to the boss.
function Shadow.AtEdge(actor,v)
    local home=centre(v)
    if not home then return false end
    local offset=actor:GetPosition()-home
    -- The Queen's minions can pin her to the last passable tile. Leave
    -- before crossing the 14-unit line used by the walking path check.
    return math.max(math.abs(offset.x),math.abs(offset.z))>(v.prefab=="charlie_boss" and 13 or 16)
end

function Shadow.QueenReturn(h,v,clear,equip,cane)
    local actor=h.actor
    local home=centre(v)
    if not home or not Shadow.AtEdge(actor,v) then return false end
    -- Prefer a clear inward leg in recovery. Crossing a cast, walking
    -- through the Queen or starting from an obstructed tile needs a blink.
    if not v.sg:HasStateTag("attack") then
        local here=actor:GetPosition()
        local inward=home-here
        local angle=math.atan2(inward.z,inward.x)
        local best,score
        for _,turn in ipairs({0,.5,-.5,1,-1}) do
            local t=angle+turn
            local pt=here+Vector3(math.cos(t),0,math.sin(t))*10
            local segment=pt-here
            local boss=v:GetPosition()
            local projection=math.max(0,math.min(1,(boss-here):Dot(segment)/segment:LengthSq()))
            local gap=(here+segment*projection):Dist(boss)
            local cost=pt:Dist(home)-math.min(6,gap)
            if gap>=2 and pt:Dist(home)<12 and (not score or cost<score) and clear(actor,here,pt) then
                best,score=pt,cost
            end
        end
        if best then
            equip(h,cane)
            local a=BufferedAction(actor,nil,ACTIONS.WALKTO,nil,best)
            a.wickerStep="DUEL_RETURN"
            a.wickerDuelTarget=v
            local issued=GetTime()
            a.validfn=function() return v:IsValid() and not v.sg:HasStateTag("attack") and GetTime()-issued<1.5 end
            h.submit(a)
            return true
        end
    end
    return Shadow.Blink(h,v,equip,false,true)
end

-- SGshadowthrall_mouth retargets between hops. The motor slows to
-- almost zero before it turns. Keep moving through that pause rather
-- than freezing to throw a bomb as soon as the first line misses.
function Shadow.Bite(actor,v,clear)
    local home=centre(v)
    if not home then return end
    local here=actor:GetPosition()
    local bites={}
    for _,o in ipairs(TheSim:FindEntities(here.x,0,here.z,6,nil,{"INLIMBO"})) do
        if o.prefab=="shadowthrall_mouth" and o.sg then
            local state=o.sg.currentstate.name
            local final=state=="shrouden_bite_final"
            local left=(state=="shrouden_bite" and 8 or 6)*FRAMES-o.sg:GetTimeInState()
            if state=="shrouden_bite" or state=="shrouden_bite_loop" or final and left>=0 then
                local t=-o.Transform:GetRotation()*DEGREES
                local pos=o:GetPosition()
                local hit=pos+Vector3(math.cos(t),0,math.sin(t))*(.75+8*math.max(0,left))
                if not final or hit:Dist(here)<3.5 then
                    bites[#bites+1]={pos=pos,hit=hit,left=left,final=final}
                end
            end
        end
    end
    if #bites==0 then return end
    local best,score
    local speed=actor.components.locomotor:GetRunSpeed()
    local boss=v:GetPosition()
    for i=0,15 do
        local angle=i*math.pi/8
        local dir=Vector3(math.cos(angle),0,math.sin(angle))
        local goal=here+dir*6
        local gap=math.huge
        for _,bite in ipairs(bites) do
            if bite.left>=0 then
                local at=here+dir*(speed*math.max(0,bite.left-2*FRAMES))
                gap=math.min(gap,at:Dist(bite.hit))
            end
            if not bite.final then
                -- The next hop may turn back toward her. Reward opening
                -- distance before it starts, even while the motor is idle.
                local nextpos=here+dir*(speed*.4)
                gap=math.min(gap,nextpos:Dist(bite.pos)-1.5,nextpos:Dist(bite.hit)-.75)
            end
        end
        local value=gap-.06*goal:Dist(home)-.5*math.max(0,7-goal:Dist(boss))
        if (not score or value>score) and clear(actor,here,goal) then best,score=goal,value end
    end
    return best
end

-- The second bite can repeatedly interrupt quickeat. Break contact
-- before starting a new meal if the attacker is still on top of her.
function Shadow.Grab(actor,v)
    if not centre(v) then return false end
    local pt=actor:GetPosition()
    for _,o in ipairs(TheSim:FindEntities(pt.x,0,pt.z,3.8,nil,{"INLIMBO"})) do
        if o.prefab=="shadowthrall_mouth" or o.prefab=="shadowthrall_horns" then return true end
    end
    return false
end

-- After surfacing, the Abomination can punch almost immediately.
-- Leave the close zone before winding up a meal or a throw.
function Shadow.Space(h,v,clear,equip,cane)
    local actor=h.actor
    local here,there=actor:GetPosition(),v:GetPosition()
    local home=centre(v)
    local away=here-there
    local heading=math.atan2(away.z,away.x)
    local best,score
    for _,turn in ipairs({0,.45,-.45,.9,-.9,1.35,-1.35}) do
        local t=heading+turn
        local goal=there+Vector3(math.cos(t),0,math.sin(t))*10.5
        local cost=goal:Dist(here)+goal:Dist(home)*.35
        if (not score or cost<score) and clear(actor,here,goal) then best,score=goal,cost end
    end
    if not best or v.sg:HasStateTag("attack") then return false end
    equip(h,cane)
    local a=BufferedAction(actor,nil,ACTIONS.WALKTO,nil,best)
    a.wickerStep="DUEL_RANGE"
    a.wickerDuelTarget=v
    local issued=GetTime()
    a.validfn=function()
        return v:IsValid() and not v.sg:HasStateTag("attack") and GetTime()-issued<1.25
    end
    h.submit(a)
    return true
end

-- A visible spike rises at f29. Only an actively flashing spike explodes.
-- Leave a cluster by checking every spike against the same destination.
function Shadow.Spikes(h,v,clear)
    local home=centre(v)
    if not home then return false end
    local actor=h.actor
    local here=actor:GetPosition()
    local danger,spikes=false,{}
    for _,o in ipairs(TheSim:FindEntities(here.x,0,here.z,11,{"groundspike"},{"INLIMBO"})) do
        if o.prefab=="charliearena_spike" and (o.task or o.flash or o.explosion_task) then
            local r=o.task and 2 or 4
            local pt=o:GetPosition()
            spikes[#spikes+1]={p=pt,r=r}
            if pt:DistSq(here)<r*r then danger=true end
        end
    end
    if not danger then return false end
    local best,score
    for _,length in ipairs({3,4.5,6}) do
        for i=0,11 do
            local t=math.pi/6*i
            local pt=here+Vector3(math.cos(t),0,math.sin(t))*length
            local margin=3
            for _,o in ipairs(spikes) do margin=math.min(margin,pt:Dist(o.p)-o.r) end
            local value=margin-length*.6-pt:Dist(home)*.22
            if margin>.2 and (not score or value>score) and clear(actor,here,pt) then best,score=pt,value end
        end
    end
    if not best then return false end
    local a=BufferedAction(actor,nil,ACTIONS.WALKTO,nil,best)
    a.wickerStep="DUEL_SPIKE"
    a.wickerDuelTarget=v
    local issued=GetTime()
    a.validfn=function()
        return v:IsValid() and not v.sg:HasStateTag("attack") and GetTime()-issued<.85
    end
    h.submit(a)
    return true
end

-- A Glow Berry casts an actual spell on the eater. A carried light or
-- light from the arena is not enough to give up Grue protection.
local function charged(actor)
    local light=actor.wormlight
    local spell=light and light:IsValid() and light.components.spell
    return spell and spell.active and spell.duration-spell.lifetime>18
end

function Shadow.Lit(actor)
    return charged(actor) and actor:IsInLight()
end

-- Use a stack of forge kits in a sealed room. The USEITEM picker must
-- offer REPAIR, including on a broken item that lost equippable.
local function repairWindow(actor,v)
    if not v:IsValid() or v.components.health:IsDead() or not centre(v)
        or v.sg:HasStateTag("attack") then return false end
    if v.sg:HasStateTag("spawning") then return true end
    local pt=actor:GetPosition()
    for _,o in ipairs(TheSim:FindEntities(pt.x,0,pt.z,9,nil,{"INLIMBO"})) do
        if o.prefab=="charlie_boss_runner" or o.prefab=="shadowthrall_mouth" or o.prefab=="shadowthrall_hands"
            or o.prefab=="shadowthrall_horns" or o.prefab=="charliearena_spike" and (o.task or o.flash or o.explosion_task)
            then return false end
    end
    return true
end

-- Solo runners enter at 20% Queen health. Their presence can
-- close the repair window for the rest of the phase. Start topping up
-- both pieces shortly before the threshold while a quiet gap exists.
function Shadow.RepairLimit(v,spawning)
    if spawning then return .85 end
    if v.prefab=="charlie_boss" and v.components.health:GetPercent()<=.28 then return .68 end
    return .4
end
function Shadow.Repair(h,v,canSpend)
    local actor=h.actor
    local c=actor.components
    local inv=c.inventory
    if actor.sg:HasStateTag("busy") or c.health:GetPercent()<.7 or not inv:Has("voidcloth_kit",1) then return false end
    local spawning=v.sg:HasStateTag("spawning")
    if not spawning and v.components.combat:GetCooldown()<1.35 and actor:IsNear(v,13) then return false end
    if not repairWindow(actor,v) then return false end
    local kit=inv:FindItem(function(i) return i.prefab=="voidcloth_kit" and i.components.forgerepair end)
    if not kit or not canSpend(h,kit) then return false end
    -- Each kit fully restores the piece. Avoid spending it at 65%
    -- when the successor still has a full health bar ahead.
    local item,low=nil,Shadow.RepairLimit(v,spawning)
    for _,i in ipairs(inv:FindItems(function(o) return o.prefab=="armor_voidcloth" or o.prefab=="voidclothhat" end)) do
        local armor,forge=i.components.armor,i.components.forgerepairable
        if armor and forge and forge.repairable and armor:GetPercent()<low
            and forge.repairmaterial==kit.components.forgerepair.repairmaterial and h:reserved(i.prefab)==0 then
            item,low=i,armor:GetPercent()
        end
    end
    if v.prefab=="charlie_boss" then
        local boom=inv:FindItems(function(i)
            if i.prefab~="voidcloth_boomerang" or h:reserved(i.prefab)>0 then return false end
            local f=i.components.forgerepairable
            return f and f.repairable and i.components.finiteuses:GetPercent()<math.min(.25,low)
                and f.repairmaterial==kit.components.forgerepair.repairmaterial
        end)[1]
        item=boom or item
    end
    if not item then return false end
    return require("wicker_combat_forge").Repair(h,v,item,kit,canSpend,repairWindow)
end

function Shadow.Ration(h,v,lightOnly)
    local actor=h.actor
    if actor.sg:HasStateTag("busy") or not actor.HasDebuff then return false end
    local c=actor.components
    local calm=v.sg:HasStateTag("spawning") or v.components.combat:GetCooldown()>1.25 or not actor:IsNear(v,12)
    if not calm or c.health:GetPercent()<.7 then return false end
    local name
    if not actor:HasDebuff("healthregenbuff") and h:reserved("jellybean")==0 then
        name="jellybean"
    end
    local function find(prefab)
        return c.inventory:FindItem(function(i)
            return i.prefab==prefab and c.eater:CanEat(i)
                and not (i.components.perishable and i.components.perishable:IsSpoiled())
        end)
    end
    local item
    -- Queen projectiles lose tracking after 0.3s in darkness without
    -- night vision. Keep the Brightshade Helm's actual Grue protection
    -- and save glow berries for after it breaks or the next phase.
    local immune=v.prefab=="charlie_boss" and c.grue and c.grue.immunity and c.grue.immunity.lunarplanthat
    local function usableHat(i)
        return i and i.prefab=="voidclothhat" and i.components.armor and i.components.armor.condition>0
            and h:reserved("voidclothhat")==0 and i.components.equippable
            and not i.components.equippable:IsRestricted(actor)
    end
    -- FindItem excludes equipment. Once the bright helm breaks the
    -- replacement is usually already worn before the next quiet window.
    local helm=c.inventory:GetEquippedItem(EQUIPSLOTS.HEAD)
    -- Start the spell while there is still time to finish eating.
    -- The next volley can break a low helmet and pin her in darkness.
    local fading=immune and helm and helm.prefab=="lunarplanthat" and helm.components.armor
        and helm.components.armor:GetPercent()<.3
    if (not immune or fading) and centre(v) and not charged(actor) and h:reserved("wormlight")==0
        and (usableHat(c.inventory:GetEquippedItem(EQUIPSLOTS.HEAD)) or c.inventory:FindItem(usableHat)
            or not actor:IsInLight()) then
        item=find("wormlight")
    end
    if lightOnly and not item then return false end
    item=item or name and find(name)
    if not item and c.sanity and c.sanity:GetPercent()<.65 then
        for _,dish in ipairs({"leafymeatsouffle","vegstinger"}) do
            if h:reserved(dish)==0 then item=find(dish) end
            if item then break end
        end
    end
    if not item then return false end
    local picker=c.playeractionpicker
    local a=h.findAction(picker:GetInventoryActions(item,false),ACTIONS.EAT)
        or h.findAction(picker:GetInventoryActions(item,true),ACTIONS.EAT)
    if not a then return false end
    a.wickerStep=item.prefab=="wormlight" and "DUEL_LIGHT" or item.prefab=="jellybean" and "DUEL_REGEN" or "DUEL_SANITY"
    a.wickerDuelTarget=v
    h.submit(a)
    return true
end
return Shadow
