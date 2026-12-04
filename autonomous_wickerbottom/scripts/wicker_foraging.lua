local Nav=require("wicker_land_navigation")
-- Field supplies before settlement and personal food when the pantry cannot feed the player.
local Forage = {}
local omit={"INLIMBO","NOCLICK","FX","fire","burnt","outofreach"}
local function safeProduce(product)
    local v=VEGGIES and VEGGIES[product]
    return v and v.hunger>0 and v.health>=0 and (v.sanity or 0)>=0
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

local function isSource(v)
    if v.components.inventoryitem and not v.components.inventoryitem.owner and not v:IsInLimbo() then return v.prefab,"pickup" end
    local pick=v.components.pickable
    if pick and pick:CanBePicked() and pick.caninteractwith then return pick.product,"pick" end
end

local hearths={firepit=true,campfire=true,coldfirepit=true,coldfire=true}
local function harmless(actor,p)
    if not TheWorld.Map:IsAboveGroundAtPoint(p:Get()) or TheWorld.Map:IsPointNearHole(p) then return false end
    for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,8,nil,{"INLIMBO","FX"},{"hostile","fire","tentacle"})) do
        if v~=actor and (v:HasTag("fire") and not hearths[v.prefab] or v.components.combat
            and not (v.components.health and v.components.health:IsDead())
            and not actor.components.combat:IsAlly(v)) then
            return false
        end
    end
    return true
end
Forage.SafePoint=harmless
Forage.SafeAt=harmless

local function needFood(actor)
    -- Carry enough safe food for at least a third of a day and a short detour.
    return packedFood(actor)<math.min(actor.components.hunger.max*.4,
        actor.components.hunger.hungerrate*TUNING.TOTAL_DAY_TIME/3+6)
end

local function houndWarning()
    local pack=TheWorld.components.hounded
    return pack and (pack:GetWarning() or pack:GetAttacking())
end

-- The home point is at the centre of a solid firepit. Budget and check the
-- walk back to its usable edge from the food, including hazards on that leg.
local function safeLeg(actor,from,to,night)
    if not Nav.Leg(actor,from,to,true) then return false end
    local delta=to-from
    local steps=math.max(1,math.ceil(from:Dist(to)/(night and 1.5 or 5)))
    for i=1,steps do
        local p=from+delta*(i/steps)
        if not harmless(actor,p) or night and TheSim:GetLightAtPoint(p.x,0,p.z,.09)<.09 then return false end
    end
    return true
end

local function tripDistance(actor,from,to,night)
    if safeLeg(actor,from,to,night) then return from:Dist(to) end
    local coastal=Nav.Itinerary(actor,from,to)
    if not coastal then return end
    local total=0
    for _,point in ipairs(coastal) do
        if not safeLeg(actor,from,point,night) then return end
        total=total+from:Dist(point)
        from=point
    end
    return total
end

local function homeTrip(h,home,q,product,gain,s)
    local actor=h.actor
    local p=actor:GetPosition()
    local outward,back=p:Dist(q),home:Dist(q)
    if back>48 or houndWarning() then return end
    local night=TheWorld.state.isnight or TheWorld:HasTag("cave")
    local speed=math.max(.1,actor.components.locomotor:GetRunSpeed())
    if not harmless(actor,q) then return end
    local approach=not product and q or outward>1 and q+(p-q)*(1/outward) or p
    local homeEdge=back>2 and home+(q-home)*(2/back) or approach
    local outLength=tripDistance(actor,p,approach,night)
    local backLength=outLength and tripDistance(actor,approach,homeEdge,night)
    if not backLength then return end
    outward,back=math.max(outward,outLength),math.max(back,backLength)
    local arrival=outward/speed+3 -- approach, pick up or pluck, then eat
    local roundTrip=arrival+back/speed+4
    if night then
        if not product or outward>4 or back>8 or not actor:IsInLight() then return end
    else
        local untilDark=s and s.untilDark or require("wicker_survival").NightWindow()
        if roundTrip+3>untilDark then return end
    end
    local hunger=actor.components.hunger
    local rate=math.max(.001,hunger.hungerrate*hunger.burnrate*hunger.burnratemodifiers:Get())
    local foodSeconds=hunger.current/rate
    if foodSeconds<roundTrip then
        -- Only a visible, immediately edible serving may pay for the return.
        -- Blind searching must leave enough hunger to make it home unaided.
        if not gain or gain<=0 or foodSeconds+gain/rate<roundTrip then return end
        local keep=h:reserved(product)
        if keep>0 and (h:counts()[product] or 0)<keep then return end
        if foodSeconds+actor.components.health.currenthealth/math.max(.001,hunger.hurtrate)<=arrival+1 then return end
    end
    return roundTrip
end

function Forage.SupplyTrip(h,to,product)
    return homeTrip(h,h.materialHome,to,product)
end

local function homeYield(actor,v,product,kind)
    if kind=="pickup" then
        return edible(actor,v) and v.components.edible:GetHunger(actor)*actor.components.eater.hungerabsorption or 0
    end
    return safeProduce(product) and VEGGIES[product].hunger*actor.components.eater.hungerabsorption or 0
end

local function homeHungry(h,home)
    local current
    if h.currentHome then current=h.currentHome()
    else current=TheWorld.components.wicker_hearth:GetHome() end
    return current and current:DistSq(home)<.25 and require("wicker_meals").NeedsFood(h.actor)=="hunger"
        and not houndWarning()
end

local function source(h,food,materials,radius,s)
    local actor=h.actor
    local pos=actor:GetPosition()
    local best,bestScore
    local missing,room={},{}
    local recipe=materials and GetValidRecipe("torch")
    for _,ing in ipairs(recipe and recipe.ingredients or {}) do missing[ing.type]=lacks(actor,ing.type) end
    for _,v in ipairs(TheSim:FindEntities(pos.x,0,pos.z,radius,nil,omit,{"_inventoryitem","pickable"})) do
        local item,action=isSource(v)
        local light=missing[item]
        local meal=item and food and (action=="pickup" and edible(actor,v) or action=="pick" and safeProduce(item))
        if item and food and not meal and action=="pickup" and v.components.cookable then
            meal=require("wicker_roasting").CanGather(h,v)
        end
        if s and meal and action=="pick" and room[item]==nil then room[item]=h:canReceive(item) end
        if (light or meal) and h:available(v) and (action~="pickup" or actor.components.inventory:CanAcceptCount(v,1)>0)
            and room[item]~=false and harmless(actor,v:GetPosition()) then
            local dist=math.sqrt(actor:GetDistanceSqToInst(v))
            local score=(meal and actor.components.hunger:GetPercent()<.42 and 15 or 0)
                +(light and (TheWorld.state.isdusk or TheWorld.state.isnight) and 24 or 0)-dist
            if not bestScore or score>bestScore or score==bestScore and v.GUID<best.entity.GUID then
                local budget=s and homeTrip(h,s.home,v:GetPosition(),item,homeYield(actor,v,item,action),s)
                if not s or budget then
                    bestScore=score
                    best={kind=action,entity=v,product=item,food=meal,material=light,distance=dist,
                        home=s and s.home,roundTrip=budget,
                        reason=light and "collect "..item.." for a torch" or s and "gather food near home" or "collect a safe travel ration",
                        urgency=light and 81 or 78,tier=3,eta=2}
                end
            end
        end
    end
    return best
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

local function cell(pt) return math.floor(pt.x/12).."/"..math.floor(pt.z/12) end

local function explore(h,reason,s)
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
    for _,choice in ipairs(choices) do
        local q=choice.q
        local budget=s and homeTrip(h,s.home,q,nil,nil,s)
        if budget or not s and harmless(actor,q) and Nav.Leg(actor,p,q,true) then
            return {kind="explore",point=q,bearing=choice.angle,distance=16,reason=reason,urgency=49,tier=3,eta=1,
                home=s and s.home,roundTrip=budget}
        end
    end
end

function Forage.Observe(h,s,hasLight)
    if s.home then
        if s.need~="hunger" or s.danger or s.retreat or s.hounds or houndWarning() then return end
        local plan=source(h,true,false,TheWorld.state.isday and 48 or 16,s)
        if plan then return plan end
        if TheWorld.state.isday and not TheWorld.state.israining and not s.full and not TheWorld:HasTag("cave") then
            return explore(h,"search for food within walking distance of home",s)
        end
        return
    end
    local actor=h.actor
    local meal,materials=needFood(actor),not hasLight
    if not meal and not materials then return end
    local torch=GetValidRecipe("torch")
    if materials and torch and actor.components.builder:KnowsRecipe(torch) and
            (actor.components.builder:IsBuildBuffered("torch") or actor.components.builder:HasIngredients(torch)) then
        return {kind="craft",distance=0,reason="craft a torch before leaving shelter",urgency=82,tier=3,eta=2}
    end
    local plan=source(h,meal,materials,TheWorld.state.isday and 48 or 20)
    if plan then return plan end
    if not s.hounds and TheWorld.state.isday and not TheWorld.state.israining and not s.full then
        return explore(h,meal and "search for edible plants" or "search for torch materials")
    end
end

function Forage.Work(h,s,plan)
    if not plan then return false end
    if plan.kind=="craft" then return h:craft("torch") end
    if plan.kind=="explore" then
        local pt=plan.point
        local from=h.actor:GetPosition()
        h.searchCells=h.searchCells or {}
        local a=BufferedAction(h.actor,nil,ACTIONS.WALKTO,nil,pt)
        a.wickerStep=plan.home and "SEARCH_HOME_FOOD" or nil
        a.validfn=function()
            if not TheWorld.state.isday or not harmless(h.actor,pt) then return false end
            return not plan.home or not TheWorld.state.israining and homeHungry(h,plan.home) and homeTrip(h,plan.home,pt)~=nil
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
                h.searchBearing=plan.bearing
                h.searchCells[cell(from)]=GetTime()
            end
            mark()
        end)
        local function failed() if not a.wickerCancelled then mark() end end
        a:AddFailAction(failed)
        h.submit(a,failed)
        return true
    end
    local v=plan.entity
    local function valid()
        if not v:IsValid() or isSource(v)~=plan.product or not harmless(h.actor,v:GetPosition()) then return false end
        if plan.home then
            if not homeHungry(h,plan.home) then return false end
            local gain=homeYield(h.actor,v,plan.product,plan.kind)
            if gain<=0 and (plan.kind~="pickup" or not v.components.cookable or not require("wicker_roasting").CanGather(h,v)) then return false end
            if plan.kind=="pick" and not h:canReceive(plan.product) then return false end
            return homeTrip(h,plan.home,v:GetPosition(),plan.product,gain)~=nil
        end
        return plan.material and lacks(h.actor,plan.product) or plan.food and needFood(h.actor)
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
    return h:action(v,ACTIONS.PICK,nil,valid,function()
        local _,after=h.actor.components.inventory:Has(plan.product,1)
        return after>before or groundCount()>onGround
    end)
end

return Forage
