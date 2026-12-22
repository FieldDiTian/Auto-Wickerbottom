local Spend=require("robot/resource_spend")
-- One carried ingredient, one real cooker, one native COOK. Stock vegetables
-- publish their roasted stats in VEGGIES. The other entries are from the
-- installed meats.lua, fish.lua and froglegs.lua, which have no shared table.
local Roast={}
local meats={
    cookedmeat={"CALORIES_MED","HEALING_SMALL"},cookedsmallmeat={"CALORIES_SMALL","HEALING_TINY"},
    drumstick_cooked={"CALORIES_SMALL","HEALING_TINY"},froglegs_cooked={"CALORIES_SMALL","HEALING_TINY"},
    fish_cooked={"CALORIES_SMALL","HEALING_TINY"},fishmeat_small_cooked={"CALORIES_SMALL","HEALING_TINY"},
    fishmeat_cooked={"CALORIES_MED","HEALING_MEDSMALL"},batwing_cooked={"CALORIES_MEDSMALL","HEALING_MEDSMALL"},
    barnacle_cooked={"CALORIES_SMALL","HEALING_TINY"},plantmeat_cooked={"CALORIES_MEDSMALL","HEALING_TINY"},
}
local function projected(item)
    local product=item.components.cookable and item.components.cookable.product
    if type(product)~="string" or item:HasTag("smallcreature") then return end
    if item.prefab=="green_cap" and product=="green_cap_cooked" then
        -- The mushroom prefab defines its cooked stats outside VEGGIES.
        return product,{health=-TUNING.HEALING_TINY,hunger=0,sanity=TUNING.SANITY_MED,
            perishtime=TUNING.PERISH_MED,foodtype=FOODTYPE.VEGGIE}
    end
    local v=VEGGIES and VEGGIES[item.prefab]
    if v and product==item.prefab.."_cooked" then
        return product,{health=v.cooked_health,hunger=v.cooked_hunger,sanity=v.cooked_sanity or 0,
            foodtype=FOODTYPE.VEGGIE,secondaryfoodtype=v.secondary_foodtype,perishtime=v.cooked_perishtime}
    end
    local meat=meats[product]
    if meat then
        return product,{health=TUNING[meat[2]],hunger=TUNING[meat[1]],sanity=0,foodtype=FOODTYPE.MEAT}
    end
end

local function freshness(item)
    local p=item.components.perishable
    return p and p:GetPercent() or 1
end

local function amount(actor,item,stat)
    local meals=require("wicker_food_policy")
    if not (stat=="sanity" and meals.SanityFood(actor,item) or meals.SafeFood(actor,item)) then return 0 end
    local e=item.components.edible
    return stat=="health" and e:GetHealth(actor) or stat=="sanity" and e:GetSanity(actor) or e:GetHunger(actor)
end

local function pickIngredient(h,stat,deficit,rows)
    local actor,meals=h.actor,require("wicker_food_policy")
    local candidates,loose={},{}
    local counts={}
    h:eachStock(function(item,own)
        if not item.components.inventoryitem.islockedinslot then
            local stack=item.components.stackable
            counts[item.prefab]=(counts[item.prefab] or 0)+(stack and stack:StackSize() or 1)
            if own and h:available(item) and item.components.edible then loose[#loose+1]=item end
        end
    end)
    local direct=0
    for _,item in ipairs(loose) do
        if counts[item.prefab]>Spend.Hold(h,item.prefab) then
            local raw=amount(actor,item,stat)
            if raw>0 and not item.components.cookable then return end -- eat a usable ready item first
            direct=math.max(direct,math.min(deficit,raw))
            local id,recipe=projected(item)
            if id and ((counts[id] or 0)+1)>h:reserved(id) then
                local fresh=freshness(item)
                local g=meals.PredictedGain(actor,recipe,stat,.5+.5*fresh) or 0
                local refused=h.refusedRoast and h.refusedRoast[id.."/"..stat]
                if fresh>0 and g>0 and (not refused or refused<=GetTime()) then
                    candidates[#candidates+1]={item=item,product=id,gain=math.min(deficit,g),fresh=fresh}
                end
            end
        end
    end
    table.sort(candidates,function(a,b)
        if a.gain~=b.gain then return a.gain>b.gain end
        if a.fresh~=b.fresh then return a.fresh<b.fresh end
        return a.item.GUID<b.item.GUID
    end)
    local first
    for _,v in ipairs(candidates) do
        if v.gain<=direct then break end
        local stack=v.item.components.stackable
        local freesSlot=(not stack or stack:StackSize()==1) and v.item.components.inventoryitem.owner==actor
        if freesSlot or h:canReceive(v.product) then
            first=first or v
            if not rows then return v,direct end
            rows[#rows+1]=v
        end
    end
    return first,direct
end

local function safeCooker(h,source,item,rawReady,detour)
    if not source:IsValid() or not h:available(source) or source.components.inventoryitem or source:HasTag("smolder")
        or not (source:HasTag("campfire") or source.prefab=="stafflight") then return end
    local actor,c=h.actor,source.components
    if not c.cooker or item and not c.cooker:CanCook(item,actor)
        or not item and source:HasTag("dangerouscooker") and not actor:HasTag("expertchef")
        or (c.burnable and not c.burnable:IsBurning()) or source._killed then return end
    local p,q=actor:GetPosition(),source:GetPosition()
    local distance=p:Dist(q)
    local eta=distance/math.max(1,actor.components.locomotor:GetRunSpeed())+3+(detour or 0)
    local perishable=item and item.components.perishable
    if perishable and perishable.perishremainingtime then
        local owner=item.components.inventoryitem.owner or actor
        if perishable.perishremainingtime<=eta*require("wicker_perish").PerishRate(actor,item,owner) then return end
    end
    if c.fueled and (not c.fueled.consuming or c.fueled.currentfuel<=eta*c.fueled.rate*c.fueled.rate_modifiers:Get()) then return end
    if source.prefab=="stafflight" and (not c.timer or (c.timer:GetTimeLeft("extinguish") or 0)<=eta) then return end
    local hunger=actor.components.hunger
    local untilStarving=hunger.current/math.max(.001,hunger.hungerrate*hunger.burnrate*hunger.burnratemodifiers:Get())
    if rawReady and untilStarving<eta+5 or untilStarving+actor.components.health.currenthealth/math.max(.001,hunger.hurtrate)<=eta+1 then return end
    local near=distance>1 and q+(p-q)*(1/distance) or p
    if not require("wicker_dark").SafeApproach(actor,near,eta) then return end
    return distance
end

-- Check both legs before harvesting from a living plant. No preview item is
-- spawned; CanCook runs against the actual cap once it is in the pack.
function Roast.AfterPickup(h,source,raw)
    local actor=h.actor
    local p,q=actor:GetPosition(),source:GetPosition()
    local out=p:Dist(q)
    local speed=math.max(1,actor.components.locomotor:GetRunSpeed())
    local dark=require("wicker_dark")
    local cold,delay
    local fires=TheSim:FindEntities(p.x,0,p.z,20,{"cooker"},{"INLIMBO","burnt","outofreach"})
    table.sort(fires,function(v,w) return q:Dist(v:GetPosition())<q:Dist(w:GetPosition()) end)
    for _,fire in ipairs(fires) do
        local f=fire:GetPosition()
        local back=q:Dist(f)
        local edge=back>1.2 and f+(q-f)*(1.2/back) or q
        local seconds=(out+back)/speed+6
        local pcap=raw and raw.components.perishable
        if pcap and pcap.perishremainingtime and pcap.perishremainingtime<=seconds*
            require("wicker_perish").PerishRate(actor,raw,raw.components.inventoryitem.owner) then break end
        -- A green mushroom already closing has a real growtask; it disappears
        -- into the ground when this expires even if it can still be clicked.
        local closing=source.data and source.data.open_time~=TheWorld.state.cavephase and source.growtask
        if closing and GetTaskRemaining(closing)<=out/speed+2 then return end
        local lit=back<=18 and safeCooker(h,fire,raw,false,math.max(0,seconds-p:Dist(f)/speed-3))
        -- Allow one justified refuelling step for the home pit. Recheck the
        -- original cap, pending harvest, reservations and need at ADDFUEL.
        local refuel=not lit and back<=18 and h.materialHome and fire.prefab=="firepit"
            and not fire:HasTag("smolder") and require("wicker_fire_fuel").FuelForRoast(h,fire,seconds,nil,true)
        if (lit or refuel) and dark.SafeApproach(actor,edge,seconds)
            and dark.SafeApproach(actor,q,seconds) and TheWorld.Pathfinder:IsClear(q.x,0,q.z,edge.x,0,edge.z,actor.components.locomotor.pathcaps or {}) then
            local night=require("wicker_light_budget").NightWindow()
            local needsLight=dark.RequiresLight(actor) or seconds>=night
            local portable=false
            if needsLight then
                for _,v in pairs(actor.components.inventory.equipslots) do
                    if require("wicker_equipped_light").Active(actor,v) then
                        local fuel=v.components.fueled
                        if not fuel or fuel.currentfuel>seconds*fuel.rate*fuel.rate_modifiers:Get() then portable=true; break end
                    end
                end
            end
            local n=math.max(1,math.ceil(back/2))
            local usable=true
            for i=0,n do
                local at=q+(edge-q)*(i/n)
                if not require("wicker_field_safety").SafePoint(actor,at)
                    or needsLight and not portable and not dark.FixedLightAt(actor,at,seconds) then
                    usable=false; break
                end
            end
            if usable then
                if lit then return fire,seconds end
                if not cold or seconds<delay then cold,delay=fire,seconds end
            end
        end
    end
    return cold,delay,cold~=nil
end

local function cooker(h,item,rawReady,visit)
    local p=h.actor:GetPosition()
    local best,distance
    -- House:scan omits burning entities. Look specifically for real cooker
    -- components around the actor, even when the home anchor is elsewhere.
    for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,20,{"cooker"},{"INLIMBO","burnt","outofreach"})) do
        local d=safeCooker(h,v,item,rawReady)
        if d and visit then visit(v,d) end
        if d and (not best or d<distance) then best,distance=v,d end
    end
    return best
end

-- Raw monster meat costs 20 health and 15 sanity, cooked 3 and 10 for the
-- same hunger (meats.lua). Neither is a safe meal, so the ordinary roast
-- above never picks it. Before she is hungry enough to eat it raw, cook it
-- at a fire she can reach in time.
local function milder(actor,item)
    local product=item.components.cookable and item.components.cookable.product
    local e=item.components.edible
    if product~="cookedmonstermeat" or not e then return end
    if e:GetHealth(actor)< -TUNING.HEALING_SMALL then return product end
end

function Roast.Lessen(h)
    local actor=h.actor
    local inv=actor.components.inventory
    local item
    h:eachStock(function(v,own)
        if not item and own and v.components.inventoryitem and not v.components.inventoryitem.islockedinslot
            and h:available(v) and milder(actor,v)~=nil then item=v end
    end)
    if not item or select(2,inv:Has(item.prefab,1))<=Spend.Hold(h,item.prefab) then return false end
    if item.components.stackable and item.components.stackable:StackSize()>1
        and not h:canReceive(milder(actor,item)) then return false end
    local fire=cooker(h,item,true)
    local raw,product=item.prefab,milder(actor,item)
    if not fire then
        -- An urgent meal may justify relighting the existing home pit.
        -- Budget the approach and cooking before spending the fuel.
        local hunger=actor.components.hunger
        local function viable(seconds)
            local burn=hunger.hungerrate*(hunger.burnrate or 1)*hunger.burnratemodifiers:Get()
            return hunger:GetPercent()<require("robot/homeostasis").Hunger.URGENT
                and hunger.current>burn*(seconds+8) and item:IsValid() and h:available(item)
                and item.components.inventoryitem.owner==actor
                and select(2,inv:Has(raw,1))>Spend.Hold(h,raw)
        end
        if h.materialHome and viable(0) and actor:GetPosition():Dist(h.materialHome)<=18 then
            local pit,seconds,cold=Roast.AfterPickup(h,actor,item)
            if cold and viable(seconds) then
                return require("wicker_fire_fuel").FuelForRoast(h,pit,seconds,function() return viable(seconds) end)
            end
        end
        return false
    end
    local beforeRaw,beforeProduct
    return h:action(fire,ACTIONS.COOK,item,function()
        if not item:IsValid() or select(2,inv:Has(raw,1))<=Spend.Hold(h,raw) or not safeCooker(h,fire,item,true) then return false end
        beforeRaw=select(2,inv:Has(raw,1))
        beforeProduct=select(2,inv:Has(product,1))
        return true
    end,function()
        return select(2,inv:Has(raw,1))<beforeRaw and select(2,inv:Has(product,1))>beforeProduct
    end,"ROAST_HARSH_FOOD")
end

function Roast.CanGather(h,item)
    local product,recipe=projected(item)
    if not product then return false end
    local g=require("wicker_food_policy").PredictedGain(h.actor,recipe,"hunger",.5+.5*freshness(item)) or 0
    return g>0 and cooker(h,item,false)~=nil
end

function Roast.SourceSignal(h)
    local actor=h.actor
    local sample=actor.components.inventory:FindItem(function(item)
        return item.components.cookable and not item.components.inventoryitem.islockedinslot and projected(item)~=nil
    end)
    if not sample then return "" end
    local p=actor:GetPosition()
    local ids={}
    for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,20,{"cooker"},{"INLIMBO","burnt","outofreach"})) do
        if safeCooker(h,v,sample,false) then ids[#ids+1]=v.GUID end
    end
    table.sort(ids)
    return table.concat(ids,",")
end

function Roast.Work(h,stat,deficit,preferred,collect)
    local s,rows=h.context,{}
    local row,direct=pickIngredient(h,stat,deficit,rows)
    if not row then return false end
    local actor,fire=h.actor
    if s and s.world then
        local options={}
        for _,r in ipairs(rows) do
            if not preferred or r.item==preferred.entity then
                cooker(h,r.item,direct>0,function(v,d)
                    if not preferred or preferred.fire==v then
                        options[#options+1]={kind="roast",entity=r.item,item=r.item,fire=v,gain=r.gain,
                            product=r.product,fresh=r.fresh,eta=3+d/math.max(1,s.speed)}
                    end
                end)
            end
        end
        if collect then
            for _,r in ipairs(options) do collect[#collect+1]=r end
            return
        end
        local status
        row,status=require("robot/recovery").Choose(h,s,"roast_"..stat,options)
        if status=="budget" then return "continue" end
        fire=row and row.fire
    else fire=cooker(h,row.item,direct>0) end
    if not fire then return false end
    local inv=actor.components.inventory
    local beforeRaw,beforeProduct
    local function valid()
        if not row.item:IsValid() or require("wicker_food_policy").NeedsFood(actor,h)~=stat then return false end
        local eligible,fresh={}
        local _,ready=pickIngredient(h,stat,deficit,eligible)
        for _,v in ipairs(eligible) do if v.item==row.item then fresh=v;break end end
        if not fresh or fresh.item~=row.item or fresh.product~=row.product or not safeCooker(h,fire,row.item,ready>0) then return false end
        beforeRaw=select(2,inv:Has(row.item.prefab,1))
        beforeProduct=select(2,inv:Has(row.product,1))
        return true
    end
    local raw=row.item.prefab
    return h:action(fire,ACTIONS.COOK,row.item,valid,function()
        local _,rawNow=inv:Has(raw,1)
        local _,cookedNow=inv:Has(row.product,1)
        if rawNow>=beforeRaw or cookedNow<=beforeProduct then return false end
        local edible=inv:FindItem(function(v) return v.prefab==row.product and amount(actor,v,stat)>0 end)
        if not edible then
            h.refusedRoast=h.refusedRoast or {}
            h.refusedRoast[row.product.."/"..stat]=GetTime()+60
        end
        return edible~=nil
    end,"ROAST_FOOD")
end

return Roast
