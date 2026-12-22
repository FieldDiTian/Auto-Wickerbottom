local Forage = require("wicker_field_safety")
local Knowledge = require("wicker_knowledge")
local Need = require("wicker_sanity_need")
local Spare = require("wicker_spare_gear")
local Sanity = {}
local lights = setmetatable({},{__index=function(_,prefab) return require("wicker_light_gear").IsPrefab(prefab) end})
local flowerTags, beeTags = {"flower"}, {"beebox"}
local exclude = {"INLIMBO","NOCLICK","FX","outofreach","fire","smolder","burnt"}

function Sanity.Recovered(actor,h)
    local stat=actor.components.sanity
    return stat and stat.current>=math.max(.65*stat:GetMaxWithPenalty(),h and h.bookSanityTarget or 0)
end

local function needsRecovery(h)
    return Need.Deficit(h.actor,h)>0
end

local function dapperness(actor,item)
    if not item then return 0 end
    local eq,stat=item.components.equippable,actor.components.sanity
    local amount=stat.get_equippable_dappernessfn and stat.get_equippable_dappernessfn(actor,eq)
        or eq:GetDapperness(actor,stat.no_moisture_penalty)
    return amount*stat.dapperness_mult*TUNING.SANITY_DAPPERNESS*stat.rate_modifier
end

local function replaceable(worn)
    if not worn then return true end
    local c=worn.components
    return not c.equippable.preventunequipping and not c.container and not c.armor and not c.insulator
        and not lights[worn.prefab] and not (c.inventoryitem and c.inventoryitem.islockedinslot)
        and not ((TheWorld.state.israining or TheWorld.state.isacidraining) and c.waterproofer)
end

local function improvement(actor,item)
    local c=item.components
    local eq=c.equippable
    if not eq or (eq.equipslot~=EQUIPSLOTS.HEAD and eq.equipslot~=EQUIPSLOTS.BODY) or eq:IsRestricted(actor)
        or not c.inventoryitem or c.inventoryitem.islockedinslot or c.curseditem or item:HasTag("heavy")
        or lights[item.prefab] or c.fueled and c.fueled:IsEmpty() then return 0 end
    local worn=actor.components.inventory:GetEquippedItem(eq.equipslot)
    if worn==item or not replaceable(worn) then return 0 end
    local benefit=dapperness(actor,item)
    return benefit>0 and math.max(0,benefit-dapperness(actor,worn)) or 0
end

local function hasRoom(inv)
    if not inv:IsFull() then return true end
    local bag=inv:GetOverflowContainer()
    if bag and not bag:IsFull() then return true end
    return inv:FindItem(function(v)
        return v.prefab=="petals" and v.components.stackable and not v.components.stackable:IsFull()
    end)~=nil
end

local function wild(v)
    if not v:IsValid() then return false end
    local p=v.components.pickable
    return v.prefab=="flower" and not v.planted and not v:HasTag("thorny")
        and p and p.product=="petals" and p.caninteractwith and p:CanBePicked()
end

local function warning()
    local waves=TheWorld.components.hounded
    return waves and (waves:GetWarning() or waves:GetAttacking())
end

-- Measure the actual native modifier, including wetness. Keep protection
-- while fighting or preparing for a threat, even if it costs sanity.
Sanity.WornRate=dapperness
function Sanity.CanStowDraining(h,item)
    local actor,s=h.actor,h.context or {}
    local stat=actor.components.sanity
    local eq=item.components.equippable
    if not stat or not eq or not eq.GetDapperness or stat.ignore or stat.inducedinsanity
        or stat.inducedlunacy or stat.IsLunacyMode and stat:IsLunacyMode()
        or s.danger or s.retreat or s.hounds or s.raid or s.spiderHunt or s.playerOrder
        or h.playerOrder or actor.components.combat and actor.components.combat.target
        or dapperness(actor,item)>=0 or warning() then return false end
    return Forage.SafePoint(actor,actor:GetPosition())
end

local function safeRoute(actor,pt)
    local p=actor:GetPosition()
    if not TheWorld.Pathfinder:IsClear(p.x,0,p.z,pt.x,0,pt.z,actor.components.locomotor.pathcaps or {}) then return false end
    local steps=math.max(1,math.ceil(p:Dist(pt)/6))
    for i=1,steps do
        if not Forage.SafePoint(actor,p+(pt-p)*(i/steps)) then return false end
    end
    return true
end

local function forageTime(actor)
    return TheWorld.state.isday and not TheWorld.state.israining and not warning()
        and actor.components.hunger:GetPercent()>.3 and actor.components.health:GetPercentWithPenalty()>.45
end

-- The native FindFlower behaviour scans 30 units. Leave wild flowers near
-- bee boxes as well as flowers that players planted by releasing butterflies.
local function beeGarden(v)
    local p=v:GetPosition()
    return #TheSim:FindEntities(p.x,0,p.z,30,beeTags,exclude)>0
end

local function flowerRoute(h,home,pt,s)
    local actor=h.actor
    if not safeRoute(actor,pt) then return false end
    if actor:GetPosition():Dist(pt)<=32 then return true end
    if not home or actor.components.hunger:GetPercent()<require("robot/homeostasis").Hunger.URGENT then return false end
    local seconds=require("wicker_field_trip").Home(h,home,pt,nil,nil,s,96)
    return seconds and (not s or not s.tripClimate or not s.tripClimate(seconds,{id="recover_sanity",point=pt}))
end

local function nearestFlower(h,rows,s)
    local actor=h.actor
    if not forageTime(actor) or not hasRoom(actor.components.inventory) then return end
    local p=actor:GetPosition()
    local home=s and s.home or h.materialHome
    local radius=home and actor.components.sanity:GetPercentWithPenalty()<.45 and 72 or 32
    local flowers=TheSim:FindEntities(p.x,0,p.z,radius,flowerTags,exclude)
    table.sort(flowers,function(a,b) return actor:GetDistanceSqToInst(a)<actor:GetDistanceSqToInst(b) end)
    local boxes=TheSim:FindEntities(p.x,0,p.z,radius+30,beeTags,exclude)
    local function tended(v)
        for _,box in ipairs(boxes) do if v:GetDistanceSqToInst(box)<=30^2 then return true end end
    end
    for _,v in ipairs(flowers) do
        if wild(v) and h:available(v) and not tended(v) and flowerRoute(h,home,v:GetPosition(),s) then
            if not rows then return v end
            rows[#rows+1]={kind="pick",entity=v,distance=math.sqrt(actor:GetDistanceSqToInst(v)),eta=2}
        end
    end
end

local function craftable(h,name,home)
    local actor=h.actor
    local worn=actor.components.inventory:GetEquippedItem(EQUIPSLOTS.HEAD)
    local recipe=GetValidRecipe(name)
    if not recipe or h:held(name) then return end
    local rate=name=="tophat" and TUNING.DAPPERNESS_MED or TUNING.DAPPERNESS_TINY
    if not replaceable(worn) or dapperness(actor,worn)>=rate*TUNING.SANITY_DAPPERNESS*
        actor.components.sanity.dapperness_mult*actor.components.sanity.rate_modifier then return false end
    if h:reserved(name)>0 and (h:counts()[name] or 0)+1<=h:reserved(name) then return end
    local nearby=home and actor:GetPosition():Dist(home)<=24
    return Knowledge.Plan(h,name,not nearby,true)
end

local function green(v)
    local p=v:IsValid() and v.prefab=="green_mushroom" and v.components.pickable
    return p and p.product=="green_cap" and p:CanBePicked() and p.caninteractwith
end

local function usableCap(h,counts)
    return (counts.green_cap_cooked or 0)+1>h:reserved("green_cap_cooked")
        and Need.HealthBudget(h.actor,-TUNING.HEALING_TINY) and not warning()
end

local function mushroom(h,counts,rows)
    local a=h.actor
    if warning() then return end
    local pos=a:GetPosition()
    local visible={}
    for _,v in ipairs(TheSim:FindEntities(pos.x,0,pos.z,28,{"pickable"},exclude)) do
        if green(v) and h:available(v) then visible[#visible+1]=v end
    end
    if (counts.green_cap or 0)==0 and #visible==0 or not usableCap(h,counts) then return end
    local lots={}
    h:eachStock(function(v,held)
        if v.prefab~="green_cap" or not v.components.cookable or v.components.cookable.product~="green_cap_cooked"
            or not h:available(v) or v.components.inventoryitem.islockedinslot
            or (counts.green_cap or 0)<=h:reserved("green_cap") then return end
        local owner=v.components.inventoryitem.owner
        local fresh=v.components.perishable and v.components.perishable:GetPercent() or 1
        if fresh>0 and (held or owner and h:available(owner) and a.components.inventory:CanAcceptCount(v,1)>0) then
            lots[#lots+1]={raw=v,location=held and a or owner,held=held,fresh=fresh}
        end
    end)
    local roasting=require("wicker_roasting")
    table.sort(lots,function(x,y)
        if x.held~=y.held then return x.held end
        if x.fresh~=y.fresh then return x.fresh<y.fresh end
        return x.raw.GUID<y.raw.GUID
    end)
    for _,lot in ipairs(lots) do
        local fire,eta,needsFuel=roasting.AfterPickup(h,lot.location,lot.raw)
        if fire then
            local row={source=lot.held and "held" or "fetch",fresh=lot.fresh,kind=needsFuel and "fuel_cap" or lot.held and "roast_cap" or "fetch_cap",entity=lot.raw,fire=fire,
                distance=a:GetPosition():Dist(lot.location:GetPosition()),reason="roast a green cap for sanity",eta=eta}
            if not rows then return row end
            rows[#rows+1]=row
        end
    end
    if #visible==0 or (counts.green_cap or 0)+1<=h:reserved("green_cap") or not h:canReceive("green_cap")
        or not h:canReceive("green_cap_cooked") then return end
    table.sort(visible,function(v,w) return a:GetDistanceSqToInst(v)<a:GetDistanceSqToInst(w) end)
    for _,v in ipairs(visible) do
        local fire,eta,needsFuel=roasting.AfterPickup(h,v)
        if fire then
            local row={source="pick",kind=needsFuel and "fuel_cap" or "pick_cap",entity=v,fire=fire,distance=math.sqrt(a:GetDistanceSqToInst(v)),
            reason="pick an open green mushroom near a working cooker",eta=eta}
            if not rows then return row end
            rows[#rows+1]=row
        end
    end
end

function Sanity.Observe(h,s,rows)
    if not needsRecovery(h) then h.recoveringSanity=nil; return end
    if h.actor.components.sanity:GetPercentWithPenalty()<.55 then h.recoveringSanity=true end
    if s.danger or s.retreat then return end
    local actor=h.actor
    local inv=actor.components.inventory
    local result,bestBenefit,food=nil,0,false
    local counts=s.counts or h:counts()
    local Meals=require("wicker_food_policy")
    h:eachStock(function(item,held)
        local ii=item.components.inventoryitem
        if not ii or ii.islockedinslot or (counts[item.prefab] or 0)<=h:reserved(item.prefab)
            or not h:available(item) then return end
        local store=ii.owner
        local distance=held and 0 or store and math.sqrt(actor:GetDistanceSqToInst(store))
        if not held and (not distance or distance>20 or not h:available(store) or warning()
            or inv:CanAcceptCount(item,1)<=0) then return end
        if not food and Meals.SanityFood(actor,item)
            and (held or safeRoute(actor,store:GetPosition())) then food=true end
        local gain=improvement(actor,item)
        if gain<=0 or not held and not safeRoute(actor,store:GetPosition()) then return end
        if rows then
            rows[#rows+1]={kind=held and "equip" or "fetch",entity=item,distance=distance,gain=gain,eta=2}
        end
        if not result or held and result.kind=="fetch" or (held==(result.kind=="equip") and
            (gain>bestBenefit or gain==bestBenefit and distance<result.distance)) then
            bestBenefit=gain
            result={kind=held and "equip" or "fetch",entity=item,distance=distance,
                reason="wear "..item.prefab.." for sanity",eta=2}
        end
    end)
    if rows then
        Spare.Each(h,function(item)
            if (counts[item.prefab] or 0)+1>h:reserved(item.prefab) then return improvement(actor,item) end
        end,function(item,gain)
            rows[#rows+1]={kind="pickup",entity=item,distance=math.sqrt(actor:GetDistanceSqToInst(item)),gain=gain,eta=2}
        end)
        local home=s.home or h.materialHome
        for _,name in ipairs({"tophat","flowerhat"}) do
            if craftable(h,name,home) then rows[#rows+1]={kind="craft",name=name,entity=actor,distance=0,eta=3} end
        end
        if not food then mushroom(h,counts,rows) end
        nearestFlower(h,rows,s)
        return
    end
    if not result or result.kind~="equip" then
        local ground=Spare.Find(h,function(item)
            local keep=h:reserved(item.prefab)
            if keep==0 or (counts[item.prefab] or 0)+1>keep then return improvement(actor,item) end
        end)
        if ground then result={kind="pickup",entity=ground,distance=math.sqrt(actor:GetDistanceSqToInst(ground)),
            reason="pick up spare "..ground.prefab.." for sanity",eta=2} end
    end
    if not result then
        for _,worn in pairs(inv.equipslots) do
            if not food and not h.bookSanityTarget and actor.components.sanity.rate>0 and dapperness(actor,worn)>0 then return nil,true end
        end
        local home=s.home or h.materialHome
        local name=craftable(h,"tophat",home) and "tophat"
        if name then result={kind="craft",name=name,entity=actor,distance=0,reason="make a top hat for sanity",eta=3} end
        if not result and not food then result=mushroom(h,counts) end
        if not result and craftable(h,"flowerhat",home) then
            result={kind="craft",name="flowerhat",entity=actor,distance=0,reason="make a garland from available petals",eta=2}
        end
        if not result then
            local v=nearestFlower(h,nil,s)
            if not v then return end
            result={kind="pick",entity=v,distance=math.sqrt(actor:GetDistanceSqToInst(v)),reason="pick a wild flower for sanity",eta=2}
        end
    end
    result.preferred=not food
    return result
end

function Sanity.Work(h,s,plan)
    if not plan or not needsRecovery(h) then return false end
    if s.world then
        local rows,status={}
        Sanity.Observe(h,s,rows)
        plan,status=require("robot/recovery").Choose(h,s,"sanity",rows)
        if status=="budget" then return "continue" end
        if not plan then return false end
    end
    local actor,item=h.actor,plan.entity
    local inv=actor.components.inventory
    local function stillChosen()
        local rows={}
        Sanity.Observe(h,{home=s.home,danger=s.danger,retreat=s.retreat},rows)
        for _,fresh in ipairs(rows) do
            if fresh.kind==plan.kind and fresh.entity==item and fresh.name==plan.name and fresh.fire==plan.fire then return true end
        end
        return false
    end
    if plan.kind=="craft" then
        local home=s.home or h.materialHome
        return Knowledge.Craft(h,plan.name,not (home and actor:GetPosition():Dist(home)<=24),stillChosen,true)
    end
    if plan.kind=="pickup" then return Spare.Work(h,item,stillChosen,"PICK_UP_SANITY_GEAR") end
    if plan.kind=="fuel_cap" then return require("wicker_fire_fuel").FuelForRoast(h,plan.fire,plan.eta,stillChosen,false) end
    if plan.kind=="roast_cap" then return require("wicker_roasting").Work(h,"sanity",Need.Deficit(actor,h),plan) end
    if plan.kind=="fetch_cap" then
        local _,held=inv:Has("green_cap",1)
        return h:fetch("green_cap",held+1,stillChosen,function(v) return v==item end)
    end
    if plan.kind=="pick_cap" then
        local before
        return h:action(item,ACTIONS.PICK,nil,function()
            if not stillChosen() then return false end
            before=select(2,inv:Has("green_cap",1))
            return true
        end,function() return not green(item) and select(2,inv:Has("green_cap",1))>before end,"PICK_SANITY_MUSHROOM")
    end
    if plan.kind=="pick" then
        local before
        return h:action(item,ACTIONS.PICK,nil,function()
            before=actor.components.sanity.current
            return needsRecovery(h) and forageTime(actor) and wild(item) and hasRoom(inv)
                and not beeGarden(item) and flowerRoute(h,s.home or h.materialHome,item:GetPosition(),h.context)
        end,function() return not wild(item) and actor.components.sanity.current>before end,"PICK_SANITY_FLOWER")
    end
    local function eligible()
        if require("wicker_amulet").Is(item) then return false end
        if not item:IsValid() or not needsRecovery(h) or improvement(actor,item)<=0 then return false end
        local keep=h:reserved(item.prefab)
        return keep==0 or (h:counts()[item.prefab] or 0)>keep
    end
    if plan.kind=="fetch" then
        local store=item:IsValid() and item.components.inventoryitem.owner
        if not store or not store.components.container then return false end
        local function available() return store:IsValid() and not warning() and eligible() and stillChosen()
            and item.components.inventoryitem.owner==store and not store.components.container:IsOpenedByOthers(actor)
            and safeRoute(actor,store:GetPosition()) end
        local _,count=inv:Has(item.prefab,1)
        return h:fetch(item.prefab,count+1,available,function(v) return v==item end)
    end
    local picker=actor.components.playeractionpicker
    if not eligible() or item.components.inventoryitem:GetGrandOwner()~=actor then return false end
    local act=h.findAction(picker:GetInventoryActions(item,false),ACTIONS.EQUIP)
        or h.findAction(picker:GetInventoryActions(item,true),ACTIONS.EQUIP)
    if not act then return false end
    local native=act.validfn
    act.validfn=function(a) return (not native or native(a)) and eligible() and item.components.inventoryitem:GetGrandOwner()==actor end
    act.wickerStep="EQUIP_SANITY"
    act:AddSuccessAction(function()
        act.wickerEffect=item:IsValid() and inv:GetEquippedItem(item.components.equippable.equipslot)==item and dapperness(actor,item)>0
    end)
    h.submit(act,function() h:failed(item) end)
    return true
end

return Sanity
