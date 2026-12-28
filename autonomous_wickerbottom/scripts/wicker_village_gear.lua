local Spend=require("robot/resource_spend")
-- Use the same native inventory, pickup, withdrawal and build paths for a
-- forecast encounter and for packing a paid pig-village trip.
local Kit=require("wicker_combat_gear")
local Knowledge=require("wicker_knowledge")
local Dark=require("wicker_dark")
local Spare=require("wicker_spare_gear")
local Gear={}
local rank={equip=1,pickup=2,fetch=3,craft=4}

local seasonalInsulation=Kit.Seasonal

Gear.ARMS_WALK=60
local function choose(h,score,recipes,forecast,rows,role,home)
    local actor,inv=h.actor,h.actor.components.inventory
    local wornBest,carry,carryValue,store,storeValue=nil,nil,0,nil,0
    local speed=actor.components.locomotor and math.max(1,actor.components.locomotor:GetRunSpeed()) or 1
    local function travelTime(target)
        return target and 3+3*math.sqrt(actor:GetDistanceSqToInst(target))/speed or 3
    end
    -- Carrying a spare and wearing it are different actions. The native
    -- builder only auto-equips into an empty slot. A lamp or winter coat
    -- must stay on now, but does not prevent packing for a later fight.
    local function usableSlot(slot,item)
        local worn=inv:GetEquippedItem(slot)
        if not worn or worn==item then return true end
        if worn.components.container or worn.components.equippable:ShouldPreventUnequipping() then return false end
        return not forecast or not (Dark.NeedsEquippedLight(actor,worn,item) or seasonalInsulation(worn))
    end
    local function available(item)
        local c=item.components
        local eq,ii=c.equippable,c.inventoryitem
        if not eq or not ii or ii.islockedinslot or c.curseditem or h.available and not h:available(item) then return end
        if not usableSlot(eq.equipslot,item) then return end
        return score(h,item)
    end
    local carried,stored={},{}
    local function add(kind,item,name,eta,value,onHand)
        local step={kind=kind,item=item,name=name,eta=eta,onHand=onHand,value=value,role=rows and role,carry=not forecast}
        if rows then rows[#rows+1]=step end
        return step
    end
    local function consider(item,held)
        local value=available(item)
        if not value then return end
        if rows then
            if held then carried[item]=value
            elseif inv:CanAcceptCount(item,1)>0 and (not forecast or forecast.nearHome and
                travelTime(item.components.inventoryitem.owner)<=forecast.errand) then stored[item]=value end
        end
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
    if carry then
        -- A warning pays for having a weapon ready, not for wielding a
        -- draining blade while waiting. Combat equips it on contact.
        if forecast and forecast.seconds>=1 then
            local function offer(item,value)
                local eq=item.components.equippable
                if forecast.hounds and item.components.weapon and eq.GetDapperness
                    and eq:GetDapperness(actor,true)<0 then return end
                return add("equip",item,item.prefab,1,value)
            end
            if not rows then return offer(carry,carryValue) end
            for item,value in pairs(carried) do offer(item,value) end
        end
        return
    end

    -- While provisioning at home, the same yard is available from
    -- either side of the hearth. The walking leg still starts at the actor.
    local yard=home and require("wicker_home_range").StorageRadius
    local reach=home and actor:GetPosition():Dist(home)+yard
    local function evaluate(item)
        if home and item:GetPosition():DistSq(home)>yard^2 then return end
        if not forecast or travelTime(item)<=forecast.errand then return available(item) end
    end
    if rows then
        local start=#rows
        Spare.Each(h,evaluate,function(item,value) add("pickup",item,item.prefab,travelTime(item),value) end)
        for item,value in pairs(stored) do
            add("fetch",item,item.prefab,travelTime(item.components.inventoryitem.owner),value)
        end
        if #rows>start then return end
    else
        local loose=Spare.Find(h,evaluate,reach)
        if loose then
            local step=add("pickup",loose,loose.prefab,travelTime(loose))
            step.reach=reach
            return step
        end
        if store then return add("fetch",store,store.prefab,travelTime(store.components.inventoryitem.owner)) end
    end
    for _,name in ipairs(recipes) do
        local slot=(name=="armorwood" or name=="armorgrass") and EQUIPSLOTS.BODY or name=="footballhat" and EQUIPSLOTS.HEAD or EQUIPSLOTS.HANDS
        if usableSlot(slot) and h:canReceive(name) then
            local keep=Spend.Hold(h,name)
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
                if not forecast or eta<=forecast.errand then
                    local row=add("craft",nil,name,eta,nil,onHand)
                    if not rows then return row end
                end
            end
        end
    end
    -- Eleven knight lances, new, lay 50 from the hearth while she fought
    -- with a watering can (SV1). With nothing fit in the yard or the
    -- chests, and nothing to make one of, a weapon is worth that walk by day.
    if not rows and home and role=="hand" and TheWorld.state.isday then
        yard=Gear.ARMS_WALK
        local far=actor:GetPosition():Dist(home)+yard
        local loose=Spare.Find(h,evaluate,far)
        if loose then
            local step=add("pickup",loose,loose.prefab,travelTime(loose))
            step.reach=far
            return step
        end
    end
end

local function kit(h,forecast,hp,n,impact,rows,raidWeapon,home,blades)
    local function weapon(h,item) return Kit.PreparationWeapon(h,item,hp,n) end
    local function armor(h,item)
        local stopped=Kit.PreparationArmor(h,item,impact)
        if not stopped or not raidWeapon then return stopped end
        -- A raid repeats the same approach and dodge. Rank usable
        -- protection per travel time for that distance, at native speed.
        local eq=item.components.equippable
        local speed=eq.GetWalkSpeedMult and eq:GetWalkSpeedMult() or 1
        return stopped*speed
    end
    local w=choose(h,forecast and weapon or raidWeapon or Kit.HuntWeapon,blades or {"spear"},forecast,rows,"hand",home)
    local a=choose(h,impact and armor or Kit.HuntArmor,{"armorwood","footballhat"},forecast,rows,"armor",home)
    if a and (not w or rank[a.kind]<rank[w.kind] or forecast and rank[a.kind]==rank[w.kind]) then return a end
    return w
end

function Gear.Plan(h) return kit(h,false) end

local function commandStep(h,rows)
    local budget={nearHome=true,seconds=math.huge,errand=math.huge}
    local w=choose(h,Kit.HuntWeapon,{"spear"},budget,rows,"hand")
    local a=choose(h,Kit.HuntArmor,{"armorwood","footballhat"},budget,rows,"armor")
    if a and (not w or rank[a.kind]<rank[w.kind]) then return a end
    return w
end

local function selectStep(h,plan)
    local s=h.context
    if not s or not s.world then return plan() end
    local rows={}
    plan(rows)
    if #rows==0 then return end
    return require("robot/equipment").Choose(h,s,"combat_kit",rows)
end

local function execute(h,step,plan)
    local function needed()
        if step.role then
            local rows={}
            plan(rows)
            for _,now in ipairs(rows) do
                if now.role==step.role and now.kind==step.kind and now.name==step.name and now.item==step.item
                    and now.onHand==step.onHand then return true end
            end
            return false
        end
        local now=plan()
        return now and now.kind==step.kind and now.name==step.name and now.item==step.item
    end
    if not needed() then return false end
    if step.kind=="craft" then return Knowledge.Craft(h,step.name,step.onHand or false,needed,true) end
    -- What she packs for a fight is not surplus. The spare grass suit was put
    -- down to free a slot and picked up again, 274 times in a day (SV1).
    if step.item and step.item.GUID then
        h.packedFor=h.packedFor or {}
        h.packedFor[step.item.GUID]=GetTime()+TUNING.TOTAL_DAY_TIME
    end
    if step.kind=="pickup" then return Spare.Work(h,step.item,needed,"PICK_UP_COMBAT_GEAR",step.reach) end
    if step.kind=="equip" then return h:inventoryAction(step.item,ACTIONS.EQUIP,needed,"EQUIP_COMBAT_GEAR") end
    local _,before=h.actor.components.inventory:Has(step.name,1)
    return h:fetch(step.name,before+1,needed,function(item)return item==step.item end)
end

-- Finish with the best kit she can actually assemble. A Guide order must not
-- hold the queue forever for armor nobody can make, and must not keep taking
-- the hands back from a parasol, umbrella or light that another need equips.
local GEAR_PATIENCE=60
local REEQUIP_LIMIT=3
-- Readiness is about what she carries. Combat equips from the pack
-- when needed, including when a light or walking cane occupies her hands.
function Gear.Carried(h)
    local inv=h.actor.components.inventory
    local weapon,armor
    local function check(item)
        local c=item.components
        if not c.inventoryitem or c.inventoryitem.islockedinslot or c.curseditem or h.available and not h:available(item) then return end
        weapon=weapon or Kit.HuntWeapon(h,item)
        armor=armor or Kit.HuntArmor(h,item)
    end
    for _,item in pairs(inv.equipslots or {}) do check(item) end
    h:eachStock(function(item,held) if held and item.components.equippable then check(item) end end)
    return weapon and armor
end

function Gear.ReadyForCommand(h,o)
    o=o or {}
    if Gear.Carried(h) then return "done","装备已齐 / Gear ready" end
    local function plan(rows) if not Gear.Carried(h) then return commandStep(h,rows) end end
    local inv=h.actor.components.inventory
    local weapon=Kit.HuntWeapon(h,inv:GetEquippedItem(EQUIPSLOTS.HANDS))
    local armor=Kit.HuntArmor(h,inv:GetEquippedItem(EQUIPSLOTS.BODY)) or Kit.HuntArmor(h,inv:GetEquippedItem(EQUIPSLOTS.HEAD))
    -- Remember what this order has seen worn, by prefab (the order is saved).
    o.gearWorn=o.gearWorn or {}
    for _,slot in ipairs({EQUIPSLOTS.HANDS,EQUIPSLOTS.BODY,EQUIPSLOTS.HEAD}) do
        local worn=inv:GetEquippedItem(slot)
        if worn and (slot==EQUIPSLOTS.HANDS and Kit.HuntWeapon(h,worn) or slot~=EQUIPSLOTS.HANDS and Kit.HuntArmor(h,worn)) then
            o.gearWorn[worn.prefab]=true
        end
    end
    local step,status=selectStep(h,plan)
    if status=="budget" then return "continue" end
    if step and step.kind=="equip" and o.gearWorn[step.name] then
        o.gearEquips=o.gearEquips or {}
        local n=(o.gearEquips[step.name] or 0)+1
        o.gearEquips[step.name]=n
        if n>REEQUIP_LIMIT then
            return "done","装备已随身，手上需要其他工具 / Gear carried; another need keeps her hands busy"
        end
    end
    if step then
        o.gearWaitUntil=nil
        return execute(h,step,plan)
    end
    -- Nothing more to fetch, pick up or craft right now. Give stock and
    -- materials a minute to turn up, then settle for what is worn.
    local now=GetTime()
    if not o.gearWaitUntil or o.gearWaitUntil>now+GEAR_PATIENCE then o.gearWaitUntil=now+GEAR_PATIENCE end
    if now<o.gearWaitUntil then return false,"等候可用的装备或材料 / Waiting for gear or crafting materials" end
    if weapon then return "done","已装备武器，暂无可用护甲 / Weapon equipped; no armor available" end
    if armor then return "done","已穿戴护甲，暂无可用武器 / Armor worn; no weapon available" end
    return "failed","没有可用的武器或护甲，也缺少材料 / No weapon or armor available, and no materials to make them"
end

-- Enough left on one weapon for the two shadows that hunt her together.
local SIDEARM_DAMAGE=800
-- A shovel outlasts a shadow only on paper: at 17 a hit the duel ran on until
-- she was down to 19 health. An axe (27) is the least that counts: with no
-- flint left for a spear, gold and twigs still made one, and she never asked.
function Gear.Sidearm(h,item)
    local weapon=item.components.weapon
    -- Tools wear out at their work, and a pickaxe in the pack was why she made
    -- no spear (SV1). An axe counts where no spear can be made.
    if item.components.tool and ((item.prefab~="goldenaxe" and item.prefab~="axe") or Knowledge.Plan(h,"spear",false,true)) then return end
    if not weapon or type(weapon.damage)=="number" and weapon.damage<(TUNING.AXE_DAMAGE or TUNING.SPEAR_DAMAGE) then return end
    return Kit.HuntWeapon(h,item,SIDEARM_DAMAGE)
end

-- Armor that stops at least half a hound's bite; a grass suit is enough.
-- One about to break is no suit: a log suit with 59 left passed for one on the
-- morning of a spider fight, broke in it, and four warriors killed her (E05).
Gear.COAT_LEFT=100
function Gear.Coat(h,item)
    local armor=item.components.armor
    if armor and armor.condition and armor.condition<Gear.COAT_LEFT then return end
    return Kit.PreparationArmor(h,item,TUNING.HOUND_DAMAGE or 20)
end

-- A second body armor behind the one she will wear, or behind the first `behind`.
function Gear.SpareSuit(h,item,behind)
    local function suit(v)
        local eq=v.components.equippable
        if not eq or eq.equipslot~=EQUIPSLOTS.BODY then return end
        local n=Kit.PreparationArmor(h,v,TUNING.DEERCLOPS_DAMAGE*TUNING.DEERCLOPS_DAMAGE_PLAYER_PERCENT)
        return n and v.components.armor.condition>=150 and n or nil
    end
    local n=suit(item)
    if not n then return end
    local rows={}
    local function look(v,held)
        local k=held and suit(v)
        if k then rows[#rows+1]={v=v,k=k} end
    end
    for _,v in pairs(h.actor.components.inventory.equipslots or {}) do look(v,true) end
    h:eachStock(look)
    table.sort(rows,function(a,b) if a.k~=b.k then return a.k>b.k end return a.v.GUID<b.v.GUID end)
    for i=1,math.min(behind or 1,#rows) do if rows[i].v==item then return end end
    return n
end

-- Match the raid approach test even if a durable farm tool is worn.
function Gear.RaidStock(h,needed,score,weaponOnly,impact,preview,home,recipes)
    local function plan()
        if not needed() then return end
        if weaponOnly then return choose(h,score,recipes or {},false,nil,"hand",recipes and home) end
        local step=kit(h,false,nil,nil,impact,nil,score,home,recipes)
        if step or not impact or Spend.Hold(h,"yellowstaff")>0 then return step end
        -- Use the same pickup, storage and ownership checks as the
        -- weapon. Only a usable staff can replace the campfire.
        local function star(_,item)
            local uses=item.prefab=="yellowstaff" and item.components.finiteuses
            if uses and uses:GetUses()>0 then return uses:GetUses() end
        end
        return choose(h,star,{},false,nil,"star",home)
    end
    local step=plan()
    if not step or step.kind=="craft" and not preview then return false end
    if preview then return step,function() return execute(h,step,plan) end end
    return execute(h,step,plan)
end

function Gear.Work(h,step,needed)
    local function plan(rows) if needed() then return kit(h,false,nil,nil,nil,rows) end end
    if not h.context or not h.context.world then return execute(h,step,plan) end
    local selected,status=selectStep(h,plan)
    if status=="budget" then return "continue" end
    return selected and execute(h,selected,plan) or false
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

function Gear.Anticipate(h,intent,rows)
    if not intent then return end
    local hp,n,damage,budget=profile(h,intent)
    if not hp or exposed(h) then return end
    local clock=TheWorld.net and TheWorld.net.components.clock
    local day=clock and (TheWorld.state.isnight and 0 or clock:GetTimeUntilPhase("night")) or math.huge
    budget=math.min(budget,intent.seconds or math.huge)
    if budget<1 then return end
    local nearHome=h.materialHome and h.actor:GetPosition():DistSq(h.materialHome)<=18^2
    return kit(h,{seconds=budget,errand=math.min(budget,day),nearHome=nearHome,hounds=intent.kind=="hound"},hp,n,damage,rows)
end

function Gear.Prepare(h,intent,stillNeeded)
    local start=GetTime()
    local function plan(rows)
        if stillNeeded and not stillNeeded() then return end
        local step=Gear.Anticipate(h,intent,rows)
        if rows and intent.seconds then
            for i=#rows,1,-1 do if GetTime()-start+rows[i].eta>intent.seconds then table.remove(rows,i) end end
        end
        if step and (not intent.seconds or GetTime()-start+step.eta<=intent.seconds) then return step end
    end
    local step,status=selectStep(h,plan)
    if status=="budget" then return "continue" end
    return step and execute(h,step,plan) or false
end
return Gear
