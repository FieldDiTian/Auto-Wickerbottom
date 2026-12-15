-- Read-only estimates choose a short defensive engagement. The stock
-- attack stategraph, combat component and armor still settle every hit.
local Combat={}
local Pursuit=require("wicker_pursuit")
local groups={"spider","hound","pig","merm","rabbitman"}
local lights=setmetatable({},{__index=function(_,prefab) return require("wicker_light_gear").IsPrefab(prefab) end})
local omit={"INLIMBO","FX","NOCLICK","playerghost"}

-- A beefalo is off limits while it is being tamed: any domestication, a
-- training plan on it (the home beefalo), a rider, a saddle or a bell
-- owner. A wild one that attacks her is fought like any creature.
function Combat.TamedBeefalo(v)
    local c=v.components
    local d=c.domesticatable
    if d and (d:IsDomesticated() or (d:GetDomestication() or 0)>0) then return true end
    local plan=c.wicker_beefalo_training
    if plan and plan.goal then return true end
    local ride=c.rideable
    if ride and (ride:IsBeingRidden() or ride.saddle~=nil) then return true end
    return v.GetBeefBellOwner~=nil and v:GetBeefBellOwner()~=nil
end

local function protected(actor,v)
    if v:HasTag("player") or actor.components.combat:IsAlly(v) then return true end
    if v:HasTag("beefalo") and Combat.TamedBeefalo(v) then return true end
    local follower=v.components.follower
    local leader=follower and follower:GetLeader()
    return leader and leader:HasTag("player")
end

local function liveEnemy(actor,v,hunting,pond,recentHound,bird,boss)
    if not v or not v:IsValid() or protected(actor,v) or v:HasTag("brightmare_gestalt") then return false end
    local c=v.components
    if v.prefab=="pigman" and v:HasTag("werepig") and require("wicker_pig_claims").Protected(v) then return false end
    return c.health and not c.health:IsDead() and not c.health:IsInvincible() and c.combat and
        (bird or c.combat.target==actor or require("wicker_combat_stance").Hunted(v)
            or not c.combat.target and (hunting and v.prefab=="pigman" and v:HasTag("werepig")
            or pond and (v.prefab=="frog" or v.prefab=="mosquito") or recentHound and v.prefab=="hound"))
        and not (c.sleeper and c.sleeper:IsAsleep()) and not (c.freezable and c.freezable:IsFrozen())
        and not c.damagereflect and not c.explosive and not c.combat.redirectdamagefn and not c.combat.areahitrange
        and not v:HasOneOfTags("explosive","reflectdamage","electricdamage","alwaysblock")
        and (boss or not v:HasTag("epic"))
        and actor.components.combat:CanTarget(v)
end

local function isolated(actor,target)
    local p=actor:GetPosition()
    for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,22,{"_combat"},omit)) do
        local c=v.components
        if v~=actor and v~=target and c.combat and c.health and not c.health:IsDead() and not protected(actor,v) then
            local enemy=c.combat.target
            if enemy==actor or enemy and enemy:HasTag("player") then return false end
            if target:IsNear(v,12) then
                if target.prefab==v.prefab then return false end
                for _,tag in ipairs(groups) do if target:HasTag(tag) and v:HasTag(tag) then return false end end
            end
        end
    end
    return true
end

local function swappable(actor,item)
    local eq=item.components.equippable
    if not eq or eq:IsRestricted(actor) then return false end
    local old=actor.components.inventory:GetEquippedItem(eq.equipslot)
    if old==item then return true end
    if old and (old.components.container or old.components.equippable:ShouldPreventUnequipping()) then return false end
    -- An equipped torch itself makes IsInLight true. Preserve it when the
    -- ambient phase cannot independently support sight.
    return not (old and lights[old.prefab] and (TheWorld:HasTag("cave") or TheWorld.state.isnight and not require("wicker_dark").Moonlit(actor)))
end

local function wearLeft(actor,w)
    local f=w.components.finiteuses
    if not f or f:IgnoresCombatDurabilityLoss() then return math.huge end
    local weapon=w.components.weapon
    local perHit=(weapon.attackwear or 1)*weapon.attackwearmultipliers:Get()
    local efficient=actor.components.efficientuser
    if efficient then perHit=perHit*(efficient:GetMultiplier(ACTIONS.ATTACK) or 1) end
    return perHit>0 and math.ceil(f:GetUses()/perHit) or math.huge
end

local function melee(w)
    local c=w.components
    return c.weapon and c.equippable and c.equippable.equipslot==EQUIPSLOTS.HANDS and not c.projectile
        and not c.weapon.projectile and not c.weapon.onattack and (not c.complexprojectile or c.complexprojectile.ismeleeweapon)
        and not c.aoeweapon_leap and not c.aoeweapon_lunge and not w:HasOneOfTags("rangedweapon","lighter","extinguisher")
        and w.prefab~="firestaff" and w.prefab~="orangestaff"
end

local function clearLine(actor,target)
    local a,b=actor:GetPosition(),target:GetPosition()
    return TheWorld.Pathfinder:IsClear(a.x,0,a.z,b.x,0,b.z,actor.components.locomotor.pathcaps or {})
end

local function swinging(actor,target)
    return target.sg and target.sg:HasStateTag("attack") and actor:GetDistanceSqToInst(target)<=target.components.combat:CalcHitRangeSq(actor)
end

local function canSpend(h,item)
    local keep=h:reserved(item.prefab)
    if keep==0 then return true end
    local amount=0
    local function count(v)
        if v.prefab==item.prefab then amount=amount+(v.components.stackable and v.components.stackable:StackSize() or 1) end
    end
    h:eachStock(count)
    for _,v in pairs(h.actor.components.inventory.equipslots) do count(v) end
    local ii=item.components.inventoryitem
    if ii and not ii.owner and item.IsInLimbo and not item:IsInLimbo() then count(item) end
    return amount>keep
end

-- A Moonblind Crow or Misshapen Bird has only 10 native health. Let the
-- stock ATTACK close the gap, including with empty hands. Never follow a
-- distant combat lock or start a separate trip for gear.
function Combat.BirdTarget(actor,v)
    if not Pursuit.Bird(v) or not v:IsValid() or not v.components.combat
        or not actor:IsNear(v,v.components.combat.target==actor and Pursuit.range or 8)
        or v.components.inventoryitem and v.components.inventoryitem.owner
        or actor.components.rider and actor.components.rider:IsRiding() then return false end
    local skip=actor._wickerBirdRetry
    if skip and skip[v] and GetTime()<skip[v] then return false end
    return liveEnemy(actor,v,nil,nil,nil,true) and clearLine(actor,v)
        and require("wicker_dark").WorkAccess(actor,v)
end

local function skipBird(actor,v)
    actor._wickerBirdRetry=actor._wickerBirdRetry or setmetatable({},{__mode="k"})
    actor._wickerBirdRetry[v]=GetTime()+3
end

function Combat.ClearBird(h,v)
    local actor=h.actor
    local c=actor.components.combat
    if not Combat.BirdTarget(actor,v) then return false,"bird out of reach",.25,"combat_cooldown" end
    if c:InCooldown() then return false,"waiting for native attack cooldown",c:GetCooldown(),"combat_cooldown" end
    local w=c:GetWeapon()
    if w and (not melee(w) or not canSpend(h,w)) then
        local function canStow()
            return c:GetWeapon()==w and w.components.equippable and not w.components.equippable:ShouldPreventUnequipping()
                and not require("wicker_dark").NeedsEquippedLight(actor,w) and Combat.BirdTarget(actor,v)
        end
        if canStow() and h:inventoryAction(w,ACTIONS.UNEQUIP,canStow) then return true end
        skipBird(actor,v)
        return false,"keep current equipment",.25,"combat_cooldown"
    end
    local a=BufferedAction(actor,v,ACTIONS.ATTACK)
    a.wickerDuelTarget=v
    a.wickerCombat={target=v,weapon=w,unarmed=not w,bird=true}
    a.wickerEffect=false
    a.validfn=function()
        return c:GetWeapon()==w and (not w or canSpend(h,w)) and Combat.BirdTarget(actor,v)
    end
    h.submit(a)
    return true
end

local function absorbs(piece,attacker,weapon,total)
    local a=piece and piece.components.armor
    if not a then return 0 end
    local amount=total*math.min(1,math.max(0,a:GetAbsorption(attacker,weapon) or 0))
    if a.indestructible then return amount end
    local wear=a.conditionlossmultipliers:Get()
    return wear>0 and math.min(amount,a.condition/wear) or amount
end

-- Pre-departure ranking uses the actual specimen, including its remaining
-- uses. At the field we recalculate damage against the live target.
function Combat.HuntWeapon(h,item)
    if not item or not melee(item) or not canSpend(h,item) or item.components.equippable:IsRestricted(h.actor) then return end
    local damage=item.components.weapon.damage
    if type(damage)~="number" or damage<=0 then return end
    local uses=wearLeft(h.actor,item)
    if uses*damage>=TUNING.WEREPIG_HEALTH then return damage end
end

function Combat.HuntArmor(h,item)
    local c=item and item.components
    local eq=c and c.equippable
    if not eq or not c.armor or eq:IsRestricted(h.actor) or not canSpend(h,item)
        or eq.equipslot~=EQUIPSLOTS.HEAD and eq.equipslot~=EQUIPSLOTS.BODY then return end
    local damage=TUNING.WEREPIG_DAMAGE
    local prevented=absorbs(item,nil,nil,damage)
    if prevented>=damage*.5 then return prevented/damage end
end

-- Choose serviceable kit before an encounter, without rolling damage or
-- triggering weapon callbacks against a synthetic target.
function Combat.PreparationWeapon(h,item,health,count)
    if not item or not melee(item) or not canSpend(h,item) or item.components.equippable:IsRestricted(h.actor) then return end
    local damage=item.components.weapon.damage
    if type(damage)~="number" or damage<=0 then return end
    damage=damage*(h.actor.components.combat.damagemultiplier or 1)
    if damage<=0 then return end
    local hits=math.ceil(health/damage)
    if hits<=6 and wearLeft(h.actor,item)>=hits*count then return damage end
end

function Combat.PreparationArmor(h,item,damage)
    local eq=item.components.equippable
    if not eq or not item.components.armor or eq:IsRestricted(h.actor) or not canSpend(h,item)
        or eq.equipslot~=EQUIPSLOTS.HEAD and eq.equipslot~=EQUIPSLOTS.BODY then return end
    local amount=absorbs(item,nil,nil,damage)
    if amount>=damage*.5 then return amount end
end

local function received(v,attacker,weapon,damage)
    local c=v.components
    local resistance=c.damagetyperesist and c.damagetyperesist:GetResist(attacker,weapon) or 1
    if c.combat.conditionexternaldamagetakenmultipliers then
        damage=resistance*c.combat:ApplyConditionExternalDamageTakenMultiplier(damage,attacker,weapon)
    end
    return damage*resistance*c.combat.externaldamagetakenmultipliers:Get()
end

local function chooseWeapon(actor,target,items,hunting,kiting,preferEquipped,partial,range)
    local combat=actor.components.combat
    local current=combat:GetWeapon()
    local best
    local d2=actor:GetDistanceSqToInst(target)
    for _,w in ipairs(items) do
        -- Stock plain darts are single-target damage. Fire, electric, sleep
        -- and returning projectiles have different effects and costs.
        local dart=w.prefab=="blowdart_pipe" and w.components.projectile~=nil
        if (melee(w) or dart) and swappable(actor,w) then
            local reach=math.max(0,combat.attackrange+(w.components.weapon.attackrange or 0))+target:GetPhysicsRadius(0)
            local damage,special=combat:CalcDamage(target,w)
            damage=received(target,actor,w,damage or 0)
            local hp=target.components.health
            local armor=0
            local inv=target.components.inventory
            for _,piece in pairs(inv and inv.equipslots or {}) do armor=math.max(armor,absorbs(piece,actor,w,damage)) end
            local absorb=math.min(1,math.max(0,(hp.absorb or 0)+(hp.playerabsorb or 0)))
            damage=math.max(0,(damage-armor)*(1-absorb)*math.max(0,1-hp.externalabsorbmodifiers:Get())-hp.externalreductionmodifiers:Get())
            if hp.maxdamagetakenperhit then damage=math.min(damage,-hp.maxdamagetakenperhit) end
            local hits=damage>0 and math.ceil(hp.currenthealth/damage) or math.huge
            local available=(not kiting or preferEquipped) and dart and hits==1 and d2<=reach^2
                or not dart and (kiting or hits<=(hunting and 12 or 2)) and wearLeft(actor,w)>=(partial and math.min(hits,partial) or hits)
                    and d2<=math.max(reach,range or hunting and 24 or 7)^2
            if available and (not kiting or not (special and next(special))) then
                local score=hits*10+(w~=current and 1 or 0)+(d2>reach*reach and 25 or 0)+(dart and 4 or 0)
                if preferEquipped and w==current and w.components.weapon.damage~=(TUNING.UNARMED_DAMAGE or 10) then
                    -- A usable weapon should stay in hand, but the stock
                    -- watering can only punches for unarmed damage.
                    score=score-8
                end
                if not best or score<best.score or score==best.score and w.GUID<best.weapon.GUID then
                    best={weapon=w,hits=hits,score=score,reach=reach,damage=damage,dart=dart}
                end
            end
        end
    end
    return best
end

-- Estimate one missed dodge using the worn protection. The expedition must
-- still carry a weapon with enough native uses and have time for every hit.
local function singleStrikeKit(h,pig,field,intent)
    local actor=h.actor
    local c=actor.components
    if not liveEnemy(actor,pig,field,intent and intent.kind=="clear_pond",not field and Combat.Lingering(h)==pig)
        or field and not isolated(actor,pig) or not clearLine(actor,pig)
        or c.health:GetPercentWithPenalty()<(field and .8 or .7) or c.health.takingfiredamage or c.rider and c.rider:IsRiding()
        or c.hunger and c.hunger:GetPercent()<.25 or c.sanity and c.sanity:GetPercent()<.25
        or c.temperature and (c.temperature:IsFreezing() or c.temperature:IsOverheating())
        or field and (not TheWorld.state.isday or TheWorld:HasTag("cave")) then return end
    local items=c.inventory:FindItems(function(v) return (v.components.weapon or v.components.armor) and canSpend(h,v) end)
    local p=chooseWeapon(actor,pig,items,true,true,not field)
    if not p then return end
    local enemy=pig.components.combat
    local incoming,special=enemy:CalcDamage(actor,enemy:GetWeapon())
    if not incoming or incoming<=0 or special and next(special) then return end
    local raw=received(actor,pig,enemy:GetWeapon(),incoming)
    local protection,best,gear=0,0,nil
    for _,v in ipairs(items) do
        if v.components.armor and swappable(actor,v) then
            local n=absorbs(v,pig,enemy:GetWeapon(),raw)
            if v.components.equippable:IsEquipped() then protection=math.max(protection,n) end
            if n>best then best,gear=n,v end
        end
    end
    local maximum=math.min(field and raw*.55 or 12,c.health.currenthealth*.16)
    if raw-math.max(best,protection)>maximum then return end
    p.equip=raw-protection>maximum and gear or p.weapon~=c.combat:GetWeapon() and p.weapon or nil
    local duration=p.hits*(math.max(enemy.min_attack_period,c.combat.min_attack_period)+.5)+2
    local revert=pig.components.werebeast and pig.components.werebeast._reverttask
    if revert and GetTaskRemaining(revert)<duration then return end
    return p
end

-- Kit for a profiled duel (wicker_combat_duel): the weapon with the fewest
-- hits, and the incoming hit after the worn and the best carried armor.
local function duelKit(h,v,p)
    local actor=h.actor
    local c=actor.components
    -- Profiled bosses (bearger, dragonfly) carry per-move data for the duel.
    if not liveEnemy(actor,v,nil,nil,nil,nil,p.boss) then return nil,"not a live enemy" end
    if not clearLine(actor,v) then return nil,"no clear line" end
    if c.rider and c.rider:IsRiding() or c.health.takingfiredamage
        or c.temperature and (c.temperature:IsFreezing() or c.temperature:IsOverheating()) then return nil,"her condition" end
    if p.class~="lock" and not isolated(actor,v) then return nil,"not isolated" end
    local items=c.inventory:FindItems(function(i) return (i.components.weapon or i.components.armor) and canSpend(h,i) end)
    -- No carried weapon outlasts a boss (bearger 6000 HP: 177 spear hits of
    -- 150): one that lands a good share of it will do, and the duel ends when
    -- it breaks and nothing else qualifies.
    -- The duel itself decides how far to go: a mossling ends its spin up to
    -- 30 away, dizzy (Duel.Opening reaches 40).
    local kit=chooseWeapon(actor,v,items,true,true,true,p.boss and 20 or nil,40)
    if not kit or kit.dart then return nil,"no weapon" end
    local enemy=v.components.combat
    local incoming,special=enemy:CalcDamage(actor,enemy:GetWeapon())
    if not incoming or incoming<=0 then return nil,"no incoming damage" end
    local raw=received(actor,v,enemy:GetWeapon(),incoming)
    for _,x in pairs(special or {}) do raw=raw+x end
    local worn,best,piece=0,0,nil
    for _,i in ipairs(items) do
        if i.components.armor and swappable(actor,i) then
            local n=absorbs(i,v,enemy:GetWeapon(),raw)
            if i.components.equippable:IsEquipped() then worn=math.max(worn,n) end
            if n>best then best,piece=n,i end
        end
    end
    kit.hit=raw-worn
    if piece and best>worn+.5 and not piece.components.equippable:IsEquipped() then kit.armor,kit.armored=piece,raw-best end
    -- A walking cane turns a step she cannot finish inside a windup into one
    -- she can: equipping is instant (ACTIONS.EQUIP is instant), and moving
    -- after her damage frame drops the backswing anyway.
    local function cane(i)
        local eq=i and i.prefab=="cane" and i.components.equippable
        return eq and eq.equipslot==EQUIPSLOTS.HANDS and eq:GetWalkSpeedMult()>1 and not eq:IsRestricted(actor)
            and not i.components.inventoryitem.islockedinslot and canSpend(h,i)
    end
    -- FindItem skips the equip slots: the cane in her hands counts too.
    local held=c.inventory:GetEquippedItem(EQUIPSLOTS.HANDS)
    kit.cane=cane(held) and held or c.inventory:FindItem(cane)
    return kit
end
Combat.DuelKit=duelKit

-- Kit for a group fight (wicker_combat_group): the weapon against the closest
-- creature, both armor slots (absorption does not stack, but two pieces of the
-- best grade halve the wear over a long fight), the hit each creature lands
-- through them, and the walking cane for long steps.
local function groupKit(h,list)
    local actor=h.actor
    local c=actor.components
    if c.rider and c.rider:IsRiding() or c.health.takingfiredamage then return nil,"her condition" end
    local near,nd
    for _,e in ipairs(list) do
        if not liveEnemy(actor,e.v) then return nil,"not a live enemy" end
        local d=actor:GetDistanceSqToInst(e.v)
        if not nd or d<nd then near,nd=e.v,d end
    end
    local items=c.inventory:FindItems(function(i) return (i.components.weapon or i.components.armor) and canSpend(h,i) end)
    local kit=chooseWeapon(actor,near,items,true,true,true,10,16)
    if not kit or kit.dart then return nil,"no weapon" end
    local best={}
    local worst=0
    for _,e in ipairs(list) do
        local enemy=e.v.components.combat
        local incoming=enemy:CalcDamage(actor,enemy:GetWeapon()) or 0
        worst=math.max(worst,received(actor,e.v,enemy:GetWeapon(),incoming))
    end
    for _,i in ipairs(items) do
        local eq=i.components.equippable
        local slot=eq and eq.equipslot
        if i.components.armor and (slot==EQUIPSLOTS.HEAD or slot==EQUIPSLOTS.BODY) and swappable(actor,i) then
            local n=absorbs(i,near,nil,worst)
            if not best[slot] or n>best[slot].n then best[slot]={item=i,n=n} end
        end
    end
    kit.armor={}
    for _,slot in ipairs({EQUIPSLOTS.BODY,EQUIPSLOTS.HEAD}) do
        local b=best[slot]
        if b and b.n>0 then kit.armor[#kit.armor+1]=b.item end
    end
    -- The hit she takes now, through what she is wearing (the group director
    -- takes cheap bites only once the armor is on).
    local absorbed=0
    for _,slot in ipairs({EQUIPSLOTS.BODY,EQUIPSLOTS.HEAD}) do
        local worn=c.inventory:GetEquippedItem(slot)
        if worn and worn.components.armor then absorbed=math.max(absorbed,absorbs(worn,near,nil,worst)/math.max(1,worst)) end
    end
    kit.hits={}
    for _,e in ipairs(list) do
        local enemy=e.v.components.combat
        local incoming=received(actor,e.v,enemy:GetWeapon(),enemy:CalcDamage(actor,enemy:GetWeapon()) or 0)
        kit.hits[e.v]=incoming*(1-absorbed)
    end
    local held=c.inventory:GetEquippedItem(EQUIPSLOTS.HANDS)
    local function cane(i)
        local eq=i and i.prefab=="cane" and i.components.equippable
        return eq and eq.equipslot==EQUIPSLOTS.HANDS and eq:GetWalkSpeedMult()>1 and not eq:IsRestricted(actor)
            and not i.components.inventoryitem.islockedinslot and canSpend(h,i)
    end
    kit.cane=cane(held) and held or nil
    for _,i in ipairs(items) do if not kit.cane and cane(i) then kit.cane=i end end
    -- A sleep book with a use to spare that leaves her sanity above 45%
    -- (docs/COMBAT_DESIGN.md 6.6).
    local sanity=c.sanity
    local cost=TUNING.SANITY_LARGE or 33
    if sanity and sanity.current-cost>sanity.max*.45 then
        for _,b in ipairs(c.inventory:FindItems(function(i) return i.prefab=="book_sleep" end)) do
            local uses=b.components.finiteuses
            if uses and uses:GetUses()>=1 and canSpend(h,b) then kit.sleep=b break end
        end
    end
    return kit
end
Combat.GroupKit=groupKit

-- Two or more profiled creatures on her: the group director, before any
-- single-creature routine (hounds and frogs otherwise refuse company).
function Combat.Group(h,min)
    local Group=require("wicker_combat_group")
    local list,unknown=Group.Engaged(h.actor)
    if #list>=(min or 2) and not unknown then return true,Group.Work(h,list,groupKit) end
    Group.Release(h)
    return false
end

-- Can the Guide holder order her to hunt v? A creature that fights back,
-- is not hers or a player's, and has a playbook when it is a boss.
function Combat.Huntable(actor,v)
    if not v or not v:IsValid() or v==actor or protected(actor,v) or v:HasTag("brightmare_gestalt") then return false,"protected" end
    local c=v.components
    if not (c.health and c.combat) or c.health:IsDead() or c.health:IsInvincible() then return false,"not a creature" end
    if (c.combat.defaultdamage or 0)<=0 then return false,"harmless" end
    if v:HasTag("wall") or v:HasTag("structure") then return false,"structure" end
    if c.damagereflect or c.explosive or c.combat.redirectdamagefn
        or v:HasOneOfTags("explosive","reflectdamage","electricdamage","alwaysblock") then return false,"unsafe" end
    if v.prefab=="pigman" and v:HasTag("werepig") and require("wicker_pig_claims").Protected(v) then return false,"protected" end
    local p=require("wicker_combat_profiles").Get(v)
    if v:HasTag("epic") and not (p and p.boss) then return false,"no playbook" end
    if not actor.components.combat:CanTarget(v) and not (c.sleeper and c.sleeper:IsAsleep()) then return false,"untargetable" end
    return true
end

-- The first move on a hunted creature that is not fighting her yet: her
-- best armor and weapon for it, then the stock ATTACK, which walks her in.
-- Once it answers, the duel or group director takes the fight.
function Combat.HuntOpen(h,v,valid)
    local actor=h.actor
    local c=actor.components
    if c.rider and c.rider:IsRiding() then return false,"riding" end
    -- Far off (a boss wanders once it drops her): walk up to it first.
    local d=math.sqrt(actor:GetDistanceSqToInst(v))
    if d>30 then
        local here,there=actor:GetPosition(),v:GetPosition()
        local goal=there+(here-there):GetNormalized()*12
        local a=BufferedAction(actor,nil,ACTIONS.WALKTO,nil,goal)
        a.wickerStep="HUNT_APPROACH"
        local issued=GetTime()
        a.validfn=function() return (not valid or valid()) and v:IsValid() and GetTime()-issued<4 end
        h.submit(a)
        return true
    end
    local items=c.inventory:FindItems(function(i) return (i.components.weapon or i.components.armor) and canSpend(h,i) end)
    local plan=chooseWeapon(actor,v,items,true,true,true,20,40)
    if not plan or plan.dart then return false,"no weapon" end
    local enemy=v.components.combat
    local raw=enemy:CalcDamage(actor,enemy:GetWeapon()) or 0
    local best={}
    for _,i in ipairs(items) do
        local eq=i.components.equippable
        local slot=eq and eq.equipslot
        if i.components.armor and (slot==EQUIPSLOTS.HEAD or slot==EQUIPSLOTS.BODY) and swappable(actor,i) then
            local n=absorbs(i,v,enemy:GetWeapon(),math.max(1,raw))
            if not best[slot] or n>best[slot].n then best[slot]={item=i,n=n} end
        end
    end
    local gear
    for _,slot in ipairs({EQUIPSLOTS.BODY,EQUIPSLOTS.HEAD}) do
        local b=best[slot]
        if not gear and b and b.n>0 and not b.item.components.equippable:IsEquipped()
            and not require("wicker_amulet").Is(b.item) then gear=b.item end
    end
    if not gear and c.combat:GetWeapon()~=plan.weapon then gear=plan.weapon end
    local a
    if gear then
        local picker=c.playeractionpicker
        a=h.findAction(picker:GetInventoryActions(gear,false),ACTIONS.EQUIP)
            or h.findAction(picker:GetInventoryActions(gear,true),ACTIONS.EQUIP)
        if not a then return false,"cannot equip" end
        a.wickerStep="HUNT_EQUIP"
    else
        a=BufferedAction(actor,v,ACTIONS.ATTACK)
        a.wickerStep="HUNT_STRIKE"
        a.wickerEffect=false
        a.wickerCombat={target=v,weapon=plan.weapon}
        local native=a.validfn
        a.validfn=function(act)
            if native and not native(act) then return false end
            return (not valid or valid()) and v:IsValid() and not v.components.health:IsDead()
                and c.combat:GetWeapon()==plan.weapon
        end
    end
    a.wickerDuelTarget=v
    h.submit(a)
    return true
end

function Combat.FedKit(h,pig)
    return singleStrikeKit(h,pig,true)
end

function Combat.Assess(h,target,intent)
    return require("wicker_combat_timing").Assess(h,target,intent,singleStrikeKit)
end

-- On leaving a bite the stock hound sometimes clears its own target as it
-- taunts. Keep the nearby animal in sight until the animation ends.
function Combat.Lingering(h)
    local duel=h.timedDuel
    local v=duel and duel.v
    if v and v.prefab=="hound" and v:IsValid() and not v.components.health:IsDead() and v.components.combat.target==nil
        and v.sg and v.sg.currentstate.name=="taunt" and duel.focused and GetTime()-duel.focused<3
        and h.actor:IsNear(v,10) then return v end
end

function Combat.Encounter(h,target,intent)
    return require("wicker_combat_timing").Work(h,target,intent,singleStrikeKit)
end

local function armorFor(actor,target,items,weapon,hits,raw,hunting)
    local inv=actor.components.inventory
    local enemy=target.components.combat
    local theirWeapon=enemy:GetWeapon()
    local period=math.max(.1,enemy.min_attack_period)
    local swaps=weapon~=actor.components.combat:GetWeapon() and 1 or 0
    local time=(hits-1)*actor.components.combat.min_attack_period+1+swaps*.5
    if hunting then time=time+math.sqrt(actor:GetDistanceSqToInst(target))/math.max(1,actor.components.locomotor:GetRunSpeed()) end
    local function possibleHits(seconds)
        return 1+math.floor(math.max(0,seconds-enemy:GetCooldown())/period)
    end
    local function loss(n,extra)
        local total,special=n*raw.damage,n*raw.special
        local best=0
        for _,piece in pairs(inv.equipslots) do
            if not extra or extra.components.equippable.equipslot~=piece.components.equippable.equipslot then
                best=math.max(best,absorbs(piece,target,theirWeapon,total))
            end
        end
        return total-math.max(best,absorbs(extra,target,theirWeapon,total))+special
    end
    local armor,risk=nil,loss(possibleHits(time))
    for _,v in ipairs(items) do
        if v.components.armor and swappable(actor,v) and not v.components.equippable:IsEquipped() then
            local hitsBeforeSwap=enemy:GetCooldown()<.5 and actor:GetDistanceSqToInst(target)<=enemy:CalcHitRangeSq(actor) and 1 or 0
            local projected=loss(hitsBeforeSwap)+loss(possibleHits(time+.5)-hitsBeforeSwap,v)
            if projected+.1<risk then armor,risk=v,projected end
        end
    end
    return armor,risk
end

function Combat.Plan(h,target,hunting)
    local actor=h.actor
    local c=actor.components
    if h.huntWithdrawal and h.huntWithdrawal.target==target and GetTime()<h.huntWithdrawal.untilTime then return end
    if h.combatRetry and h.combatRetry.target==target and GetTime()<h.combatRetry.untilTime then return end
    if not liveEnemy(actor,target,hunting) or c.health:GetPercentWithPenalty()<.65 or c.rider and c.rider:IsRiding() or not clearLine(actor,target)
        or not isolated(actor,target) then return end
    if hunting and swinging(actor,target) then return end
    local items=c.inventory:FindItems(function(v)
        return (v.components.weapon or v.components.armor) and canSpend(h,v)
    end)
    local plan=chooseWeapon(actor,target,items,hunting)
    if not plan then return end
    local enemy=target.components.combat
    local enemyWeapon=enemy:GetWeapon()
    if enemyWeapon and enemyWeapon.components.weapon and enemyWeapon.components.weapon.stimuli=="electric" then return end
    local damage,special=enemy:CalcDamage(actor,enemyWeapon)
    if not damage or damage<=0 then return end
    local extra=0
    for _,v in pairs(special or {}) do extra=extra+v end
    local armor,risk=armorFor(actor,target,items,plan.weapon,plan.hits,{damage=received(actor,target,enemyWeapon,damage),special=extra},hunting)
    if risk>c.health.currenthealth*(hunting and .16 or .28) then return end
    local gear=armor or (plan.weapon~=c.combat:GetWeapon() and plan.weapon)
    if gear then
        if swinging(actor,target) then return end
        return {equip=gear,weapon=plan.weapon}
    end
    if actor:GetDistanceSqToInst(target)<=plan.reach^2 and c.combat:CanAttack(target) then return {weapon=plan.weapon} end
    if hunting and c.combat:InCooldown() and not swinging(actor,target) and enemy:GetCooldown()>c.combat:GetCooldown()+.15 then
        return {wait=math.min(.5,c.combat:GetCooldown()),weapon=plan.weapon}
    end
    if hunting and actor:GetDistanceSqToInst(target)>plan.reach^2 and not c.combat:InCooldown() and not swinging(actor,target) then
        return {weapon=plan.weapon,approach=true}
    end
end

function Combat.Work(h,target,forHunt)
    if not target or not target:IsValid() then return false end
    local feeding=h.feedingHunt
    if not forHunt and feeding and feeding.pig==target then
        return feeding.work(h,target,feeding.context)
    end
    local guard=forHunt or h.werepigHunt and h.werepigHunt.pig==target and h.werepigHunt.guard
    if guard and not guard() then
        h.werepigHunt=nil
        h.huntWithdrawal={target=target,untilTime=GetTime()+8}
        return false
    end
    local hunting=type(guard)=="function"
    if not hunting and target then
        local grouped,acted,why,delay,signal=Combat.Group(h)
        if grouped then return acted,why,delay,signal end
        -- Survival first: any creature she can outrun is left, not fought.
        if require("wicker_combat_stance").Flees(target)
            and require("wicker_combat_duel").Outruns(h.actor,target) then return false end
        local timing=require("wicker_combat_timing")
        if timing.Kind(target) then
            if target.prefab=="pigman" and (h.manurePig==target or
                (require("wicker_pig_claims").Trip() or {}).pig==target) then return false end
            return Combat.Encounter(h,target)
        end
        local duel=require("wicker_combat_duel")
        if duel.Profile(target) then return duel.Work(h,target,duelKit) end
        if target:HasTag("hound") or target.prefab=="lunarfrog" then return false end
    end
    local p=Combat.Plan(h,target,hunting)
    if not p then
        -- A creature she was sent to hunt with no playbook of its own (a
        -- pigman: the duel never landed a hit on its back-off) keeps the
        -- hunt's stock attack, whichever task holds her: refusing here sent a
        -- close pursuit into the escape (merge round m2: pig hunt timed out).
        if not hunting and require("wicker_combat_stance").Hunted(target) then return Combat.HuntOpen(h,target) end
        return false
    end
    if p.wait then return false,"waiting for native attack cooldown",p.wait,"combat_cooldown" end
    local actor=h.actor
    local a
    if p.equip and require("wicker_amulet").Is(p.equip) then return false
    elseif p.equip then
        local picker=actor.components.playeractionpicker
        a=h.findAction(picker:GetInventoryActions(p.equip,false),ACTIONS.EQUIP)
            or h.findAction(picker:GetInventoryActions(p.equip,true),ACTIONS.EQUIP)
    elseif p.approach then
        local dest=target:GetPosition()
        local delta=actor:GetPosition()-dest
        local reach=math.max(.5,actor.components.combat:CalcAttackRangeSq(target)^.5-.3)
        a=BufferedAction(actor,nil,ACTIONS.WALKTO,nil,dest+delta:GetNormalized()*reach)
        a.wickerStep="APPROACH_WILD_WEREPIG"
    else a=BufferedAction(actor,target,ACTIONS.ATTACK) end
    if not a then return false end
    local enemyHealth=target.components.health.currenthealth
    a.wickerCombat={target=target,weapon=p.weapon,dart=not p.equip and p.weapon.prefab=="blowdart_pipe",hunting=hunting}
    if not p.equip and not p.approach then a.wickerEffect=false end
    local native=a.validfn
    a.validfn=function(action)
        if native and not native(action) or guard and not guard() or actor.components.health:GetPercentWithPenalty()<.65 or not liveEnemy(actor,target,hunting)
            or target.components.health.currenthealth>enemyHealth or not clearLine(actor,target) or not isolated(actor,target) then return false end
        if p.equip then return not swinging(actor,target) and p.equip:IsValid() and p.equip.components.inventoryitem:GetGrandOwner()==actor
            and canSpend(h,p.equip) and swappable(actor,p.equip) end
        if p.approach then return not swinging(actor,target) end
        local c=actor.components.combat
        -- StartAttack starts the native cooldown before the damage frame.
        return c:GetWeapon()==p.weapon and canSpend(h,p.weapon) and actor:GetDistanceSqToInst(target)<=c:CalcHitRangeSq(target)
    end
    if guard and a.action==ACTIONS.ATTACK then
        target._wickerHuntedBy,target._wickerHuntUntil=h,GetTime()+3
    end
    h.submit(a)
    return true
end

function Combat.Failed(h,action)
    if action.wickerCombat.bird then skipBird(h.actor,action.wickerCombat.target); return end
    if action.wickerDuelTarget then return end
    h.combatRetry={target=action.wickerCombat.target,untilTime=GetTime()+2}
end

function Combat.WatchHit(actor,action,wake)
    local expected=action.wickerCombat
    local launching=false
    local function started(_,data)
        if data and data.target==expected.target and data.weapon==expected.weapon and not data.projectile then launching=true end
    end
    local function dropped(_,data)
        local shot=data and data.item
        if launching and shot and shot.prefab==expected.weapon.prefab then
            -- Native DropItem splits a single dart off a held stack before Throw.
            launching=false
            expected.shot=shot
            local speed=shot.components.projectile.speed
            expected.deadline=GetTime()+.4+math.sqrt(actor:GetDistanceSqToInst(expected.target))/math.max(1,speed)
        end
    end
    local function hit(_,data)
        local weapon=expected.weapon
        if expected.dart then weapon=expected.shot end
        if data and (weapon or expected.unarmed) and data.target==expected.target and data.weapon==weapon and data.from_doattack
            and not data.redirected and not action.wickerEffect and (data.damageresolved or 0)>0 then
            action.wickerEffect=true
            if expected.onConfirmed then expected.onConfirmed(data) end
            if (expected.dart or expected.onConfirmed) and wake then wake() end
        end
    end
    actor:ListenForEvent("onhitother",hit)
    if expected.dart then
        actor:ListenForEvent("onattackother",started)
        actor:ListenForEvent("dropitem",dropped)
    end
    return function()
        actor:RemoveEventCallback("onhitother",hit)
        if expected.dart then
            actor:RemoveEventCallback("onattackother",started)
            actor:RemoveEventCallback("dropitem",dropped)
        end
    end
end

function Combat.Awaiting(actor,a,threat)
    local plan=a.wickerCombat
    return plan and plan.dart and not a.wickerEffect and (plan.target==threat or (plan.hunting or plan.pond) and not threat)
        and actor.components.health:GetPercentWithPenalty()>=.65 and liveEnemy(actor,plan.target,plan.hunting,plan.pond)
        and plan.shot and plan.shot:IsValid() and GetTime()<plan.deadline and isolated(actor,plan.target)
end

return Combat
