-- Shared combat movement. Only the live locomotor knows the combined
-- effects of equipment, terrain, grogginess and other speed modifiers.
local Movement={}

function Movement.Speed(actor)
    return math.max(.01,actor.components.locomotor:GetRunSpeed())
end

-- Returning to the lamp restores the precondition for a short sortie,
-- even when the same target is still beyond its reach. A rejected sortie
-- loses only that exception. Native reach and covered approaches stay live.
function Movement.RefusedDip(actor,target)
    local missed=actor._wickerDarkApproach or setmetatable({},{__mode="k"})
    actor._wickerDarkApproach=missed
    missed[target]=TheWorld.state.cycles
end

-- Keep an active defense inside usable light. The combat planner still
-- owns spacing away from danger, reactive dodges and escape.
function Movement.LitApproach(actor,plan,foe)
    if not (TheWorld.state and TheWorld.state.isnight) then return true end
    local target=plan.target or foe
    if not target then return true end
    local dark=require("wicker_dark")
    -- The torch in her other hand lights every step but the blow itself.
    if Movement.NightFoe(actor,target) and Movement.Torch(actor) then return true end
    if plan.stage=="attack" then
        local missed=actor._wickerDarkApproach
        return dark.StrikeAccess(actor,target,true)
            or not (missed and missed[target]==TheWorld.state.cycles) and dark.Dip(actor,target)
    end
    if plan.stage~="approach" and plan.stage~="space" or dark.Moonlit(actor) then return true end
    local here,there=actor:GetPosition(),target:GetPosition()
    if plan.point:DistSq(there)>=here:DistSq(there) then return true end
    local seconds=here:Dist(plan.point)/Movement.Speed(actor)
    return dark.CoveredLeg(actor,here,plan.point,seconds+FRAMES,EQUIPSLOTS.HANDS)
end

-- A blocked approach is only a reason to wait if the light keeps her
-- outside every attacker's reach. Otherwise let the caller choose an
-- escape route. Even a cheap hit can steal the weapon or the light.
local function leavesCooling(actor,plan,target,profile,group,post)
    if not post or plan.stage~="attack" or not target or not target.components.combat
        or target.components.combat.target~=actor or profile and profile.deathFire then return false end
    if group then
        for _,e in ipairs(group) do
            if e.d<=e.R or e.p.deathFire then return false end
        end
    end
    local p,q=actor:GetPosition(),target:GetPosition()
    local distance=p:Dist(q)
    local reach=math.sqrt(actor.components.combat:CalcAttackRangeSq(target))
    if distance<=reach then return false end
    -- Evaluate the point of contact, not the moving creature's centre.
    local edge=q+(p-q)*(reach/distance)
    return edge:DistSq(post:GetPosition())>7^2
end

function Movement.LitPlan(actor,plan,foe,profile,group,post)
    local cooling=leavesCooling(actor,plan,plan.target or foe,profile,group,post)
    if not cooling and Movement.LitApproach(actor,plan,foe) then return plan end
    if group then
        for _,e in ipairs(group) do
            if e.d<=e.R then return nil,"attacker can reach the light" end
        end
    elseif actor:GetDistanceSqToInst(foe)<=require("wicker_combat_profiles").ThreatRadius(actor,foe,profile)^2 then
        if cooling then return plan end
        return nil,"attacker can reach the light"
    end
    return {stage="wait",why=cooling and "let the attacker approach while cooling"
        or "let the attacker enter the light",delay=FRAMES}
end

function Movement.HoldingCane(actor)
    local hand=actor.components.inventory:GetEquippedItem(EQUIPSLOTS.HANDS)
    return hand~=nil and (hand.prefab=="cane" or hand.prefab=="orangestaff")
end

-- EQUIP is normally instant. The picker can decline, or the stategraph
-- can block a swap. No caller budgets the speedup before reading back.
function Movement.Equip(h,cane)
    local actor=h.actor
    local c=actor.components
    local slot=cane and cane.components and cane.components.equippable and cane.components.equippable.equipslot or EQUIPSLOTS.HANDS
    if not cane or c.inventory:GetEquippedItem(slot)==cane then return false end
    local picker=c.playeractionpicker
    local equip=h.findAction(picker:GetInventoryActions(cane,false),ACTIONS.EQUIP)
        or h.findAction(picker:GetInventoryActions(cane,true),ACTIONS.EQUIP)
    if not equip then return false end
    actor:PushBufferedAction(equip)
    return c.inventory:GetEquippedItem(slot)==cane
end

-- Stone armor makes her 4.2 to a giant's 4.9. In it she landed one blow for
-- each she took and wore from 125 health to 69; bare, in the same fights, she
-- took the giant down by another 1000 to 2000 before one touched her (E05).
-- Equipping is instant, so a heavy suit goes on for the frames that can hurt
-- and comes off again for the walk.
local HEAVY=.95
function Movement.Heavy(item)
    local c=item and item.components
    local eq=c and c.equippable
    return eq and c.armor and eq.equipslot==EQUIPSLOTS.BODY and eq.GetWalkSpeedMult and eq:GetWalkSpeedMult()<HEAVY or false
end

-- Is the duel's own watcher putting this suit on when it is needed?
function Movement.Snaps(h,v,item)
    local run=h.duel
    return run and run.v==v and run.snapping and Movement.Heavy(item) or false
end

-- A torch with fuel for the night's fight, held or in the pack.
local TORCH_SECONDS=8
function Movement.Torch(actor)
    if not (TheWorld.state and TheWorld.state.isnight) then return nil end
    local inv=actor.components.inventory
    local function good(i)
        local f=i and i.prefab=="torch" and i.components.fueled
        return f and f.currentfuel and f.currentfuel>=TORCH_SECONDS or false
    end
    local held=inv.GetEquippedItem and inv:GetEquippedItem(EQUIPSLOTS.HANDS)
    if good(held) then return held end
    return inv.FindItems and inv:FindItems(good)[1] or nil
end

-- Giants, and whatever with known moves is hunting her. For giants alone, a
-- hound wave by night found her "no weapon": eleven bites with the torch in
-- her hand and a sound spear in her pack (SV1, day 253).
function Movement.NightFoe(actor,v)
    if not v or not v.HasTag then return false end
    if v:HasTag("epic") then return true end
    local combat=v.components and v.components.combat
    return combat and combat.target==actor and require("wicker_combat_profiles").Get(v)~=nil or false
end

-- The torch leaves her hand for the blow. Whatever minds the dark waits that
-- long for it: called back at every pause between blows, it changed hands
-- thirty times a second, never lit, and Charlie struck twice (SV1, day 255).
function Movement.Arming(actor)
    if not actor._wickerArming then return false end
    local grue=actor.components.grue
    if GetTime()-actor._wickerArming>2 or grue and grue.nextHitTime and grue.nextHitTime<2 then return false end
    return Movement.Torch(actor)~=nil
end

-- Her only light is the torch in her hand and this one is hunting her. The
-- weapon can wait in the pack until a blow is due. The Deerclops keeps its own
-- order: it has been fought that way through whole nights.
function Movement.ByTorch(actor,v)
    if not v or v.prefab=="deerclops" or v.prefab=="mutateddeerclops" or not Movement.NightFoe(actor,v) then return false end
    local held=actor.components.inventory:GetEquippedItem(EQUIPSLOTS.HANDS)
    return held~=nil and held.prefab=="torch" and Movement.Torch(actor)==held and not require("wicker_dark").LitHere(actor)
end

function Movement.Ready(actor,v,kit)
    return actor.components.combat:GetWeapon()==kit.weapon or Movement.ByTorch(actor,v)
end

-- The combat cooldown can finish before SGwilson accepts another ATTACK
-- against the same target. A different target and a dodge remain legal.
function Movement.SameSwing(actor,target)
    local sg=actor.sg
    if not (sg and sg.statemem and sg.statemem.attacktarget==target) then return false end
    local controller=actor.components.playercontroller
    local predicted=controller and controller.remote_authority and controller.remote_predicting
    return sg:HasStateTag(predicted and "abouttoattack" or "attack")
end

-- The blow is due with the torch still in her hand. Out of reach she walks up
-- by its light; in reach she waits until it shines, then changes hands.
Movement.SHINE=.6
function Movement.Draw(h,run,v,kit)
    local actor=h.actor
    if not kit.weapon or actor.components.combat:GetWeapon()==kit.weapon or not Movement.ByTorch(actor,v) then return end
    local here,there=actor:GetPosition(),v:GetPosition()
    local gap=here:Dist(there)
    if gap>kit.reach+.5 then
        return "walk",there+(here-there):GetNormalized()*math.max(0,kit.reach-.25)
    end
    if not actor:IsInLight() and GetTime()-(run.torchAt or -math.huge)<Movement.SHINE then return "wait" end
    if Movement.Equip(h,kit.weapon) then actor._wickerArming=GetTime() end
end

local put

-- Night fell on a Deerclops at 515 and one at 713. Every blow was refused for
-- want of light, it drove her from fire to fire, and she froze (E05). The
-- torch is in her hand between blows and the weapon only for the blow:
-- changing hands is instant, and Charlie needs five seconds.
local ARMED_SECONDS=1.2
function Movement.Glow(h,v,p,run,Profiles,threat)
    local actor=h.actor
    local torch=Movement.NightFoe(actor,v) and Movement.Torch(actor)
    local held=actor.components.inventory:GetEquippedItem(EQUIPSLOTS.HANDS)
    if not torch or held==torch or require("wicker_dark").LitHere(actor) then run.armed=nil return end
    run.armed=run.armed or GetTime()
    local act=actor:GetBufferedAction()
    if act and act.action==ACTIONS.ATTACK or actor.sg and actor.sg:HasStateTag("abouttoattack") then return end
    if threat==nil then threat=Profiles.Danger(v,p) and not Profiles.Recovering(v,p) end
    if threat or GetTime()-run.armed>ARMED_SECONDS then
        run.glows=(run.glows or 0)+1
        run.armed=nil
        run.torchAt=GetTime()
        put(actor,torch,ACTIONS.EQUIP)
    end
end

-- In a storm without goggles she runs at 3 to a giant's 4.9: she could only
-- be hit, and never once reached it (E05).
function Movement.Sight(h,v,p,Profiles)
    local actor=h.actor
    if not require("wicker_season_gear").InStorm(actor) or Profiles.Danger(v,p) then return end
    local inv=actor.components.inventory
    local head=inv:GetEquippedItem(EQUIPSLOTS.HEAD)
    if head and (head:HasTag("goggles") or head.components.equippable:ShouldPreventUnequipping()
        or require("wicker_dark").NeedsEquippedLight(actor,head,nil)) then return end
    local pair=inv:FindItems(function(i)
        local eq=i.components.equippable
        return eq and eq.equipslot==EQUIPSLOTS.HEAD and i:HasTag("goggles") and not eq:IsRestricted(actor)
    end)[1]
    if pair then put(actor,pair,ACTIONS.EQUIP) end
end

put=function(actor,item,action)
    local act=BufferedAction(actor,nil,action,item)
    actor:PushBufferedAction(act)
end

function Movement.Snap(h,v,p,run,Profiles)
    local actor=h.actor
    local inv=actor.components.inventory
    local worn=inv:GetEquippedItem(EQUIPSLOTS.BODY)
    local suit=Movement.Heavy(worn) and worn or nil
    local light
    for _,item in ipairs(inv:FindItems(function(i)
        local eq=i.components.equippable
        return eq and eq.equipslot==EQUIPSLOTS.BODY and not i.components.container and not eq:IsRestricted(actor)
    end)) do
        if Movement.Heavy(item) then suit=suit or item
        elseif item.components.armor and item~=worn and (not light
            or (item.components.armor.absorb_percent or 0)>(light.components.armor.absorb_percent or 0)) then light=item end
    end
    run.snapping=suit~=nil
    -- Dodging is chosen ahead of dressing. She died in 28 seconds to three
    -- blows of 75 with ruins and dreadstone armor in her pack (E05). A light
    -- suit goes on for the first blow that can land, and stays.
    if not suit and light and not (worn and (worn.components.armor or worn.components.container)) then suit=light end
    if not suit or actor.sg and actor.sg:HasStateTag("attack") and not actor.sg:HasStateTag("idle") and suit~=worn
        and actor.bufferedaction then return end
    local due=false
    if Profiles.Danger(v,p) then
        local t=Profiles.TimeInState(v)
        local last=Profiles.HitFrames(v,p)
        -- A charge (hit 999) hurts for as long as it lasts.
        due=(last>=900 or t>=Profiles.Impact(v,p)-3.5*FRAMES and t<=(last+2)*FRAMES)
            and actor:IsNear(v,Profiles.ThreatRadius(actor,v,p)+.8) and not Profiles.AimedAway(actor,v,p)
    end
    if due and worn~=suit then
        run.coat=worn
        run.snaps=(run.snaps or 0)+1
        put(actor,suit,ACTIONS.EQUIP)
    elseif not due and worn==suit and not suit.components.equippable:ShouldPreventUnequipping() then
        local coat=light or run.coat
        if coat and coat:IsValid() and coat.components.inventoryitem.owner==actor then put(actor,coat,ACTIONS.EQUIP)
        elseif not inv:IsFull() then put(actor,suit,ACTIONS.UNEQUIP)
        else run.snapping=false end
    end
end

-- Leave four frames for the brain, changing direction and an imperfect
-- stop. Recheck each frame while waiting: a lost cane or slow changes the
-- latest safe start. Moving / multi-stage attacks may require an immediate
-- step even when the endpoint appears close.
function Movement.Delay(actor,distance,left)
    local frames=math.floor(left/FRAMES+.001)
    local walk=math.ceil(distance/(Movement.Speed(actor)*FRAMES)-.001)
    return math.max(0,frames-walk-4)*FRAMES
end

function Movement.Wait(h,run,key,delay,urgent)
    local wake=urgent and h.reflex or h.wakeForDecision
    if not wake then return end
    if urgent and run.wake then run.wake:Cancel() run.wake=nil end
    if run.wake then return end
    run.wake=h.actor:DoTaskInTime(urgent and math.min(delay,FRAMES) or delay,function()
        run.wake=nil
        if h[key]==run then wake() end
    end)
end

function Movement.Trace(actor,kind,v,elapsed,impact,distance)
    if not TheWorld._wickerDuelTrace then return end
    print(string.format("[Wickerbot] STEP %s %s windup=%.3f impact=%.3f walk=%.2f speed=%.2f cane=%s",
        kind,v.prefab,elapsed,impact,distance,Movement.Speed(actor),tostring(Movement.HoldingCane(actor))))
end

return Movement
