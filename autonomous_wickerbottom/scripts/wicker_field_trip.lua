local Field=require("wicker_field_safety")
local Hunger=require("robot/homeostasis").Hunger
local harmless,safeLeg,fieldRoute=Field.SafePoint,Field.SafeLeg,Field.FieldRoute
local Forage={SafeAt=harmless}
local function houndWarning()
    local pack=TheWorld.components.hounded
    return pack and (pack:GetWarning() or pack:GetAttacking())
end

local function tripDistance(actor,from,to,night)
    if safeLeg(actor,from,to,night) then return from:Dist(to) end
    local coastal=fieldRoute(actor,from,to,night)
    if not coastal then return end
    local total=0
    for _,point in ipairs(coastal) do
        if not safeLeg(actor,from,point,night) then return end
        total=total+from:Dist(point)
        from=point
    end
    return total
end

local function homeTrip(h,home,q,product,gain,s,range)
    local actor=h.actor
    local p=actor:GetPosition()
    local outward,back=p:Dist(q),home:Dist(q)
    local night=TheWorld:HasTag("cave") or TheWorld.state.isnight and not require("wicker_dark").Moonlit(actor)
    local lamp=night and gain and gain>0 and outward<=28 and actor.components.hunger:GetPercent()<Hunger.CRITICAL
        and require("wicker_dark").WornLightSeconds(actor) or 0
    -- When stranded and running out of food, budget a real serving against
    -- the walk to it and back to the current safe ground.
    local fieldMeal=gain and gain>0 and product~="fish" and product~="monstermeat" and product~="cookedmonstermeat"
        and actor.components.hunger:GetPercent()<Hunger.CRITICAL and outward<=96 and
        (p:DistSq(home)>60^2 or lamp>0 or actor.components.hunger:GetPercent()<.18 and outward<=48)
    local knownPond=h.fishedPond
    local limit=math.max(h.foodSearchRange or 48,range or 0)
    if knownPond and knownPond:IsValid() and knownPond:GetPosition():DistSq(q)<=9^2 then
        limit=math.max(limit,home:Dist(knownPond:GetPosition())+10)
    end
    -- The second result names the refusal for the plan trace.
    if houndWarning() then return nil,"hound warning" end
    if not fieldMeal and back>limit then return nil,"beyond the search range" end
    local speed=math.max(.1,actor.components.locomotor:GetRunSpeed())
    local clear,what=harmless(actor,q)
    if not clear then return nil,"threat near the point"..(what and ": "..what or "") end
    local reach=product and (product=="green_cap" or product=="blue_cap") and 2 or 1
    local approach=not product and q or outward>reach and q+(p-q)*(reach/outward) or p
    local refuge=h.nightHearth
    local destination=fieldMeal and p or refuge and refuge:IsValid() and refuge:GetPosition() or home
    local homeDistance=back
    back=q:Dist(destination)
    if not product and refuge and back>80 and (require("wicker_light_budget").LightSupply(actor) or math.huge)<16 then return nil,"no light to carry" end
    local edge=back>2 and destination+(q-destination)*(1.6/back) or approach
    local needsLitGround=night and lamp<=0
    local outLength=tripDistance(actor,p,approach,needsLitGround)
    local backLength=outLength and tripDistance(actor,approach,edge,needsLitGround)
    if not backLength then return nil,"no clear way there and back" end
    outward,back=math.max(outward,outLength),math.max(back,backLength)
    local arrival=outward/speed+3
    local roundTrip=arrival+back/speed+(refuge and 14 or 4)
    if night then
        if not product or not actor:IsInLight() then return end
        if outward>4 or math.min(homeDistance,back)>8 then
            local _,toDawn=require("wicker_light_budget").NightWindow()
            if lamp<math.max(roundTrip+10,toDawn+5) then return end
        end
    else
        local untilDark=s and s.untilDark or require("wicker_light_budget").NightWindow()
        if roundTrip+3>untilDark then return nil,"not enough daylight" end
        local temp=actor.components.temperature
        if refuge and TheWorld.state.issummer and temp and temp.rate>0 and temp.delta>0
            and temp:GetCurrent()>=52 and temp:GetCurrent()+temp.delta>=temp.overheattemp then
            local safeSeconds=(temp.overheattemp-temp:GetCurrent())/temp.rate
            if arrival+back/speed+5>=safeSeconds then return nil,"too hot for the walk" end
        end
    end
    local hunger=actor.components.hunger
    local rate=math.max(.001,hunger.hungerrate*hunger.burnrate*hunger.burnratemodifiers:Get())
    local foodSeconds=hunger.current/rate
    if foodSeconds<roundTrip then
        -- Only a visible, immediately edible serving may pay for the return.
        -- Blind searching must leave enough hunger to make it home unaided.
        if not gain or gain<=0 or foodSeconds+gain/rate<roundTrip then return nil,"hunger will not last the trip" end
        local keep=h:reserved(product)
        if keep>0 and (h:counts()[product] or 0)<keep then return end
        if foodSeconds+actor.components.health.currenthealth/math.max(.001,hunger.hurtrate)<=arrival+1 then return end
    end
    return roundTrip
end

function Forage.SupplyTrip(h,to,product)
    return homeTrip(h,h.materialHome,to,product)
end

Forage.Distance,Forage.Home,Forage.HoundWarning=tripDistance,homeTrip,houndWarning
return Forage
