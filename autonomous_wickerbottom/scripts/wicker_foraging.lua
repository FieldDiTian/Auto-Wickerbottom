local Reasons=require("robot/reasons")
local Spend=require("robot/resource_spend")
local Nav=require("wicker_land_navigation")
local Hunger=require("robot/homeostasis").Hunger
-- Field supplies before settlement and personal food when the pantry cannot feed the player.
local Forage = {}
local Ex=require("robot/explored")
local omit={"INLIMBO","NOCLICK","FX","fire","burnt","outofreach"}
local function safeProduce(product)
    local v=VEGGIES and VEGGIES[product]
    return v and v.hunger>0 and v.health>=0 and (v.sanity or 0)>=0
end

local function wildCalories(actor,product)
    if safeProduce(product) then return VEGGIES[product].hunger end
    if (product=="blue_cap" or product=="green_cap") and actor.components.hunger:GetPercent()<Hunger.CRITICAL then
        return TUNING.CALORIES_SMALL
    end
    if product=="honey" and actor.components.hunger:GetPercent()<Hunger.CRITICAL then return TUNING.CALORIES_TINY end
end
local function edible(actor,item)
    local e=item.components.edible
    return e and actor.components.eater:PrefersToEat(item) and e:GetHealth(actor)>=0
        and e:GetSanity(actor)>=0 and e:GetHunger(actor)>0
end

local function packedFood(actor)
    local total=0
    for _,v in ipairs(actor.components.inventory:FindItems(function(item) return edible(actor,item) end)) do
        total=total+v.components.edible:GetHunger(actor)*(v.components.stackable and v.components.stackable:StackSize() or 1)
    end
    return total
end

local function lacks(actor,ingredient)
    local recipe,builder=GetValidRecipe("torch"),actor.components.builder
    if not recipe then return end
    for _,ing in ipairs(recipe.ingredients) do
        if ing.type==ingredient then
            local n=math.max(1,RoundBiasedUp(ing.amount*builder.ingredientmod))
            return not actor.components.inventory:Has(ingredient,n),n
        end
    end
end

local function isSource(v,actor)
    if v.components.inventoryitem and not v.components.inventoryitem.owner and not v:IsInLimbo() then
        -- The stock rod hides a hooked fish until catchfish lands it.
        if v.prefab=="pondfish" and not v.persists then return end
        return v.prefab,"pickup"
    end
    local pick=v.components.pickable
    if pick and pick:CanBePicked() and pick.caninteractwith and require("wicker_crop_group").Ready(v) then return pick.product,"pick" end
    local colony=v.prefab=="beebox" and v.components.childspawner
    local safeBox=colony and (TheWorld.state.iswinter or colony.childreninside==0)
    -- A stocked box releases its resident bees on harvest. When the pantry is
    -- exhausted, budget the stings and the native crop before risking a visit.
    local emergencyBox=colony and actor and not safeBox and actor.components.hunger:GetPercent()<.22
        and v.components.harvestable and (v.components.harvestable.produce or 0)>=(actor.components.hunger:GetPercent()<.08 and 1 or 2)
        and actor.components.health.currenthealth>25+2*colony.childreninside*TUNING.BEE_DAMAGE
    local farm=(v.prefab=="mushroom_farm" or safeBox or emergencyBox) and v.components.harvestable
    if farm and farm:CanBeHarvested() and (farm.produce or 0)>0 then return farm.product,"harvest" end
end

local Field=require("wicker_field_safety")
local harmless,safeLeg,fieldRoute=Field.SafePoint,Field.SafeLeg,Field.FieldRoute
Forage.SafePoint,Forage.SafeAt=harmless,harmless
Forage.SafeLeg,Forage.FieldRoute=safeLeg,fieldRoute
Forage.CanFishInHeat=Field.CanFishInHeat

function Forage.TravelTarget(actor)
    -- Carry enough safe food for at least a third of a day and a short detour.
    return math.min(actor.components.hunger.max*Hunger.URGENT,
        actor.components.hunger.hungerrate*TUNING.TOTAL_DAY_TIME/3+6)
end
local function needFood(actor)
    return packedFood(actor)<Forage.TravelTarget(actor)
end

local Trip=require("wicker_field_trip")
local houndWarning,tripDistance,homeTrip=Trip.HoundWarning,Trip.Distance,Trip.Home
Forage.SupplyTrip=Trip.SupplyTrip

local function homeYield(actor,v,product,kind)
    if kind=="pickup" then
        return (edible(actor,v) or require("wicker_food_policy").EmergencyFood(actor,v)) and v.components.edible:GetHunger(actor)*actor.components.eater.hungerabsorption or 0
    end
    return (wildCalories(actor,product) or 0)*actor.components.eater.hungerabsorption
end

local function homeHungry(h,home)
    local current
    if h.currentHome then current=h.currentHome()
    else current=TheWorld.components.wicker_hearth:GetHome() end
    return current and current:DistSq(home)<.25
        and (require("wicker_food_policy").NeedsFood(h.actor)=="hunger" or require("wicker_strategy").Stocking(h))
        and not houndWarning()
end

local function burnRate(hunger)
    return math.max(.001,hunger.hungerrate*hunger.burnrate*hunger.burnratemodifiers:Get())
end

-- Closely spaced planted bushes and mushroom planters can block the chosen
-- approach side. The native PICK/HARVEST route can use another side.
local function urgentHarvest(h,v,item,standing)
    local a=h.actor
    local threshold=(item=="berries" or item=="berries_juicy") and .50 or .26
    if a.components.hunger:GetPercent()>=threshold or houndWarning()
        or not (TheWorld.state.isday or TheWorld.state.isdusk) then return end
    local distance=a:GetPosition():Dist(v:GetPosition())
    local berry=item=="berries" or item=="berries_juicy"
    local radius=berry and a.components.hunger:GetPercent()<.3 and 80 or v.prefab=="beebox" and 72 or 48
    if distance>radius then return end
    if distance>48 and berry then
        local p,q=a:GetPosition(),v:GetPosition()
        if not tripDistance(a,p,standing or q+(p-q)*(1/distance),false) then return end
    end
    local reserved=h:reserved(item)
    if reserved>0 and (h:counts()[item] or 0)<reserved then return end
    local approach=distance/math.max(1,a.components.locomotor:GetRunSpeed())+3
    local hunger=a.components.hunger
    local rate=burnRate(hunger)
    if hunger.current/rate+a.components.health.currenthealth/math.max(.001,hunger.hurtrate)<=approach+1 then return end
    local seconds=2*approach+2
    if seconds<require("wicker_light_budget").NightWindow() and harmless(a,standing or v:GetPosition()) then return seconds end
end

-- A berry bush can overlap a rooted enemy while one side is safe for a
-- normal PICK. Approach that side before submitting the stock action.
local function berrySide(h,v,item)
    if item~="berries" and item~="berries_juicy" or h.actor.components.hunger:GetPercent()>=.35 then return end
    local a=h.actor
    local p,q=a:GetPosition(),v:GetPosition()
    if p:DistSq(q)>(a.components.hunger:GetPercent()<.3 and 80 or 48)^2 then return end
    local heading=math.atan2(p.z-q.z,p.x-q.x)
    local best,cost
    for i=0,11 do
        local angle=heading+i*math.pi/6
        local edge=Vector3(q.x+1.3*math.cos(angle),0,q.z+1.3*math.sin(angle))
        if harmless(a,edge) then
            local d=tripDistance(a,p,edge,false)
            if d and (not cost or d<cost) then best,cost=edge,d end
        end
    end
    return best
end

local function torchTrip(h,v,refuge)
    if not (TheWorld.state.isday or TheWorld.state.isdusk) then return false end
    local actor=h.actor
    local from,to=actor:GetPosition(),v:GetPosition()
    local dist=from:Dist(to)
    local edge=dist>1 and to+(from-to)*(1/dist) or from
    local outward=tripDistance(actor,from,edge,false)
    if not outward then return false end
    local back=refuge:Dist(edge)
    local shelter=back>2 and refuge+(edge-refuge)*(1.6/back) or edge
    back=tripDistance(actor,edge,shelter,false)
    if not back then return false end
    return (outward+back)/math.max(1,actor.components.locomotor:GetRunSpeed())+15
        <require("wicker_light_budget").NightWindow()
end

-- A first bite can end permission to eat a poor trade immediately.
-- If the pantry failed, pack nearby portions for the dark hours before
-- leaving for a survey. Never price them as food for this walk.
local function nightReserve(h,v)
    local actor=h.actor
    local belly=actor.components.hunger
    if belly:GetPercent()>=Hunger.CRITICAL or not (TheWorld.state.isday or TheWorld.state.isdusk)
        or actor:GetDistanceSqToInst(v)>8^2 or not require("wicker_food_policy").EmergencyFood(actor,v,"night_reserve") then return false end
    local _,night=require("wicker_light_budget").NightWindow(actor)
    if not night or night<=0 then return false end
    local stock=h:counts()
    local units=math.max(0,(stock[v.prefab] or 0)-h:reserved(v.prefab))
    local gain=v.components.edible:GetHunger(actor)*actor.components.eater.hungerabsorption
    return belly.current+units*gain<night*burnRate(belly)+Forage.TravelTarget(actor)
end

local function source(h,food,materials,radius,s,torchRefuge,pantryShort,rows,stockRange)
    local actor=h.actor
    local pos=actor:GetPosition()
    local best,bestScore,bestRate,reserve
    local missing,room={},{}
    local recipe=materials and GetValidRecipe("torch")
    for _,ing in ipairs(recipe and recipe.ingredients or {}) do missing[ing.type]=lacks(actor,ing.type) end
    for _,v in ipairs(TheSim:FindEntities(pos.x,0,pos.z,radius,nil,omit,{"_inventoryitem","pickable","harvestable"})) do
        local item,action=isSource(v,pantryShort and actor or nil)
        local light=missing[item]
        local meal=item and food and (action=="pickup" and edible(actor,v) or action~="pickup" and (wildCalories(actor,item) or 0)>0)
        local roast
        if item and s and food and not meal and action=="pickup" and v.components.edible and actor.components.hunger:GetPercent()<Hunger.CRITICAL then
            meal=require("wicker_food_policy").EmergencyFood(actor,v)
        end
        if item and food and not meal and action=="pickup" and v.components.cookable then
            meal=require("wicker_roasting").CanGather(h,v)
            roast=meal
        end
        local forEgg=s and food and not meal and action=="pickup" and (item=="monstermeat" or item=="cookedmonstermeat")
            and require("wicker_trade").FoodInput(h,s.home,v)
        meal=meal or forEgg
        if not meal and not best and food and pantryShort and s and s.need=="hunger" and not stockRange
            and action=="pickup" and v.components.edible and nightReserve(h,v)
            and h:available(v) and actor.components.inventory:CanAcceptCount(v,1)>0 then
            local q=v:GetPosition()
            local d=pos:Dist(q)
            if not reserve or d<reserve.distance then
                local budget=homeTrip(h,s.home,q,item,0,s)
                if budget then
                    reserve={kind=action,entity=v,product=item,distance=d,home=s.home,roundTrip=budget,
                        nightReserve=true,food=true,reason="pack emergency food for the night",urgency=49,tier=3,eta=2}
                end
            end
        end
        if s and meal and action~="pickup" and room[item]==nil then room[item]=h:canReceive(item) end
        local eligible=(light or meal) and h:available(v) and (action~="pickup" or actor.components.inventory:CanAcceptCount(v,1)>0)
            and room[item]~=false
        local safe=eligible and harmless(actor,v:GetPosition())
        local side=eligible and not safe and s and action=="pick" and berrySide(h,v,item)
        if safe or side then
            local dist=math.sqrt(actor:GetDistanceSqToInst(v))
            local score=(meal and actor.components.hunger:GetPercent()<.42 and 15 or 0)
                +(light and (TheWorld.state.isdusk or TheWorld.state.isnight) and 24 or 0)-dist
            if v.prefab=="beebox" and not TheWorld.state.iswinter and v.components.childspawner.childreninside>0 then
                score=score-48
            end
            local units=action=="harvest" and v.components.harvestable.produce
                or action=="pick" and v.components.pickable.numtoharvest or 1
            if s and meal and not stockRange and action=="pick" then
                score=score+(units-1)*(wildCalories(actor,item) or 0)
            end
            local improve=not bestScore or score>bestScore or score==bestScore and v.GUID<best.entity.GUID
            if rows or improve or stockRange then
                local gain=s and homeYield(actor,v,item,action)
                local planted=action=="harvest" or action=="pick" and v.components.pickable.transplanted
                    or action=="pickup" and dist<=5 and (item=="berries_juicy" or item=="blue_cap" or item=="green_cap")
                local native=s and gain>0 and (planted or side) and urgentHarvest(h,v,item,side)
                local budget=s and (native or homeTrip(h,s.home,v:GetPosition(),item,gain,s,stockRange))
                if (not s or budget) and (not torchRefuge or torchTrip(h,v,torchRefuge)) then
                    local rate
                    if stockRange then
                        -- Compare only feasible trips. A cookable ingredient
                        -- without a ready serving gets no raw calorie credit.
                        rate=gain*units/budget
                        improve=not bestRate or rate>bestRate or rate==bestRate and improve
                    end
                    local row={benefit=score+dist,kind=action,entity=v,product=item,food=meal,material=light,distance=dist,
                        home=s and s.home,range=stockRange,roundTrip=budget,foodRate=rate,nativeHarvest=native,pickSide=side,torchRefuge=torchRefuge,pantryShort=pantryShort,
                        forEgg=forEgg,roast=roast,reason=forEgg and "collect meat to exchange for fresh eggs" or light and "collect "..item.." for a torch" or s and "gather food near home" or "collect a safe travel ration",
                        urgency=native and 94 or light and 81 or 78,tier=native and 4 or 3,eta=2}
                    if improve then bestScore,best,bestRate=score,row,rate end
                    if rows then rows[#rows+1]=row end
                end
            end
        end
    end
    if not best and reserve and rows then rows[#rows+1]=reserve end
    return best or reserve
end

function Forage.NearMeal(h,s)
    if packedFood(h.actor)>=.4*h.actor.components.hunger.max then return end
    local rows={}
    local plan=source(h,true,false,h.actor.components.hunger:GetPercent()<.3 and 80 or 48,s,nil,nil,rows)
    if plan and homeYield(h.actor,plan.entity,plan.product,plan.kind)>0 then
        s.forageOptions={}
        for _,p in ipairs(rows) do
            if homeYield(h.actor,p.entity,p.product,p.kind)>0 then table.insert(s.forageOptions,p) end
        end
        plan.tier=4
        plan.urgency=94
        return plan
    end
end

function Forage.ShelterRation(h,clear)
    local a=h.actor
    if not (TheWorld.state.isday or TheWorld.state.isdusk) or not needFood(a) then return false end
    local plan=source(h,true,false,14,nil,nil,true)
    if not plan then return false end
    local point=plan.entity:GetPosition()
    local seconds=2*plan.distance/math.max(1,a.components.locomotor:GetRunSpeed())+6
    if seconds>=require("wicker_light_budget").NightWindow() or not clear(point) then return false end
    return Forage.Work(h,nil,plan)
end

function Forage.VisibleTorchMaterial(h,radius,home)
    if not (TheWorld.state.isday or TheWorld.state.isdusk) then return end
    local fire=h.nightHearth or h.summerPit
    local refuge=fire and fire:IsValid() and fire:GetPosition() or home or h.actor:GetPosition()
    return source(h,false,true,radius,nil,refuge)
end

function Forage.LocalTorchMaterial(h,searchField)
    if not (TheWorld.state.isday or TheWorld.state.isdusk) then return end
    local a=h.actor
    local origin=a:GetPosition()
    local near=source(h,false,true,searchField and 80 or 14,nil,origin)
    if near or not searchField or not h.materialHome or origin:DistSq(h.materialHome)<=60^2 then return near end
    -- A bare stretch of coast can separate the resident from every grass
    -- tuft. Use the daylight left for a checked round trip from this shore.
    local daylight=require("wicker_light_budget").NightWindow()
    local reach=math.min(220,(daylight-10)*a.components.locomotor:GetRunSpeed()/2)
    if reach>80 then return source(h,false,true,reach,nil,origin) end
end

function Forage.TorchMaterial(h,radius,stores)
    if stores then
        local recipe=GetValidRecipe("torch")
        for _,ing in ipairs(recipe and recipe.ingredients or {}) do
            local missing,n=lacks(h.actor,ing.type)
            if missing and h:fetch(ing.type,n) then return true end
        end
    end
    local plan=source(h,false,true,radius)
    return plan and Forage.Work(h,nil,plan)
end

function Forage.RaidRation(h,raid)
    local actor=h.actor
    if not raid or not raid.center or not (TheWorld.state.isday or TheWorld.state.isdusk)
        or actor.components.hunger:GetPercent()>=.58 or not needFood(actor) then return false end
    local p=actor:GetPosition()
    local speed=math.max(1,actor.components.locomotor:GetRunSpeed())
    local window=require("wicker_light_budget").NightWindow()
    local allowed=require("wicker_raid").AllowsApproach
    local best,score
    local hungry=actor.components.hunger:GetPercent()<Hunger.CRITICAL
    -- A voluntary round trip must finish before the giant lands too.
    if not hungry and raid.warning and raid.deadline and not raid.boss then
        local state=TheWorld.state
        window=math.min(window,raid.deadline-(state.cycles+state.time)*TUNING.TOTAL_DAY_TIME)
    end
    local radius=hungry and math.max(88,math.min(132,(window-12)*speed/2)) or 88
    for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,radius,nil,omit,{"_inventoryitem","pickable","harvestable"})) do
        local item,kind=isSource(v,hungry and actor or nil)
        local yield=kind and homeYield(actor,v,item,kind)
        if yield and yield>0 and h:available(v) and (kind=="pickup" and actor.components.inventory:CanAcceptCount(v,1)>0
            or kind~="pickup" and h:canReceive(item)) then
            local q=v:GetPosition()
            local d=p:Dist(q)
            local merit=yield/(3+d/speed)
            if (not score or merit>score) and 2*d/speed+12<window and allowed(raid,p,q) and harmless(actor,q) then
                local edge=d>1 and q+(p-q)*(1/d) or p
                local dist=tripDistance(actor,p,edge,false)
                local duration=dist and 2*dist/speed+12
                if duration and duration<window and not require("wicker_climate").Trip(h,p,duration,{point=q}) then
                    best,score={kind=kind,entity=v,product=item,food=true,raid=raid,pantryShort=hungry},merit
                end
            end
        end
    end
    return best and Forage.Work(h,nil,best) or false
end

local function cell(pt) return math.floor(pt.x/12).."/"..math.floor(pt.z/12) end

local function foodSearchWeather(actor)
    if not TheWorld.state.israining then return true end
    if actor.components.hunger:GetPercent()>=.3 then return false end
    local t,wet=actor.components.temperature,actor.components.moisture
    if not t or not wet or t:GetCurrent()<12 then return false end
    return wet:GetWaterproofness()>=.75 or t:GetCurrent()+math.min(0,t.rate or 0)*30>=15
end

-- No empty slot is needed if a forage crop can join a carried stack.
-- Confirm the exact product again at the source before picking.
local function searchRoom(h,full)
    if not full then return true end
    local inv=h.actor.components.inventory
    return inv:FindItem(function(v)
        return v.components.stackable and safeProduce(v.prefab)
            and not v.components.inventoryitem.islockedinslot and inv:CanAcceptCount(v,1)>0
    end)~=nil
end

local function explore(h,reason,s,rows)
    local actor=h.actor
    local p=actor:GetPosition()
    local choices={}
    h.searchCells=h.searchCells or {}
    local heading=h.searchBearing or actor.Transform:GetRotation()*DEGREES
    for i=0,11 do
        local angle=heading+i*math.pi/6
        local q=p+Vector3(math.cos(angle)*16,0,-math.sin(angle)*16)
        local visited=h.searchCells[cell(q)]
        local fresh=not s or not visited or GetTime()-visited>=120
        if fresh then
            choices[#choices+1]={q=q,angle=angle,score=(visited and math.min(1,(GetTime()-visited)/120) or 2)+.2*math.cos(angle-heading)}
        end
    end
    table.sort(choices,function(a,b) return a.score>b.score or a.score==b.score and a.angle<b.angle end)
    local first
    h.forageBlocked=#choices==0 and "every direction was searched in the last two minutes" or nil
    for _,choice in ipairs(choices) do
        local q=choice.q
        local budget,why
        if s then budget,why=homeTrip(h,s.home,q,nil,nil,s) end
        if not budget and not first then h.forageBlocked="search step refused: "..tostring(why) end
        if budget or not s and harmless(actor,q) and Nav.Leg(actor,p,q,true) then
            h.forageBlocked=nil
            local row={kind="explore",benefit=12*choice.score,point=q,bearing=choice.angle,distance=16,reason=reason,urgency=49,tier=3,eta=1,
                home=s and s.home,roundTrip=budget}
            if not rows then return row end
            first=first or row
            rows[#rows+1]=row
        end
    end
    -- At the edge of the search a recent return cell can be the only
    -- clear leg. Retrace toward camp under the same round-trip checks
    -- instead of starting unrelated chores just to reopen the search.
    if not first and s and rows and h.searchBearing and p:DistSq(s.home)>16^2 then
        local q=p+(s.home-p)*(16/p:Dist(s.home))
        local budget=homeTrip(h,s.home,q,nil,nil,s)
        if budget then
            h.forageBlocked=nil
            first={kind="explore",benefit=0,point=q,distance=16,reason="return toward home from a blocked food search",
                urgency=49,tier=3,eta=1,home=s.home,roundTrip=budget}
            rows[#rows+1]=first
        end
    end
    return first
end

-- A berry or carrot patch she saw while scouting (robot/site_survey):
-- like a player, walk back to food she knows about before searching at
-- random. A patch is revisited after the native regrowth interval.
-- A trip the budget refused (daylight, hunger, a threat on the way) is
-- priced again after this long. It used to count as a visit, which hid the
-- patch for two days and, one refusal a pass, soon hid them all.
local PATCH_RETRY=60
local function canSurvey()
    local hearth=TheWorld.components.wicker_hearth
    return not (hearth and hearth.noExploration)
end

local function knownPatch(h,s,radius,stocking)
    local m=require("robot/atlas").Local(TheWorld)
    local survey=m and m.survey
    if type(survey)~="table" or type(survey.cells)~="table" then return end
    local p=h.actor:GetPosition()
    h.patchVisits=h.patchVisits or {}
    h.patchRefused=h.patchRefused or {}
    local now=GetTime()
    local grid=stocking and m.settle and m.settle.stage~="scout" and m.explored
    local knownRange=grid and require("wicker_settle").TRIP_RANGE or radius
    local choices={}
    local function candidate(k,food,yield,reach)
        local refused=h.patchRefused[k]
        if refused and now-refused<PATCH_RETRY then return end
        local x,z=Ex.Centre(Ex.Unkey(k))
        local q=Vector3(x,0,z)
        local d,back=p:Dist(q),s.home:Dist(q)
        if d<=Ex.VIEW or d>reach or back>reach then return end
        choices[#choices+1]={q=q,d=d,k=k,food=food,range=reach,score=yield/(d+back)}
    end
    local function trip()
        table.sort(choices,function(a,b) return a.score>b.score or a.score==b.score and a.k<b.k end)
        for _,c in ipairs(choices) do
            local budget=homeTrip(h,s.home,c.q,nil,nil,s,c.range)
            if budget then
                local known=c.food~=nil
                return {kind="explore",benefit=c.food,distance=c.d,urgency=52,tier=3,eta=1,
                    reason=known and "walk to a known berry or carrot patch" or "survey unseen ground for food",
                    home=s.home,point=c.q,roundTrip=budget,range=c.range,patch=known and c.k or nil,
                    frontier=not known and c.k or nil}
            end
            h.patchRefused[c.k]=now
        end
    end
    for k,c in pairs(survey.cells) do
        local seen=h.patchVisits[k]
        if (c.berries or c.carrot) and (not seen or now-seen>=(TUNING.BERRY_REGROW_TIME or TUNING.TOTAL_DAY_TIME)) then
            local berries,carrots=c.berries or 0,c.carrot or 0
            candidate(k,berries+carrots,berries*VEGGIES.berries.hunger+carrots*VEGGIES.carrot.hunger,knownRange)
        end
    end
    local plan=trip()
    if plan or not grid then return plan end
    -- Leave the current search area only for a surveyed food lead.
    -- For a new lead, scout from the walked edge with the normal return checks.
    if not canSurvey() or s.moveOrder or s.playerOrder or s.thermalDeadline or s.hearthDeadline then return nil,true end
    choices={}
    for _,c in ipairs(Ex.Frontier(grid,TheWorld.state.cycles or 0)) do
        candidate(Ex.Key(c.cx,c.cz),nil,1,radius)
    end
    return trip(),true
end

local function reserveAtPond(h)
    local p=h.fishedPond
    if not p or not p:IsValid() or not TheWorld.state.isday or not h.actor:IsNear(p,28)
        or houndWarning() or require("wicker_summer").Risk(h.actor) then return false end
    local hunger=h.actor.components.hunger
    local daily=burnRate(hunger)*TUNING.TOTAL_DAY_TIME
    return packedFood(h.actor)<math.min(.7*hunger.max,daily)
end

local function fishingLight()
    return TheWorld.state.isday or TheWorld.state.isdusk and require("wicker_light_budget").NightWindow()>24
end

local function pondMeal(h,s)
    local actor=h.actor
    local rod=h:held("fishingrod")
    local fishing=rod and rod.components.fishingrod
    local pond=fishing and fishing.target
    local shore
    if not pond then
        if not fishingLight() or (s.untilDark or 0)<24 or not Forage.CanFishInHeat(actor) then return end
        local p=actor:GetPosition()
        local distance
        local seen=TheSim:FindEntities(p.x,0,p.z,92,{"fishable"},omit)
        h.foodPonds=h.foodPonds or {}
        for _,v in ipairs(seen) do
            if (v.prefab=="pond" or v.prefab=="pond_mos") and not h.foodPonds[v] then h.foodPonds[v]=true end
        end
        for v in pairs(h.foodPonds) do
            if not v:IsValid() then
                h.foodPonds[v]=nil
            elseif v:HasTag("fishable") and v.components.fishable:GetFishPercent()>0 and h:available(v) then
                local q=v:GetPosition()
                local angle=math.atan2(p.z-q.z,p.x-q.x)
                -- Walls, shoreline and animal groups can block one bank.
                -- Remember a successful approach between casts.
                local last=h.foodPonds[v]
                for _,offset in ipairs({0,.85,-.85,1.7,-1.7,math.pi}) do
                    local bank=offset==0 and type(last)=="table" and last or
                        q+Vector3(math.cos(angle+offset)*3,0,math.sin(angle+offset)*3)
                    local travel=homeTrip(h,s.home,bank,"fish",TUNING.CALORIES_SMALL,s)
                    if travel and travel+20<s.untilDark then
                        local cost=travel+(1-v.components.fishable:GetFishPercent())*15
                        if not distance or cost<distance then pond,distance,shore=v,cost,bank end
                        break
                    end
                end
            end
        end
        if pond then h.foodPonds[pond]=shore end
        if not pond then return end
        if not rod and (s.counts.fishingrod or 0)<=Spend.Hold(h,"fishingrod")
            and not require("wicker_knowledge").Plan(h,"fishingrod") then return end
    end
    return {kind="fish",entity=pond,point=shore,food=true,home=s.home,reason="catch pond fish for a personal meal",tier=3,urgency=80,eta=6,
        distance=math.sqrt(actor:GetDistanceSqToInst(pond))}
end

function Forage.FishReserve(h,s)
    if not reserveAtPond(h) or s.hounds or s.retreat or (s.untilDark or 0)<65 then return end
    local p=h.actor:GetPosition()
    for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,8,{"_inventoryitem"},omit)) do
        if v.prefab=="pondfish" and v.persists and isSource(v) and h:available(v) and h.actor.components.inventory:CanAcceptCount(v,1)>0 then
            return {kind="pickup",entity=v,product=v.prefab,food=true,reserveFish=true,home=s.home,
                reason="pack the landed fish for the night",tier=3,urgency=82}
        end
    end
    local plan=pondMeal(h,s)
    if plan and plan.entity==h.fishedPond then
        plan.reserveFish=true
        plan.reason="catch spare fish before leaving the pond"
        return plan
    end
end

local function fish(h,plan)
    local actor=h.actor
    local pond=plan.entity
    local function needed()
        return pond:IsValid() and pond:HasTag("fishable") and (homeHungry(h,plan.home) or plan.reserveFish and reserveAtPond(h))
    end
    if not needed() then return false end
    local rod=h:held("fishingrod")
    if not rod then
        if (h:counts().fishingrod or 0)>Spend.Hold(h,"fishingrod") and h:fetch("fishingrod",1,needed) then return true end
        return require("wicker_knowledge").Craft(h,"fishingrod",false,needed)
    end
    if plan.point and actor:GetPosition():DistSq(plan.point)>3^2 then
        local from,bank=actor:GetPosition(),plan.point
        local nextPoint=bank
        if not safeLeg(actor,from,bank,false) then
            local route=fieldRoute(actor,from,bank,false)
            if not route or not safeLeg(actor,from,route[1],false) then
                h:failed(pond)
                return false
            end
            nextPoint=route[1]
        end
        return h:walkOut(pond,nextPoint,function() return fishingLight() and needed() and harmless(actor,nextPoint) end)
    end
    h.fishingHandUntil=GetTime()+8
    if not rod.components.equippable:IsEquipped() then return h:inventoryAction(rod,ACTIONS.EQUIP,needed,"EQUIP_POND_ROD") end
    local f=rod.components.fishingrod
    if f:HasCaughtFish() then h.fishedPond=pond;return "continue" end
    if f:IsFishing() then
        local hooked=f:HasHookedFish()
        if hooked then h.fishedPond=pond end
        if not hooked and not f:FishIsBiting() then return "continue" end
        return h:action(pond,ACTIONS.REEL,rod,function() return f:HasHookedFish() or f:FishIsBiting() end,
            function()
                if f:HasCaughtFish() then h.fishedPond=pond;return true end
                return f:HasHookedFish()
            end,hooked and "REEL_POND_FISH" or "HOOK_POND_FISH")
    end
    local cast=h:action(pond,ACTIONS.FISH,rod,function() return needed() and fishingLight() end,
        function() return f:IsFishing() end,"CAST_POND_ROD")
    if not cast then h:failed(pond) end
    return cast
end

Forage.SEARCH_LIMIT=144
Forage.DUSK_MARGIN=45 -- seconds of dusk a search keeps in hand beyond the walk home
function Forage.Observe(h,s,hasLight)
    if s.home then
        -- Not hungry: stock the pantry to the strategy agenda's level, by day
        -- (S2), as a lower-tier chore that yields to the rest.
        -- s.stockRound: only a welcome meal is due (robot/observation).
        local stocking,passing
        if s.need~="hunger" or s.stockRound then stocking,passing=require("wicker_strategy").Stocking(h) end
        local daylight=TheWorld.state.isday or TheWorld.state.isdusk and (s.untilDark or 0)>Forage.DUSK_MARGIN
        if s.need~="hunger" and not (stocking and daylight) then return end
        -- Why a hungry resident has no forage plan, for the plan trace.
        h.forageBlocked=nil
        if s.danger or s.retreat or s.hounds or houndWarning() then
            h.forageBlocked=s.danger and "danger" or s.retreat and "retreat" or "hounds"
            return
        end
        if stocking then
            -- Only a known source can justify a longer trip. With no lead,
            -- reuse the local search and its full return budget.
            local range=Forage.SEARCH_LIMIT
            local away=s.home:Dist(h.actor:GetPosition())+Ex.VIEW>range
            local reach=(passing or away) and Ex.VIEW or 96
            local limit=away and require("wicker_settle").TRIP_RANGE or range
            local plan=source(h,true,false,reach,s,nil,true,nil,limit)
            if not plan and not passing and foodSearchWeather(h.actor) and searchRoom(h,s.full) and not TheWorld:HasTag("cave") then
                local mapped
                plan,mapped=knownPatch(h,s,range,true)
                if not plan and not mapped then plan=explore(h,"search locally for the pantry deficit",s) end
            end
            if plan then
                -- Keep every discretionary trip's outing checks. Only a
                -- visible serving that pays for the round trip can outrank
                -- routine gathering below the pantry reserve.
                plan.tier=2
                if plan.foodRate and h.pantryMemo then
                    local burn=burnRate(h.actor.components.hunger)
                    local reserve=burn*TUNING.TOTAL_DAY_TIME*require("robot/investment").PANTRY_DAYS
                    plan.pantryMeal=plan.foodRate>burn and h.pantryMemo.total<reserve
                elseif not plan.food then plan.urgency=40 end
                plan.reason="stock the pantry: "..tostring(plan.reason)
            end
            return plan
        end
        if h.foodSearchSince and GetTime()-h.foodSearchSince>18 then
            h.foodSearchRange=math.min(Forage.SEARCH_LIMIT,48+16*math.floor((GetTime()-h.foodSearchSince)/18))
        end
        h.foodSearchSince=h.foodSearchSince or GetTime()
        local rod=s.counts and h:held("fishingrod")
        if rod and rod.components.fishingrod:IsFishing() then return pondMeal(h,s) end
        local hungry=h.actor.components.hunger:GetPercent()<Hunger.CRITICAL
        -- Dusk is still daylight: a hungry resident keeps foraging until the
        -- walk home would run into the night (the trip budget checks every
        -- step against s.untilDark). Before, only a starving one did, and
        -- she stood hungry through nearly half of every dusk (E05 trial
        -- 2026-12-18: 700 of 1440 dusk seconds in eight days).
        local lit=TheWorld.state.isday
            or TheWorld.state.isdusk and (s.untilDark or 0)>(hungry and 20 or Forage.DUSK_MARGIN)
        local radius=lit and math.min(Forage.SEARCH_LIMIT,math.max(hungry and 96 or 48,h.foodSearchRange or 0)) or hungry and 28 or 16
        s.forageOptions={}
        local plan=source(h,true,false,radius,s,nil,true,s.forageOptions)
        if plan and (not s.counts or plan.forEgg or plan.distance<=8) then return plan end
        if s.counts then
            local pond=pondMeal(h,s)
            if pond then table.insert(s.forageOptions,pond) end
            if pond and (not plan or pond.distance+10<plan.distance) then return pond end
        end
        if plan then return plan end
        if lit and foodSearchWeather(h.actor) and searchRoom(h,s.full) and not TheWorld:HasTag("cave") then
            local lead=knownPatch(h,s,radius)
            if lead then
                table.insert(s.forageOptions,lead)
                return lead
            end
            if require("wicker_stone_fruit").Openable(h,s.home) then
                h.forageBlocked="stone fruit at home comes first"
                return
            end
            return explore(h,"search for food within walking distance of home",s,s.forageOptions)
        end
        h.forageBlocked=not lit and "no food in the lit range after dark"
            or s.full and "pack full" or "rain"
        return
    end
    local actor=h.actor
    local dark=require("wicker_dark")
    local bright=dark.BrightNightForecast() and (not TheWorld.state.isnight or dark.Moonlit(actor))
    if not bright and TheWorld.state.isnight then bright=dark.Daylight(actor) end
    local meal,materials=needFood(actor),not hasLight and not bright
    if not meal and not materials then return end
    local torch=GetValidRecipe("torch")
    if materials and torch and actor.components.builder:KnowsRecipe(torch) and
            (actor.components.builder:IsBuildBuffered("torch") or actor.components.builder:HasIngredients(torch)) then
        return {kind="craft",distance=0,reason="craft a torch before leaving shelter",urgency=82,tier=3,eta=2}
    end
    s.forageOptions={}
    local plan=source(h,meal,materials,TheWorld.state.isday and 48 or 20,nil,nil,nil,s.forageOptions)
    if plan then return plan end
    if not s.hounds and TheWorld.state.isday and not TheWorld.state.israining and not s.full then
        return explore(h,meal and "search for edible plants" or "search for torch materials",nil,s.forageOptions)
    end
end

function Forage.Work(h,s,plan)
    if not plan then return false end
    if s and s.world and s.forageOptions and #s.forageOptions>0 then
        local status
        plan,status=require("robot/production").Gather(h,s,"forage",s.forageOptions)
        if status=="budget" then return "continue" end
        if not plan then return false end
    end
    if plan.kind=="fish" then return fish(h,plan) end
    if plan.kind=="craft" then return h:craft("torch") end
    if plan.kind=="explore" then
        local pt=plan.point
        local from=h.actor:GetPosition()
        h.searchCells=h.searchCells or {}
        local a=BufferedAction(h.actor,nil,ACTIONS.WALKTO,nil,pt)
        a.wickerStep=plan.patch and "WALK_TO_FOOD_PATCH" or plan.home and "SEARCH_HOME_FOOD" or nil
        a.validfn=function()
            -- From home, dusk counts while the trip budget below still
            -- brings her back before night.
            local lit=TheWorld.state.isday or TheWorld.state.isdusk and plan.home~=nil
            local Say=require("robot/reasons").Say
            if plan.frontier and not canSurvey() then return Say("food_not_needed") end
            if not lit then return Say("not_daylight",{phase=TheWorld.state.phase}) end
            if not harmless(h.actor,pt) then return Say("danger_at_goal",{x=pt.x,z=pt.z}) end
            if not plan.home then return true end
            if h.freeSlots and not searchRoom(h,h:freeSlots()==0) then return Say("pack_full") end
            if not foodSearchWeather(h.actor) then return Say("weather") end
            if not homeHungry(h,plan.home) then return Say("food_not_needed") end
            return homeTrip(h,plan.home,pt,nil,nil,nil,plan.range)~=nil or Say("trip_too_long_or_unsafe",{x=pt.x,z=pt.z})
        end
        if not a.validfn() then return false end
        local function mark()
            if not h.searchCells then return end
            local now=GetTime()
            h.searchCells[cell(pt)]=now
            for key,t in pairs(h.searchCells) do if now-t>150 then h.searchCells[key]=nil end end
        end
        a:AddSuccessAction(function()
            a.wickerEffect=h.actor:GetPosition():DistSq(pt)<=4
            if a.wickerEffect then
                if plan.patch then h.patchVisits[plan.patch]=GetTime() end
                h.searchBearing=plan.bearing
                h.searchCells[cell(from)]=GetTime()
            end
            mark()
        end)
        local function failed()
            if a.wickerCancelled then return end
            local key=plan.patch or plan.frontier
            if key then h.patchRefused[key]=GetTime() end
            mark()
        end
        a:AddFailAction(failed)
        h.submit(a,failed)
        return true
    end
    local v=plan.entity
    local function no(check,values)
        values=values or {}
        values.target,values.wanted=v,plan.product
        return Reasons.Say(check,values)
    end
    local function valid()
        if not v:IsValid() or isSource(v,plan.pantryShort and h.actor or nil)~=plan.product then return no("source_gone") end
        if not harmless(h.actor,plan.pickSide or v:GetPosition()) then return no("danger_at_source") end
        if plan.pickSide and h.actor:GetPosition():DistSq(v:GetPosition())<2^2 and not harmless(h.actor,h.actor:GetPosition()) then
            return no("danger_at_source")
        end
        if plan.torchRefuge and not torchTrip(h,v,plan.torchRefuge) then return no("too_late_to_get_back_to_light") end
        if plan.raid and not require("wicker_raid").AllowsApproach(plan.raid,h.actor:GetPosition(),v:GetPosition()) then return no("raid_area") end
        if plan.home then
            if not homeHungry(h,plan.home) and not (plan.reserveFish and reserveAtPond(h)) then return no("pantry_no_longer_short") end
            local gain=homeYield(h.actor,v,plan.product,plan.kind)
            if plan.nightReserve then
                return nightReserve(h,v) and homeTrip(h,plan.home,v:GetPosition(),plan.product,0)~=nil
                    or no("pantry_no_longer_short")
            end
            -- The fire that will cook it is looked for within 20 of her. Asked again
            -- on the way, 67 out, it was gone: she turned back 30 times from the
            -- same morsel and starved (SV1).
            if gain<=0 and not (plan.forEgg and require("wicker_trade").FoodInput(h,plan.home,v)) and not (plan.roast and v.components.cookable) then return no("no_food_value") end
            if plan.kind~="pickup" and not h:canReceive(plan.product) then return no("pack_full") end
            if plan.nativeHarvest then return urgentHarvest(h,v,plan.product,plan.pickSide)~=nil or no("harvest_not_possible_now") end
            return homeTrip(h,plan.home,v:GetPosition(),plan.product,gain,nil,plan.range)~=nil
                or no("trip_not_possible",{distance=h.actor:GetPosition():Dist(v:GetPosition())})
        end
        return plan.material and lacks(h.actor,plan.product) or plan.food and needFood(h.actor) or no("supply_no_longer_needed")
    end
    if plan.pickSide then
        local actor=h.actor
        local from,edge=actor:GetPosition(),plan.pickSide
        if from:DistSq(edge)>.6^2 then
            local nextPoint=edge
            if not safeLeg(actor,from,edge,false) then
                local path=fieldRoute(actor,from,edge,false)
                nextPoint=path and path[1]
            end
            return nextPoint and h:walkOut(v,nextPoint,function()
                return valid() and safeLeg(actor,actor:GetPosition(),nextPoint,false)
            end) or false
        end
    elseif (plan.raid or plan.home and not plan.nativeHarvest) and v:IsValid() then
        local actor=h.actor
        local from,to=actor:GetPosition(),v:GetPosition()
        local d=from:Dist(to)
        local night=TheWorld:HasTag("cave") or TheWorld.state.isnight and not require("wicker_dark").Moonlit(actor)
        if night and d<=28 and actor.components.hunger:GetPercent()<Hunger.CRITICAL and homeYield(actor,v,plan.product,plan.kind)>0 then
            local _,toDawn=require("wicker_light_budget").NightWindow()
            if require("wicker_dark").WornLightSeconds(actor)>=math.max((plan.roundTrip or 0)+10,toDawn+5) then night=false end
        end
        if d>3 then
            local reach=plan.kind=="harvest" and 2 or 1
            local edge=to+(from-to)*(reach/d)
            if not safeLeg(actor,from,edge,night) then
                local path=fieldRoute(actor,from,edge,night)
                if not path then return false end
                return h:walkOut(v,path[1],function() return valid() and safeLeg(actor,actor:GetPosition(),path[1],night)
                    and (not plan.raid or require("wicker_raid").AllowsApproach(plan.raid,actor:GetPosition(),path[1])) end)
            end
        end
    end
    if plan.kind=="pickup" then return h:pickup(v,valid) end
    local _,before=h.actor.components.inventory:Has(plan.product,1)
    local pos=v:GetPosition()
    local function groundCount()
        local count=0
        for _,drop in ipairs(TheSim:FindEntities(pos.x,0,pos.z,4,{"_inventoryitem"},omit)) do
            if drop.prefab==plan.product and not drop.components.inventoryitem.owner then
                count=count+(drop.components.stackable and drop.components.stackable:StackSize() or 1)
            end
        end
        return count
    end
    local onGround=groundCount()
    return h:action(v,plan.kind=="harvest" and ACTIONS.HARVEST or ACTIONS.PICK,nil,valid,function()
        local _,after=h.actor.components.inventory:Has(plan.product,1)
        return after>before or groundCount()>onGround
    end)
end

return Forage
