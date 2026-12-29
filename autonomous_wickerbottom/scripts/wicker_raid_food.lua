-- E05. A giant can stay at the hearth for days: once it falls asleep with
-- no player near, it neither wrecks the base nor leaves. While she waits it
-- out at the retreat she lives off the land there: pick nearby food or take
-- food lying on the ground, by the same safe-route rules as raid supplies.
-- Eating it is Meals.EatCarriedInDanger's job on the next tick.
local Hunger=require("robot/homeostasis").Hunger
local Field=require("wicker_field_safety")
local Food={}

-- Pickable products she eats raw or roasts; cactus and other harmful
-- products stay out, as do seeds kept for planting (wicker_ingredients). So does
-- stone fruit: it feeds nobody until it is mined. She picked five bushes in the
-- last half minute before a Deerclops, and it landed on the home (SV1).
Food.PICKED={berries=true,berries_juicy=true,carrot=true,red_cap=true,green_cap=true,blue_cap=true,
    cave_banana=true,kelp=true,succulent_picked=false,wormlight_lesser=true,
    lightbulb=true,cutlichen=true,foliage=true,petals=false}
local RADIUS=30
local exclude={"INLIMBO","FX","NOCLICK","fire","burnt","smolder"}

local function carriesFood(h)
    local inv=h.actor.components.inventory
    return #inv:FindItems(function(v)
        local e=v.components.edible
        return e and e:GetHunger(h.actor)>0 and require("wicker_meals").EmergencyFood(h.actor,v,false)
    end)>0
end

function Food.Wanted(h)
    local a=h.actor
    return a.components.hunger:GetPercent()<Hunger.LOW and not carriesFood(h)
end

function Food.Candidate(h,raid,v)
    local a=h.actor
    if not v:IsValid() or v:IsInLimbo() or not h:available(v) then return end
    local c=v.components
    local kind
    if c.pickable and c.pickable.caninteractwith and c.pickable:CanBePicked() and Food.PICKED[c.pickable.product] then
        kind="pick"
    elseif c.inventoryitem and not c.inventoryitem.owner and c.edible and c.edible:GetHunger(a)>0
        and require("wicker_meals").EmergencyFood(a,v,false) then
        kind="pickup"
    else return end
    local from,to=a:GetPosition(),v:GetPosition()
    if from:DistSq(to)>RADIUS^2 then return end
    local route=require("wicker_raid")
    if raid and not route.AllowsApproach(raid,from,to) then return end
    if TheWorld.state.isnight then return end
    local steps=math.max(1,math.ceil(from:Dist(to)/3))
    for i=1,steps do if not Field.SafePoint(a,from+(to-from)*(i/steps)) then return end end
    local product=kind=="pick" and c.pickable.product or v.prefab
    if not h:canReceive(product) then return nil,product end
    return kind,product
end

function Food.Work(h,raid)
    if not Food.Wanted(h) then return false end
    local a=h.actor
    if raid and raid.warning and raid.deadline and raid.home then
        local state=TheWorld.state
        local left=raid.deadline-(state.cycles+state.time)*TUNING.TOTAL_DAY_TIME
        if left<require("wicker_raid").StagingDistance(raid.center or raid.home)/6+15 then return false end
    end
    local p=a:GetPosition()
    local best,kind,score,product,needsRoom
    for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,RADIUS,nil,exclude,{"pickable","_inventoryitem"})) do
        local k,name=Food.Candidate(h,raid,v)
        if k then
            local d=p:DistSq(v:GetPosition())
            if not score or d<score then best,kind,score,product=v,k,d,name end
        elseif name then needsRoom=true end
    end
    -- Prefer a product that still stacks. Only clear a slot for safe food
    -- inside the staging window, then reselect after the native drop.
    if not best then return needsRoom and require("wicker_meals").MakeRoom(h) or false end
    local function needed()
        if not Food.Wanted(h) then return false end
        local k,name=Food.Candidate(h,raid,best)
        return k==kind and name==product
    end
    if kind=="pickup" then return h:pickup(best,needed,nil,"GATHER_RAID_FOOD") end
    local inv=a.components.inventory
    local inventory=require("wicker_inventory")
    local before=inventory.PackedCount(inv,product)
    return h:action(best,ACTIONS.PICK,nil,needed,function()
        return inventory.PackedCount(inv,product)>before
    end,"PICK_RAID_FOOD")
end

return Food
