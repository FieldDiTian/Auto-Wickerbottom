-- The twinmanager owns the pair. Never merge two encounters simply
-- because their eyes happen to be close to each other.
local Twins={}
local Dodge=require("wicker_combat_twin_dodge")
local Gear=require("wicker_combat_gear")
local Profiles=require("wicker_combat_profiles")
local Live=require("wicker_commitment_live")
local Movement=require("wicker_combat_movement")
local pairsByFight=setmetatable({},{__mode="k"})
local encounters=setmetatable({},{__mode="k"})
local function alive(v)
    return v and v:IsValid() and not v:IsInLimbo() and not v.components.health:IsDead()
end
local function members(manager)
    local et=manager.components.entitytracker
    return et:GetEntity("twin1"),et:GetEntity("twin2")
end

function Twins.Find(boss)
    local pt=boss:GetPosition()
    for _,v in ipairs(TheSim:FindEntities(pt.x,0,pt.z,55,nil,{"INLIMBO","FX"})) do
        if v.prefab=="twinmanager" and v.components.entitytracker then
            local a,b=members(v)
            if a==boss or b==boss then return v end
        end
    end
end

function Twins.Start(c,manager,actor)
    encounters[actor]=manager
    local a,b=members(manager)
    pairsByFight[c]={manager=manager,first=a,second=b,deaths={},origin=actor:GetPosition()}
    return alive(a) and a or b
end

-- At dawn loose hatchlings may keep pursuing her. When the same
-- encounter returns the nearest threat can still be one of them.
-- Only offer a live member actively chasing this actor.
function Twins.Pursuer(actor)
    local manager=encounters[actor]
    if not manager or not manager:IsValid() or manager:IsInLimbo() or not TheWorld.state.isnight then return end
    local a,b=members(manager)
    for _,v in ipairs({a or false,b or false}) do
        if alive(v) and v.components.combat.target==actor and actor:IsNear(v,32) then return v end
    end
end

-- Withdrawal ends attacks immediately at dawn. The second Twin can
-- still finish several charges while the first is already flying away.
function Twins.Departing(actor)
    local manager=encounters[actor]
    if not manager or not TheWorld.state.isday or not manager:IsValid() or manager:IsInLimbo() then return end
    local a,b=members(manager)
    local first,second=Dodge.Read(actor,a),Dodge.Read(actor,b)
    if Dodge.Threat(first) or Dodge.Threat(second) then return manager,first,second end
end

function Twins.ExitStep(h)
    local actor=h.actor
    local manager,first,second=Twins.Departing(actor)
    if not manager then return false end
    Movement.Equip(h,Gear.Cane(h))
    local now=GetTime()
    local pt=Dodge.Point(actor,{origin=actor:GetPosition()},first,second,Movement.Speed(actor),
        require("wicker_combat_duel").ClearLeg,now)
    if not pt then return false end
    local a=BufferedAction(actor,nil,ACTIONS.WALKTO,nil,pt)
    a.wickerStep="RETREAT_TWIN"
    -- This short sidestep has no persistent route to score or blacklist.
    a.wickerRetreat={mode="twin",point=pt,settled=true}
    a.validfn=function()
        return GetTime()-now<.35 and encounters[actor]==manager and manager:IsValid() and not manager:IsInLimbo()
    end
    if TheWorld._wickerDuelTrace then
        print(string.format("[Wickerbot] TWIN exit t=%.2f",now))
    end
    h.submit(a)
    return true
end

function Twins.Other(c,v)
    local pair=pairsByFight[c]
    if not pair or not pair.manager:IsValid() then return nil,"lost pair" end
    local other
    if pair.first==v then other=pair.second
    elseif pair.second==v then other=pair.first
    else return nil,"wrong pair" end
    -- bind() unhooks the previous actor before all death listeners
    -- necessarily run. Keep the observed death after its corpse despawns.
    if v:IsValid() and v.components.health:IsDead() then pair.deaths[v]=true end
    if alive(other) then pair.watching=nil return other end
    if other and not pair.deaths[other] and not (other:IsValid() and other.components.health:IsDead()) then
        return nil,"departure"
    end
end

-- Timestamp the native state change. Do not replace a projectile or
-- swap its stack from inside the projectile's own damage callback.
local function watch(h,c,pair)
    if pair.watching then return end
    pair.watching=true
    for _,v in ipairs({pair.first or false,pair.second or false}) do
        if alive(v) then
            local watched=v
            Live.Hook(c,v,"death",function() pair.deaths[watched]=true end)
            Live.Hook(c,v,"newstate",function(_,data)
                local name=data and data.statename
                if name=="charge_pre" or name=="charge_pst" or name=="mouthcharge_loop"
                    or name=="charge_loop" or name=="chomp" then
                    pair.change=(pair.change or 0)+1
                    h.actor:DoTaskInTime(FRAMES,function()
                        if h.actor:IsValid() and Live.Get(c) and h.reflex then h.reflex() end
                    end)
                end
            end)
        end
    end
end

function Twins.Lane(actor,v)
    local r=Dodge.Read(actor,v)
    if Dodge.Threat(r) then return v:GetPosition(),r.dir,r.delta:Length() end
end

local function danger(actor,pair)
    return Dodge.Threat(Dodge.Read(actor,pair.first)) or Dodge.Threat(Dodge.Read(actor,pair.second))
end

local function pause(why) return false,why,.12,"combat_cooldown" end
local function walk(h,boss,pt,dodge,pair,spacing)
    local actor=h.actor
    Movement.Equip(h,Gear.Cane(h))
    local action=BufferedAction(actor,nil,ACTIONS.WALKTO,nil,pt)
    local issued,change=GetTime(),pair.change
    local limit=dodge and .55 or spacing and 1.7 or .7
    local function crossing(r)
        if not r then return false end
        if Dodge.Threat(r) then return true end
        local step=pt-actor:GetPosition()
        local length=step:Length()
        if length<.1 then return false end
        local speed=Movement.Speed(actor)
        return Dodge.Gap(r,step*(speed/length),length/speed)<2.5
    end
    action.wickerDuelTarget=boss
    action.wickerStep=dodge and "TWIN_DODGE" or spacing and "TWIN_SPACE" or "TWIN_APPROACH"
    action.validfn=function()
        return Live.Bound(boss) and GetTime()-issued<limit
            and (dodge and change==pair.change or not dodge
                and not crossing(Dodge.Read(actor,pair.first)) and not crossing(Dodge.Read(actor,pair.second)))
    end
    h.submit(action)
    return true
end

-- A sleeping flier above a bay cannot follow her back onto land.
-- When no forward leg works, gain space toward the fight's starting
-- point instead of spending the next flute charge on that same spot.
function Twins.Inland(actor,origin,target,clear)
    local here,there=actor:GetPosition(),target:GetPosition()
    local home=here:Dist(origin)
    local range=here:Dist(there)
    local best,score
    for _,distance in ipairs({6,3,1.5}) do
        for i=0,15 do
            local angle=i*math.pi/8
            local pt=here+Vector3(math.cos(angle),0,math.sin(angle))*distance
            local gain=pt:Dist(there)-range
            local value=gain+.75*(home-pt:Dist(origin))
            if gain>.5 and (not score or value>score) and clear(actor,here,pt) then
                best,score=pt,value
            end
        end
        if best then return best end
    end
end

local function regroup(h,boss,pair,target,Duel)
    local pt=Twins.Inland(h.actor,pair.origin,target,Duel.ClearLeg)
    pair.retry=GetTime()+7
    if not pt then return pause("waiting for an inland route") end
    if TheWorld._wickerDuelTrace then
        print("[Wickerbot] TWIN inland",target.prefab,GetTime(),pt.x,pt.z)
    end
    pair.pullFrom=h.actor:GetPosition()
    pair.pullUntil=GetTime()+2
    return walk(h,boss,pt,false,pair)
end

-- Leave the other eye asleep while focusing the summoner. A successful
-- play spends a finite use. Decide when to play again from actual sleepers,
-- since a charge, interruption or missed flute must not buy a fictitious gap.
local function asleep(v)
    return v.components.sleeper and v.components.sleeper:IsAsleep()
end
local function swarm(actor)
    local pt=actor:GetPosition()
    local attackers,near={},0
    for _,o in ipairs(TheSim:FindEntities(pt.x,0,pt.z,12,{"_combat"},{"INLIMBO","FX"})) do
        if o.prefab=="eyeofterror_mini" and alive(o) and not asleep(o)
            and o.components.combat.target==actor then
            attackers[#attackers+1]=o:GetPosition()
            if o:IsNear(actor,4) then near=near+1 end
        end
    end
    return attackers,near
end

-- A flute takes longer than a quick meal. Neither action survives
-- repeated hits. First run away from the closest attackers, while still
-- checking both charge lanes every decision. Never run through a wall.
function Twins.Space(actor,origin,attackers,clear,distance)
    local here=actor:GetPosition()
    local best,score
    for i=0,15 do
        local a=i*math.pi/8
        local pt=here+Vector3(math.cos(a),0,math.sin(a))*(distance or 8)
        local gap=math.huge
        for _,pos in ipairs(attackers) do gap=math.min(gap,pt:Dist(pos)) end
        local value=gap-.18*pt:Dist(origin)
        if gap>=7 and (not score or value>score) and clear(actor,here,pt) then
            best,score=pt,value
        end
    end
    return best
end

-- Save the last plays for a group already closing in. A distant pair
-- alone should not consume the entire flute stock before the first kill.
function Twins.NeedLull(n,near,health)
    return n>=2 and (near>=2 or near>=1 and (n>=4 or health<.72))
end
-- A hatchling walks four units before PLAY fires at frame 30. Allow for
-- its hit radius and a decision tick. Only use this opening after a crowd
-- forced us to retreat, never for two distant bystanders.
function Twins.LullOpening(pair,here,attackers,now)
    if #attackers<2 or (pair.lullUntil or 0)<=now then return false end
    for _,pos in ipairs(attackers) do
        if here:Dist(pos)<6.75 then return false end
    end
    return true
end
local function lull(h,boss,pair,n,opening)
    local actor=h.actor
    if n<2 or actor.sg:HasStateTag("busy") or (pair.retry or 0)>GetTime() then return false end
    local item,busy,verb=Gear.Calmer(h,12)
    if not item or verb~=ACTIONS.PLAY then return false end
    local picker=actor.components.playeractionpicker
    local a=h.findAction(picker:GetInventoryActions(item,false),verb)
        or h.findAction(picker:GetInventoryActions(item,true),verb)
    if not a then return false end
    a.wickerStep="DUEL_CALM"
    a.wickerDuelTarget=boss
    pair.lullUntil=nil
    if opening and TheWorld._wickerDuelTrace then
        print(string.format("[Wickerbot] TWIN opening t=%.2f attackers=%d",GetTime(),n))
    end
    a:AddFailAction(function() pair.interruptedUntil=GetTime()+5 end)
    a:AddSuccessAction(function() pair.interruptedUntil=nil end)
    pair.retry=GetTime()+busy+1
    h.duelCalm={v=boss,untilTime=GetTime()+busy+.3}
    h.submit(a)
    return true
end

-- A forge kit can restore a damaged equipped helm or the broken
-- item in a bag. Do not assume sleep lasts the full nominal duration.
function Twins.Repair(h,boss,pair)
    local actor=h.actor
    local inv=actor.components.inventory
    if actor.sg:HasStateTag("busy") or not inv:Has("lunarplant_kit",1) then return false end
    local kit=inv:FindItem(function(i) return i.prefab=="lunarplant_kit" and Gear.CanSpend(h,i) end)
    if not kit or h:reserved("lunarplanthat")>0 then return false end
    local function worn(item)
        return item and item.prefab=="lunarplanthat" and item.components.armor
            and item.components.armor:GetPercent()<.48
    end
    local item=inv:GetEquippedItem(EQUIPSLOTS.HEAD)
    if not worn(item) then item=inv:FindItem(worn) end
    if not item then return false end
    local function safe()
        if not Live.Bound(boss) or not TheWorld.state.isnight or actor.components.health:GetPercent()<.6
            or danger(actor,pair) then return false end
        local pt=actor:GetPosition()
        for _,o in ipairs(TheSim:FindEntities(pt.x,0,pt.z,8,{"_combat"},{"INLIMBO","FX"})) do
            if o~=actor and o.components.health and alive(o) and not asleep(o)
                and o.components.combat.target==actor and (o.prefab=="eyeofterror_mini" or o.sg and o.sg:HasStateTag("attack")) then
                return false
            end
        end
        return true
    end
    if not safe() then return false end
    return require("wicker_combat_forge").Repair(h,boss,item,kit,Gear.CanSpend,safe)
end

-- At daybreak only the twins fly away. Fleeing indefinitely from
-- their remaining hatchlings left her pinned on a shore. Use the melee
-- reserve against active pursuers in reach, including on the walk back
-- to the box at dusk. Stop when the pair returns or the attacker sleeps.
function Twins.DayGuard(h,v,armorUp)
    local actor=h.actor
    local function departed()
        local owner=TheWorld.components and TheWorld.components.wicker_survivor
        if owner and owner.playerOrder and owner.playerOrder.kind=="hunt_eye" then
            return require("wicker_command_terrarium").RestingEye(owner)
        end
        return encounters[actor]
    end
    local manager=departed()
    local combat=actor.components.combat
    local function close()
        return (TheWorld.state.isday or TheWorld.state.isdusk)
            and manager and departed()==manager and manager:IsValid() and manager:IsInLimbo()
            and alive(v) and v.prefab=="eyeofterror_mini" and not asleep(v) and v.components.combat.target==actor
            and actor:IsNear(v,3.5) and combat:CanTarget(v)
    end
    if not close() then return false end
    if armorUp(h,v) then return true end
    if require("wicker_combat_duel").Heal(h,v,{twins=true,healAt=.63}) then return true end
    if actor.components.health:GetPercent()<.35 then return false end
    local kit=combat:GetWeapon()
    if not (kit and Gear.BossWeapon(actor,kit,v) and Gear.CanSpend(h,kit)) then
        kit=nil
        for _,item in ipairs(Gear.Items(h)) do
            if Gear.BossWeapon(actor,item,v) and (not kit or item.components.weapon.damage>kit.components.weapon.damage) then
                kit=item
            end
        end
        if not kit or not Movement.Equip(h,kit) then return false end
    end
    if combat:InCooldown() then return pause("hatchling counterattack") end
    local a=BufferedAction(actor,v,ACTIONS.ATTACK)
    a.wickerStep="DUEL_STRIKE"
    a.wickerDuelTarget=v
    a.wickerEffect=false
    a.wickerCombat={target=v,weapon=kit}
    a.validfn=function()
        return close() and actor.components.health:GetPercent()>=.35 and combat:GetWeapon()==kit and Gear.CanSpend(h,kit)
    end
    h.submit(a)
    return true
end

function Twins.Work(h,boss,c,armorUp)
    local actor=h.actor
    local pair=pairsByFight[c]
    if not pair then return pause("waiting for both eyes") end
    watch(h,c,pair)
    local Duel=require("wicker_combat_duel")
    local first,second=Dodge.Read(actor,pair.first),Dodge.Read(actor,pair.second)
    if Dodge.Threat(first) or Dodge.Threat(second) then
        Movement.Equip(h,Gear.Cane(h))
        local pt,gap=Dodge.Point(actor,pair,first,second,Movement.Speed(actor),Duel.ClearLeg,GetTime())
        if pt then
            if TheWorld._wickerDuelTrace and first and second then
                print(string.format("[Wickerbot] TWIN dodge t=%.2f both=%s gap=%.2f",
                    GetTime(),tostring(Dodge.Threat(first) and Dodge.Threat(second)),gap))
            end
            return walk(h,boss,pt,true,pair)
        end
        return pause("no clear lane")
    end
    if armorUp(h,boss) then return true end
    if pair.pullUntil and GetTime()<pair.pullUntil and actor:GetPosition():Dist(pair.pullFrom)<7 then
        local pt=Twins.Inland(actor,pair.origin,boss,Duel.ClearLeg)
        if pt then return walk(h,boss,pt,false,pair) end
    end
    local attackers,near=swarm(actor)
    local hp=actor.components.health:GetPercent()
    local profile=Profiles.Get(boss)
    -- Use an opening after a burst before the longer flute animation.
    -- The duel still checks the attacker's reach and nearby hatchlings.
    if hp<profile.healAt and near==0 and Duel.Heal(h,boss,profile) then return true end
    local now=GetTime()
    local need=Twins.NeedLull(#attackers,near,hp)
    if #attackers<2 then pair.lullUntil=nil end
    if Twins.LullOpening(pair,actor:GetPosition(),attackers,now)
        and lull(h,boss,pair,#attackers,true) then return true end
    local interrupted=need and (pair.interruptedUntil or 0)>now
    if (near>=2 and hp<.76 or interrupted) and (pair.spaceAfter or 0)<=now then
        local goal=Twins.Space(actor,pair.origin,attackers,Duel.ClearLeg,12)
            or Twins.Space(actor,pair.origin,attackers,Duel.ClearLeg)
        if goal then
            pair.spaceAfter=now+2.4
            pair.lullUntil=now+2.4
            return walk(h,boss,goal,false,pair,true)
        end
    end
    if need and lull(h,boss,pair,#attackers) then return true end
    if hp<profile.healAt and near>0 and Duel.Heal(h,boss,profile) then return true end
    if hp<.96 and near==0 and not actor.sg:HasStateTag("busy") and not actor:HasDebuff("healthregenbuff") then
        local bean=actor.components.inventory:FindItem(function(i)
            return i.prefab=="jellybean" and Gear.CanSpend(h,i) and actor.components.eater:PrefersToEat(i)
        end)
        if bean and h:inventoryAction(bean,ACTIONS.EAT,function()
            return Live.Bound(boss) and not danger(actor,pair) and not actor:HasDebuff("healthregenbuff")
                and Gear.CanSpend(h,bean)
        end,"DUEL_REGEN") then return true end
    end
    if hp>=profile.healAt and Duel.Heal(h,boss,profile) then return true end
    if Twins.Repair(h,boss,pair) then return true end
    local combat=actor.components.combat
    local function available(v)
        return alive(v) and not v.components.health:IsInvincible()
            and not v.sg:HasStateTag("noattack") and combat:CanTarget(v)
    end
    local other=pair.first==boss and pair.second or pair.first
    if other==boss then other=nil end
    local target=available(boss) and boss or available(other) and other
    if not target then return pause("waiting for the twins to land") end
    local items=Gear.Items(h)
    local function choose(v)
        return Gear.Weapon(actor,v,items,true,true,true,1,45,false,true)
    end
    local kit=choose(target)
    -- Punish the second eye in reach while the first is finishing a dash.
    if available(other) and not asleep(other) and target==boss and kit and not actor:IsNear(target,kit.reach) then
        local alt=choose(other)
        if alt and actor:IsNear(other,alt.reach) then kit,target=alt,other end
    end
    if not kit then return pause("no twin weapon in range") end
    if not actor:IsNear(target,kit.reach+.1) then
        local here,there=actor:GetPosition(),target:GetPosition()
        local goal=here+(there-here):GetNormalized()*math.min(7,here:Dist(there)-kit.reach+.5)
        if not Duel.ClearLeg(actor,here,goal) then goal=Duel.EyeRejoin(actor,target) end
        if goal then return walk(h,boss,goal,false,pair) end
        return regroup(h,boss,pair,target,Duel)
    end
    if combat:GetWeapon()~=kit.weapon then
        Movement.Equip(h,kit.weapon)
        if combat:GetWeapon()~=kit.weapon then return pause("arming for the twins") end
    end
    if combat:InCooldown() then return pause("native attack cooldown") end
    local a=BufferedAction(actor,target,ACTIONS.ATTACK)
    a.wickerDuelTarget=boss
    a.wickerStep="DUEL_STRIKE"
    a.wickerEffect=false
    a.wickerCombat={target=target,weapon=kit.weapon,returning=kit.returning,boss=true,twins=true}
    -- A flying eye may be in theoretical melee range while the native
    -- attack still needs one step across water. Check the same short
    -- leg as the actuator and change angle before issuing that attack.
    local _,refusal=require("wicker_land_navigation").Plan(actor,a,{},true)
    if refusal then
        local goal=Duel.EyeRejoin(actor,target)
        if goal then return walk(h,boss,goal,false,pair) end
        return regroup(h,boss,pair,target,Duel)
    end
    a.validfn=function()
        return Live.Bound(boss) and available(target) and not danger(actor,pair)
            and combat:GetWeapon()==kit.weapon and Gear.CanSpend(h,kit.weapon)
    end
    h.submit(a)
    return true
end

return Twins
