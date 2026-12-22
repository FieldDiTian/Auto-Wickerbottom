local Claims=require("wicker_fauna_claims")
local Dark=require("wicker_dark")
local Fish={}
local meat={"fishmeat","fishmeat_small","fishmeat_cooked","fishmeat_small_cooked"}
local function kitchenShort(h,s)
    if s.fishFoodCounts==s.counts then return s.fishFoodShort end
    local goal=h:target("preparedfood",2)
    local servings=s.counts.preparedfood or 0
    local needed=s.need=="hunger" and servings<goal and (s.counts.meat or 0)<=h:reserved("meat")
    if needed then
        for _,name in ipairs(meat) do if (s.counts[name] or 0)>h:reserved(name) then needed=false;break end end
    end
    if needed then
        -- Leave a full pantry to the recipe planner before paying for a school.
        local cooking=require("cooking")
        local slots,food=0,false
        for name,n in pairs(s.counts) do
            local ing=cooking.ingredients[name]
            local available=n-h:reserved(name)
            if ing and available>0 then
                slots=slots+available
                food=food or not (ing.tags and (ing.tags.inedible or 0)>0)
            end
        end
        needed=slots<4 or not food
    end
    if needed then
        local Meals=require("wicker_meals")
        for _,pot in ipairs(h.nearby or {}) do servings=servings+Meals.PendingServings(h,pot) end
        needed=servings<goal
    end
    s.fishFoodCounts,s.fishFoodShort=s.counts,needed
    return needed
end
local function product(h,s,def,individual)
    local loot=def and def.loot or {}
    if individual and individual.components.weighable and def.heavy_loot and
        individual.components.weighable:GetWeightPercent()>=TUNING.WEIGHABLE_HEAVY_LOOT_WEIGHT_PERCENT then loot=def.heavy_loot end
    for _,name in ipairs(loot) do
        if (s.counts[name] or 0)<math.max(h:target(name,0),h:reserved(name)) then return name end
    end
    if kitchenShort(h,s) then
        for _,name in ipairs(loot) do
            for _,edible in ipairs(meat) do if edible==name then return name end end
        end
    end
end
local function tackle(rod)
    local c=rod and rod.components.oceanfishingrod
    if not c or not c.gettackledatafn or not rod.replica.oceanfishingrod then return end
    local loaded=c.gettackledatafn(rod)
    local lure=loaded and loaded.lure
    local data=lure and lure.components.oceanfishingtackle
    if not data or not data.lure_data or lure.components.perishable and lure.components.perishable:GetPercent()<=0 then return end
    return data.lure_data,rod.replica.oceanfishingrod:GetMaxCastDist(),data.lure_setup
end
local function compatible(data,def,setup,fish)
    if not data or not def then return end
    local weather=TheWorld.state.israining and "raining" or TheWorld.state.issnowing and "snowing" or "default"
    local charm=(data.charm or 0)+math.max(0,data.reel_charm or 0)
    local mod=setup and setup.fns and setup.fns.charm_mod_fn
    return charm>0 and (data.timeofday and data.timeofday[TheWorld.state.phase] or 0)>0
        and (data.weather and data.weather[weather] or TUNING.OCEANFISHING_LURE_WEATHER_DEFAULT[weather] or 1)>0
        and (not def.lures or (def.lures[data.style] or 0)>0)
        and (not mod or fish and (mod(fish) or 0)>0)
end
local function rodFor(h)
    local inv=h.actor.components.inventory
    local equipped=inv:GetEquippedItem(EQUIPSLOTS.HANDS)
    if equipped and equipped.components.oceanfishingrod and (equipped.components.oceanfishingrod.target or tackle(equipped)) then return equipped end
    return inv:FindItem(function(v)return v.components.oceanfishingrod and tackle(v)~=nil end)
end
local function openWater(p)
    return TheWorld.Map:IsOceanAtPoint(p:Get()) and not TheWorld.Map:GetPlatformAtPoint(p.x,p.z)
end
local function edge(h,land,water)
    if not TheWorld.Map:IsPassableAtPoint(land:Get()) or not openWater(water) then return end
    local dry,wet=land,water
    -- Find a dry point from which stock CheckOceanFishingCastRange sees sea
    -- 1.5 + the player's physics radius in front of the caster.
    for i=1,7 do
        local mid=(dry+wet)*.5
        if openWater(mid) then wet=mid else dry=mid end
    end
    local dir=(water-land):GetNormalized()
    local p=dry-dir*.75
    if TheWorld.Map:IsPassableAtPoint(p:Get()) and openWater(p+dir*(h.actor:GetPhysicsRadius(0)+1.5)) then return p end
end
local function shore(h,s)
    local old=h.shoreCache
    if old and old.home:DistSq(s.home)<1 and old.expires>GetTime() then return old.points end
    local points={}
    for i=0,15 do
        local angle=i*math.pi/8
        local dir=Vector3(math.cos(angle),0,math.sin(angle))
        local prev=s.home
        for distance=4,32,4 do
            local q=s.home+dir*distance
            if openWater(q) then
                local p=edge(h,prev,q)
                if p then points[#points+1]=p end
                break
            end
            prev=q
        end
    end
    h.shoreCache={home=s.home,points=points,expires=GetTime()+20}
    return points
end
local function lightForTrip(h,s,p)
    if not Dark.RequiresLight(h.actor) and (s.untilDark or math.huge)>40 then return true end
    local budget=40+p:Dist(s.home)/math.max(1,s.speed or 1)
    for slot,item in pairs(h.actor.components.inventory.equipslots) do
        if slot~=EQUIPSLOTS.HANDS and require("wicker_equipped_light").Active(h.actor,item) then
            local fuel=item.components.fueled
            if not fuel or fuel.currentfuel>=budget*fuel.rate*fuel.rate_modifiers:Get() then return true end
        end
    end
    return false
end
local function safe(h,s,p)
    return s.home and not s.hounds and not s.danger and not s.need and p:DistSq(s.home)<=34^2
        and lightForTrip(h,s,p) and require("wicker_field_safety").SafeAt(h.actor,p) and Dark.SafeApproach(h.actor,p,40)
end
local function castable(h,p,q,range)
    if p:DistSq(q)>range^2 or not openWater(q) or p:DistSq(q)<4 then return false end
    return openWater(p+(q-p):GetNormalized()*(h.actor:GetPhysicsRadius(0)+1.5))
end
local function mayStart(h,s,rod)
    if not rod or not s.home or s.need or s.danger or s.hounds or h.fishRetry and GetTime()<h.fishRetry or h:freeSlots()==0 then return false end
    local worn=h.actor.components.inventory:GetEquippedItem(EQUIPSLOTS.HANDS)
    return rod==worn or not Dark.NeedsEquippedLight(h.actor,worn,rod) and not require("wicker_rain").KeepCover(h.actor,worn,rod)
end
function Fish.Points(h,s)
    return s.home and rodFor(h) and shore(h,s) or {}
end
local function usefulSchool(h,s,p,rod)
    if not mayStart(h,s,rod) or not safe(h,s,p) then return false end
    local data,range,setup=tackle(rod)
    if not data then return false end
    local defs=require("prefabs/oceanfishdef")
    local schools=defs.school[TheWorld.state.season] or {}
    -- The school book tries a ring of radius ten. Consult the same seasonal
    -- tile weights and ignore schools this tackle cannot convert to needed food.
    for i=0,17 do
        local a=i*math.pi/9
        local q=p+Vector3(10*math.cos(a),0,10*math.sin(a))
        if castable(h,p,q,range+(data.radius or 0)) then
            local total,good=0,0
            for prefab,weight in pairs(schools[TheWorld.Map:GetTileAtPoint(q:Get())] or {}) do
                local def=defs.fish[prefab]
                total=total+weight
                if product(h,s,def) and compatible(data,def,setup) then good=good+weight end
            end
            if good>0 and good*2>=total then return true end
        end
    end
    return false
end
function Fish.CanRead(h,s,p,handsOnly)
    local equipped=h.actor.components.inventory:GetEquippedItem(EQUIPSLOTS.HANDS)
    local rod=rodFor(h)
    if not rod or handsOnly and rod~=equipped or Dark.NeedsEquippedLight(h.actor,equipped,rod) then return false end
    if not Claims.Ready("fish") or not usefulSchool(h,s,p,rod) or rod.components.oceanfishingrod.target then return false end
    if #TheSim:FindEntities(p.x,0,p.z,22,{"oceanfishable","oceanfish"},{"INLIMBO"})>0 then return false end
    -- An awake controller-free player alone does not prove nearby mobs run.
    -- An ordinary active animal/plant/structure or a real nearby player does.
    for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,18,nil,{"INLIMBO","FX","playerghost"},{"player","animal","plant","structure"})) do
        if v~=h.actor and not v:IsAsleep() and (not v:HasTag("player") or v.userid and v.userid~="") then return true end
    end
    return false
end
function Fish.EquipForRead(h,s,p)
    local rod=rodFor(h)
    if not rod then return false end
    if rod~=h.actor.components.inventory:GetEquippedItem(EQUIPSLOTS.HANDS) then
        return h:inventoryAction(rod,ACTIONS.EQUIP,function()return rodFor(h)==rod and Fish.CanRead(h,s,p) end,"EQUIP_OCEAN_FISHING_ROD")
    end
end
local function receipt(h,fish)
    local owner=TheWorld.components.wicker_survivor
    local name=fish.fish_def and fish.fish_def.prefab.."_inv"
    local weigh=fish.components.weighable
    if not name or not weigh then return end
    local weight=weigh:GetWeight()
    local existing={}
    local p=h.actor:GetPosition()
    for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,20,{"_inventoryitem"},{"INLIMBO"})) do
        if v.prefab==name then existing[v]=true end
    end
    -- Stock CatchFish launches the swimming entity, then replaces it with a
    -- separate inventory prefab on land and copies its exact catch weight.
    fish:ListenForEvent("onremove",function()
        local q=fish:GetPosition()
        if not TheWorld.Map:IsPassableAtPoint(q:Get()) then return end
        local found
        for _,v in ipairs(TheSim:FindEntities(q.x,0,q.z,1.2,{"_inventoryitem"},{"INLIMBO"})) do
            if v.prefab==name and not existing[v] and not v.components.inventoryitem.owner and v.components.weighable
                and v.components.weighable:GetWeight()==weight and v.components.weighable.owner_name==h.actor.name
                and v.components.weighable.owner_userid==h.actor.userid then
                if found then return end
                found=v
            end
        end
        if found then Claims.Mark(owner,found,"fish") end
    end)
end
function Fish.Attach(h,wake)
    h.actor:ListenForEvent("fishcaught",function(_,e)
        if e and h.fishingLine and h.fishingLine.catch==e.fish then
            h.fishingLine.caught=e.fish
            receipt(h,e.fish)
        end
    end)
    h.actor:ListenForEvent("newfishingtarget",function()
        if h.fishingLine then wake() end
    end)
end
local function plan(rod,stage,urgency,why)
    return {entity=rod,kind="shore_fishing",stage=stage,urgency=urgency,reason=why,seconds=4}
end
local function linePlan(h,s,rod,committing)
    local c=rod.components.oceanfishingrod
    local t=c.target
    local row=h.fishingLine
    if not t or c.fisher~=h.actor or not row then return end
    local stage="wait"
    if GetTime()-row.start>80 or s.hounds or s.need or not lightForTrip(h,s,h.actor:GetPosition()) then
        stage="abandon"
    elseif h.actor:HasTag("fishing_idle") and not t:HasTag("projectile") and
        (committing or not h.actor.sg:HasStateTag("reeling") or h.actor.sg.statemem.allow_repeat) then
        if t:HasTag("oceanfishing_catchable") then stage=t.components.oceanfishinghook and "stop" or "catch"
        elseif t:HasTag("partiallyhooked") then stage="reel"
        elseif t.components.oceanfishinghook then
            local lure=c:GetLureData()
            if GetTime()-row.start>=24 or lure and (lure.reel_charm or 0)>0 and GetTime()-(row.lastReel or row.start)>=4 then stage="reel" end
        elseif t.components.oceanfishable and not c:IsLineTensionHigh() and
            (c:IsLineTensionLow() or not t.components.oceanfishable:IsStruggling()) then stage="reel" end
    end
    local result=plan(rod,stage,86,"follow the native line and fish tension")
    result.fishingHere,result.targetFish=true,t
    return result
end
function Fish.Observe(h,s,choices)
    for v,kind in pairs(Claims.Items()) do
        if kind=="fish" and v:IsValid() and v.fish_def then
            local dest=product(h,s,v.fish_def,v)
            local owner=v.components.inventoryitem:GetGrandOwner()
            if not owner and not v:IsInLimbo() and h.actor:IsNear(v,24) and h:available(v) and h.actor.components.inventory:CanAcceptCount(v,1)>0
                and safe(h,s,v:GetPosition()) then return plan(v,"pickup",80,"collect the landed fish") end
            if dest and owner==h.actor and (s.counts[v.prefab] or 0)>h:reserved(v.prefab) and h:canReceive(dest) then
                local r=plan(v,"process",74,"prepare landed fish for kitchen stock");r.item=dest;return r
            end
        end
    end
    local rod=rodFor(h)
    if h.fishingLine then
        if rod and rod==h.fishingLine.rod then
            local active=linePlan(h,s,rod)
            if active then return active end
        end
        h.fishRetry=GetTime()+(h.fishingLine.caught and 2 or 22)
        h.fishingLine=nil
    end
    if not mayStart(h,s,rod) or not tackle(rod) then return end
    local data,range,setup=tackle(rod)
    local best,bestDistance
    local home=s.home
    local visible=TheSim:FindEntities(home.x,0,home.z,28,{"oceanfish","oceanfishable"},{"INLIMBO"})
    if h.actor:GetPosition():DistSq(home)>4^2 then
        local at=h.actor:GetPosition()
        for _,fish in ipairs(TheSim:FindEntities(at.x,0,at.z,22,{"oceanfish","oceanfishable"},{"INLIMBO"})) do visible[#visible+1]=fish end
    end
    local seen={}
    for _,fish in ipairs(visible) do
        local c=not seen[fish] and fish.components.oceanfishable
        seen[fish]=true
        local dest=c and fish.fish_def and not fish:IsAsleep() and not c:GetRod() and compatible(data,fish.fish_def,setup,fish)
            and product(h,s,fish.fish_def,fish)
        if dest and not fish:HasTag("projectile") and h:available(fish) then
            local pt=fish:GetPosition()
            for _,p in ipairs(shore(h,s)) do
                local d=h.actor:GetPosition():DistSq(p)
                if (choices or not bestDistance or d<bestDistance) and castable(h,p,pt,range) and safe(h,s,p) then
                    local option=plan(rod,"cast",62,"catch an accessible school for kitchen supplies")
                    option.point,option.targetFish,option.item=p,fish,dest
                    if choices then choices[#choices+1]=option end
                    if not bestDistance or d<bestDistance then best,bestDistance=option,d end
                end
            end
        end
    end
    local equipped=h.actor.components.inventory:GetEquippedItem(EQUIPSLOTS.HANDS)
    if best and equipped~=rod then
        best.stage="equip"
        for _,p in ipairs(choices or {}) do p.stage="equip" end
    end
    return best
end
function Fish.Work(h,s,chosen)
    local v,stage=chosen.entity,chosen.stage
    local function valid()
        if not v:IsValid() then return false end
        if chosen.fishingHere then
            local now=linePlan(h,s,v,true)
            return now and now.stage==stage and now.targetFish==chosen.targetFish
        end
        local now=setmetatable({counts=h:counts()},{__index=s})
        if stage=="pickup" or stage=="process" then
            if Claims.Items()[v]~="fish" then return false end
            local owner=v.components.inventoryitem:GetGrandOwner()
            if stage=="pickup" then return not owner and not v:IsInLimbo() and safe(h,s,v:GetPosition()) end
            return owner==h.actor and (now.counts[v.prefab] or 0)>h:reserved(v.prefab) and product(h,now,v.fish_def,v)==chosen.item
        end
        local fish=chosen.targetFish
        local rod=rodFor(h)
        local data,range,setup=tackle(rod)
        return rod==v and data and mayStart(h,s,rod) and fish and fish:IsValid() and not fish:IsAsleep()
            and fish.components.oceanfishable and not fish.components.oceanfishable:GetRod()
            and compatible(data,fish.fish_def,setup,fish) and product(h,now,fish.fish_def,fish)~=nil
            and safe(h,s,chosen.point) and castable(h,chosen.point,fish:GetPosition(),range)
    end
    if not valid() then return false end
    if stage=="pickup" then return h:pickup(v,valid,nil,"COLLECT_LANDED_FISH") end
    if stage=="process" then return require("wicker_bird_harvest").Process(h,v,valid,chosen.item,"PROCESS_LANDED_FISH") end
    if stage=="equip" then return h:inventoryAction(v,ACTIONS.EQUIP,valid,"EQUIP_OCEAN_FISHING_ROD") end
    if stage=="abandon" then return h:inventoryAction(v,ACTIONS.UNEQUIP,valid,"END_UNPRODUCTIVE_FISHING") end
    if stage=="wait" then return false,"wait for native bite or release line tension",.25,"fishing_line" end
    local c=v.components.oceanfishingrod
    if stage=="cast" then
        local p=chosen.point
        local fish=chosen.targetFish
        if h.actor:GetPosition():DistSq(p)>1 then
            local a=BufferedAction(h.actor,nil,ACTIONS.WALKTO,nil,p)
            a.validfn=valid
            a.wickerStep="WALK_TO_FISHING_SHORE"
            h.submit(a)
            return true
        end
        local q=fish:GetPosition()
        local _,range=tackle(v)
        local function cast()
            return valid() and not c.target and fish:IsValid() and fish:GetPosition():DistSq(q)<9
                and castable(h,h.actor:GetPosition(),q,range)
        end
        return h:point(q,v,ACTIONS.OCEAN_FISHING_CAST,cast,function()
            if c.fisher==h.actor and c.target then h.fishingLine={rod=v,start=GetTime()};return true end
            return false
        end,"CAST_TO_OBSERVED_FISH")
    end
    local t=chosen.targetFish
    local line=h.fishingLine
    if not line or not t:IsValid() then return false end
    local id=stage=="reel" and ACTIONS.OCEAN_FISHING_REEL or stage=="catch" and ACTIONS.OCEAN_FISHING_CATCH or ACTIONS.OCEAN_FISHING_STOP
    if stage=="catch" then line.catch=t end
    local before=c.line_dist
    local partial=t:HasTag("partiallyhooked")
    return h:point(t:GetPosition(),v,id,valid,function()
        if stage=="stop" then return c.target==nil end
        if stage=="catch" then return line.caught==t end
        line.lastReel=GetTime()
        return c.target==t and (partial and not t:HasTag("partiallyhooked") or before and c.line_dist and c.line_dist<before)
    end,id.id)
end
return Fish
