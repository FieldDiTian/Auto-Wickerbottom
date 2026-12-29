local Forage = require("wicker_field_safety")
local Knowledge = require("wicker_knowledge")
local Need = require("wicker_sanity_need")
local Spare = require("wicker_spare_gear")
local Sanity = {}
local lights = setmetatable({},{__index=function(_,prefab) return require("wicker_light_gear").IsPrefab(prefab) end})
-- The crown gives back 50 a day whether it shines or not. Kept only as a
-- lamp, it came off by day, went dark below 85 percent and was never worn
-- again: from 246 to 4 in ten days with it in her pack (E05).
local CROWN="alterguardianhat"
local function burns(item) return item.prefab~=CROWN and lights[item.prefab] end
local flowerTags, beeTags = {"flower"}, {"beebox"}
local exclude = {"INLIMBO","NOCLICK","FX","outofreach","fire","smolder","burnt"}

function Sanity.Recovered(actor,h)
    local stat=actor.components.sanity
    return stat and stat.current>=math.max(.65*stat:GetMaxWithPenalty(),h and h.bookSanityTarget or 0)
end

local function needsRecovery(h)
    return Need.Deficit(h.actor,h)>0
end

-- A calming hat costs nothing to wear, and each dusk and night costs 40 to
-- 60 sanity. Taken off at 70 percent and fetched again below 55, it was in a
-- chest while she slid to zero (E05).
local function wantsGear(h)
    if needsRecovery(h) then return true end
    local stat=h.actor.components.sanity
    return stat and stat.GetPercentWithPenalty and not stat.ignore and not stat.inducedinsanity and not stat.inducedlunacy
        and not (stat.IsLunacyMode and stat:IsLunacyMode()) and stat:GetPercentWithPenalty()<.85 or false
end

local function dapperness(actor,item)
    if not item then return 0 end
    local eq,stat=item.components.equippable,actor.components.sanity
    local amount=stat.get_equippable_dappernessfn and stat.get_equippable_dappernessfn(actor,eq)
        or eq:GetDapperness(actor,stat.no_moisture_penalty)
    return amount*stat.dapperness_mult*TUNING.SANITY_DAPPERNESS*stat.rate_modifier
end

-- Dusk and night are what the winter costs her, and she spends them warm at
-- the hearth. There the warm hat may come off for one that calms her; the
-- climate forecast puts it back on when she cools or sets out.
-- Walking eight steps to the hat pile already cools her a little: fetching
-- the calming one only asks that she is not cold, wearing it asks for heat.
local function hearthside(mine,fetching)
    local s,t=TheWorld.state,mine.temperature
    if not require("wicker_cold_season")() or not t then return false end
    if fetching then return t:GetCurrent()>20 end
    return (s.isdusk or s.isnight) and t:GetCurrent()>30 and (t.rate or 0)>=-.1
end

local function warning()
    local waves=TheWorld.components.hounded
    return waves and (waves:GetWarning() or waves:GetAttacking())
end

local function safeToChange(h)
    local actor,s=h.actor,h.context or {}
    if s.danger or s.retreat or s.hounds or s.raid or s.spiderHunt or s.playerOrder
        or h.playerOrder or actor.components.combat and actor.components.combat.target
        or h.bladeOut and GetTime()<h.bladeOut or warning() then return false end
    return Forage.SafePoint(actor,actor:GetPosition())
end

-- In the yard, put the vest back on after the fight while it can
-- still pay for the next one. Keep protection on a trip or alert.
local function wardrobeRadius(h)
    local radius=require("wicker_home_range").StorageRadius
    if h.materialHome and h.actor:GetPosition():Dist(h.materialHome)<=radius then return radius end
end

local function replaceable(worn,h,fetching,owned,replacement)
    local actor=h.actor
    if not worn then return true end
    local c=worn.components
    local mine=actor and actor.components
    -- Between fights a helm, and out of winter a warm hat, gives way.
    local quiet=mine and not (mine.combat and mine.combat.target)
    local armorFree=not c.armor or (mine.sanity:GetPercentWithPenalty()<.5
        or owned and c.equippable.equipslot==EQUIPSLOTS.BODY and wardrobeRadius(h)) and safeToChange(h)
    if c.insulator and require("wicker_wetcold").KeepWarm(actor,worn,replacement) then return false end
    local warm=not c.insulator or quiet and c.insulator.IsType and c.insulator:IsType(SEASONS.WINTER) and hearthside(mine,fetching)
        or quiet and not require("wicker_cold_season")() and c.insulator.IsType and c.insulator:IsType(SEASONS.WINTER)
        and mine.temperature and mine.temperature:GetCurrent()>20 and (TheWorld.state.temperature or 0)>10
    return not c.equippable.preventunequipping and not c.container and armorFree and warm
        and not lights[worn.prefab] and not (c.inventoryitem and c.inventoryitem.islockedinslot)
        and not ((TheWorld.state.israining or TheWorld.state.isacidraining) and c.waterproofer)
end

-- In summer a warm hat only slows her cooling at the pit. One rule put it on
-- for her mind and another took it straight off, a hundred times a day, and
-- she stayed at 0 (E05). Both ask here: off for the cooling, on otherwise.
function Sanity.SlowsCooling(h,item)
    local ins=item.components.insulator
    if not TheWorld.state.issummer or not ins or not ins.IsType or not ins:IsType(SEASONS.WINTER) then return false end
    local t=h.actor.components.temperature
    return h.summerCooling and true or t~=nil and t:GetCurrent()>58
end

-- The one calming hat she takes off for the warm one by day stays in the pack:
-- tidied onto the hat pile, it was never on her head again (E05).
function Sanity.KeepHat(h,item)
    local c=item.components
    if not require("wicker_cold_season")() or not c.equippable or c.equippable.equipslot~=EQUIPSLOTS.HEAD
        or c.armor or burns(item) or not h.actor.components.sanity
        or not c.equippable.GetDapperness or require("wicker_worn_out").Is(item) then return 0 end
    return wantsGear(h) and math.max(0,dapperness(h.actor,item)) or 0
end

-- The tam wears out in 25 days. She wore it through an autumn and a winter with
-- her mind above 200, and spent the spring at nothing without it (SV1). Whole
-- again, she puts a calming hat that wears by for the days that need it.
Sanity.WHOLE=.95
function Sanity.Rested(h,item)
    local c,stat=item.components,h.actor.components.sanity
    if not stat or not stat.GetPercentWithPenalty or stat.ignore or stat:GetPercentWithPenalty()<Sanity.WHOLE
        or not c.equippable or c.equippable.equipslot~=EQUIPSLOTS.HEAD or not c.equippable.GetDapperness
        or not c.fueled or c.armor or burns(item) then return false end
    return dapperness(h.actor,item)>0
end

function Sanity.Calms(h,item)
    return dapperness(h.actor,item)>0 and wantsGear(h) and not Sanity.SlowsCooling(h,item)
end

local function improvement(h,item)
    local actor=h.actor
    if Sanity.SlowsCooling(h,item) then return 0 end
    -- The native pickup puts gear on when its slot is empty, so an amulet
    -- must not even be picked up: the red one turns food into health.
    if require("wicker_amulet").Is(item) then return 0 end
    local c=item.components
    local eq=c.equippable
    if not eq or (eq.equipslot~=EQUIPSLOTS.HEAD and eq.equipslot~=EQUIPSLOTS.BODY) or eq:IsRestricted(actor)
        or not c.inventoryitem or c.inventoryitem.islockedinslot or c.curseditem or item:HasTag("heavy")
        or burns(item) or c.fueled and c.fueled:IsEmpty()
        -- The survival rule takes a worn-out one straight off again. She put
        -- on and took off the same goggles 583 times (E05).
        or require("wicker_worn_out").Is(item) then return 0 end
    local worn=actor.components.inventory:GetEquippedItem(eq.equipslot)
    local ii=c.inventoryitem
    -- Only a spare calming hat is retained until the next warm dusk.
    -- A fetched vest must be wearable under the same conditions as a
    -- carried one, or storage drops it straight back on the pile.
    local benefit=dapperness(actor,item)
    if worn==item or benefit<=0 then return 0 end
    local spareHat=eq.equipslot==EQUIPSLOTS.HEAD and ii.GetGrandOwner and ii:GetGrandOwner()~=actor
    if not replaceable(worn,h,spareHat,true,item) then return 0 end
    return math.max(0,benefit-dapperness(actor,worn))
end

-- She picked a vest up to calm herself, tidied it back onto the pile before it
-- was on, and picked it up again: 296 times in one winter and spring, and a
-- desert hat 35 times in a day and a half (SV1).
function Sanity.KeepGarment(h,item)
    local eq=item.components.equippable
    return eq~=nil and h.actor.components.sanity~=nil
        and (needsRecovery(h) or eq.equipslot==EQUIPSLOTS.BODY and wantsGear(h)) and improvement(h,item)>0
end

local function hasRoom(inv)
    if not inv:IsFull() then return true end
    local bag=inv:GetOverflowContainer()
    if bag and not bag:IsFull() then return true end
    return inv:FindItem(function(v)
        return v.prefab=="petals" and v.components.stackable and not v.components.stackable:IsFull()
    end)~=nil
end

-- A flower the household planted is left alone, until her mind is about to go.
-- She lost it and died to the shadows with fifteen of them in reach (E05).
-- So is one by a bee box: with sixteen of those 40 from her hearth she lost it
-- again. At a fifth it was already the last day (SV1).
Sanity.LAST_FLOWERS=Need.CRITICAL
local function wild(v,actor)
    if not v:IsValid() then return false end
    local p=v.components.pickable
    local mind=actor and actor.components.sanity
    local spared=v.planted and not (mind and mind:GetPercentWithPenalty()<Sanity.LAST_FLOWERS)
    return v.prefab=="flower" and not spared and not v:HasTag("thorny")
        and p and p.product=="petals" and p.caninteractwith and p:CanBePicked()
end

-- Measure the actual native modifier, including wetness. Keep protection
-- while fighting or preparing for a threat, even if it costs sanity.
Sanity.WornRate=dapperness
function Sanity.CanStowDraining(h,item)
    local actor=h.actor
    local stat=actor.components.sanity
    local eq=item.components.equippable
    if not stat or not eq or not eq.GetDapperness or stat.ignore or stat.inducedinsanity
        or item.components.armor and stat.IsInsane and stat:IsInsane()
        or stat.inducedlunacy or stat.IsLunacyMode and stat:IsLunacyMode()
        or dapperness(actor,item)>=0 then return false end
    return safeToChange(h)
end

local function safeRoute(actor,pt)
    local p=actor:GetPosition()
    if not TheWorld.Pathfinder:IsClear(p.x,0,p.z,pt.x,0,pt.z,actor.components.locomotor.pathcaps or {}) then
        -- Sixteen flowers and an ice rock stood 40 from the hearth, on the far
        -- side of the yard wall. Asking for a straight line she never went
        -- round for one, and her mind was gone in three wet days (SV1).
        if p:Dist(pt)<=6 then return false end
        local field=require("wicker_field_trip")
        return field.Distance~=nil and field.Distance(actor,p,pt,false)~=nil
    end
    local steps=math.max(1,math.ceil(p:Dist(pt)/6))
    for i=1,steps do
        if not Forage.SafePoint(actor,p+(pt-p)*(i/steps)) then return false end
    end
    return true
end

-- It rained the whole spring day her mind went, and the flowers waited for
-- the sun; a terrorbeak had her by dusk (E05). Near the end she goes wet.
local function forageTime(actor)
    local last=actor.components.sanity:GetPercentWithPenalty()<Sanity.LAST_FLOWERS
    return TheWorld.state.isday and (last or not TheWorld.state.israining) and not warning()
        and actor.components.hunger:GetPercent()>.3 and actor.components.health:GetPercentWithPenalty()>.45
end

-- The native FindFlower behaviour scans 30 units. Leave wild flowers near
-- bee boxes as well as flowers that players planted by releasing butterflies.
local function beeGarden(v)
    local p=v:GetPosition()
    return #TheSim:FindEntities(p.x,0,p.z,30,beeTags,exclude)>0
end

-- Four to eleven wild flowers stand within 80 of the old homes and thirty
-- within 150. A picked one never grows back, so a mind nearly gone may go far.
local function flowerRange(h,home)
    local mind=h.actor.components.sanity:GetPercentWithPenalty()
    return home and mind<.35 and 150 or home and mind<.45 and 72 or 32
end
local function flowerRoute(h,home,pt,s)
    local actor=h.actor
    if home and require("wicker_flingomatic").WildfireReturn(h,home,pt,actor:GetPosition()) then return false end
    if not safeRoute(actor,pt) then return false end
    if actor:GetPosition():Dist(pt)<=32 then return true end
    -- On spring berries her hunger never rose above .4 at all.
    local Hunger=require("robot/homeostasis").Hunger
    local least=actor.components.sanity:GetPercentWithPenalty()<Sanity.LAST_FLOWERS and Hunger.CRITICAL or Hunger.URGENT
    if not home or actor.components.hunger:GetPercent()<least then return false end
    local seconds=require("wicker_field_trip").Home(h,home,pt,nil,nil,s,math.max(96,flowerRange(h,home)))
    return seconds and (not s or not s.tripClimate or not s.tripClimate(seconds,{id="recover_sanity",point=pt}))
end

local function nearestFlower(h,rows,s)
    local actor=h.actor
    if not forageTime(actor) or not hasRoom(actor.components.inventory) then return end
    local p=actor:GetPosition()
    local home=s and s.home or h.materialHome
    local radius=flowerRange(h,home)
    local flowers=TheSim:FindEntities(p.x,0,p.z,radius,flowerTags,exclude)
    table.sort(flowers,function(a,b) return actor:GetDistanceSqToInst(a)<actor:GetDistanceSqToInst(b) end)
    local boxes=TheSim:FindEntities(p.x,0,p.z,radius+30,beeTags,exclude)
    local last=actor.components.sanity:GetPercentWithPenalty()<Sanity.LAST_FLOWERS
    local function tended(v)
        if last then return false end
        for _,box in ipairs(boxes) do if v:GetDistanceSqToInst(box)<=30^2 then return true end end
    end
    for _,v in ipairs(flowers) do
        if wild(v,actor) and h:available(v) and not tended(v) and flowerRoute(h,home,v:GetPosition(),s) then
            if not rows then return v end
            rows[#rows+1]={kind="pick",entity=v,distance=math.sqrt(actor:GetDistanceSqToInst(v)),eta=2}
            -- Each far one costs a priced walk home.
            if radius>32 and #rows>=4 then return end
        end
    end
end

-- A winter hat holds the head from the first snow to the last, and with only
-- that on she lost 17 a day until the shadows killed her, beside 83 hound's
-- teeth (E05). The knitted vest gives back 27 a day and is warm.
local VEST="sweatervest"
-- One gold and one pigskin, as calming as the silk hat, ten days' wear.
local GOGGLES="goggleshat"
local function usableOne(h,name)
    local found=false
    h:eachStock(function(v) if v.prefab==name and not require("wicker_worn_out").Is(v) then found=true end end)
    return found
end
local function craftable(h,name,home)
    local actor=h.actor
    if name==VEST and actor.components.inventory:GetEquippedItem(EQUIPSLOTS.BODY)
        and actor.components.inventory:GetEquippedItem(EQUIPSLOTS.BODY).prefab==VEST then return false end
    local worn=actor.components.inventory:GetEquippedItem(name==VEST and EQUIPSLOTS.BODY or EQUIPSLOTS.HEAD)
    local recipe=GetValidRecipe(name)
    if not recipe or h:held(name) and name~=GOGGLES or (name==GOGGLES or name==VEST) and usableOne(h,name) then return end
    -- Made by day, worn at the hearth in the evening.
    if name==GOGGLES and worn and require("wicker_cold_season")() and worn.components.insulator then worn=nil end
    local rate=(name=="tophat" or name==VEST or name==GOGGLES) and TUNING.DAPPERNESS_MED or TUNING.DAPPERNESS_TINY
    if not replaceable(worn,h) or dapperness(actor,worn)>=rate*TUNING.SANITY_DAPPERNESS*
        actor.components.sanity.dapperness_mult*actor.components.sanity.rate_modifier then return false end
    if h:reserved(name)>0 and (h:counts()[name] or 0)+1<=h:reserved(name) then return end
    for _,ing in ipairs(recipe.ingredients or {}) do
        if (ing.type=="silk" or ing.type=="pigskin") and not require("wicker_rain_kit").Spares(h,ing.type,ing.amount,true) then return end
    end
    local nearby=home and actor:GetPosition():Dist(home)<=24
    local plan,why=Knowledge.Plan(h,name,not nearby,true)
    -- She slid to 0 beside 80 silk, 211 gold and 40 pigskins, and nothing in
    -- the log said why none of it was made into a hat (E05).
    if not plan and actor.components.sanity:GetPercentWithPenalty()<.5 and GetTime
        and GetTime()>=(h.calmLog and h.calmLog[name] or 0) then
        h.calmLog=h.calmLog or {}
        h.calmLog[name]=GetTime()+60
        print(string.format("[Wickerbot] CALM_GEAR none name=%s why=%s nearby=%s",name,tostring(why),tostring(nearby)))
        local lacking=tostring(why):match("^missing:(.+)$")
        local p=actor:GetPosition()
        for _,v in ipairs(lacking and TheSim.FindEntities and TheSim:FindEntities(p.x,0,p.z,40,{"structure"},{"INLIMBO","burnt"}) or {}) do
            local c=v.components.container
            local found,n=nil,0
            for slot=1,c and c:GetNumSlots() or 0 do
                local i=c:GetItemInSlot(slot)
                if i and i.prefab==lacking then found,n=i,n+(i.components.stackable and i.components.stackable:StackSize() or 1) end
            end
            if found then
                local q=v:GetPosition()
                local Storage=require("wicker_inventory")
                print(string.format("[Wickerbot] CALM_GEAR shelf %s@%.0f,%.0f holds %s x%d home=%s d=%.1f at_home=%s available=%s counted=%s reserved=%s",v.prefab,q.x,q.z,lacking,n,
                    tostring(home),home and q:Dist(home) or -1,tostring(Storage.AtHome and Storage.AtHome(h,v,h.materialHome)),tostring(h:available(v)),
                    tostring(h:counts()[lacking]),tostring(h:reserved(lacking))))
            end
        end
    end
    return plan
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

-- She slid to 0 in twelve wet spring days. The one pigskin her goggles lacked
-- lay 39 from the hearth, where the Deerclops had killed a pig, with hound's
-- teeth beside it (E05). With a mind below half she walks for the last pieces.
Sanity.LOOSE_RANGE=60
local function looseMaterial(h,home,counts)
    local actor=h.actor
    if not home or not TheWorld.state.isday or TheWorld.state.israining or warning()
        or actor.components.sanity:GetPercentWithPenalty()>=.5 or not hasRoom(actor.components.inventory)
        or not actor.Transform or actor:GetPosition():Dist(home)>Sanity.LOOSE_RANGE then return end
    local pieces
    for _,name in ipairs({GOGGLES,VEST}) do
        local recipe=GetValidRecipe(name)
        if recipe and not usableOne(h,name) and actor.components.builder:KnowsRecipe(recipe) then
            local lacking={}
            for _,i in ipairs(recipe.ingredients) do
                local short=math.max(1,RoundBiasedUp(i.amount*actor.components.builder.ingredientmod))
                    -((counts[i.type] or 0)-h:reserved(i.type))
                if short>0 then lacking[i.type]=short end
            end
            if next(lacking) then
                pieces=pieces or TheSim:FindEntities(home.x,0,home.z,Sanity.LOOSE_RANGE,{"_inventoryitem"},exclude)
                local found,best,distance={},nil,math.huge
                for _,v in ipairs(pieces) do
                    local ii=v.components.inventoryitem
                    if lacking[v.prefab] and ii and not ii.owner and ii.canbepickedup and h:available(v)
                        and not v:HasOneOfTags("fire","smolder","outofreach") and flowerRoute(h,home,v:GetPosition(),h.context) then
                        local stack=v.components.stackable
                        found[v.prefab]=(found[v.prefab] or 0)+(stack and stack:StackSize() or 1)
                        local d=actor:GetDistanceSqToInst(v)
                        if d<distance then best,distance=v,d end
                    end
                end
                local complete=best~=nil
                for item,n in pairs(lacking) do if (found[item] or 0)<n then complete=false end end
                if complete then
                    return {kind="material",entity=best,distance=math.sqrt(distance),eta=2,
                        reason="pick up "..best.prefab.." for "..name}
                end
            end
        end
    end
end

-- Four wet spring days took her from 150 to nothing with two flowers left near
-- home. Tomatoes, asparagus and a field of potatoes were there, and ice stood
-- 19 from the hearth: together one pot gives back 33, and nothing ever sent her
-- for the ice (E05). One piece is enough; self_meal does the cooking.
Sanity.ICE_RANGE,Sanity.ICE_AT=60,.6
local STINGER={"tomato","asparagus"}
local GREENS={"tomato","asparagus","potato","carrot","corn","pumpkin","eggplant","onion","garlic","pepper"}
local iceAsked=0
local function noIce(why)
    if GetTime and GetTime()>=iceAsked then
        iceAsked=GetTime()+60
        print("[Wickerbot] CALM_ICE none why="..why)
    end
end
local function dishIce(h,home,counts)
    local actor=h.actor
    if not home or not TheWorld.state.isday or warning() or (counts.ice or 0)>0
        or actor.components.sanity:GetPercentWithPenalty()>=Sanity.ICE_AT then return end
    if not hasRoom(actor.components.inventory) then return noIce("pack full") end
    if actor.components.hunger:GetPercent()<.2 or actor:GetPosition():Dist(home)>Sanity.ICE_RANGE then return noIce("hungry or far") end
    local body=actor.components.temperature
    if body and body:GetCurrent()<12 then return noIce("cold") end
    local function spare(name) return math.max(0,(counts[name] or 0)-h:reserved(name)) end
    local base,greens=0,0
    for _,name in ipairs(STINGER) do base=base+spare(name) end
    for _,name in ipairs(GREENS) do greens=greens+spare(name) end
    local pots=#require("wicker_cooking").FreePots(h)
    if base<1 or greens<3 or pots==0 then return noIce(string.format("base=%d greens=%d pots=%d",base,greens,pots)) end
    local seen=0
    local best,distance
    for _,v in ipairs(TheSim:FindEntities(home.x,0,home.z,Sanity.ICE_RANGE,{"frozen"},exclude)) do
        local c=v.components
        local loose=v.prefab=="ice" and c.inventoryitem and not c.inventoryitem.owner and c.inventoryitem.canbepickedup
        local rock=v.prefab=="rock_ice" and c.workable and c.workable:CanBeWorked()
        if (loose or rock) and h:available(v) then
            seen=seen+1
            -- What she has just broken off comes before the next rock.
            local d=math.sqrt(actor:GetDistanceSqToInst(v))-(loose and 30 or 0)
            if (not best or d<distance) and flowerRoute(h,home,v:GetPosition(),h.context) then best,distance=v,d end
        end
    end
    if not best then return noIce("no way to any of "..seen) end
    return {kind=best.prefab=="ice" and "ice" or "mine_ice",entity=best,distance=math.sqrt(actor:GetDistanceSqToInst(best)),
        eta=best.prefab=="ice" and 2 or 6,reason="ice for a dish that calms her"}
end

-- Only two routes are searched for at one instant. When others had asked first,
-- the way she was walking on counted as gone: 14 of 16 trips for ice and 12 of
-- 14 for a flower were called off, and at nothing two terrorbeaks killed her
-- (SV1). A way once found holds for some seconds.
Sanity.ROUTE_HOLD=6
local function onRoute(h,item,open)
    local now=GetTime and GetTime() or 0
    if open then h.calmRoute={item=item,at=now};return true end
    local held=h.calmRoute
    return held~=nil and held.item==item and now>=held.at and now-held.at<Sanity.ROUTE_HOLD
end

-- What beside her eats her mind: 40 points went in one minute at one chest and
-- the log could not say to what (E05).
local function drain(actor)
    local mind=actor.components.sanity
    if (mind.rate or 0)>-.4 or not GetTime or GetTime()<(actor._wickerDrainLog or 0) or not TheSim.FindEntities then return end
    actor._wickerDrainLog=GetTime()+20
    local p,near=actor:GetPosition(),{}
    for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,20,{"sanityaura"},{"INLIMBO"})) do
        local aura=v~=actor and v.components.sanityaura
        local n=aura and aura:GetAura(actor) or 0
        if n<0 then near[#near+1]=string.format("%s:%.2f@%.0f",tostring(v.prefab),n,p:Dist(v:GetPosition())) end
    end
    print(string.format("[Wickerbot] MIND_DRAIN rate=%.2f at=%.0f,%.0f from=%s",mind.rate,p.x,p.z,#near>0 and table.concat(near," ") or "none"))
end

-- To a troubled mind a rabbit is a beardling. One sat at her feet by the
-- hearth and took 40 a minute; she stayed at nothing for four days (E05).
local function beardling(h)
    local a=h.actor
    if (a.components.sanity.rate or 0)>-.2 or not TheSim.FindEntities or not a.components.combat then return end
    local combat=a.components.combat
    local held=combat.GetWeapon and combat:GetWeapon()
    local p=a:GetPosition()
    for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,6,{"rabbit","sanityaura"},{"INLIMBO"})) do
        local c=v.components
        if c.sanityaura and c.sanityaura:GetAura(a)<-.05 and c.health and not c.health:IsDead() and h:available(v)
            and combat:CanTarget(v) and combat:CanAttack(v)
            and require("wicker_combat_gear").CanAttack(held,v) then return v end
    end
end

function Sanity.Observe(h,s,rows)
    drain(h.actor)
    local mild=not needsRecovery(h)
    if mild then
        h.recoveringSanity=nil
        if not wantsGear(h) then return end
    end
    if h.actor.components.sanity:GetPercentWithPenalty()<.55 then h.recoveringSanity=true end
    if s.danger or s.retreat then
        if h.actor.components.sanity:GetPercentWithPenalty()<.5 and GetTime and GetTime()>=(h.calmHeld or 0) then
            h.calmHeld=GetTime()+60
            print(string.format("[Wickerbot] CALM_GEAR held danger=%s retreat=%s",tostring(s.danger),tostring(s.retreat and (s.retreat.id or true))))
        end
        return
    end
    local pest=not mild and not rows and beardling(h)
    if pest then return {kind="beardling",entity=pest,distance=0,eta=1,preferred=true,reason="kill the beardling at her feet"} end
    local actor=h.actor
    local inv=actor.components.inventory
    local result,bestBenefit,food=nil,0,false
    local counts=s.counts or h:counts()
    local Meals=require("wicker_food_policy")
    -- One calming hat waiting in the pack is enough. By day the warm one kept
    -- the head, so she picked up a second, stored it for want of room and
    -- picked it up again, 97 times in one day (E05).
    local carried=0
    for _,v in ipairs(inv.FindItems and inv:FindItems(function(v)
        return v.components.equippable~=nil and not v.components.equippable:IsEquipped() end) or {}) do
        carried=math.max(carried,Sanity.KeepHat(h,v))
    end
    local function spare(item)
        local eq=item.components.equippable
        return carried>0 and eq and eq.equipslot==EQUIPSLOTS.HEAD and dapperness(actor,item)<=carried
    end
    h:eachStock(function(item,held)
        local ii=item.components.inventoryitem
        if not ii or ii.islockedinslot or (counts[item.prefab] or 0)<=h:reserved(item.prefab)
            or not h:available(item) then return end
        local store=ii.owner
        -- Dressed for a den or a hound, she stays dressed (Hunt.Work).
        if h.bladeOut and GetTime()<h.bladeOut and item.components.equippable then return end
        local distance=held and 0 or store and math.sqrt(actor:GetDistanceSqToInst(store))
        if not held and (not distance or distance>20 or not h:available(store) or warning()
            or inv:CanAcceptCount(item,1)<=0) then return end
        if not food and Meals.SanityFood(actor,item,h)
            and (held or safeRoute(actor,store:GetPosition())) then food=true end
        local gain=improvement(h,item)
        if gain<=0 or not held and spare(item) or not held and not safeRoute(actor,store:GetPosition()) then return end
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
    local radius=wardrobeRadius(h)
    if rows then
        local available={}
        Spare.Each(h,function(item)
            if not spare(item) and (counts[item.prefab] or 0)+1>h:reserved(item.prefab) then return improvement(h,item) end
        end,function(item,gain)
            available[item.prefab]=true
            rows[#rows+1]={kind="pickup",entity=item,distance=math.sqrt(actor:GetDistanceSqToInst(item)),gain=gain,eta=2}
        end,radius)
        local home=s.home or h.materialHome
        for _,name in ipairs(mild and {GOGGLES,"tophat",VEST} or {GOGGLES,"tophat",VEST,"flowerhat"}) do
            if not available[name] and craftable(h,name,home) then rows[#rows+1]={kind="craft",name=name,entity=actor,distance=0,eta=3} end
        end
        if mild then return end
        if not food then mushroom(h,counts,rows) end
        local piece=looseMaterial(h,home,counts)
        if piece then rows[#rows+1]=piece end
        local ice=not food and dishIce(h,home,counts)
        if ice then rows[#rows+1]=ice end
        nearestFlower(h,rows,s)
        return
    end
    if not result or result.kind~="equip" then
        local ground=Spare.Find(h,function(item)
            -- The same test Work uses, or she sets out for a hat it refuses.
            if spare(item) then return end
            local keep=h:reserved(item.prefab)
            if keep==0 or (counts[item.prefab] or 0)+1>keep then return improvement(h,item) end
        end,radius)
        if ground then result={kind="pickup",entity=ground,distance=math.sqrt(actor:GetDistanceSqToInst(ground)),
            reason="pick up spare "..ground.prefab.." for sanity",eta=2} end
    end
    if not result and not mild and not food then result=dishIce(h,s.home or h.materialHome,counts) end
    if not result then
        -- Goggles give back 11 by day and the evening takes it again. Below
        -- half that is no recovery, and she never went out for a flower (E05).
        for _,worn in pairs(actor.components.sanity:GetPercentWithPenalty()>=.45 and inv.equipslots or {}) do
            if not food and not h.bookSanityTarget and actor.components.sanity.rate>0 and dapperness(actor,worn)>0 then return nil,not mild end
        end
        local home=s.home or h.materialHome
        local name=craftable(h,GOGGLES,home) and GOGGLES or craftable(h,"tophat",home) and "tophat" or craftable(h,VEST,home) and VEST
        if name then result={kind="craft",name=name,entity=actor,distance=0,
            reason=name==VEST and "knit a vest for sanity" or name==GOGGLES and "make goggles for sanity" or "make a top hat for sanity",eta=3} end
        if mild and not result then return end
        if not result and not food then result=mushroom(h,counts) end
        if not result and craftable(h,"flowerhat",home) then
            result={kind="craft",name="flowerhat",entity=actor,distance=0,reason="make a garland from available petals",eta=2}
        end
        if not result then result=looseMaterial(h,home,counts) end
        if not result then
            local v=nearestFlower(h,nil,s)
            if not v then return end
            result={kind="pick",entity=v,distance=math.sqrt(actor:GetDistanceSqToInst(v)),reason="pick a wild flower for sanity",eta=2}
        end
    end
    -- The same sanity meal freed a slot for ingredients and lost it to
    -- three replacement hats. Keep the other remedy as a fallback until
    -- the pot takes the batch or cooking yields. Dressing needs no trip.
    local job=h.cookJob
    local packing=job and job.intent=="sanity" and not job.waitingLight
        and job.pots[1] and not job.pots[1].done
    local takesSpace=result.kind=="craft" or result.kind=="fetch" or result.kind=="pickup"
    result.preferred=not food and not (packing and takesSpace)
    result.mild=mild
    return result
end

function Sanity.Work(h,s,plan)
    if not plan or not wantsGear(h) then return false end
    local pest=beardling(h)
    if pest then
        local a=BufferedAction(h.actor,pest,ACTIONS.ATTACK)
        a.wickerStep="KILL_BEARDLING"
        -- Not CanAttack: the swing itself makes her busy, and asking again a
        -- quarter second in called off every blow she ever aimed at one (E05).
        a.validfn=function()
            local c=pest:IsValid() and pest.components
            return c and c.health and not c.health:IsDead() and c.sanityaura and c.sanityaura:GetAura(h.actor)<-.05
                and h.actor.components.combat:CanTarget(pest) and h.actor:IsNear(pest,8)
        end
        a:AddSuccessAction(function() a.wickerEffect=not pest:IsValid() or pest.components.health:IsDead() end)
        h.submit(a,function() h:failed(pest) end)
        return true
    end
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
    if plan.kind=="pickup" then return Spare.Work(h,item,stillChosen,"PICK_UP_SANITY_GEAR",
        wardrobeRadius(h)) end
    if plan.kind=="material" then return h:pickup(item,stillChosen,nil,"PICK_UP_CALM_MATERIAL") end
    -- Chosen anew at every step, the nearest piece changed as she walked, and so
    -- did the free pots: 49 of 72 trips for ice were called off (SV1).
    local function iceWanted()
        local mind=actor.components.sanity
        local home=s.home or h.materialHome
        local why=not (item:IsValid() and home) and "gone" or not TheWorld.state.isday and "dusk" or warning() and "hounds"
            or not h:available(item) and "taken" or mind:GetPercentWithPenalty()>=Sanity.ICE_AT+.1 and "calm again"
            or actor.components.hunger:GetPercent()<.15 and "hungry" or (h:counts().ice or 0)>0 and "has ice"
            or not hasRoom(inv) and "pack full"
            or item.prefab=="rock_ice" and not (item.components.workable and item.components.workable:CanBeWorked()) and "mined out"
            -- The hunger for so long a walk was judged at the door: at 40
            -- percent, one bite less on the way called it off (SV1).
            or not onRoute(h,item,safeRoute(actor,item:GetPosition())) and "no way" or nil
        if why and h.iceSaid~=why then
            h.iceSaid=why
            local p=actor:GetPosition()
            print(string.format("[Wickerbot] CALM_ICE dropped why=%s at=%.0f,%.0f",why,p.x,p.z))
        end
        return not why
    end
    if plan.kind=="ice" then return h:pickup(item,iceWanted,nil,"PICK_UP_DISH_ICE") end
    if plan.kind=="mine_ice" then return h:work(item,ACTIONS.MINE,"pickaxe",iceWanted) end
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
            return needsRecovery(h) and forageTime(actor) and wild(item,actor) and hasRoom(inv)
                and (actor.components.sanity:GetPercentWithPenalty()<Sanity.LAST_FLOWERS or not beeGarden(item)) and onRoute(h,item,flowerRoute(h,s.home or h.materialHome,item:GetPosition(),h.context))
        end,function() return not wild(item,actor) and actor.components.sanity.current>before end,"PICK_SANITY_FLOWER")
    end
    local function eligible()
        if not item:IsValid() or not wantsGear(h) or improvement(h,item)<=0 then return false end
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
