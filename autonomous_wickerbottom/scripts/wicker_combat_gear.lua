local Spend=require("robot/resource_spend")
-- Combat gear: every weapon, armor, walking cane and sleep book choice the
-- fights and the battle preparation make. Pure estimates over her inventory
-- and the target's stock components: nothing here issues an action, and the
-- module depends on no task, so the duel, the group director, the hunt and
-- wicker_village_gear (preparation) all read the same numbers.
local Gear={}
local lights=setmetatable({},{__index=function(_,prefab) return require("wicker_light_gear").IsPrefab(prefab) end})

local function swappable(actor,item,target)
    if not Gear.Allowed(item.prefab,target) then return false end
    local eq=item.components.equippable
    if not eq or eq:IsRestricted(actor) then return false end
    local old=actor.components.inventory:GetEquippedItem(eq.equipslot)
    if old==item then return true end
    if old and (old.components.container and old.prefab~="houndstooth_blowpipe" or old.components.equippable:ShouldPreventUnequipping()) then return false end
    if eq.equipslot==EQUIPSLOTS.HANDS and old and lights[old.prefab] then
        local grue=actor.components.grue
        if TheWorld.Map and TheWorld.Map.IsPointInCharlieBossArena
            and TheWorld.Map:IsPointInCharlieBossArena(actor.Transform:GetWorldPosition())
            and (grue and grue.immunity and grue.immunity.lunarplanthat
                or actor.wormlight and require("wicker_combat_shadow").Lit(actor)) then return true end
    end
    -- Against a giant the torch and the weapon change hands for each blow
    -- (Movement.Glow). Held to be her only light, it left her "no weapon" at
    -- every look: two Deerclops nights she ran with a sound spear in her pack,
    -- struck twice, and died (E05).
    if eq.equipslot==EQUIPSLOTS.HANDS and old and old.prefab=="torch" and target
        and require("wicker_combat_movement").NightFoe(actor,target) and require("wicker_combat_movement").Torch(actor) then return true end
    -- An equipped torch itself makes IsInLight true. Preserve it when the
    -- ambient phase cannot independently support sight.
    return not (old and lights[old.prefab] and require("wicker_light_gear").Working(old) and (TheWorld:HasTag("cave") or TheWorld.state.isnight and not require("wicker_dark").Moonlit(actor)))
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

-- On-attack effects read and found harmless to her (prefabs/
-- sword_lunarplant OnAttack: hit sparks; prefabs/ruins_bat: a chance of a
-- shadow tentacle that attacks her target only). Others stay out until
-- checked. Without the club she fought the Celestial Champion with the
-- walking cane (fixture: 132 hits of 17).
local cosmeticOnAttack={sword_lunarplant=true,ruins_bat=true}
local function melee(w,target,allowHam)
    local c=w.components
    -- The Ham Bat refreshes its damage from freshness on equip and on hit.
    -- The Brightshade worker recomputes its estimate between those hits.
    local ham=w.prefab=="hambat" and (allowHam or target and ( target.prefab=="lunarthrall_plant" or target.prefab=="warg" or target.prefab=="mossling" or target.prefab=="eyeofterror_mini" or target.prefab=="klaus_sack" or target.prefab=="beequeenhivegrown" or target.prefab=="junk_pile_big" or target.prefab=="shadowheart" or target.prefab=="fossil_stalker" or target:HasTag("epic") or target:HasTag("shadowchesspiece") or target:HasTag("chess_moonevent")))
    return c.weapon and c.equippable and c.equippable.equipslot==EQUIPSLOTS.HANDS and not c.projectile
        and not c.weapon.projectile and (not c.weapon.onattack or cosmeticOnAttack[w.prefab] or ham) and (not c.complexprojectile or c.complexprojectile.ismeleeweapon)
        and not c.aoeweapon_leap and not c.aoeweapon_lunge and not w:HasOneOfTags("rangedweapon","lighter","extinguisher")
        and w.prefab~="firestaff" and w.prefab~="orangestaff"
end

-- hats.lua gives the wearer protection from the Grue. This does not
-- illuminate a path or make the helmet a general-purpose lamp.
function Gear.DarkHelm(actor,item)
    if not item or item.prefab~="lunarplanthat" or not actor.components.grue then return false end
    local c=item.components
    return c.armor and (c.armor.condition or 0)>0 and c.equippable
        and c.equippable.equipslot==EQUIPSLOTS.HEAD and swappable(actor,item) or false
end

-- Opening a scripted fight needs a usable melee weapon, even if a
-- travel item also implements the weapon component. A moving strike
-- may still use a cane in an emergency once the fight has started.
function Gear.BossWeapon(actor,item,target,allowHam)
    if not Gear.Allowed(item.prefab) then return false end
    local c=item.components
    local eq=c.equippable
    if not eq or item.prefab=="gestalt_cage" or item.prefab=="cane" or item.prefab=="orangestaff" or item.prefab=="walking_stick"
        or not melee(item,target,allowHam) or eq:IsRestricted(actor) then return false end
    return type(c.weapon.damage)=="number" and c.weapon.damage>0
        and (not c.finiteuses or c.finiteuses:GetUses()>0)
        and (not c.perishable or not c.perishable:IsSpoiled())
end

local excluded={yoth_knightstick=true,gunpowder=true,mitegland=true,firegland=true,bomb_lunarplant=true,
    staff_tornado=true,boomerang=true,voidcloth_boomerang=true,staff_lunarplant=true,firestaff=true,
    icestaff=true,icestaff2=true,icestaff3=true,firepen=true,firestaff2=true}
-- The mode flags change before the taunt actually turns reflection off.
-- Never authorize a projectile on a health threshold or animation alone.
function Gear.QueenMode(v)
    if not v or v.prefab~="charlie_boss" then return end
    local sg=v.sg
    if sg and (sg.mem and sg.mem.forcetaunt or sg.currentstate and sg.currentstate.name=="taunt") then return "switch" end
    if v.canvinecounter then
        if v.canreflectprojectiles or v.isreflectingprojectiles then return "switch" end
        return "vine"
    end
    return (v.canreflectprojectiles or v.isreflectingprojectiles) and "reflect" or "opening"
end

-- The fire staff stays forbidden but for one use, her player's word
-- (2026-12-26): lighting the crystal Deerclops, whose ice only fire breaks.
function Gear.Igniter(item,target)
    local f=item and item.prefab=="firestaff" and item.components.finiteuses
    return f and f:GetUses()>0 and (not target or target.prefab=="mutateddeerclops") or false
end
function Gear.Allowed(prefab,target)
    if prefab=="firestaff" and target and target.prefab=="mutateddeerclops" then return true end
    if prefab=="voidcloth_boomerang" then return Gear.QueenMode(target)=="vine" end
    if prefab=="houndstooth_blowpipe" then
        return target~=nil and (target.prefab=="shrouden" or Gear.QueenMode(target)=="vine")
    end
    return not excluded[prefab] and not (type(prefab)=="string" and
        (prefab:match("^blowdart") or prefab:match("^slingshot")))
end
local function teeth(c)
    local tooth=c.container and c.container:GetItemInSlot(1)
    if tooth and tooth.prefab=="houndstooth" and c.weapon and c.weapon.projectile=="houndstooth_proj" then
        return tooth.components and tooth.components.stackable and tooth.components.stackable:StackSize() or 1
    end
    return 0
end

local reserve=10
function Gear.QueenRanged(actor,item)
    local c=item.components
    if not c.equippable or c.equippable:IsRestricted(actor) then return false end
    if item.prefab=="houndstooth_blowpipe" then return teeth(c)>reserve end
    return item.prefab=="voidcloth_boomerang" and c.weapon and c.finiteuses and c.finiteuses:GetUses()>0 or false
end

function Gear.CanAttack(item,target,step)
    if not item then return true end
    -- The ice staff has one use: freezing the Brightshade a player keeps by an
    -- Ice Crystaleyezer (user, 2026-12-28).
    if item.prefab=="icestaff" and target and target.prefab=="lunarthrall_plant" then
        return require("wicker_brightshade_access").OneShot(target,item)
    end
    if not Gear.Allowed(item.prefab,target) then return false end
    local c=item.components or {}
    if item.prefab=="firestaff" then return Gear.Igniter(item,target) end
    -- Torch onattack can ignite even a killing blow. Deliberate thawing
    -- is a separate action with its own timing guard in Duel.TorchBlow.
    if item.prefab=="torch" or c.lighter then
        return item.prefab=="torch" and step=="TORCH_BLOW" and target~=nil and target.prefab=="mutateddeerclops"
    end
    if item.prefab=="houndstooth_blowpipe" then
        return teeth(c)>(target.prefab=="shrouden" and 0 or reserve)
    elseif item.prefab=="voidcloth_boomerang" then
        return c.weapon and c.weapon.projectile=="voidcloth_boomerang_proj" and c.finiteuses and c.finiteuses:GetUses()>0 or false
    end
    return not (c.projectile or c.weapon and c.weapon.projectile or
        c.complexprojectile and not c.complexprojectile.ismeleeweapon or item.HasTag and item:HasTag("rangedweapon"))
end
local function canSpend(h,item,target)
    if not Gear.Allowed(item.prefab,target) then return false end
    local keep=Spend.Hold(h,item.prefab)
    if keep==0 then return true end
    local amount=0
    local function count(v)
        if v.prefab==item.prefab then amount=amount+(v.components.stackable and v.components.stackable:StackSize() or 1) end
    end
    h:eachStock(count,true)
    for _,v in pairs(h.actor.components.inventory.equipslots) do count(v) end
    local ii=item.components.inventoryitem
    if ii and not ii.owner and item.IsInLimbo and not item:IsInLimbo() then count(item) end
    return amount>keep
end

-- Is this worn piece keeping her warm in winter or cool in summer?
function Gear.Seasonal(worn)
    local ins=worn and worn.components.insulator
    local state=TheWorld and TheWorld.state
    if not ins or not state or not ins.GetInsulation then return false end
    local value,kind=ins:GetInsulation()
    if not value or value<=0 then return false end
    return require("wicker_cold_season")() and kind~="summer" or state.issummer and kind=="summer"
end

function Gear.SummerHat(h)
    local function usable(item)
        local eq=item.components.equippable
        local ins=item.components.insulator
        return eq and eq.equipslot==EQUIPSLOTS.HEAD and not eq:IsRestricted(h.actor)
            and ins and ins:IsType(SEASONS.SUMMER) and Gear.Seasonal(item)
            and h:available(item) and not item.components.inventoryitem.islockedinslot
            and not require("wicker_worn_out").Is(item) and canSpend(h,item)
    end
    local hat
    for _,item in ipairs(h.actor.components.inventory:FindItems(usable)) do
        if not hat or item.components.insulator:GetInsulation()>hat.components.insulator:GetInsulation() then hat=item end
    end
    return hat
end

-- Would wearing item take off the last such piece? Without any she cools
-- five times faster: battle helmets for the winter hat froze her inside one
-- deerclops fight, with equal wood armor in the pack.
local function exposes(actor,item)
    local slots=actor.components.inventory.equipslots
    local eq=item.components.equippable
    local old=slots and eq and slots[eq.equipslot]
    if not old or old==item or not Gear.Seasonal(old) or Gear.Seasonal(item) then return false end
    -- With nothing sound on her chest the helmet is all that stops a blow.
    -- Her wood armor broke, the battle helm stayed in the pack for warmth at
    -- 20 degrees, and two bites of a warglet took 88 (E05).
    local t=actor.components.temperature
    if eq.equipslot==EQUIPSLOTS.HEAD and item.components.armor and t and t:GetCurrent()>=8 then
        local chest=slots[EQUIPSLOTS.BODY]
        local armor=chest and chest.components.armor
        local inv=actor.components.inventory
        if (not armor or armor.condition<=0) and not (inv.FindItem and inv:FindItem(function(i)
            local e,plate=i.components.equippable,i.components.armor
            return e~=nil and e.equipslot==EQUIPSLOTS.BODY and plate~=nil and plate.condition>0
        end)) then return false end
    end
    -- Her battle helm broke among a spider queen's brood. The log suit stayed
    -- in the pack because the vest over it was warm, and 87 health went in
    -- ten seconds at 28 degrees (E05).
    if eq.equipslot==EQUIPSLOTS.BODY and item.components.armor and t and t:GetCurrent()>=8 then
        local head=slots[EQUIPSLOTS.HEAD]
        local plate=head and head.components.armor
        if not plate or plate.condition<=0 then return false end
    end
    for _,piece in pairs(slots) do
        if piece~=old and Gear.Seasonal(piece) then return false end
    end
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
function Gear.HuntWeapon(h,item,required)
    if not item or not melee(item,nil,required~=nil) or not canSpend(h,item) or item.components.equippable:IsRestricted(h.actor) then return end
    local damage=item.components.weapon.damage
    if type(damage)~="number" or damage<=0 then return end
    local uses=wearLeft(h.actor,item)
    local multiplier=required and h.actor.components.combat.damagemultiplier or 1
    if uses*damage*multiplier>=(required or TUNING.WEREPIG_HEALTH) then return damage end
end

function Gear.HuntArmor(h,item)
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
function Gear.PreparationWeapon(h,item,health,count)
    if not item or not melee(item) or not canSpend(h,item) or item.components.equippable:IsRestricted(h.actor) then return end
    local damage=item.components.weapon.damage
    if type(damage)~="number" or damage<=0 then return end
    damage=damage*(h.actor.components.combat.damagemultiplier or 1)
    if damage<=0 then return end
    local hits=math.ceil(health/damage)
    if hits<=6 and wearLeft(h.actor,item)>=hits*count then return damage end
end

function Gear.PreparationArmor(h,item,damage)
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

-- Planar rules (components/planarentity, spdamageutil, inventory
-- ApplyDamage): a planar creature takes a physical hit d as
-- (sqrt(4d+64)-8)*4 (a 34 spear: 24.6), planar damage whole less its own
-- planar defense. On her, armor absorbs only the physical part; the planar
-- part is stopped point for point by the planar defense of what she wears.
local function planarTaken(target,d)
    if target.components.planarentity then return (math.sqrt(d*4+64)-8)*4 end
    return d
end
local function planarDefense(item)
    local d=item and item.components.planardefense
    return d and d:GetDefense() or 0
end
-- The planar defense she wears, with piece in its slot instead if given.
local function wornPlanar(actor,piece)
    local slot=piece and piece.components.equippable and piece.components.equippable.equipslot
    local total=0
    for s,i in pairs(actor.components.inventory.equipslots or {}) do
        if s~=slot then total=total+planarDefense(i) end
    end
    return total+planarDefense(piece)
end
Gear.PlanarTaken=planarTaken
Gear.WornPlanar=wornPlanar

-- A reflex may cancel the action after the throw. The projectile lives
-- on. Avoid the actual landing zone until the native explosion removes it.
local airborne=setmetatable({},{__mode="k"})
function Gear.TrackBomb(actor,shot,target)
    local pending=airborne[actor] or {}
    pending[shot]=target:GetPosition()
    airborne[actor]=pending
end

function Gear.BombPending(actor)
    local pending=airborne[actor]
    if not pending then return false end
    for shot in pairs(pending) do
        if shot:IsValid() and not shot:IsInLimbo() then return true end
    end
    airborne[actor]=nil
    return false
end

function Gear.BlastPath(actor,a,b)
    local pending=airborne[actor]
    if not pending then return true end
    local dx,dz=b.x-a.x,b.z-a.z
    local d2=math.max(.001,dx*dx+dz*dz)
    for shot,pt in pairs(pending) do
        if not shot:IsValid() or shot:IsInLimbo() then
            pending[shot]=nil
        else
            local x,z=pt.x-a.x,pt.z-a.z
            local dot=dx*x+dz*z
            local t=math.min(1,dot/d2)
            -- If already inside, permit movement strictly away.
            if dot>0 and (x-t*dx)^2+(z-t*dz)^2<4.25^2 then return false end
        end
    end
    if not next(pending) then airborne[actor]=nil end
    return true
end

-- A melee hit in the switching vine mode produces seven more pursuers.
-- Recheck reservations before an actual strike. Plan checks can be run
-- before the fight has acquired a worker or the boss has spawned.
function Gear.Blade(actor,h)
    local best
    for _,i in ipairs(actor.components.inventory:FindItems(function(item)
        return Gear.BossWeapon(actor,item,nil,true) and Gear.CanAttack(item)
            and (not h or canSpend(h,item))
    end)) do
        if not best or i.components.weapon.damage>best.components.weapon.damage then best=i end
    end
    return best
end
function Gear.Pipe(h,target)
    if not Gear.Allowed("houndstooth_blowpipe",target) or Spend.Hold(h,"houndstooth")>0 then return end
    local a=h.actor
    return a.components.inventory:FindItems(function(i)
        return i.prefab=="houndstooth_blowpipe" and Gear.CanAttack(i,target)
            and swappable(a,i,target) and canSpend(h,i,target)
    end)[1]
end
function Gear.PipeShot(h,target)
    local a=h.actor
    if a:IsNear(target,4) or not a:IsNear(target,11.5) then return end
    local pipe=Gear.Pipe(h,target)
    if not pipe then return end
    local dmg=TUNING.HOUNDSTOOTH_BLOWPIPE_DAMAGE+TUNING.HOUNDSTOOTH_BLOWPIPE_PLANAR_DAMAGE
    return {weapon=pipe,pipe=true,damage=dmg,hits=math.ceil(target.components.health.currenthealth/dmg),
        reach=pipe.components.weapon.attackrange+target:GetPhysicsRadius(0)}
end

-- Carry a repairable boomerang. Waiting for it to return costs no teeth.
-- A broken or missing one permits the pipe, with ten shots kept for Shrouden.
function Gear.QueenShot(h,v)
    if Gear.QueenMode(v)~="vine" then return end
    local a=h.actor
    local w=a.components.inventory:FindItems(function(i)
        return i.prefab=="voidcloth_boomerang" and i.components.finiteuses and i.components.finiteuses:GetUses()>0
            and swappable(a,i,v) and canSpend(h,i,v)
    end)[1]
    local returning=w~=nil
    w=w or Gear.Pipe(h,v)
    if not w then return end
    local dmg=returning and (TUNING.VOIDCLOTH_BOOMERANG_DAMAGE.max+TUNING.VOIDCLOTH_BOOMERANG_PLANAR_DAMAGE.max)
        or (TUNING.HOUNDSTOOTH_BLOWPIPE_DAMAGE+TUNING.HOUNDSTOOTH_BLOWPIPE_PLANAR_DAMAGE)
    return {weapon=w,pipe=not returning,returning=returning,damage=dmg,
        hits=math.ceil(v.components.health.currenthealth/dmg),reach=returning and 10 or 11.5}
end

function Gear.QueenStrike(h,v,kit)
    local mode=Gear.QueenMode(v)
    if not mode or mode=="switch" then return false end
    if kit.returning or kit.pipe then
        return mode=="vine" and not h.actor:IsNear(v,5.5) and h.actor:IsNear(v,kit.reach)
            and Gear.CanAttack(kit.weapon,v) and canSpend(h,kit.weapon,v)
            and (not kit.pipe or Spend.Hold(h,"houndstooth")==0)
    end
    return mode~="vine" and Gear.CanAttack(kit.weapon,v) and canSpend(h,kit.weapon,v)
end

local function chooseWeapon(actor,target,items,hunting,kiting,preferEquipped,partial,range,volley,allowHam,minRange)
    local combat=actor.components.combat
    local current=combat:GetWeapon()
    local best
    local d2=actor:GetDistanceSqToInst(target)
    for _,w in ipairs(items) do
        -- A watering can hits like a bare fist and never wears out, so it was
        -- the one "weapon" with enough blows left: 500 of them in a day (SV1).
        if melee(w,target,allowHam) and w.components.weapon.damage~=(TUNING and TUNING.UNARMED_DAMAGE or 10)
            and swappable(actor,w,target) and Gear.CanAttack(w,target) then
            local reach=math.max(0,combat.attackrange+(w.components.weapon.attackrange or 0))+target:GetPhysicsRadius(0)
            local damage,special=combat:CalcDamage(target,w)
            damage=received(target,actor,w,damage or 0)
            local hp=target.components.health
            local armor=0
            local inv=target.components.inventory
            for _,piece in pairs(inv and inv.equipslots or {}) do armor=math.max(armor,absorbs(piece,actor,w,damage)) end
            local absorb=math.min(1,math.max(0,(hp.absorb or 0)+(hp.playerabsorb or 0)))
            damage=math.max(0,(damage-armor)*(1-absorb)*math.max(0,1-hp.externalabsorbmodifiers:Get())-hp.externalreductionmodifiers:Get())
            damage=planarTaken(target,damage)
            local planar=special and special.planar
            if planar and planar>0 then
                local def=target.components.planardefense and target.components.planardefense:GetDefense() or 0
                damage=damage+math.max(0,planar-def)
            end
            if hp.maxdamagetakenperhit then damage=math.min(damage,-hp.maxdamagetakenperhit) end
            local hits=damage>0 and math.ceil(hp.currenthealth/damage) or math.huge
            local available=(kiting or hits<=(hunting and 12 or 2)) and wearLeft(actor,w)>=(partial and math.min(hits,partial) or hits)
                    and d2<=math.max(reach,range or hunting and 24 or 7)^2
            -- Kiting estimates count planar damage (above) but no other
            -- special kind. Excluding planar too left a brightshade sword
            -- out of every moon-boss duel: she fought with the walking cane
            -- (17, 14 on a planar body, against 57).
            local unknown=false
            for k in pairs(special or {}) do if k~="planar" then unknown=true end end
            if available and (not kiting or not unknown) then
                local score=hits*10+(w~=current and 1 or 0)+(d2>reach*reach and 25 or 0)
                if preferEquipped and w==current then
                    score=score-8
                end
                if not best or score<best.score or score==best.score and w.GUID<best.weapon.GUID then
                    best={weapon=w,hits=hits,score=score,reach=reach,damage=damage}
                end
            end
        end
    end
    return best
end

-- A sword and a lance with 19 blows each were "no weapon" beside a floor of 20
-- apiece. She let a Deerclops go with 1314 of its 4000 health, five fights
-- running, and it came home behind her (SV1). Blades she carries are one supply.
Gear.LONG=20
function Gear.LongFight(actor,target,all,range)
    -- A hoe is no blade: with it she stayed at a moose of 6000 health until
    -- 43 was left of her own 125 (SV1). Without a real one she keeps away.
    local items={}
    for _,w in ipairs(all) do if not w.components.tool then items[#items+1]=w end end
    local kit=chooseWeapon(actor,target,items,true,true,true,Gear.LONG,range,false)
    if kit then return kit end
    local blows=0
    for _,w in ipairs(items) do
        if melee(w,target) and swappable(actor,w,target) and Gear.CanAttack(w,target)
            and w.components.weapon.damage~=(TUNING.UNARMED_DAMAGE or 10) then blows=blows+math.min(1000,wearLeft(actor,w)) end
    end
    if blows<2 then return end
    kit=chooseWeapon(actor,target,items,true,true,true,1,range,false)
    return kit and blows>=math.min(kit.hits,Gear.LONG) and kit or nil
end

-- Estimate one missed dodge using the worn protection. The expedition must
-- still carry a weapon with enough native uses and have time for every hit.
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
        if v.components.armor and swappable(actor,v) and not exposes(actor,v) and not v.components.equippable:IsEquipped() then
            local hitsBeforeSwap=enemy:GetCooldown()<.5 and actor:GetDistanceSqToInst(target)<=enemy:CalcHitRangeSq(actor) and 1 or 0
            local projected=loss(hitsBeforeSwap)+loss(possibleHits(time+.5)-hitsBeforeSwap,v)
            if projected+.1<risk then armor,risk=v,projected end
        end
    end
    return armor,risk
end

Gear.Swappable=swappable
Gear.WearLeft=wearLeft
Gear.Melee=melee
Gear.CanSpend=canSpend

-- The Eye charges much farther than the radius of a camp lantern.
-- Keep the hands free and leave the body slot available for armor.
function Gear.GlowAmulet(item)
    return item and item.prefab=="yellowamulet" and item.components.fueled
        and not item.components.fueled:IsEmpty() or false
end

function Gear.ChaseLamp(actor,item)
    local eq=item and item.components.equippable
    return eq and eq.equipslot==EQUIPSLOTS.HEAD and require("wicker_light_gear").Working(item)
        and swappable(actor,item) or false
end
Gear.Absorbs=absorbs
Gear.Received=received
Gear.Weapon=chooseWeapon
Gear.ArmorFor=armorFor

-- Weapons and armor she may spend (reservations honoured).
function Gear.Items(h,excludePipe,target)
    return h.actor.components.inventory:FindItems(function(i)
        return (i.components.weapon or i.components.armor) and not (excludePipe and i.prefab=="houndstooth_blowpipe")
            and canSpend(h,i,target)
    end)
end

-- Armor against one attacker's raw hit: what the worn pieces stop, and the
-- carried piece that stops most. planar is the hit's planar part: armor
-- absorption leaves it alone, planar defense stops it point for point.
function Gear.BestArmor(actor,attacker,items,raw,weapon,planar)
    planar=planar or 0
    local function stops(i)
        return absorbs(i,attacker,weapon,raw)+math.min(planar,wornPlanar(actor,i))
    end
    local worn,best,piece=math.min(planar,wornPlanar(actor)),0,nil
    for _,i in ipairs(items) do
        if i.components.armor and swappable(actor,i) and not exposes(actor,i) then
            local n=stops(i)
            if i.components.equippable:IsEquipped() then worn=math.max(worn,n) end
            if n>best then best,piece=n,i end
        end
    end
    return worn,math.max(best,worn),piece
end

-- The best head and body piece against a raw hit, slot by slot (absorption
-- does not stack, but two pieces of the best grade halve the wear).
function Gear.ArmorBySlot(actor,attacker,items,raw,weapon)
    local best={}
    for _,i in ipairs(items) do
        local eq=i.components.equippable
        local slot=eq and eq.equipslot
        if i.components.armor and (slot==EQUIPSLOTS.HEAD or slot==EQUIPSLOTS.BODY) and swappable(actor,i) and not exposes(actor,i) then
            local n=absorbs(i,attacker,weapon,raw)
            -- FindItems visits the pack before the worn slots. Two
            -- equivalents would trade places on every decision tick.
            if not best[slot] or n>best[slot].n or n==best[slot].n and eq:IsEquipped() then
                best[slot]={item=i,n=n}
            end
        end
    end
    return best
end

-- A walking cane turns a step she cannot finish inside a windup into one
-- she can: equipping is instant (ACTIONS.EQUIP), and moving after her damage
-- frame drops the backswing anyway. The one in her hands counts first.
function Gear.Cane(h)
    local actor=h.actor
    local function cane(i)
        local eq=i and (i.prefab=="cane" or i.prefab=="orangestaff" and TheWorld.Map
            and (TheWorld.Map.IsPointInCharlieBossArena and TheWorld.Map:IsPointInCharlieBossArena(actor.Transform:GetWorldPosition())
                or TheWorld.Map.IsPointInWagPunkArenaAndBarrierIsUp and TheWorld.Map:IsPointInWagPunkArenaAndBarrierIsUp(actor.Transform:GetWorldPosition())))
            and i.components.equippable
        return eq and eq.equipslot==EQUIPSLOTS.HANDS and eq:GetWalkSpeedMult()>1 and swappable(actor,i)
            and not i.components.inventoryitem.islockedinslot and canSpend(h,i)
    end
    local inv=actor.components.inventory
    local held=inv:GetEquippedItem(EQUIPSLOTS.HANDS)
    if cane(held) then return held end
    return inv:FindItems(cane)[1]
end

-- A sleep book with a use to spare that leaves her sanity above 45%
-- (docs/COMBAT_DESIGN.md 6.6), or above the given share in an emergency.
function Gear.SleepBook(h,floor)
    local c=h.actor.components
    local sanity=c.sanity
    local cost=TUNING.SANITY_LARGE or 33
    if not sanity or sanity.current-cost<=sanity.max*(floor or .45) then return end
    for _,b in ipairs(c.inventory:FindItems(function(i) return i.prefab=="book_sleep" end)) do
        local uses=b.components.finiteuses
        if uses and uses:GetUses()>=1 and canSpend(h,b) then return b end
    end
end

-- Something that puts a creature d away to sleep right now, and how long
-- she is busy before it lands: the pan flute (range 15, PLAY fires at frame
-- 30 of play_flute, no sanity) or the sleep book (range 30, sleep 58
-- frames after the read starts, measured; 33 sanity, kept above 15%). Both add sleepiness 10 over any
-- resistance (sleeper.lua AddSleepiness; dragonfly resistance 4).
-- The strongest usable ice staff she carries, and the coldness a shot adds
-- (icestaff 1; the upgraded icestaff2/icestaff3 more: staff.lua).
function Gear.IceStaff(h)
    -- Observation only. Preserve a player’s partially frozen Brightshade.
    local inv=h.actor.components.inventory
    local held=inv:GetEquippedItem(EQUIPSLOTS.HANDS)
    local list=inv:FindItems(function(i) return i:HasTag("icestaff") end)
    if held and held:HasTag("icestaff") then table.insert(list,1,held) end
    local best,cold
    for _,s in ipairs(list) do
        local uses=s.components.finiteuses
        local n=s.icestaff_coldness or 1
        if (not uses or uses:GetUses()>=1) and (not cold or n>cold) then best,cold=s,n end
    end
    return best,cold
end

function Gear.Calmer(h,d)
    local actor=h.actor
    local flute=TUNING.PANFLUTE_SLEEPRANGE or 15
    if d<=flute-1 then
        for _,f in ipairs(actor.components.inventory:FindItems(function(i) return i.prefab=="panflute" end)) do
            local uses=f.components.finiteuses
            if f.components.instrument and (not uses or uses:GetUses()>=1) and canSpend(h,f) then
                return f,30*FRAMES,ACTIONS.PLAY
            end
        end
    end
    if d<=29 then
        local book=Gear.SleepBook(h,.15)
        if book then return book,58*FRAMES,ACTIONS.READ end
    end
end

return Gear
