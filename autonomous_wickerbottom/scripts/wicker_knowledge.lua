local Reasons=require("robot/reasons")
local Spend=require("robot/resource_spend")
-- Query the live server registries and collections; never spawn sample items.
local Knowledge = {}
local Fabrication=require("robot/fabrication")
local Permission=require("wicker_craft_permission")
local Recovery=require("wicker_recovery")
local Materials=require("wicker_material_index")
Knowledge.Products=require("wicker_yields").Describe

function Knowledge.Recipes(product)
    local result = {}
    for name, data in pairs(AllRecipes) do
        if (not product or data.product == product) and GetValidRecipe(name) then
            result[#result+1] = data
        end
    end
    table.sort(result, function(a,b) return a.name < b.name end)
    return result
end

function Knowledge.CookingRecipes(cooker)
    return require("cooking").recipes[cooker]
end

-- A target means a scene/use/equipped action. A point means an action at
-- that position (optionally under the target). Neither means an inventory action.
function Knowledge.Actions(actor, item, target, point)
    local picker = actor.components.playeractionpicker
    local result, seen = {}, {}
    if not picker or item and not item:IsValid() or target and not target:IsValid() then return result end
    local equipped = item and item.components.equippable and
        actor.components.inventory:GetEquippedItem(item.components.equippable.equipslot) == item
    local function collect(list)
        for _, action in ipairs(list) do
            if not seen[action.action] and action:IsValid() then
                result[#result+1], seen[action.action] = action, true
            end
        end
    end
    for _, right in ipairs({false, true}) do
        if point then
            if item then collect(picker:GetPointActions(point, item, right, target)) end
        elseif target then
            if item then
                if equipped then collect(picker:GetEquippedItemActions(target, item, right)) end
                collect(picker:GetUseItemActions(target, item, right))
            else
                collect(picker:GetSceneActions(target, right))
            end
        elseif item then
            collect(picker:GetInventoryActions(item, right))
        end
    end
    return result
end

-- Forecast the ordinary DoToolWork / FiniteUses paths. Several modded
-- hooks (and the native lunar crystal recoil callback) mutate the world, so
-- observations never invoke effect callbacks. The actual hit still runs them.
local function toolStats(actor,item,action,target)
    if not item or not item:IsValid() then return end
    local c=item.components
    local tool,eq,f=c.tool,c.equippable,c.finiteuses
    if not tool or not tool:CanDoAction(action) or not eq or eq:IsRestricted(actor)
        or c.inventoryitem and c.inventoryitem.islockedinslot or item:HasTag("usesdepleted") then return end
    local left=f and f:GetUses() or math.huge
    if left<=0 then return end
    local work=target and target.components.workable
    if target and (not target:IsValid() or not work or not work:CanBeWorked() or work:GetWorkAction()~=action) then return end
    if work and work.tough and not actor:HasTag("toughworker") and not tool:CanDoToughWork() then return end
    local power=work and tool:GetEffectiveness(action) or 1
    local multiplier=actor.components.workmultiplier
    if multiplier then power=power*multiplier:GetMultiplier(action) end
    if power<=0 then return end
    local needed=work and work:GetWorkLeft() or 1
    -- WorkedBy_Internal finishes a remaining unit (or less) in one hit.
    local hits=math.ceil(math.max(0,needed-1)/power)
    if needed-hits*power>=.01 then hits=hits+1 end
    hits=math.max(1,hits)
    local cost=f and f.consumption[action] or 0
    local efficient=actor.components.efficientuser
    if efficient then cost=cost*(efficient:GetMultiplier(action) or 1) end
    -- Native tools with a fraction of a use left still deliver the last hit.
    local remaining=cost>0 and math.ceil(left/cost) or math.huge
    local special=c.fueled or c.hunger or f and f.modifyuseconsumption
    local total=f and f.total or 1
    return {remaining=remaining,finish=remaining>=hits,loss=hits*cost/math.max(total,1),hits=hits,
        fraction=f and f:GetPercent() or 1,special=special~=nil and special~=false}
end

Knowledge.ToolStats=toolStats

-- Better tools first among those she carries: brightshade and thulecite,
-- then gold, then flint.
local TIER={multitool_axe_pickaxe=3,pickaxe_lunarplant=3,shovel_lunarplant=3,
    goldenaxe=2,goldenpickaxe=2,goldenshovel=2,golden_farm_hoe=2,goldenpitchfork=2}
Knowledge.ToolTier=function(item) return TIER[item.prefab] or 1 end

local function preferable(a,b)
    if not b then return true end
    if a.finish~=b.finish then return a.finish end
    if a.held~=b.held then return a.held end
    local ta,tb=TIER[a.item.prefab] or 1,TIER[b.item.prefab] or 1
    if ta~=tb then return ta>tb end
    if a.ground~=b.ground then return a.ground end
    if a.special~=b.special then return not a.special end
    if math.abs(a.loss-b.loss)>.000001 then return a.loss<b.loss end
    if a.hits~=b.hits then return a.hits<b.hits end
    if a.fraction~=b.fraction then return a.fraction<b.fraction end
    if a.inHand~=b.inHand then return a.inHand end
    if a.distance~=b.distance then return a.distance<b.distance end
    return a.item.GUID<b.item.GUID
end

function Knowledge.ToolUsable(house,item,action,target)
    local stats=toolStats(house.actor,item,action,target)
    if not stats then return false end
    local remaining,keep=Spend.ToolBudget(house,item,stats)
    if remaining<=0 then return false end
    if keep<=0 then return true end
    local n=0
    local function count(v)
        if v.prefab==item.prefab and not v:HasTag("usesdepleted") then n=n+1 end
    end
    house:eachStock(count,true)
    for _,v in pairs(house.actor.components.inventory.equipslots) do count(v) end
    if not item.components.inventoryitem.owner then n=n+1 end
    return n>keep
end

function Knowledge.FindTool(house,action,target)
    local actor=house.actor
    local inv=actor.components.inventory
    local hand=inv:GetEquippedItem(EQUIPSLOTS.HANDS)
    local best,blocked
    local tools=house.context and house.context.world and {}
    local function consider(item,held,ground)
        local candidate=toolStats(actor,item,action,target)
        if not candidate or not house:available(item) then return end
        if Spend.Hold(house,item.prefab)>0 and not Knowledge.ToolUsable(house,item,action,target) then return end
        if not held and inv:CanAcceptCount(item,1)<=0 then blocked=blocked or item; return end
        candidate.item,candidate.held,candidate.inHand,candidate.ground=item,held,item==hand,ground==true
        local owner=item.components.inventoryitem.owner
        local location=not held and (owner or item)
        candidate.distance=location and actor:GetDistanceSqToInst(location) or 0
        if tools then
            local steps={}
            if not held then steps[#steps+1]={action=ground and "PICKUP" or "FETCH",name=item.prefab,entity=location} end
            if item~=hand then steps[#steps+1]={action="EQUIP",name=item.prefab} end
            steps[#steps+1]={action=action.id or "WORK",name=item.prefab,seconds=candidate.hits}
            tools[#tools+1]={kind="tool",id=tostring(item.GUID),tool=candidate,steps=steps,
                penalty=(candidate.finish and 0 or 35)+candidate.loss+(3-Knowledge.ToolTier(item))*2}
        end
        if preferable(candidate,best) then best=candidate end
    end
    if hand then consider(hand,true) end
    house:eachStock(consider,true)
    if house.materialSources and (tools or not (best and best.held and best.finish)) then
        Materials.EachGroundTool(house,action,function(v) consider(v,false,true) end)
    end
    if tools and #tools>1 then
        local selected=require("robot/methods").Select(house,house.context,"tool_"..(action.id or "work"),tools,nil,false)
        best=selected and selected.tool
    end
    if best then
        local ground=best.ground and {kind="material_pickup",prefab=best.item.prefab,entity=best.item}
        return best.item,best.held,ground
    end
    return nil,nil,nil,blocked
end

local function copy(t)
    local b = {}
    for k,v in pairs(t) do b[k] = v end
    return b
end

local function eligible(item) return not item:HasTag("nocrafting") end

local Perception=require("robot/perception")
local Account=require("robot/resource_account")
local function stockNow(house)
    return Account.Live(house,eligible)
end
-- One bill-of-materials pass can plan dozens of recipes. Share one stock
-- reading per frame and stock version; each planner gets its own copies.
-- Reservations change without stock events, so they are applied live.
local priority=Spend.Priority

local function stock(house,product,request)
    local raw,carried=Perception.Memo("craft_stock",house,function() return stockNow(house) end)
    local bypass=request and request.override or not request and priority(house)
    local debit=request and request.debit
    local facts=house.resourcePlanFacts
    local ticket=debit and debit.ticket
    -- A read-only feasibility probe can still see the current job. Only
    -- the exact submitted action can revalidate a pending charge.
    if not request and not house.context and facts and facts.pending and facts.pending.name==product then
        ticket=facts.pending
    end
    local keep=facts and require("robot/resource_plan").ProtectedFor(
        facts,product,ticket,bypass,request and request.worker or house.resourceWorker)
    return Account.Net(raw,carried,function(name) return house:reserved(name)+(keep and keep[name] or 0) end)
end

-- A station contributes bonuses exactly in the BONUS_TECH disciplines.
-- Other disciplines (for example a station-specific currency) are not boosted.
local function treesAt(builder, machine)
    local tree = copy(machine.components.prototyper.trees)
    local definitions = require("techtree")
    for _, kind in ipairs(definitions.BONUS_TECH) do
        local key = string.lower(kind)
        tree[kind] = (tree[kind] or 0) + (builder[definitions.AVAILABLE_TECH_BONUS[kind] or key.."_bonus"] or 0)
            + (builder[definitions.AVAILABLE_TECH_TEMPBONUS[kind] or key.."_tempbonus"] or 0)
    end
    return tree
end

local function stationGrants(station, recipe)
    local maker = station and station.components.craftingstation
    return maker and maker:KnowsRecipe(recipe.name) and (maker:GetRecipeCraftingLimit(recipe.name) or 1)>0
end

local function materialsAt(recipe, trees)
    for _,v in ipairs(recipe.tech_ingredients) do
        if not IsTechIngredient(v.type) or v.type:sub(-9) ~= "_material"
            or (trees[v.type:sub(1,-10):upper()] or 0) < v.amount then return false end
    end
    return true
end

local function recipeSkin(actor, recipe)
    if recipe.unlocks_from_skin and actor.userid and actor.userid ~= "" then
        for _,skin in ipairs(PREFAB_SKINS[recipe.product] or {}) do
            if ValidateRecipeSkinRequest(actor.userid, recipe.product, skin) then return skin end
        end
    end
end

local function access(house, recipe, placement,stations)
    local builder = house.actor.components.builder
    -- Spellbooks are made only for a Guide craft order, never as a side step.
    if recipe.product and recipe.product:sub(1,5)=="book_" and require("wicker_book_catalog").Rules[recipe.product]
        and not require("wicker_book_order").Allows(recipe.product) then return false end
    if recipe.placer and recipe~=placement or not builder:CanLearn(recipe.name) then return false end
    if recipe.getlimitedrecipecount and recipe:getlimitedrecipecount(house.actor) <= 0 then return false end
    if recipe.unlocks_from_skin and not recipeSkin(house.actor, recipe) then return false end
    local known = builder:KnowsRecipe(recipe)
    local current = builder.current_prototyper
    if (known or CanPrototypeRecipe(recipe.level, builder.accessible_tech_trees))
        and (not recipe.manufactured or current and current:IsValid() and current.components.prototyper and (stationGrants(current, recipe)
            or CanPrototypeRecipe(recipe.level, current.components.prototyper.trees)))
        and materialsAt(recipe, builder.accessible_tech_trees)
        and builder.station_recipes[recipe.name] ~= 0 then return true end
    for _,station in ipairs(house.nearby or {}) do
        local proto = station:IsValid() and station.components.prototyper
        if proto and station ~= current and house:available(station) and station:HasTag("prototyper")
            and not station:HasOneOfTags(builder.exclude_tags)
            and (not proto.restrictedtag or house.actor:HasTag(proto.restrictedtag))
            and (not proto.overridecanuseprototyper or proto:CanUsePrototyper(house.actor)) then
            local trees = treesAt(builder, station)
            local granted = stationGrants(station, recipe)
            if (known or granted or CanPrototypeRecipe(recipe.level, trees))
                and (not recipe.manufactured or granted or CanPrototypeRecipe(recipe.level, proto.trees))
                and materialsAt(recipe, trees) then
                if not stations then return true,station end
                stations[#stations+1]=station
            end
        end
    end
    if stations and stations[1] then return true,stations[1] end
    return false
end

-- Product aliases added by mods and alternate vanilla recipes share an index
-- only within the current simulation tick. Event/game-mode validity is checked
-- when an entry is used.
local index, indexTime, registry
local function alternatives(product)
    -- Recipes only change when mods load or a recipe is unlocked by name.
    -- Rebuild the product index once a minute instead of on every frame.
    local now = GetTime()
    if not indexTime or now-indexTime>60 or now<indexTime or AllRecipes ~= registry then
        index, indexTime, registry = {}, now, AllRecipes
        for name,r in pairs(AllRecipes) do
            if r.product and r.product ~= name then
                local names = index[r.product] or {}
                index[r.product] = names
                names[#names+1] = name
            end
        end
        for _, names in pairs(index) do table.sort(names) end
    end
    local result = {}
    local literal = GetValidRecipe(product)
    if literal and literal.product == product then result[1] = literal end
    for _,name in ipairs(index[product] or {}) do
        local r = GetValidRecipe(name)
        if r then result[#result+1] = r end
    end
    return result
end

-- The rolling forecast may compare alternatives, never add their costs.
-- Execution still resolves the complete bill and station access below.
function Knowledge.Candidates(product)
    return alternatives(product)
end

-- Plan the complete bill of materials before suggesting the first action.
-- Each recipe branch owns a ledger so a rejected alternative consumes nothing.
local function resolve(house, recipe, runs, state, path, done, placement)
    if Permission.Blocked(house,recipe) then return nil,"craft_not_allowed:"..recipe.name end
    if path[recipe.product] then return nil, "recipe_cycle:"..recipe.product end
    local stations=state.bill and {}
    local allowed, station = access(house, recipe, placement,stations)
    if not allowed then return nil, "recipe_unavailable:"..recipe.name end
    local actor, builder = house.actor, house.actor.components.builder
    local start = {left=copy(state.left), carried=state.carried, character=copy(state.character), first=state.first,bill=state.bill and copy(state.bill)}
    path = copy(path)
    path[recipe.product] = true
    for _,ing in ipairs(recipe.character_ingredients) do
        local cost = (start.character[ing.type] or 0) + runs*ing.amount
        if not builder:HasCharacterIngredient({type=ing.type,amount=cost}) then return nil, "character_ingredient:"..ing.type end
        start.character[ing.type] = cost
    end

    local function required(ing)
        return math.max(1, RoundBiasedUp(ing.amount*builder.ingredientmod))
    end
    local function finish(plan)
        if plan.bill then
            local cost,tools={},{}
            for _,ing in ipairs(recipe.ingredients) do
                local dest=ing.amount>0 and cost or tools
                dest[ing.type]=(dest[ing.type] or 0)+required(ing)
            end
            local output=recipe.override_numtogive_fn and recipe.override_numtogive_fn(recipe,actor) or recipe.numtogive or 1
            plan.bill[#plan.bill+1]={recipe=recipe,runs=runs,output=output,cost=cost,tools=tools,station=station,stations=stations}
        end
        if not plan.first then
            for _,ing in ipairs(recipe.ingredients) do
                local amount = required(ing)
                -- Inventory:Has(...,true) includes opened chests. Opening the
                -- source must not cancel the withdrawal before it transfers.
                local held=state.carried[ing.type] or 0
                if held<amount then
                    local _, raw = actor.components.inventory:Has(ing.type, amount)
                    plan.first = {kind="fetch", recipe=recipe, prefab=ing.type, total=raw+amount-held}
                    break
                end
            end
            if not plan.first then plan.first = {kind=station and "station" or "craft", recipe=recipe, station=station} end
        end
        return done(plan)
    end

    local function ingredient(i, plan)
        local ing = recipe.ingredients[i]
        if not ing then return finish(plan) end
        local name, each = ing.type, required(ing)
        local amount = ing.amount > 0 and each*runs or each
        local available = plan.left[name] or -house:reserved(name)
        local deficit = amount-available
        if deficit <= 0 then
            if ing.amount > 0 then plan.left[name] = available-amount end
            return ingredient(i+1, plan)
        end
        -- Validate the remaining bill inside each alternative. Two branches
        -- may both work alone while only one leaves materials for the next item.
        for _,candidate in ipairs(alternatives(name)) do
            local output = candidate.override_numtogive_fn and candidate.override_numtogive_fn(candidate, actor) or candidate.numtogive
            if output and output > 0 then
                local n = math.ceil(deficit/output)
                local completed = resolve(house, candidate, n, plan, path, function(filled)
                    local left = filled.left[name] or -house:reserved(name)
                    filled.left[name] = left+n*output-(ing.amount > 0 and amount or 0)
                    return ingredient(i+1, filled)
                end)
                if completed then return completed end
            end
        end
        return nil, "missing:"..name
    end
    return ingredient(1, start)
end

local function complete(plan) return plan end

local function planRecipe(house, name, onHandOnly, placement,request)
    local literal = GetValidRecipe(name)
    local candidates = literal and literal.product ~= name and {literal} or alternatives(name)
    local reason = "no_recipe:"..name
    if #candidates == 0 then return nil, reason end
    local counts,carried=stock(house,name,request)
    if request and request.shelves then
        for k,rows in pairs(request.shelves) do
            if (counts[k] or 0)<=0 and #rows>0 then counts[k]=1 end
        end
    end
    local bills=request and {}
    local state = {left=counts, carried=carried, character={},bill=bills and {}}
    for _, recipe in ipairs(candidates) do
        local function collect(plan)
            if onHandOnly and (plan.first.kind~="craft" or plan.first.recipe~=recipe) then return end
            if request.want then
                local fresh=Fabrication.Matches(request.want,plan.bill[1],carried)
                if fresh then return {first=fresh} end
            else
                bills[#bills+1]=plan.bill
            end
        end
        local planned, why = resolve(house, recipe, 1, state, {}, request and collect or complete, placement)
        if planned and (not onHandOnly or planned.first.kind=="craft" and planned.first.recipe==recipe) then return planned.first end
        if planned then why="needs_"..tostring(planned.first.kind)..":"..tostring(planned.first.prefab or planned.first.recipe and planned.first.recipe.name) end
        reason = why or reason
    end
    if bills and #bills>0 then
        local first,status=Fabrication.Choose(house,house.context,name,bills,counts,carried,request.shelves)
        request.status=status
        return first,status
    end
    return nil, reason
end

-- With more than GOLD_RESERVE gold nuggets at home, a basic tool is made in
-- gold instead (it lasts several times longer), when she can craft it.
Knowledge.GOLD_RESERVE=40
local golden={axe="goldenaxe",pickaxe="goldenpickaxe",shovel="goldenshovel",
    farm_hoe="golden_farm_hoe",pitchfork="goldenpitchfork"}
Knowledge.Golden=golden
local LUNAR={pickaxe="pickaxe_lunarplant",shovel="shovel_lunarplant"}

function Knowledge.Plan(house,name,onHandOnly,request)
    if type(request)~="table" then request=nil end
    if name=="torch" and GetTime()>=(house.kindling or 0) and Recovery.Lamp(house,house.materialHome) then return nil,"use_existing_light" end
    if name=="eyebrellahat" then
        if house:held(name) or (house:counts()[name] or 0)>0 then return nil,"already_stocked" end
        if Recovery.Existing(house,name) then return nil,"recover_existing_gear" end
    end
    local better=golden[name]
    if better and GetValidRecipe(better) then
        local counts=stock(house)
        if (counts.goldnugget or 0)>Knowledge.GOLD_RESERVE then
            local plan=planRecipe(house,better,onHandOnly,nil,request)
            if plan or request and request.status=="budget" then return plan end
        end
    end
    local plan,why,extra=planRecipe(house,name,onHandOnly,nil,request)
    if plan or not better or request and request.status=="budget" then return plan,why,extra end
    -- Without a flint in the house she had no pickaxe, and starved beside 492
    -- stone fruit with husks and brilliance in the chest (E05). The last
    -- gold, then the brightshade tool, before going without.
    for _,other in ipairs({better,LUNAR[name]}) do
        if GetValidRecipe(other) then
            local instead=planRecipe(house,other,onHandOnly,nil,request)
            if instead or request and request.status=="budget" then return instead end
        end
    end
    return plan,why,extra
end

-- Only campfires are placed on her own initiative; the opening's first base
-- (wicker_settle, opening=true) also places its five structures at its site.
function Knowledge.PlanPlacement(house,recipe,request,opening)
    -- Check before buffered builds too, including kits from older saves.
    local listed=opening and recipe.name=="lightning_rod"
    if opening then
        for _,b in ipairs(require("robot/site_survey").BUILD) do if b.name==recipe.name then listed=true end end
    end
    if recipe.name~="campfire" and recipe.name~="coldfire" and not listed then return nil end
    if house.actor.components.builder:IsBuildBuffered(recipe.name) then return {kind="place",recipe=recipe} end
    return planRecipe(house,recipe.name,false,recipe,request)
end

local function runPlan(house,plan,place,shelf,product)
    local worker=house.resourceWorker
    local request=house.context and house.context.world and {
        worker=worker,override=priority(house)}
    local order=worker=="player_order" and house.playerOrder
    local choose=plan
    local function authorized()
        return not order or not order.cancel and house.playerOrder==order and TheWorld.components.wicker_survivor.playerOrder==order
    end
    plan=function(req)
        if not authorized() or req and req.debit and not (req.debit.active and req.debit.active()) then return end
        return choose(req)
    end
    local step,reason = plan(request)
    if not step then
        if request and request.status=="budget" then return "continue" end
        Reasons.Block("cannot_craft",product,{said=reason})
        return false,reason
    end
    if shelf and step.kind=="shelf" then return shelf.take(step) end
    if request then request.want=step end
    if step.kind == "fetch" then
        local function needed()
            local fresh = plan(request)
            return fresh and fresh.kind == "fetch" and fresh.prefab == step.prefab and fresh.total == step.total
        end
        -- The recipe's other missing ingredients come along in the same visit.
        local also={}
        local builder=house.actor.components.builder
        local inv=house.actor.components.inventory
        for _,ing in ipairs(step.recipe and step.recipe.ingredients or {}) do
            if ing.type~=step.prefab then
                local amount=math.max(1,RoundBiasedUp(ing.amount*builder.ingredientmod))
                local _,held=inv:Has(ing.type,amount)
                if held<amount then also[#also+1]={prefab=ing.type,total=amount} end
            end
        end
        local function allowExtra(name,total)
            if not authorized() then return false end
            local counts=stock(house,product,request)
            return (counts[name] or 0)>=total
        end
        -- Out for this recipe, so not back into the chest for "a free slot":
        -- flint for a hoe went out and in 11 times in a row (E05).
        local held=house.craftHold
        local needs=held and GetTime()-held.at<60 and held.name==step.recipe.name and held.needs or {}
        needs[step.prefab]=step.total
        for _,v in ipairs(also) do needs[v.prefab]=v.total end
        house.craftHold={at=GetTime(),name=step.recipe.name,needs=needs}
        return house:fetch(step.prefab, step.total, needed, eligible, also, allowExtra)
    elseif step.kind == "station" then
        local position = step.station:GetPosition()
        local heading = step.station:GetAngleToPoint(house.actor.Transform:GetWorldPosition()) * DEGREES
        local offset = FindWalkableOffset(position, heading, math.min(1.5, TUNING.RESEARCH_MACHINE_DIST/2), 12, false, false)
        -- The machine works from four paces. A Brightshade twelve off reaches
        -- its near side only: she stands on the far one, or the sword that
        -- would end it is never made. The game uses the machine nearest her:
        -- beside a shrine she walked to one spot 204 times (SV1).
        local Shade=require("wicker_brightshade")
        if Shade.Present() and (not offset or Shade.Near(position+offset)) then
            offset=nil
            local others=TheSim:FindEntities(position.x,0,position.z,2*TUNING.RESEARCH_MACHINE_DIST,{"prototyper"},{"INLIMBO"})
            local clearance=require("wicker_land_navigation").Clearance
            local function good(p,r)
                if Shade.Near(p) or not TheWorld.Map:IsPassableAtPoint(p:Get()) or not clearance(house.actor,p) then return false end
                for _,v in ipairs(others) do
                    if v~=step.station and p:Dist(v:GetPosition())<r+.6 then return false end
                end
                return true
            end
            for _,r in ipairs({1.5,2,2.5,3,3.4}) do
                for i=0,23 do
                    local o=Vector3(r*math.cos(i*math.pi/12),0,r*math.sin(i*math.pi/12))
                    if not offset and good(position+o,r) then offset=o end
                end
            end
        end
        return offset ~= nil and house:walkOut(step.station,position+offset,function()
            local fresh=plan(request)
            return fresh and (fresh.kind=="craft" or fresh.kind=="station" and fresh.station==step.station)
        end)
    end
    local actor, recipe = house.actor, step.recipe
    local builder = actor.components.builder
    if not actor.components.inventory:IsOpenedBy(actor) then return false end
    if place and recipe.placer then
        return place(recipe,builder,function()
            local fresh=plan(request)
            return fresh and fresh.recipe==recipe and fresh.kind==step.kind and builder:HasIngredients(recipe)
        end)
    end
    if not builder:HasIngredients(recipe) then Reasons.Block("ingredients_not_on_hand",recipe.name); return false end
    local skin = recipeSkin(actor, recipe)
    if recipe.canbuild and not recipe.canbuild(recipe, actor, actor:GetPosition(), nil, builder.current_prototyper, skin) then
        Reasons.Block("recipe_refuses_here",recipe.name)
        return false
    end
    if not Permission.Check(house,recipe) then Reasons.Block("awaiting_craft_permission",recipe.name); return false end
    builder:MakeRecipeFromMenu(recipe, skin)
    local act = actor:GetBufferedAction() or actor.components.locomotor.bufferedaction
    if not act or act.action ~= ACTIONS.BUILD or act.recipe ~= recipe.name then
        Reasons.Block("game_started_no_build",recipe.name)
        return false
    end
    act.wickerStep = "craft_"..recipe.name
    if request and product then
        local cost={}
        for _,ing in ipairs(recipe.ingredients) do
            if ing.amount>0 then
                cost[ing.type]=(cost[ing.type] or 0)+math.max(1,RoundBiasedUp(ing.amount*builder.ingredientmod))
            end
        end
        local facts=house.resourcePlanFacts
        request.debit={product=product,cost=cost,worker=worker,
            owner=facts and require("robot/resource_plan").Owner(facts,product,worker)}
        act.wickerResourceBill=request.debit
    end
    if not recipe.manufactured then act.wickerExpectedProduct=recipe.product end
    local nativeValid = act.validfn
    act.validfn = function(action)
        if nativeValid and not nativeValid(action) then return Reasons.Else("game_check",{recipe=recipe.name}) end
        local fresh,why = plan(request)
        if fresh == nil or fresh.kind ~= "craft" or fresh.recipe ~= recipe then
            return Reasons.Say("craft_plan_changed",{recipe=recipe.name,now=fresh and fresh.kind,said=type(why)=="string" and why or nil})
        end
        return builder:HasIngredients(recipe) or Reasons.Say("ingredients_not_on_hand",{recipe=recipe.name})
    end
    house.submit(act, nil, true)
    return true
end

function Knowledge.Craft(house,name,onHandOnly,neededFor,shelf)
    -- Older callers pass a trailing true that 0.3 ignored. Only a book
    -- shelf plan (rows, take) is a shelf.
    if type(shelf)~="table" then shelf=nil end
    if name=="eyebrellahat" then
        local old=Recovery.Existing(house,name)
        if old and not house:held(name) then return Recovery.Take(house,old,neededFor) end
    end
    return runPlan(house,function(request)
        if request and shelf then request.shelves=shelf.rows end
        if not neededFor or neededFor() then return Knowledge.Plan(house,name,onHandOnly,request) end
    end,nil,shelf,name)
end

function Knowledge.Place(house,recipe,point,needed,opening)
    local function usable()
        return needed() and require("wicker_flingomatic").AllowsBuild(recipe.name,point)
    end
    return runPlan(house,function(request)
        if usable() then return Knowledge.PlanPlacement(house,recipe,request,opening) end
    end,function(r,builder,canPay)
        local function valid()
            return usable() and TheWorld.Map:CanDeployRecipeAtPoint(point,r,0,house.actor)
        end
        if not valid() then return false end
        if not Permission.Buffer(house,r,canPay) then return false end
        builder:MakeRecipeAtPoint(r,point,0)
        local a=house.actor:GetBufferedAction() or house.actor.components.locomotor.bufferedaction
        if not a or a.action~=ACTIONS.BUILD or a.recipe~=r.name then return false end
        if opening then a.wickerExpectedProduct,a.wickerPlacement=r.product,true end
        local native=a.validfn
        a.validfn=function(action)
            if native and not native(action) then return Reasons.Else("game_check",{recipe=r.name}) end
            return valid() or Reasons.Else("building_spot_unusable",{recipe=r.name,x=point.x,z=point.z})
        end
        house.submit(a,nil,true)
        return true
    end,nil,recipe.name)
end

return Knowledge
