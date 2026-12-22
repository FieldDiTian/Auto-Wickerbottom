-- From the construction site through the native robot -> Scion transition.
-- The arena owns activation, drones, barriers, replacement and unlocks.
local Live=require("wicker_commitment_live")
local Cave=require("wicker_combat_cave")
local Gear=require("wicker_combat_gear")
local Duel=require("wicker_combat_duel")
local W={}
local fights=setmetatable({},{__mode="k"})
local function valid(v) return v and v:IsValid() end
local function alive(v) return valid(v) and v.components.health and not v.components.health:IsDead() end
local function inside(v) return TheWorld.Map:IsPointInWagPunkArena(v.Transform:GetWorldPosition()) end
local function wait(s) return false,s,.1,"combat_cooldown" end
function W.ReadyItem(item,name)
    if not item or item.prefab~=name then return false end
    if name~="sword_lunarplant" then return true end
    local c=item.components
    return c.weapon~=nil and c.equippable~=nil and c.finiteuses~=nil and c.finiteuses:GetUses()>0
end
local function get(h,name)
    local i=h.actor.components.inventory:GetEquippedItem(EQUIPSLOTS.HANDS)
    if W.ReadyItem(i,name) and Gear.CanSpend(h,i) then return i end
    return Cave.find(h,function(item) return W.ReadyItem(item,name) end)
end
local function bind(f,v)
    f.v=v
    Live.Bind(f.c,v)
end
local function changed(f) f.at=GetTime() end
function W.Drones(m)
    local a,b=0,0
    for e in pairs(m.wagdrones) do
        if valid(e) then
            if e.prefab=="wagdrone_rolling" then a=a+1 elseif e.prefab=="wagdrone_flying" then b=b+1 end
        end
    end
    return a,b
end
-- Completing the perimeter without a core triggers a fresh Revenant.
-- When carrying a previously captured core, install it before slot six.
function W.Next(r,b,one,two,socketed)
    if r+b>=6 or r+b>=2 and not socketed then return 3 end
    if r==0 then return 1 end
    if b==0 then return 2 end
    if r<=b and one or not two then return 1 end
    return 2
end
-- Before donating the first cage, prove that the entire load will fit
-- after the seven trades and exchanging the pack for the body armor.
-- Counts are occupied slots, not stack units. Extra cages stay with her.
function W.Fits(inv,remaining)
    local body=inv:GetEquippedItem(EQUIPSLOTS.BODY)
    local pack=body and body.components.container
    if not pack then return true end
    local robe=inv:Has("armor_lunarplant",1) or inv:Has("armor_voidcloth",1)
    return robe and inv:NumItems()+pack:NumItems()-remaining<=inv:GetNumSlots()+1
end
function W.Plan(a,m)
    if not m or not valid(m.wagboss) or m.wagboss.prefab~="wagboss_robot" or not valid(m.lever)
        or not inside(m.wagboss) or not a:IsNear(m.wagboss,48) then return nil,"missing arena" end
    local state=m:GetStateString()
    local r,b=W.Drones(m)
    local inv=a.components.inventory
    if state=="CONSTRUCT" then
        local _,one=inv:Has("gestalt_cage_filled1",1)
        local _,two=inv:Has("gestalt_cage_filled2",1)
        if one+r==0 or two+b==0 or one+two+r+b<6 then return nil,"perimeter cages" end
        if not m.wagboss:IsSocketed() and not inv:Has("gestalt_cage_filled3",1) then return nil,"central cage" end
    elseif state=="LEVER" then
        if r+b~=6 or r*b==0 or not m.wagboss:IsSocketed() then return nil,"incomplete site" end
    elseif state~="BOSS" then return nil,"inactive site" end
    local guard=TheWorld.components and TheWorld.components.lunaralterguardianspawner
    if guard and guard:HasGuardianOrIsPending() then return nil,"unresolved Revenant" end
    if state~="BOSS" and not W.Fits(inv,6-r-b+(m.wagboss:IsSocketed() and 0 or 1)) then
        return nil,"arena supplies exceed pockets after armor swap"
    end
    local uses=0
    for _,i in ipairs(inv:FindItems(function(i) return i.prefab=="sword_lunarplant" end)) do
        uses=uses+i.components.finiteuses:GetUses()
    end
    if uses<700 then return nil,"two fights worth of sword durability" end
    return {war=m,key="wagboss_robot",chain={"wagboss_robot","alterguardian_phase4_lunarrift"},floor=.10,heal=400,armor=true}
end
local function attributed(a,d)
    return d and d.afflicter==a or false
end
-- The automatic start must leave reserves for the second fight.
-- Runtime.Engage checks Guide priority, light, health and the exit.
-- A glow berry supplies eight clock segments without using the hand
-- or head slot. Do not open the night route with a spoiled stack.
function W.HasLight(a)
    local c=a.components
    if not c.eater then return false end
    local n=0
    for _,i in ipairs(c.inventory:FindItems(function(item)
        return item.prefab=="wormlight" and item.components.edible and c.eater:CanEat(item)
            and (not item.components.perishable or not item.components.perishable:IsSpoiled())
    end)) do
        n=n+(i.components.stackable and i.components.stackable:StackSize() or 1)
    end
    return n>=5
end
function W.Prepared(a,m)
    if not m or not valid(m.wagboss) or m.wagboss.prefab~="wagboss_robot" or not valid(m.workstation) or not (a:IsNear(m.workstation,12) or inside(a) and a:IsNear(m.workstation,22))
        or m:GetStateString()~="CONSTRUCT" and m:GetStateString()~="LEVER" then return false end
    for _,other in ipairs(AllPlayers) do
        if other~=a and valid(other) and inside(other) then return false end
    end
    local charges,crowns,body,hood=0,0,false,false
    local lunar,helmet=false,false
    local inv=a.components.inventory
    for _,i in ipairs(inv:FindItems(function(i) return i.prefab=="orangestaff" or i.prefab=="armor_voidcloth"
        or i.prefab=="ruinshat" or i.prefab=="voidclothhat"
        or i.prefab=="armor_lunarplant" or i.prefab=="lunarplanthat" end)) do
        if i.prefab=="orangestaff" then charges=charges+i.components.finiteuses:GetUses()
        elseif i.components.armor.condition>=650 then
            if i.prefab=="armor_voidcloth" then body=true
            elseif i.prefab=="voidclothhat" then hood=true
            elseif i.prefab=="lunarplanthat" then helmet=true
            elseif i.prefab=="armor_lunarplant" then lunar=true
            else crowns=crowns+1 end
        end
    end
    -- The Lazy Explorer grants the full walking cane speed bonus.
    -- Four full staves fit in the same pockets as three and a cane.
    local r,b=W.Drones(m)
    if not W.Fits(inv,6-r-b+(m.wagboss:IsSocketed() and 0 or 1)) then return false end
    local light=charges>=60 and W.HasLight(a)
    if not (charges>=80 or inv:Has("cane",1) or light) then return false end
    local shadow=body and inv:Has("voidcloth_kit",6)
    local moon=lunar and helmet and inv:Has("lunarplant_kit",6)
    local uses=0
    for _,i in ipairs(inv:FindItems(function(i) return i.prefab=="sword_lunarplant" end)) do
        uses=uses+i.components.finiteuses:GetUses()
    end
    return (shadow and hood or moon) and charges>=60 and uses>=700
        and inv:Has("dragonpie",32) and inv:Has("vegstinger",18)
end
-- One uncached mission read on arrival. In three seconds of walking
-- with a cane she can leave the workstation before the next check.
local arrived=setmetatable({},{__mode="k"})
function W.Arrived(a,m)
    if not (m and valid(m.workstation) and a:IsNear(m.workstation,12)) then
        arrived[a]=nil
        return false
    end
    if arrived[a]==m.workstation or not (W.Prepared(a,m) or require("wicker_combat_revenant").Plan(a,m)) then return false end
    arrived[a]=m.workstation
    return true
end
local function attach(f,v)
    bind(f,v)
    changed(f)
    Live.Hook(f.c,v,"healthdelta",function(_,d)
        if d and d.newpercent<d.oldpercent then
            if attributed(f.a,d) then f.hits[v]=true end
            changed(f)
        end
    end)
    Live.Hook(f.c,v,"newstate",function(_,d)
        if v==f.robot and d and d.statename=="missiles" and v.sg:HasStateTag("missiles_target_fail") then
            f.fired=GetTime()
        end
        if f.reflex and d and (d.statename=="missiles_pre" or d.statename=="signal_loop" or d.statename=="slam" or W.Danger(d.statename,0)) then f.reflex() end
    end)
    Live.Hook(f.c,v,"death",function(_,d)
        if not attributed(f.a,d) or not f.hits[v] then f.failed="unconfirmed kill" return end
        if v==f.robot then f.down=true else f.final=true end
        bind(f,f.m.lever)
        changed(f)
    end)
    Live.Hook(f.c,v,"loot_prefab_spawned",function(_,d)
        local i=d.loot
        local name=i.GetSpecificSketchPrefab and i:GetSpecificSketchPrefab() or i.prefab
        if name=="chesspiece_wagboss_robot_sketch" then f.sketch=i end
        if name=="wagpunk_bits" then f.bits=true end
    end)
end
function W.Start(c,a,m)
    local f={a=a,m=m,c=c,robot=m.wagboss,hits={}}
    fights[c]=f
    attach(f,f.robot)
    Live.Hook(c,TheWorld,"ms_wagboss_alter_defeated",function(_,v)
        if v==f.scion then f.unlock=true end
    end)
    Live.Hook(c,TheWorld,"ms_wagpunk_constructrobot",function() changed(f) end)
end
function W.Update(c,a)
    local f=fights[c]
    if not f or not valid(f.m.lever) then return "lost arena" end
    if f.failed then return f.failed end
    local m=f.m
    if f.final then
        local tracker=TheWorld.components.wagboss_tracker
        if f.unlock and not m.collision and not m.collision_oneway and not m.playersdata
            and tracker and tracker:IsWagbossDefeated() and m:GetStateString()=="CONSTRUCT" then return "victory" end
    elseif f.down then
        if not f.scion and m.wagboss~=f.robot and valid(m.wagboss) then
            if m.wagboss.prefab~="alterguardian_phase4_lunarrift" then return "wrong successor" end
            f.scion=m.wagboss
            c.boss,c.stage=f.scion.prefab,2
            attach(f,f.scion)
        end
    elseif m.wagboss~=f.robot or not valid(f.robot) then return "lost robot"
    elseif f.hostile and not f.robot.hostile then return "arena reset"
    elseif f.robot.hostile then f.hostile=true end
    if GetTime()-f.at>105 then return "arena stalled" end
end
-- A construction order can last over a minute. Keep the live robot
-- binding, but interrupt deliveries to defend against a lone pursuer.
function W.Pursuer(a,e)
    if not (alive(e) and e.prefab=="hound" and a:IsNear(e,8)) then return false end
    local c,leader=e.components.combat,e.components.follower
    if not c or leader and leader.leader or a.components.combat:IsAlly(e) or not a.components.combat:CanTarget(e) then
        return false
    end
    return c.target==a or c.target==nil and e.sg and e.sg.currentstate.name=="taunt"
        and c.lastdoattacktime and GetTime()-c.lastdoattacktime<3 and c:IsRecentTarget(a)
end
-- A hound bite can interrupt the early berry and cost the next
-- dodge. Keep the emergency light threshold even if a hound is near.
function W.RenewLight(a,left,sg)
    if left<2 then return true end
    if left>=14 or sg and sg:HasStateTag("attack") then return false end
    local p=a:GetPosition()
    for _,e in ipairs(TheSim:FindEntities(p.x,0,p.z,5,{"_combat"},{"INLIMBO","playerghost"})) do
        if W.Pursuer(a,e) then return false end
    end
    return true
end
-- During a live fight, never chase out of cover. The normal dodge
-- director takes over again when either boss starts its windup.
function W.GuardWindow(v)
    local sg=v.sg
    local st=sg.currentstate.name
    if v.prefab=="alterguardian_phase4_lunarrift" then
        -- The dash stops hitting on frame 3. Leave the last part of
        -- taunt free to position the slam before tracking locks in.
        return st=="walk" or st=="walk_start" or st=="idle" or st=="hit"
            or st=="taunt" and sg:GetTimeInState()<.7
            or st=="dash_pst" and sg:GetTimeInState()>.4 or st=="supernova_burst_pst"
    end
    return not (sg:HasStateTag("missiles") or sg:HasStateTag("attack")
        or st:find("^signal") or W.Danger(st,sg:GetTimeInState()))
end
local function defendSite(h,f,enemy,alternate)
    local a=f.a
    local p=a:GetPosition()
    for _,e in ipairs(TheSim:FindEntities(p.x,0,p.z,8,{"_combat"},{"INLIMBO","playerghost"})) do
        -- During recovery, let the pursuing hound close the last few
        -- steps instead of running past it to attack the Scion.
        if enemy and enemy==f.scion and enemy.sg.currentstate.name=="dash_pst"
            and enemy.sg:GetTimeInState()<1.95 and W.Pursuer(a,e) and a:IsNear(e,6)
            and not a:IsNear(e,3.5) and e.components.combat.target==a
            and e.sg and e.sg:HasStateTag("moving") and Duel.ClearLeg(a,p,e:GetPosition()) then
            return wait("intercept approaching hound")
        end
        if W.Pursuer(a,e) and (not enemy or a:IsNear(e,3.5) and W.GuardWindow(enemy)) then
            local blade=get(h,"sword_lunarplant") or alternate and (get(h,"hambat") or get(h,"nightsword"))
            local combat=a.components.combat
            if enemy and (not blade or not Gear.CanSpend(h,blade)
                or not Duel.ClearLeg(a,p,e:GetPosition())) then return end
            if not blade then f.failed="no blade at workstation" return wait(f.failed) end
            if combat:InCooldown() or not Cave.equip(h,blade) or not a:IsNear(e,4.5)
                or not Duel.ClearLeg(a,p,e:GetPosition()) then return wait("guarding assembly") end
            local act=BufferedAction(a,e,ACTIONS.ATTACK)
            act.wickerEffect=false
            act.wickerCombat={target=e,weapon=blade}
            act.validfn=function()
                local state=f.m:GetStateString()
                return (enemy and Live.Bound(enemy) and alive(enemy) and W.GuardWindow(enemy)
                    or not enemy and Live.Bound(f.robot) and (state=="CONSTRUCT" or state=="LEVER"))
                    and W.Pursuer(a,e) and a:IsNear(e,enemy and 3.5 or 4.5) and combat:GetWeapon()==blade
                    and (not enemy or Duel.ClearLeg(a,a:GetPosition(),e:GetPosition()))
                    and Gear.CanSpend(h,blade)
            end
            return Cave.submit(h,f,act,"WAG_GUARD")
        end
    end
end
function W.DefendConstruction(h,f)
    return defendSite(h,f,nil,true)
end
local function build(h,f,perimeter,core)
    local m,a=f.m,f.a
    local npc=m.wagstaff
    local r,b=W.Drones(m)
    if r+b==6 and f.robot:IsSocketed() then return wait("installation") end
    if not valid(npc) or not npc.components.trader or npc.erodingout then
        if a:IsNear(m.workstation,2) then return wait("waiting for Wagstaff") end
        local act=BufferedAction(a,nil,ACTIONS.WALKTO,nil,m.workstation:GetPosition(),nil,1.5)
        act.wickerStep="WAG_SITE"
        h.submit(act)
        return true
    end
    if npc.components.inventory:GetFirstItemInAnySlot() then return wait("Wagstaff installing cage") end
    local kind=W.Next(r,b,get(h,"gestalt_cage_filled1"),get(h,"gestalt_cage_filled2"),perimeter or f.robot:IsSocketed())
    local i=core or get(h,"gestalt_cage_filled"..kind)
    if not i then return wait("waiting for cage placement") end
    local function allowed()
        return Live.Bound(f.robot) and valid(npc) and valid(i) and m.wagstaff==npc and npc.components.trader
            and Gear.CanSpend(h,i) and m:ShouldWagstaffAcceptItem(npc,i,a,1)
    end
    if not allowed() then return wait("waiting for trader") end
    local act=BufferedAction(a,npc,ACTIONS.GIVE,i)
    act.wickerStep,act.validfn="WAG_GIVE",allowed
    if core then
        if f.trader~=npc then
            f.trader=npc
            Live.Hook(f.c,npc,"trade",function(_,data)
                if data and data.item==core and data.giver==a and m.wagstaff==npc then f.traded=true end
            end)
        end
        act:AddSuccessAction(function()
            if f.traded then f.given=true else f.failed="core trade not confirmed" end
        end)
    end
    h.submit(act)
    return true
end
W.Build=build
function W.Danger(state,t)
    if state=="stomp" then return t<1.02 end
    if state=="tantrum_loop" then return t<.9 end
    if state=="leap_pre" or state=="leap" or state=="leap_pst" and t<.28 then return true end
    return state=="taunt" and t<1.1
end
-- signal_loop can begin in the middle of a swing. The beam object
-- owns its tracking interval, which outlives the first .54 s.
function W.BeamThreat(e,a)
    return e.prefab=="wagboss_beam_fx" and not e.targets and e.target==a
        and e.trackinglen and e.trackingt and e.trackingt<e.trackinglen
end
local function danger(a)
    local p=a:GetPosition()
    local out={}
    for _,e in ipairs(TheSim:FindEntities(p.x,0,p.z,12)) do
        if e.prefab=="wagboss_beam_fx" or e.prefab=="wagboss_beam" then
            if a:IsNear(e,4.6) then out[#out+1]=e:GetPosition() end
        elseif e.prefab=="wagdrone_rolling" and a:IsNear(e,2.6) and e.sg and e.sg:HasStateTag("running") then
            out[#out+1]=e:GetPosition()
        end
    end
    return out
end
local function retreat(h,f,v,hazards,leap)
    local a=h.actor
    local p,q=a:GetPosition(),v:GetPosition()
    local x,z=TheWorld.Map:GetWagPunkArenaCenterXZ()
    local o=Vector3(x,0,z)
    local heading=math.atan2(p.z-q.z,p.x-q.x)
    local best,score
    for _,n in ipairs({0,1,-1,2,-2,3,-3,4,-4,5,-5,6,-6,7,-7,8}) do
        local angle=heading+math.pi*n/8
        local pt=p+Vector3(math.cos(angle),0,math.sin(angle))*(leap and 5.5 or 4.3)
        if TheWorld.Map:IsPointInWagPunkArena(pt:Get()) and Duel.ClearLeg(a,p,pt) and Gear.BlastPath(a,p,pt) then
            local s=-math.abs(pt:Dist(q)-(leap and 12 or 7.5))-.12*pt:Dist(o)
            if leap then s=s+1.4*math.sin(angle-heading) end
            for _,w in ipairs(hazards) do s=s-math.max(0,6-pt:Dist(w))*2 end
            if not score or s>score then score,best=s,pt end
        end
    end
    if not best then return wait("waiting for clear arena lane") end
    Cave.equip(h,get(h,"cane") or get(h,"orangestaff"))
    return Cave.walk(h,f,best,"WAG_DODGE")
end
-- The robot can start moving at frame 41, at most 16 units/s.
-- At leap_pst it halves its speed each frame. Bound the remaining
-- travel through f7, including a tick of jitter and the landing roll.
function W.LeapClear(st,t,d,radius)
    -- A state-change callback can still report leap_pre age on
    -- entry to leap. Never use that stale clock to shorten the bound.
    if st=="leap" and t>16/30+.001 then t=0 end
    local remaining=st=="leap_pre" and 2.6-math.max(t,41/30) or st=="leap" and 16/30-t
    return remaining and d>3.3+radius+16*(math.max(0,remaining)+3/30)+.25
end
local function longLeap(h,f,v,st,t,d,risks)
    local a=h.actor
    if #risks>0 or st~="leap_pre" and st~="leap" then return end
    if W.LeapClear(st,t,d,a:GetPhysicsRadius(.5)) then
        if f.safeJump~=v.sg.statemem then
            f.safeJump=v.sg.statemem
            if TheWorld._wickerDuelTrace then print("[Wickerbot] WAG clear leap",st,t,d) end
        end
        return wait("outside landing radius")
    end
    if st~="leap_pre" or t>=1.78 or d<14 then return end
    local p,b=a:GetPosition(),v:GetPosition()
    local dir=(p-b):GetNormalized()
    local side=Vector3(-dir.z,0,dir.x)
    for _,offset in ipairs({0,.5,-.5}) do
        local goal=p+(dir+side*offset):GetNormalized()*math.min(4,26-d)
        if not TheWorld.Map:IsXZWithThicknessInWagPunkArena(goal.x,goal.z,1)
            and Duel.ClearLeg(a,p,goal) then
            Cave.equip(h,get(h,"cane") or get(h,"orangestaff"))
            local window=v.sg.statemem
            local act=BufferedAction(a,nil,ACTIONS.WALKTO,nil,goal)
            act.validfn=function()
                return Live.Bound(v) and alive(v) and v.sg.statemem==window and v.sg:GetTimeInState()<1.82
                    and Duel.ClearLeg(a,a:GetPosition(),goal)
            end
            return Cave.submit(h,f,act,"WAG_LEAP_WALK")
        end
    end
end
-- The machine tracks the runner every frame until touchdown. Cast near
-- the end of takeoff, after it has committed to the original side.
local blinkSteps={close="WAG_CLOSE_BLINK",shelter="WAG_SHELTER",escape="WAG_ESCAPE",lure="WAG_LURE",dash="WAG_CROSS",slam="WAG_FLANK"}
local function blink(h,f,v,st,t,missiles,beam,landing)
    local a=h.actor
    local staff=get(h,"orangestaff")
    if not staff or a.components.sanity.current<30 then
        if landing and TheWorld._wickerDuelTrace and (f.reportAt or 0)<GetTime() then
            f.reportAt=GetTime()+1
            print("[Wickerbot] SCION cannot cast",st,staff~=nil,a.components.sanity.current)
        end
        return
    end
    if not Cave.equip(h,staff) then return wait("equip staff") end
    if st=="leap_pre" and t<1.87 then return wait("watch takeoff") end
    -- The native landing takes .25 s. A late taunt bait leaves too
    -- little room for the usual .85 s debounce before the f43 hit.
    local delay=st=="slam" and f.lureBlink==f.blink and .32 or .85
    if f.blink and GetTime()-f.blink<delay then return wait("land") end
    local map=TheWorld.Map
    local x,z=map:GetWagPunkArenaCenterXZ()
    local center=Vector3(x,0,z)
    local start,b=a:GetPosition(),v:GetPosition()
    local best,score
    for n=1,landing and 0 or 16 do
        local dir=Vector3(math.cos(n*math.pi/8),0,math.sin(n*math.pi/8))
        local pt=missiles and b+dir*21.5 or start+dir*10
        if start:Dist(pt)<35 and map:IsPointInWagPunkArena(pt:Get()) and not map:IsXZWithThicknessInWagPunkArena(pt.x,pt.z,1)
            and map:IsPassableAtPoint(pt:Get()) and not map:IsGroundTargetBlocked(pt)
            and not require("wicker_keepout").Contains(pt) then
            local s=math.min(12,b:Dist(pt))-.45*pt:Dist(center)
            if beam then
                -- Leave the beam on one side and draw the robot across
                -- the other, not through the healing column on its way.
                local length=math.max(.1,b:Dist(start))
                local cosine=(pt-b):Dot(start-b)/(length*math.max(.1,pt:Dist(b)))
                s=s-7*cosine
            end
            if not score or s>score then score,best=s,pt end
        end
    end
    best=landing or best
    if not best then return end
    local act=h.findAction(a.components.playeractionpicker:GetPointActions(best,staff,true),ACTIONS.BLINK)
    if not act then
        if landing and TheWorld._wickerDuelTrace then print("[Wickerbot] SCION no action",st) end
        return
    end
    local native=act.validfn
    act.wickerLanding=best
    act.validfn=function(action)
        return Live.Bound(v) and (not native or native(action)) and not map:IsGroundTargetBlocked(best)
            and a.components.inventory:GetEquippedItem(EQUIPSLOTS.HANDS)==staff and Gear.CanSpend(h,staff)
    end
    local started=GetTime()
    local uses=staff.components.finiteuses:GetUses()
    act:AddFailAction(function()
        -- An interrupted windup never departed. Do not wait .85 s
        -- for a landing that cannot happen while the beam tracks us.
        if a.components.combat:GetLastAttackedTime()>=started and staff:IsValid()
            and staff.components.finiteuses:GetUses()==uses then
            act.wickerBlinkInterrupted=true
        else
            f.blink=GetTime()
        end
        if TheWorld._wickerDuelTrace then
            print("[Wickerbot] failed blink",act:IsValid(),staff==a.components.inventory:GetEquippedItem(EQUIPSLOTS.HANDS),
                a.sg.currentstate.name,a.components.inventory:IsFull(),inside(a),map:IsGroundTargetBlocked(best))
        end
    end)
    act:AddSuccessAction(function()
        f.blink=GetTime()
        f.lureBlink=st=="lure" and f.blink or nil
    end)
    local step=landing and blinkSteps[st] or missiles and "WAG_BREAK_LOCK" or beam and "WAG_BEAM" or "WAG_BLINK"
    return Cave.submit(h,f,act,step)
end
local function protect(h)
    local hat=h.actor.components.inventory:GetEquippedItem(EQUIPSLOTS.HEAD)
    if not hat or not hat.components.armor or hat.components.armor.condition<110 and not hat:HasTag("forcefield") then
        local crown=Cave.find(h,function(i) return i.prefab=="ruinshat" and i.components.armor.condition>110 end)
        if not Cave.equip(h,crown) then Cave.armor(h,EQUIPSLOTS.HEAD) end
    end
    Cave.armor(h,EQUIPSLOTS.BODY)
end
local function repair(h,v)
    local kit=get(h,"voidcloth_kit") or get(h,"lunarplant_kit")
    if not kit then return end
    local function window(a,e)
        if alive(e) and e.prefab=="wagboss_robot" then
            local st=e.sg.currentstate.name
            return not W.Danger(st,e.sg:GetTimeInState()) and #danger(a)==0
        end
        return alive(e) and not e.sg:HasStateTag("attack") and #danger(a)==0
            and (e.sg:HasStateTag("spawning") or e.components.combat:GetCooldown()>1.2 or not a:IsNear(e,9))
    end
    if not window(h.actor,v) then return end

    for _,slot in ipairs({EQUIPSLOTS.HEAD,EQUIPSLOTS.BODY}) do
        local i=h.actor.components.inventory:GetEquippedItem(slot)
        if i and i.components.armor and i.components.armor.condition<410
            and require("wicker_combat_forge").Repair(h,v,i,kit,Gear.CanSpend,window) then return true end
    end
end
-- Segment clearance for walking back around a mechanical leg.
-- Native supernova cover is checked separately in shelter().
function W.LegBetween(start,goal,obstacle,radius)
    local dir=goal-start
    local rel=obstacle-start
    local along=math.max(0,math.min(1,dir:Dot(rel)/math.max(.001,dir:LengthSq())))
    return (rel-dir*along):LengthSq()<=(radius+.4)^2
end
local function shielded(start,goal,legs)
    for _,leg in ipairs(legs) do
        if W.LegBetween(start,goal,leg:GetPosition(),leg:GetPhysicsRadius(.9)) then return true end
    end
    return false
end
-- During slam the Scion can turn at most two degrees per frame and
-- stops tracking if the target crosses behind it (>90 degrees).
-- A normal backstep clears both fists but stays in the fissure fan.
local function intact(pt)
    local map=TheWorld.Map
    local util=require("prefabs/wagboss_util")
    return map:IsPointInWagPunkArena(pt:Get()) and not util.HasFissure(util.TileCoordsToId(map:GetTileCoordsAtPoint(pt:Get())))
end
function W.Behind(delta,forward)
    local d=delta:LengthSq()
    return d>=4.2^2 and delta:Dot(forward)<-(d>=8.8^2 and .15 or .90)*math.sqrt(d)
end
-- Predict the new fissures in SGalterguardian_phase4_lunarrift.
-- Work in tile coordinates. Cardinal rows have half-widths 1,3,4,...
-- Diagonal rows start a half-step forward and alternate parity. At
-- the boundary the game backs the origin up by up to two rows.
function W.FanCost(cell,dx,dz)
    local diagonal=dx~=0 and dz~=0
    local step=diagonal and .5 or 1
    for offset=1,-1,-1 do
        local n,cost,rows=0,0,0
        local w=diagonal and (offset%2==0 and 1 or .5) or 1
        for row=0,40 do
            local validRow=false
            local forward=(offset+row)*step
            for side=-w,w do
                local score=cell(dx*forward+dz*side,dz*forward-dx*side)
                if score then
                    validRow=true
                    if score>0 then n,cost=n+1,cost+score end
                end
            end
            if not validRow then break end
            rows=rows+1
            if diagonal then w=w==.5 and 2 or w+.5
            else w=w==1 and 3 or w+1 end
        end
        if offset<0 or rows>=3 or rows==2 and n>=rows then return cost,n end
    end
end
local function fanScores(b)
    local map=TheWorld.Map
    local x,_,z=map:GetTileCenterPoint(b:Get())
    local legs=TheSim:FindEntities(x,0,z,65,{"lunarsupernovablocker"})
    local cache={}
    local function cell(i,k)
        local id=128*i+k
        if cache[id]~=nil then return cache[id] end
        local pt=Vector3(x+4*i,0,z+4*k)
        local cost=false
        if map:IsPointInWagPunkArena(pt:Get()) then
            cost=0
            if intact(pt) then
                cost=1
                for _,leg in ipairs(legs) do
                    if leg:GetPosition():DistSq(pt)<6^2 then cost=cost+4 end
                end
            end
        end
        cache[id]=cost
        return cost
    end
    local scores={}
    for k,dir in ipairs({{1,0},{1,1},{0,1},{-1,1},{-1,0},{-1,-1},{0,-1},{1,-1}}) do
        scores[k-1]=W.FanCost(cell,dir[1],dir[2])
    end
    return scores
end
-- Late in a long fight an extra teleport to aim the slam can
-- consume the last charge needed to cross it or reach nova cover.
function W.SaveLure(charges,hp,d)
    -- Earlier safe baits matter when the machine consumed most casts.
    local reserve=math.max(12,math.ceil(hp/450))
    return charges<=reserve and d>=5.6 and d<=9.8
end
-- The facing locks at f80. Finish a walking bait by f60 so a
-- blocked leg still leaves time for the native fallback cast.
function W.WalkLure(p,b,goal,t,speed)
    local path=goal-p
    if path:LengthSq()<=4 or t+path:Length()/speed+.15>2 then return false end
    local u=math.max(0,math.min(1,(b-p):Dot(path)/path:LengthSq()))
    return (p+path*u):DistSq(b)>=2.4^2
end
-- Snap toward the same 45 degree sector as the native stategraph.
-- An angle close to a boundary can burn a completely different fan.
function W.FanIndex(delta)
    return (-math.floor(math.atan2(-delta.z,delta.x)*4/math.pi+.5))%8
end
function W.KeepSector(scores,yaw,low)
    local best=math.huge
    for n=0,7 do best=math.min(best,scores[n]) end
    return scores[yaw]<=best+(low and 6 or 2)
end
local function lure(h,f,v,t)
    if v.sg.statemem.target~=h.actor then return end
    local a=h.actor
    local p,b=a:GetPosition(),v:GetPosition()
    if not f.taunt or f.taunt~=v.sg.statemem then
        f.taunt=v.sg.statemem
        f.aim=nil
        if t>2.1 or not get(h,"orangestaff") then return end
        local map=TheWorld.Map
        local scores=fanScores(b)
        local function can(pt,allowHot)
            return (intact(pt) or allowHot and map:IsPointInWagPunkArena(pt:Get())) and p:DistSq(pt)<34*34 and not map:IsXZWithThicknessInWagPunkArena(pt.x,pt.z,1)
                and map:IsPassableAtPoint(pt:Get()) and not map:IsGroundTargetBlocked(pt)
                and not require("wicker_keepout").Contains(pt)
        end
        if intact(p) then
            local charges=0
            for _,item in ipairs(a.components.inventory:FindItems(function(i) return i.prefab=="orangestaff" end)) do
                if Gear.CanSpend(h,item) then charges=charges+item.components.finiteuses:GetUses() end
            end
            local low=W.SaveLure(charges,v.components.health.currenthealth,p:Dist(b))
            local yaw=W.FanIndex(p-b)
            if W.KeepSector(scores,yaw,low) and (low or
                (p:DistSq(b)>=2.4^2 and p:DistSq(b)<=5.6^2 and a.components.health:GetPercent()>=.70)) then
                local dir=Vector3(math.cos(yaw*math.pi/4),0,math.sin(yaw*math.pi/4))
                if can(b-dir*3.75) or can(b-dir*7) or can(b-dir*4.8) or can(b-dir*8.9) then
                    if TheWorld._wickerDuelTrace then print("[Wickerbot] SCION saving lure",charges,yaw,scores[yaw]) end
                    f.aim=p
                    return
                end
            end
        end
        local best
        for n=0,23 do
            local dir=Vector3(math.cos(n*math.pi/12),0,math.sin(n*math.pi/12))
            local yaw=math.floor((n+1)/3)%8
            local goal=b+dir*7
            if not can(goal) then
                if can(b+dir*8.9) then goal=b+dir*8.9
                elseif can(b+dir*6) then goal=b+dir*6
                elseif can(b+dir*4) then goal=b+dir*4 end
            end
            -- On cracked ground a delayed second cast must still be
            -- clear of both fists before it completes.
            if not can(goal) then goal=b+dir*9.2 end
            local facing=Vector3(math.cos(yaw*math.pi/4),0,math.sin(yaw*math.pi/4))
            local strike=can(b-facing*3.75)
            local flank=strike or can(b-facing*7) or can(b-facing*4.8) or can(b-facing*8.9)
            if can(goal,a.components.health.currenthealth>85) then
                -- A sub-second crossing on hot ground is less costly
                -- than losing the intact half of the arena. The actual
                -- flank search can also land obliquely or farther back.
                local cost=(intact(goal) and 0 or 6)+(flank and 0 or 5)
                if goal:Dist(b)<5.6 then cost=cost+3 end
                cost=cost+scores[yaw]
                if strike then cost=cost-3 end
                if W.FanIndex(p-b)==yaw then cost=cost-3 end
                if n%3==0 then cost=cost-.5 end
                if not best or cost<best then best,f.aim=cost,goal end
            end
        end
        if TheWorld._wickerDuelTrace then print("[Wickerbot] SCION fan cost",best,table.concat(scores,",",0,7)) end
    end
    if not f.aim then return end
    local same=W.FanIndex(p-b)==W.FanIndex(f.aim-b)
    if same and intact(p) and p:Dist(b)<=10 then return end
    if not intact(f.aim) and (t<1.63 or a.components.health.currenthealth<=85) then return end
    if t<2.15 and (not same or p:DistSq(f.aim)>2^2) then
        if intact(p) and intact(f.aim) and W.WalkLure(p,b,f.aim,t,a.components.locomotor:GetRunSpeed())
            and Duel.ClearLeg(a,p,f.aim) then
            Cave.equip(h,get(h,"cane") or get(h,"orangestaff"))
            local walk=BufferedAction(a,nil,ACTIONS.WALKTO,nil,f.aim)
            local target,window=f.aim,v.sg.statemem
            walk.wickerStep,walk.wickerDuelTarget="WAG_LURE_WALK",v
            walk.validfn=function()
                return Live.Bound(v) and alive(v) and v.sg.statemem==window and v.sg:GetTimeInState()<2
                    and v.sg.statemem.target==a and intact(target) and Duel.ClearLeg(a,a:GetPosition(),target)
            end
            h.submit(walk)
            return true
        end
        return blink(h,f,v,"lure",t,false,false,f.aim)
    end
end
-- Fists at +/-45 degrees, three units from the Scion. Both
-- pulses check radius 5 plus player physics. Only swing in place.
function W.RearStrike(delta,forward,radius,reachSq)
    local side=Vector3(-forward.z,0,forward.x)
    local k=3/math.sqrt(2)
    local limit=(5+radius+.18)^2
    return delta:Dot(forward)<0 and delta:LengthSq()<=reachSq
        and delta:DistSq((forward+side)*k)>limit and delta:DistSq((forward-side)*k)>limit
end
-- If the last clean island is out of reach of the boss, cap a
-- contested crossing to one slam. Keep an escape cast plus a meal.
function W.CanCrossFissure(elapsed,life,food,casts)
    return elapsed>=12 and life>=.9 and food and casts>=2
end
local function canCounter(a,v,f)
    if v.sg.currentstate.name~="slam" or v.sg:GetTimeInState()>2.62
        or not intact(a:GetPosition()) and f.crossing~=v.sg.statemem
        or a.components.health:GetPercent()<.7 or v.components.health:IsInvincible() then return false end
    local theta=-v.Transform:GetRotation()*DEGREES
    local forward=Vector3(math.cos(theta),0,math.sin(theta))
    return W.RearStrike(a:GetPosition()-v:GetPosition(),forward,a:GetPhysicsRadius(.5),a.components.combat:CalcAttackRangeSq(v))
end
local function flank(h,f,v,t)
    local a=h.actor
    local b,p=v:GetPosition(),a:GetPosition()
    local theta=-v.Transform:GetRotation()*DEGREES
    local forward=Vector3(math.cos(theta),0,math.sin(theta))
    local behind=W.Behind(p-b,forward)
    if f.crossing==v.sg.statemem and W.RearStrike(p-b,forward,a:GetPhysicsRadius(.5),16) then
        if a.components.health:GetPercent()<.7 and Cave.eat(h,f,"dragonpie","WAG_FISSURE_HEAL") then return true end
        return wait("clear of the two fists")
    end
    if behind and (intact(p) or f.back==v.sg.statemem) then
        if a.components.health:GetPercent()<.70 and Cave.eat(h,f,"dragonpie","WAG_HEAL") then return true end
        if a.components.sanity.current<85 and Cave.eat(h,f,"vegstinger","WAG_MIND") then return true end
        return wait("behind both slam impacts")
    end
    if t>1.88 or not get(h,"orangestaff") then return end
    local map=TheWorld.Map
    local fallback,contested
    -- A precise rear landing can clear both punches while keeping
    -- the Scion inside native sword reach. Keep the wider retreat
    -- for healing, burning tiles, blocked points or a spent sword.
    if a.components.health:GetPercent()>=.7 and get(h,"sword_lunarplant") then
        for _,r in ipairs({3.75,3.92,3.55}) do
            for _,side in ipairs({0,.33,-.33,.65,-.65}) do
                local pt=b-forward*r+Vector3(-forward.z,0,forward.x)*side
                if W.RearStrike(pt-b,forward,a:GetPhysicsRadius(.5),a.components.combat:CalcAttackRangeSq(v))
                    and p:DistSq(pt)<34^2 and map:IsPointInWagPunkArena(pt:Get()) and not map:IsXZWithThicknessInWagPunkArena(pt.x,pt.z,1)
                    and map:IsPassableAtPoint(pt:Get()) and not map:IsGroundTargetBlocked(pt)
                    and not require("wicker_keepout").Contains(pt) then
                    if intact(pt) then return blink(h,f,v,"slam",t,false,false,pt) end
                    contested=contested or pt
                end
            end
        end
    end
    local staff=get(h,"orangestaff")
    local pie=contested and get(h,"dragonpie")
    if contested and staff and a.components.sanity.current>=60
        and W.CanCrossFissure(GetTime()-f.at,a.components.health:GetPercent(),
            pie and a.components.eater:CanEat(pie) and not (pie.components.perishable and pie.components.perishable:IsSpoiled()),
            staff.components.finiteuses:GetUses()) and W.RejoinPoint(contested,b) then
        local used,why,delay,signal=blink(h,f,v,"slam",t,false,false,contested)
        if used then
            f.crossing=v.sg.statemem
            if TheWorld._wickerDuelTrace then print("[Wickerbot] SCION short crossing",GetTime()-f.at) end
        end
        if used or signal then return used,why,delay,signal end
    end
    for _,r in ipairs({7,8.9,4.8,11,14,18,23,28}) do
        for _,n in ipairs(r<8 and {0,1,-1,2,-2} or {0,1,-1,2,-2,3,-3,4,-4,5,-5,6,-6,7,-7}) do
            local angle=theta+n*math.pi/16
            local pt=b-Vector3(math.cos(angle),0,math.sin(angle))*r
            if p:DistSq(pt)<34*34 and map:IsPointInWagPunkArena(pt:Get()) and not map:IsXZWithThicknessInWagPunkArena(pt.x,pt.z,1)
                and map:IsPassableAtPoint(pt:Get()) and not map:IsGroundTargetBlocked(pt)
                and not require("wicker_keepout").Contains(pt) then
                if intact(pt) then return blink(h,f,v,"slam",t,false,false,pt) end
                if not fallback and W.Behind(pt-b,forward) then fallback=pt end
            end
        end
    end
    -- An intact landing is preferable, but two knockbacks in front
    -- can kill her before she moves. Only hold hot cover for this slam.
    if fallback then
        f.back=v.sg.statemem
        if not behind then return blink(h,f,v,"slam",t,false,false,fallback) end
    end
end
-- A walking route may be broken even when the destination is safe to
-- blink to. Search intact tile centres, without requiring a walkable arc.
function W.RejoinPoint(p,b)
    local map=TheWorld.Map
    local x,z=map:GetWagPunkArenaCenterXZ()
    local legs=TheSim:FindEntities(b.x,0,b.z,16,{"lunarsupernovablocker"})
    local goal,score
    for i=-7,7 do for k=-7,7 do
        local pt=Vector3(x+4*i,0,z+4*k)
        local d=pt:Dist(b)
        local cost=math.abs(d-7.4)+.06*pt:Dist(p)
        if d<=10 and shielded(pt,b,legs) then cost=cost+8 end
        if d>=5.8 and p:DistSq(pt)<34^2 and (not score or cost<score)
            and intact(pt) and not map:IsXZWithThicknessInWagPunkArena(pt.x,pt.z,1)
            and map:IsPassableAtPoint(pt:Get()) and not map:IsGroundTargetBlocked(pt)
            and not require("wicker_keepout").Contains(pt) then
            goal,score=pt,cost
        end
    end end
    return goal
end
local function rejoin(h,f,v)
    if not get(h,"orangestaff") then return end
    local goal=W.RejoinPoint(h.actor:GetPosition(),v:GetPosition())
    if goal then return blink(h,f,v,"escape",0,false,false,goal) end
end
-- A fissure can drain the remaining health during a long run. A
-- dragon pie commits at frame 12. Do not delay a dash or nova dodge.
function W.FissureMeal(state,hp,t)
    return hp<.53 and (state=="walk" or state=="walk_start" or state=="idle"
        or state=="taunt" and t<1.15 or state=="supernova_burst_pst"
        or state=="dash_pst" and t>.4)
end
local function escapeTile(h,f,v)
    local map=TheWorld.Map
    local a=h.actor
    local p=a:GetPosition()
    if intact(p) then return end
    if W.FissureMeal(v.sg.currentstate.name,a.components.health:GetPercent(),v.sg:GetTimeInState())
        and Cave.eat(h,f,"dragonpie","WAG_FISSURE_HEAL") then return true end
    if v.sg.currentstate.name=="supernova_burst_pst" then
        local act,why,delay,signal=rejoin(h,f,v)
        if act or signal then return act,why,delay,signal end
    end
    local b=v:GetPosition()
    local best,score
    for _,r in ipairs({2.8,4.5,6,8,11}) do
        for i=1,16 do
            local dir=Vector3(math.cos(i*math.pi/8),0,math.sin(i*math.pi/8))
            local pt=p+dir*r
            if intact(pt) and intact(pt-dir*.85) and not map:IsXZWithThicknessInWagPunkArena(pt.x,pt.z,1)
                and Duel.ClearLeg(a,p,pt) then
                local s=r+math.max(0,8-pt:Dist(b))*2
                if not score or s<score then score,best=s,pt end
            end
        end
        if score and score<=r then break end
    end
    if best then
        if p:DistSq(best)>4*4 then
            local used,why,delay,signal=blink(h,f,v,"escape",0,false,false,best)
            if used or signal then return used,why,delay,signal end
        end
        Cave.equip(h,get(h,"cane") or get(h,"orangestaff"))
        return Cave.walk(h,f,best,"WAG_FISSURE")
    end
    if (f.checkGround or 0)<=GetTime() then
        f.checkGround=GetTime()+.35
        return rejoin(h,f,v)
    end
end
-- A short dash against a barrier can strike twice. If there is no
-- 13-unit backstep, cross the locked line late in dash_pre.
function W.CrossAt(distance)
    -- Rotation, the f8 action and the .25 s transit must fit around
    -- dash_pre f63. A slowed runner can need two more ticks to turn.
    -- A point-blank dash hits on its first loop frame. At low
    -- walking speed leave room for one extra perception interval.
    return distance<4.25 and 1.33 or distance<6.5 and 1.55 or 1.71
end
local function dash(h,f,v)
    local a=h.actor
    local p,b=a:GetPosition(),v:GetPosition()
    local t=v.sg:GetTimeInState()
    if t<1.3 or t>2 or p:DistSq(b)>11*11 or not get(h,"orangestaff") then return end
    -- SGwilson quicktele performs at f8. Aim for the last few
    -- tracking frames, before a point-blank dash can hit twice.
    if t<W.CrossAt(p:Dist(b)) then return wait("watch dash") end
    local theta=-v.Transform:GetRotation()*DEGREES
    local map=TheWorld.Map
    local best,score
    for _,r in ipairs({8,10,14,18,22}) do
        for _,n in ipairs({4,-4,5,-5,3,-3,6,-6,7,-7}) do
            local angle=theta+n*math.pi/8
            local pt=b+Vector3(math.cos(angle),0,math.sin(angle))*r
            local cost=(intact(pt) and 0 or 60)+math.abs(math.abs(n)-4)*2+math.abs(r-14)
            if (not score or cost<score) and map:IsPointInWagPunkArena(pt:Get())
                and not map:IsXZWithThicknessInWagPunkArena(pt.x,pt.z,1)
                and map:IsPassableAtPoint(pt:Get()) and not map:IsGroundTargetBlocked(pt)
                and not require("wicker_keepout").Contains(pt) then
                best,score=pt,cost
            end
        end
    end
    if best then return blink(h,f,v,"dash",t,false,false,best) end
end
-- In the sealed arena the blast fills the floor. The protected arc
-- matters even beyond the open-world 24-unit leash.
-- With no cast available, walk a short leg and re-evaluate on the
-- next tick. A fissure costs health but is not a wall. Never cross a
-- marked tile, the barrier, an obstacle or an outstanding blast.
local function emergencyStep(h,f,goal,step)
    local a=h.actor
    local p=a:GetPosition()
    local d=p:Dist(goal)
    if d<.5 then return end
    local nav=require("wicker_land_navigation")
    local dir=(goal-p)*(1/d)
    local side=Vector3(-dir.z,0,dir.x)
    local map=TheWorld.Map
    for _,k in ipairs({0,1,-1,2,-2,3,-3}) do
        local angle=k*math.pi/8
        local pt=p+(dir*math.cos(angle)+side*math.sin(angle))*math.min(d,3.5)
        if map:IsPointInWagPunkArena(pt:Get()) and not map:IsXZWithThicknessInWagPunkArena(pt.x,pt.z,.6)
            and not map:IsGroundTargetBlocked(pt) and nav.Leg(a,p,pt,true) and Gear.BlastPath(a,p,pt) then
            Cave.equip(h,get(h,"cane") or get(h,"orangestaff"))
            return Cave.walk(h,f,pt,step)
        end
    end
end
-- Search all three legs, including shelter past a single cast's reach.
-- Standing on a crack costs health. Use that arc only if no intact arc
-- is reachable, eat through the burst and move off when it ends.
-- Four 20-frame charge loops follow the initial 58 frames.
-- Exclude burst_pre and keep a full second for a fallback teleport.
function W.CoverTime(state,t,loops)
    if state=="supernova" then return 138/30-t end
    if state=="supernova_charging" then return (loops or 0)*20/30-t end
    return 0
end
function W.CoverPath(start,goal,centre,radius,boss,budget,clear)
    local function lane(a,b)
        return not W.LegBetween(a,b,centre,radius+.15) and not W.LegBetween(a,b,boss,2)
            and clear(a,b)
    end
    local direct=start:Dist(goal)
    if direct>budget or direct<.5 then return end
    if lane(start,goal) then return goal end
    -- Try tangents on either side of the leg. An endpoint which
    -- provides cover can still have a blocked straight approach.
    local out=(centre-boss):GetNormalized()
    local side=Vector3(-out.z,0,out.x)
    local best
    for _,k in ipairs({1,-1}) do
        for _,r in ipairs({radius+1.65,radius+2.75}) do
            local turn=centre+side*(r*k)
            local distance=start:Dist(turn)+turn:Dist(goal)
            if distance<=budget and start:DistSq(turn)>.5^2 and lane(start,turn) and lane(turn,goal) then
                best,budget=turn,distance
            end
        end
    end
    return best
end
local function coverTime(v)
    return W.CoverTime(v.sg.currentstate.name,v.sg:GetTimeInState(),v.sg.statemem.loops)
end
local function shelter(h,f,v)
    local a=h.actor
    local util=require("prefabs/wagboss_util")
    local p,b=a:GetPosition(),v:GetPosition()
    local map=TheWorld.Map
    local protected=util.IsSupernovaBlockedAtXZ(b.x,b.z,p.x,p.z,util.FindSupernovaBlockersNearXZ(p.x,p.z))
    local onFoot=not get(h,"orangestaff") or a.components.sanity.current<30
    if protected and (onFoot or intact(p) or f.hot and p:DistSq(f.hot)<.64) then
        if a.components.health:GetPercent()<.70 and Cave.eat(h,f,"dragonpie","WAG_HEAL") then return true end
        if a.components.sanity.current<110 and Cave.eat(h,f,"vegstinger","WAG_MIND") then return true end
        return wait("sheltered by a leg")
    end
    local function allowed(pt)
        return map:IsPointInWagPunkArena(pt:Get()) and not map:IsXZWithThicknessInWagPunkArena(pt.x,pt.z,.65)
            and not map:IsGroundTargetBlocked(pt) and map:IsPassableAtPoint(pt:Get())
            and not require("wicker_keepout").Contains(pt)
    end
    local best,cost,hot,blocker
    local routes={}
    local legs=TheSim:FindEntities(p.x,0,p.z,65,{"lunarsupernovablocker"})
    for _,leg in ipairs(legs) do
        local centre=leg:GetPosition()
        if centre:DistSq(b)>1 then
            local dir=(centre-b):GetNormalized()
            local tangent=Vector3(-dir.z,0,dir.x)
            for _,r in ipairs({2.2,3.2,1.7,3.8,2.7}) do
                for _,side in ipairs({0,.45,-.45,.8,-.8}) do
                    local goal=centre+dir*r+tangent*side
                    local d=p:Dist(goal)
                    local burning=not intact(goal)
                    local score=d+(d>34 and 20 or 0)+(burning and (onFoot and 2 or 100) or 0)+math.abs(side)*2
                    if (not cost or score<cost or not burning and not onFoot and d<25) and allowed(goal)
                        and util.IsSupernovaBlockedAtXZ(b.x,b.z,goal.x,goal.z,{leg}) then
                        if not cost or score<cost then best,cost,hot,blocker=goal,score,burning,leg end
                        if not burning and not onFoot and d<25 then
                            routes[#routes+1]={goal=goal,leg=leg,score=score}
                        end
                    end
                end
            end
        end
    end
    if not best then return end
    if onFoot then return emergencyStep(h,f,best,"WAG_COVER_RUN") end
    if not hot and coverTime(v)>1.35 and intact(p) then
        local speed=a.components.locomotor:GetRunSpeed()
        local budget=(coverTime(v)-1.25)*speed
        local function clear(from,to)
            return allowed(to) and not shielded(from,to,legs) and Duel.ClearLeg(a,from,to)
        end
        local goal
        table.sort(routes,function(x,y) return x.score<y.score end)
        for _,route in ipairs(routes) do
            if p:Dist(route.goal)<=budget then
                local leg=route.leg
                goal=W.CoverPath(p,route.goal,leg:GetPosition(),leg:GetPhysicsRadius(.9),b,budget,clear)
                if goal then best,blocker=route.goal,leg break end
            end
        end
        if goal then
            Cave.equip(h,get(h,"cane") or get(h,"orangestaff"))
            local act=BufferedAction(a,nil,ACTIONS.WALKTO,nil,goal)
            act.validfn=function()
                return Live.Bound(v) and alive(v) and valid(blocker) and coverTime(v)>1.05
                    and intact(best) and clear(a:GetPosition(),goal)
                    and util.IsSupernovaBlockedAtXZ(b.x,b.z,best.x,best.z,{blocker})
            end
            return Cave.submit(h,f,act,"WAG_COVER_WALK")
        end
    end
    if p:DistSq(best)>34^2 then
        local mid=(p+best)*.5
        local dir=(best-p):GetNormalized()
        local side=Vector3(-dir.z,0,dir.x)
        local via,dist
        for _,offset in ipairs({0,4,-4,8,-8,12,-12,16,-16}) do
            local pt=mid+side*offset
            if pt:DistSq(p)<34^2 and pt:DistSq(best)<34^2 and allowed(pt) then
                local score=math.abs(offset)+(intact(pt) and 0 or 50)
                if not dist or score<dist then via,dist=pt,score end
            end
        end
        if not via then return end
        best=via
    end
    f.hot=hot and best or nil
    return blink(h,f,v,"shelter",0,false,false,best)
end
-- SGwagboss_robot starts moving on f41 and gains noattack on f44.
-- Reserve time for the attack and the staff switch before f56. Never
-- chase an airborne target or use the blade reserved for the Scion.
function W.TakeoffWindow(st,t,d)
    return st=="leap_pre" and t<1.05 and d<=4.6 and t+math.max(0,d-2.4)/6<1.05
end
-- The dash stops on f11 and the burst loses noattack on f26.
-- Only close for the last few melee hits with health to spare.
function W.CloseOut(life)
    return life>.48
end
function W.FinishWindow(st,t,hp)
    return hp<=1500 and (st=="dash_pst" and t>.4 or st=="supernova_burst_pst" and t>.9
        or st=="slam" and t>2.75 or st=="taunt" and t<1.15
        or st=="idle" or st=="walk" or st=="walk_start" or st=="hit")
end
local function finishApproach(h,f,v,p,b)
    local a=h.actor
    local map=TheWorld.Map
    local d=p:Dist(b)
    if d>5 and d<36 and get(h,"orangestaff") and a.components.sanity.current>=30 then
        local best,score
        local heading=math.atan2(p.z-b.z,p.x-b.x)
        for k=0,15 do
            local angle=heading+k*math.pi/8
            local pt=b+Vector3(math.cos(angle),0,math.sin(angle))*2.85
            local cost=p:Dist(pt)+(intact(pt) and 0 or 30)
            if (not score or cost<score) and p:DistSq(pt)<34^2
                and map:IsPointInWagPunkArena(pt:Get()) and not map:IsXZWithThicknessInWagPunkArena(pt.x,pt.z,1)
                and map:IsPassableAtPoint(pt:Get()) and not map:IsGroundTargetBlocked(pt)
                and not require("wicker_keepout").Contains(pt)
                and (intact(pt) or a.components.health:GetPercent()>.75) then
                score,best=cost,pt
            end
        end
        if best then return blink(h,f,v,"close",0,false,false,best) end
    end
    return emergencyStep(h,f,b+(p-b):GetNormalized()*2.8,"WAG_CLOSE")
end
local function sword(h,f,v,early,counter)
    local a=h.actor
    local combat=a.components.combat
    local window=v.sg.statemem
    local blade=get(h,"sword_lunarplant")
    if early and (not blade or blade.components.finiteuses:GetUses()<=58) then return end
    if not blade then f.failed="spent blades" return wait("withdraw") end
    if not combat:CanTarget(v) or combat:InCooldown() or not Cave.equip(h,blade) then return wait("sword cooldown") end
    local act=BufferedAction(a,v,ACTIONS.ATTACK)
    act.wickerEffect=false
    act.wickerCombat={target=v,weapon=blade,boss=true}
    act.validfn=function()
        return Live.Bound(v) and alive(v) and W.ReadyItem(blade,"sword_lunarplant") and combat:GetWeapon()==blade and combat:CanTarget(v)
            and (counter and v==f.scion and v.sg.statemem==window and canCounter(a,v,f)
                or early and v.sg.statemem==window and W.TakeoffWindow(v.sg.currentstate.name,
                v.sg:GetTimeInState(),a:GetPosition():Dist(v:GetPosition())) and #danger(a)==0
                or not counter and v==f.scion and W.FinishWindow(v.sg.currentstate.name,v.sg:GetTimeInState(),v.components.health.currenthealth)
                    and not Gear.BombPending(a) and not v.components.health:IsInvincible()
                or v~=f.scion and not early and not W.Danger(v.sg.currentstate.name,v.sg:GetTimeInState()))
    end
    return Cave.submit(h,f,act,counter and "WAG_REAR_STRIKE" or "DUEL_STRIKE")
end
-- Temperature can become critical during assembly, either fight or the
-- handoff. Never spend a reserved meal or renew an active warming buff.
function W.Thermal(h,f,active)
    local a=h.actor
    if a.sg:HasStateTag("busy") or a.components.health:GetPercent()<.65 then return false end
    local function choose()
        return require("wicker_combat_champion").WarmingFood(h) or Duel.ClimateDish(h)
    end
    local food=choose()
    if not food or not Gear.CanSpend(h,food) then return false end
    return h:inventoryAction(food,ACTIONS.EAT,function()
        return (active or fights)[f.c]==f and not f.failed and not f.final and Live.Bound(Live.Get(f.c))
            and food:IsValid() and Gear.CanSpend(h,food) and choose()==food
    end,"DUEL_TEMP")
end

function W.Work(h,c,armorUp)
    local f,a=fights[c],h.actor
    if not f or f.failed then return wait("checking arena") end
    f.reflex=h.reflex
    local v=f.robot
    if TheWorld.state and TheWorld.state.isnight and not a.sg:HasStateTag("busy") then
        local glow=a.wormlight
        local spell=valid(glow) and glow.components.spell
        local left=spell and spell.active and spell.duration-spell.lifetime or 0
        local target=f.scion or v
        local sg=alive(target) and target.sg
        -- Renew during recovery. With only two seconds left darkness
        -- will interrupt the next attack, even behind a mechanical leg.
        if W.RenewLight(a,left,sg) and Cave.eat(h,f,"wormlight") then
            return true
        end
    end
    if f.down and (not f.scion or f.final) then
        -- Killing the emitter does not remove its last orbital strike.
        -- Keep moving and eating until the native replacement arrives.
        if not a.sg:HasStateTag("busy") then
            local risks=danger(a)
            if #risks>0 then return retreat(h,f,valid(v) and v or f.v,risks,true) end
            if a.components.health:GetPercent()<.78 and Cave.eat(h,f,"dragonpie","WAG_HEAL") then return true end
        end
        if not f.final and W.Thermal(h,f) then return true end
        return wait("native transition")
    end
    if f.scion then
        v=f.scion
        if not alive(v) then return wait("Scion finale") end
        local st=v.sg.currentstate.name
        if a.sg:HasStateTag("busy") then
            if st=="slam" or st=="dash_pre" or st:find("^supernova") then return wait("finishing action") end
        else
            if st=="dash_pre" then
                local act,why,delay,signal=dash(h,f,v)
                if act or signal then return act,why,delay,signal end
            end
            if st=="slam" and v.sg:GetTimeInState()<2.64 then
                if canCounter(a,v,f) and get(h,"sword_lunarplant") then
                    if armorUp(h,v) then return true end
                    return sword(h,f,v,false,true)
                end
                local act,why,delay,signal=flank(h,f,v,v.sg:GetTimeInState())
                if not act and not signal and TheWorld._wickerDuelTrace and (f.flankAt or 0)<GetTime() then
                    f.flankAt=GetTime()+1
                    print("[Wickerbot] SCION uncovered",v.sg:GetTimeInState(),a.components.sanity.current,get(h,"orangestaff")~=nil)
                end
                if act or signal then return act,why,delay,signal end
            end
            -- f80 starts the slam facing her current point. Do not
            -- let a fissure escape or an approach undo the bait.
            if st=="taunt" and v.sg.statemem.target==a and v.sg:GetTimeInState()>=1.25 then
                local act,why,delay,signal=lure(h,f,v,v.sg:GetTimeInState())
                if act or signal then return act,why,delay,signal end
                if f.aim and a:GetPosition():DistSq(f.aim)<4 then
                    return wait("holding bait until f80")
                end
            end
            if st=="supernova_burst_pst" and a.components.health:GetPercent()<.70
                and Cave.eat(h,f,"dragonpie","WAG_HEAL") then return true end
            if intact(a:GetPosition()) and a.components.health:GetPercent()>.65 and W.GuardWindow(v) then
                local act,why,delay,signal=defendSite(h,f,v)
                if act or signal then return act,why,delay,signal end
            end
            if W.FinishWindow(st,v.sg:GetTimeInState(),v.components.health.currenthealth)
                and not v.components.health:IsInvincible() and not Gear.BombPending(a)
                and W.CloseOut(a.components.health:GetPercent())
                and get(h,"sword_lunarplant") then
                if armorUp(h,v) then return true end
                local p,b=a:GetPosition(),v:GetPosition()
                if p:DistSq(b)<=3.8^2 then return sword(h,f,v,false) end
                local ok,why,delay,signal=finishApproach(h,f,v,p,b)
                if ok or signal then return ok,why,delay,signal end
            end
            if st=="supernova_burst_pst" and v.sg:GetTimeInState()<1.35
                and not Gear.BombPending(a) and intact(a:GetPosition())
                and shielded(a:GetPosition(),v:GetPosition(),TheSim:FindEntities(a:GetPosition().x,0,a:GetPosition().z,5,{"lunarsupernovablocker"})) then
                local act,why,delay,signal=rejoin(h,f,v)
                if act or signal then return act,why,delay,signal end
            end
            if st:find("^supernova") and st~="supernova_burst_pst" then
                local act,why,delay,signal=shelter(h,f,v)
                if act or signal then return act,why,delay,signal end
            elseif not (st=="taunt" and f.taunt==v.sg.statemem and f.aim and a:GetPosition():DistSq(f.aim)<1 and v.sg:GetTimeInState()>1.3) then
                f.hot=nil
                local act,why,delay,signal=escapeTile(h,f,v)
                if act or signal then return act,why,delay,signal end
            end
            if st=="spawn" or st=="taunt" or st=="idle" or st=="walk" or st=="supernova_burst_pst" or st=="dash_pst" and v.sg:GetTimeInState()>.4 then
                if a.components.health:GetPercent()<.70 and Cave.eat(h,f,"dragonpie","WAG_HEAL") then return true end
                if W.Thermal(h,f) then return true end
                if a.components.sanity.current<85 and Cave.eat(h,f,"vegstinger","WAG_MIND") then return true end
                if repair(h,v) then return true end
            end
            if st=="taunt" then
                local act,why,delay,signal=lure(h,f,v,v.sg:GetTimeInState())
                if act or signal then return act,why,delay,signal end
            end
            if st=="taunt" or st=="dash_pst" or st=="walk" or st=="idle" then
                if Gear.BombPending(a) then return wait("landing") end
                local p,b=a:GetPosition(),v:GetPosition()
                local d=p:Dist(b)
                if d>4.5 and intact(p) and not Duel.ClearLeg(a,p,b+(p-b)*(3.8/d)) then
                    return wait("interrupted by fissures")
                end
            end
        end
        if armorUp(h,v) then return true end
        local acted,why,delay,signal=require("wicker_combat").Work(h,v)
        if acted or signal then return acted,why,delay,signal end
        return Duel.KeepOff(h,v,Duel.Profile(v),25)
    end
    if a.sg:HasStateTag("busy") then return wait("finishing action") end
    local state=f.m:GetStateString()
    if (state=="CONSTRUCT" or state=="LEVER") and not f.packing then
        local act,why,delay,signal=defendSite(h,f)
        if act or signal then return act,why,delay,signal end
    end
    if state=="CONSTRUCT" then
        if W.Thermal(h,f) then return true end
        return build(h,f)
    end
    if state=="LEVER" then
        local guard=TheWorld.components.lunaralterguardianspawner
        if guard and guard:HasGuardianOrIsPending() then f.failed="unresolved Revenant" return wait(f.failed) end
        local worn=a.components.inventory:GetEquippedItem(EQUIPSLOTS.BODY)
        if worn and worn.components.container then
            local pack=worn.components.container
            for slot=1,pack:GetNumSlots() do
                local item=pack:GetItemInSlot(slot)
                if item then
                    local inv=a.components.inventory
                    if inv:IsFull() and pack:NumItems()==1 then
                        -- 15 occupied pockets plus one stack in the pack.
                        -- Swap that stack for the robe, then equip the
                        -- robe from the cursor. Only an empty pack drops.
                        local robe=get(h,"armor_voidcloth") or get(h,"armor_lunarplant")
                        local source=robe and inv:GetItemSlot(robe)
                        if robe and (source or robe==item) and not inv:GetActiveItem() then
                            pack:TakeActiveItemFromAllOfSlot(slot,a)
                            if inv:GetActiveItem()==item and source then inv:SwapActiveItemWithSlot(source) end
                            if inv:GetActiveItem()==robe and pack:NumItems()==0 then inv:SwapEquipWithActiveItem() end
                            if inv:GetEquippedItem(EQUIPSLOTS.BODY)==robe and not inv:GetActiveItem() then
                                return wait("last supply exchanged for armor")
                            end
                            if inv:GetActiveItem() then pack:PutAllOfActiveItemInSlot(slot,a) end
                        end
                        f.failed="cannot exchange backpack"
                        return wait(f.failed)
                    end
                    pack:MoveItemFromAllOfSlot(slot,a,a)
                    if pack:GetItemInSlot(slot) then f.failed="unpacked arena supplies" end
                    return wait("unpacking "..item.prefab)
                end
            end
            if not Cave.armor(h,EQUIPSLOTS.BODY) then f.failed="armor unavailable" end
            return wait("change from pack to armor")
        end
        local l=f.m.lever
        local r,b=W.Drones(f.m)
        if not (l.extended and r+b==6 and r*b>0 and v:IsSocketed()) then return wait("unready lever") end
        local act=BufferedAction(a,l,ACTIONS.ACTIVATE)
        act.validfn=function() return Live.Bound(v) and l.extended and f.m.wagboss==v and v:IsSocketed() end
        act.wickerStep="WAG_START"
        h.submit(act)
        return true
    end
    if not v.hostile or not alive(v) then return wait("waiting for hostile robot") end
    local st=v.sg.currentstate.name
    local t=v.sg:GetTimeInState()
    local d=a:GetPosition():Dist(v:GetPosition())
    local jump=st=="leap_pre" or st=="leap"
    -- The orbital strike heals the machine while it stands in the
    -- column. Draw the target well clear before the beam appears.
    if st=="signal_pre" and v.canorbitalstrike and not v.components.timer:TimerExists("orbitalstrike_cd") then
        if d<10 then return retreat(h,f,v,{},true) end
        if t>=1.1 then
            Cave.equip(h,get(h,"orangestaff"))
            return wait("ready for orbital strike")
        end
    end
    if st=="signal_loop" or st=="signal_pst" then
        local p=a:GetPosition()
        for _,e in ipairs(TheSim:FindEntities(p.x,0,p.z,6)) do
            if W.BeamThreat(e,a) then
                local act,why,delay,signal=blink(h,f,v,st,t,false,true)
                if act or signal then return act,why,delay,signal end
            end
        end
    end
    local risks=danger(a)
    -- Acquisition scans 18 from the launcher. Stay inside the barrier
    -- and within the 24-unit deaggro distance until its last launch.
    -- The original missiles search again once per second after launch.
    if v.sg:HasStateTag("missiles") or f.fired and GetTime()-f.fired<4.4 and not jump and d>18 then
        if d>18.1 then
            if a.components.health:GetPercent()<.78 and Cave.eat(h,f,"dragonpie","WAG_HEAL") then return true end
            if #risks==0 and W.Thermal(h,f) then return true end
            if repair(h,v) then return true end
            return wait("outside missile lock")
        end
        local act,why,delay,signal=blink(h,f,v,st,t,true)
        if act or signal then return act,why,delay,signal end
    end
    if jump then
        local clear,why,delay,signal=longLeap(h,f,v,st,t,d,risks)
        if clear or signal then return clear,why,delay,signal end
        if W.TakeoffWindow(st,t,d) and #risks==0 and not Gear.BombPending(a)
            and a.components.health:GetPercent()>.58 and get(h,"orangestaff") then
            local act,why,delay,signal=sword(h,f,v,true)
            if act or signal then return act,why,delay,signal end
        end
        local act,why,delay,signal=blink(h,f,v,st,t)
        if act or signal then return act,why,delay,signal end
    end
    if #risks>0 or W.Danger(st,t) and (jump or d<4.8) then return retreat(h,f,v,risks,jump) end
    local hp=a.components.health:GetPercent()
    -- At maximum threat three missiles launch every 1.5 s. Finish
    -- the barrage threshold before stopping to eat or mend.
    if hp<.78 and Cave.eat(h,f,"dragonpie","WAG_HEAL") then return true end
    if hp<.96 and not a:HasDebuff("healthregenbuff") and Cave.eat(h,f,"jellybean") then return true end
    if a.components.sanity.current<85 and Cave.eat(h,f,"vegstinger","WAG_MIND") then return true end
    if W.GuardWindow(v) then
        local act,why,delay,signal=defendSite(h,f,v)
        if act or signal then return act,why,delay,signal end
    end
    if repair(h,v) then return true end
    if not W.Danger(st,t) and W.Thermal(h,f) then return true end
    if W.Danger(st,t) or v.components.health:IsInvincible() then return wait("stomp") end
    return sword(h,f,v,false)
end
return W
