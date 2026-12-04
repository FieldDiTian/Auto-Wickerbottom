-- Use the same native inventory, pickup, withdrawal and build paths for a
-- forecast encounter and for packing a paid pig-village trip.
local Combat=require("wicker_combat")
local Knowledge=require("wicker_knowledge")
local Dark=require("wicker_dark")
local Spare=require("wicker_spare_gear")
local Gear={}
local rank={equip=1,pickup=2,fetch=3,craft=4}

local function choose(h,score,recipes,forecast)
    local actor,inv=h.actor,h.actor.components.inventory
    local wornBest,carry,carryValue,store,storeValue=nil,nil,0,nil,0
    local speed=actor.components.locomotor and math.max(1,actor.components.locomotor:GetRunSpeed()) or 1
    local function travelTime(target)
        return target and 3+3*math.sqrt(actor:GetDistanceSqToInst(target))/speed or 3
    end
    local function available(item)
        local c=item.components
        local eq,ii=c.equippable,c.inventoryitem
        if not eq or not ii or ii.islockedinslot or c.curseditem or h.available and not h:available(item) then return end
        local worn=inv:GetEquippedItem(eq.equipslot)
        if worn and worn~=item and (worn.components.container or worn.components.equippable:ShouldPreventUnequipping()
            or Dark.NeedsEquippedLight(actor,worn,item)) then return end
        return score(h,item)
    end
    local function consider(item,held)
        local value=available(item)
        if not value then return end
        if held then
            if inv:GetEquippedItem(item.components.equippable.equipslot)==item then wornBest=item end
            if value>carryValue or value==carryValue and item.GUID<carry.GUID then carry,carryValue=item,value end
        elseif (value>storeValue or value==storeValue and store and item.GUID<store.GUID)
            and inv:CanAcceptCount(item,1)>0 and (not forecast or forecast.nearHome
            and travelTime(item.components.inventoryitem.owner)<=forecast.errand) then store,storeValue=item,value end
    end
    for _,item in pairs(inv.equipslots or {}) do consider(item,true) end
    h:eachStock(consider)
    if wornBest then return end
    if carry then return forecast and forecast.seconds>=1 and {kind="equip",item=carry,name=carry.prefab,eta=1} or nil end

    local loose=Spare.Find(h,function(item)
        if not forecast or travelTime(item)<=forecast.errand then return available(item) end
    end)
    if loose then return {kind="pickup",item=loose,name=loose.prefab,eta=travelTime(loose)} end
    if store then return {kind="fetch",item=store,name=store.prefab,eta=travelTime(store.components.inventoryitem.owner)} end
    for _,name in ipairs(recipes) do
        local slot=name=="armorwood" and EQUIPSLOTS.BODY or name=="footballhat" and EQUIPSLOTS.HEAD or EQUIPSLOTS.HANDS
        local worn=inv:GetEquippedItem(slot)
        if not (worn and (worn.components.container or worn.components.equippable:ShouldPreventUnequipping()
            or Dark.NeedsEquippedLight(actor,worn,nil))) and h:canReceive(name) then
            local keep=h:reserved(name)
            -- Redundant crafting of brand-new items immediately tied up by
            -- a team reservation cannot prepare this actor.
            local enough=true
            if keep>0 then
                local n=0
                h:eachStock(function(i) if i.prefab==name then n=n+1 end end)
                for _,i in pairs(inv.equipslots) do if i.prefab==name then n=n+1 end end
                enough=n>=keep
            end
            local onHand=forecast and not forecast.nearHome or false
            local native=enough and Knowledge.Plan(h,name,onHand,true)
            if native then
                local immediate=type(native)=="table" and native.kind=="craft" and native.recipe.product==name
                local eta=immediate and 3 or 18
                if not forecast or eta<=forecast.errand then return {kind="craft",name=name,eta=eta,onHand=onHand} end
            end
        end
    end
end

local function kit(h,forecast,hp,n,impact)
    local function weapon(h,item) return Combat.PreparationWeapon(h,item,hp,n) end
    local function armor(h,item) return Combat.PreparationArmor(h,item,impact) end
    local w=choose(h,forecast and weapon or Combat.HuntWeapon,{"spear"},forecast)
    local a=choose(h,forecast and armor or Combat.HuntArmor,{"armorwood","footballhat"},forecast)
    if a and (not w or rank[a.kind]<rank[w.kind] or forecast and rank[a.kind]==rank[w.kind]) then return a end
    return w
end

function Gear.Plan(h) return kit(h,false) end

-- An explicit readiness order equips serviceable gear even before an enemy
-- appears. The existing selectors still protect active light and bound slots.
function Gear.Command(h)
    local inv=h.actor.components.inventory
    local function plan()
        local byWeapon=function(h,v) return Combat.HuntWeapon(h,v) end
        local byArmor=function(h,v) return Combat.HuntArmor(h,v) end
        local budget={nearHome=true,seconds=math.huge,errand=math.huge}
        local w=choose(h,byWeapon,{"spear"},budget)
        local a=choose(h,byArmor,{"armorwood","footballhat"},budget)
        if a and (not w or rank[a.kind]<rank[w.kind]) then return a end
        return w
    end
    local ready=Combat.HuntWeapon(h,inv:GetEquippedItem(EQUIPSLOTS.HANDS)) and
        (Combat.HuntArmor(h,inv:GetEquippedItem(EQUIPSLOTS.BODY)) or Combat.HuntArmor(h,inv:GetEquippedItem(EQUIPSLOTS.HEAD)))
    return ready,plan
end

local function execute(h,step,plan)
    local function needed()
        local now=plan()
        return now and now.kind==step.kind and now.name==step.name and now.item==step.item
    end
    if not needed() then return false end
    if step.kind=="craft" then return Knowledge.Craft(h,step.name,step.onHand or false,needed,true) end
    if step.kind=="pickup" then return Spare.Work(h,step.item,needed,"PICK_UP_COMBAT_GEAR") end
    if step.kind=="equip" then return h:inventoryAction(step.item,ACTIONS.EQUIP,needed,"EQUIP_COMBAT_GEAR") end
    local _,before=h.actor.components.inventory:Has(step.name,1)
    return h:fetch(step.name,before+1,needed,function(item)return item==step.item end)
end

function Gear.ReadyForCommand(h)
    local ready,plan=Gear.Command(h)
    if ready then return "done","武器和护甲已装备 / Weapon and armor equipped" end
    local step=plan()
    if not step then return false,"等候可用的装备或材料 / Waiting for gear or crafting materials" end
    return execute(h,step,plan)
end

function Gear.Work(h,step,needed)
    return execute(h,step,function() return needed() and Gear.Plan(h) end)
end

local function exposed(h)
    local a=h.actor
    local c=a.components
    if c.combat.target or a.sg and a.sg:HasStateTag("attack") or a._wickerHitTime and GetTime()-a._wickerHitTime<3
        or c.health:IsDead() or c.health.takingfiredamage or c.health:GetPercentWithPenalty()<.65
        or c.hunger and c.hunger:GetPercent()<.22 or c.temperature and (c.temperature:IsFreezing() or c.temperature:IsOverheating())
        or Dark.Unsafe(a) then return true end
    local p=a:GetPosition()
    for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,18,{"_combat"},{"INLIMBO","playerghost"})) do
        local b=v.components
        if b.combat and b.combat.target==a and (not b.health or not b.health:IsDead()) then return true end
    end
end

local function profile(h,intent)
    local w=TheWorld.components.hounded
    local actor=h.actor
    if intent.kind=="hound" then
        if TheWorld:HasTag("cave") or not w or not w:GetWarning() or w:GetAttacking() then return end
        local age=actor.components.age
        -- The vanilla per-player introductory wave is based on player age.
        -- Do not roll the native random size function to predict a later wave.
        local n=intent.groupSize or (age and age:GetAgeInDays()<10 and 1)
        if not n or n<1 or n>2 then return end
        local journey=intent.shelter and actor:GetPosition():Dist(intent.shelter) or 25
        local travel=1.5*journey/math.max(1,actor.components.locomotor:GetRunSpeed())
        return TUNING.HOUND_HEALTH,n,TUNING.HOUND_DAMAGE*(n+1),w:GetTimeToAttack()-travel-8
    end
    local src=intent.source
    if intent.kind~="pond" or not src or not src:IsValid() or src.frozen or src.acidinfused
        or w and (w:GetAttacking() or w:GetWarning()) then return end
    local c=src.components.childspawner
    local v=intent.threat
    if not c or c.childname~="frog" and c.childname~="mosquito" then return end
    local kind=c.childname
    if v then
        if not v:IsValid() or not v.components.health or v.components.health:IsDead()
            or v.prefab~=kind and not (kind=="frog" and v.prefab=="lunarfrog") then return end
        kind=v.prefab
    elseif not intent.releaseIn or not intent.tripSeconds or intent.releaseIn>intent.tripSeconds+4 then return end
    local hp=kind=="frog" and TUNING.FROG_HEALTH or kind=="mosquito" and TUNING.MOSQUITO_HEALTH or TUNING.LUNARFROG_HEALTH
    local dmg=kind=="frog" and TUNING.FROG_DAMAGE or kind=="mosquito" and TUNING.MOSQUITO_DAMAGE or TUNING.LUNARFROG_DAMAGE
    if hp and dmg then return hp,1,dmg*2,math.huge end
end

function Gear.Anticipate(h,intent)
    if not intent then return end
    local hp,n,damage,budget=profile(h,intent)
    if not hp or exposed(h) then return end
    local clock=TheWorld.net and TheWorld.net.components.clock
    local day=clock and (TheWorld.state.isnight and 0 or clock:GetTimeUntilPhase("night")) or math.huge
    budget=math.min(budget,intent.seconds or math.huge)
    if budget<1 then return end
    local nearHome=h.materialHome and h.actor:GetPosition():DistSq(h.materialHome)<=18^2
    return kit(h,{seconds=budget,errand=math.min(budget,day),nearHome=nearHome},hp,n,damage)
end

function Gear.Prepare(h,intent,stillNeeded)
    local start=GetTime()
    local function plan()
        if stillNeeded and not stillNeeded() then return end
        local step=Gear.Anticipate(h,intent)
        if step and (not intent.seconds or GetTime()-start+step.eta<=intent.seconds) then return step end
    end
    local step=plan()
    return step and execute(h,step,plan) or false
end
return Gear
