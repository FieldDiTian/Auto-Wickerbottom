local Ritual = {}

function Ritual.Position(source)
    local position = source:GetPosition()
    -- A furnace or decorated structure occupies its own tile. Use a clear
    -- standing point beside it and avoid placing a new player in a sinkhole.
    local function clear(pt)
        return not require("wicker_land_navigation").NearHole(TheWorld.Map,pt) and TheWorld.Map:IsDeployPointClear(pt, nil, .7)
    end
    local center = Vector3(position.x, 0, position.z)
    for _, radius in ipairs({2, 3.5, 1, 5}) do
        local offset = FindWalkableOffset(center, 0, radius, 12, false, false, clear)
        if offset then return {x=center.x + offset.x, z=center.z + offset.z} end
    end
    if TheWorld.Map:IsAboveGroundAtPoint(center.x, 0, center.z) and clear(center) then
        return {x=center.x, z=center.z}
    end
end

local Shadow = require("wicker_shadow_ritual")
Ritual.Appear, Ritual.Dismiss = Shadow.Appear, Shadow.Depart
Ritual.BURN_SECONDS = 3.4

function Ritual.Dropped(paper)
    local travel=TheWorld.components.wicker_shard_travel
    if not travel or travel.dismissing or paper._wickerCraftDelivery or paper.components.wicker_papyrus.key then return end
    -- Native DropItem finishes setting the item's position after this event.
    paper:DoTaskInTime(0,function()
        if not paper.components.inventoryitem:IsHeld() and not paper.components.wicker_papyrus.key then
            Ritual.Invoke(paper,paper,"drop")
        end
    end)
end

local function paperFire(rite,remaining)
    local fx=SpawnPrefab("wicker_papyrus_burning_fx")
    fx.Transform:SetPosition(rite.x,rite.y,rite.z)
    fx:StartBurn(remaining)
end

-- Called after the singleton reservation and (on caves) payment have settled.
function Ritual.GroundBurn(rite,remaining)
    remaining=remaining or Ritual.BURN_SECONDS
    if remaining>0 then paperFire(rite,remaining) end
    return remaining
end

local function ritualSite(source,kind)
    local x,y,z=source.Transform:GetWorldPosition()
    if kind=="adorn" then y=y+1.05 elseif kind=="burn" then y=y+.5 end
    return {kind=kind,x=x,y=y,z=z}
end

-- Only one local cave request can be pending. Its physical paper and its
-- unique key are saved in the same snapshot as the shard's request.
function Ritual.ResolveRequest(world,point,accepted)
    local rite=point and point.ritual
    if not rite then return true end -- native fuel already paid, or an older save
    local paper=world._wickerRitualPaper
    if not paper or not paper:IsValid() or paper.components.wicker_papyrus.key~=rite.key then return false end
    paper.components.wicker_papyrus:SetPending(nil)
    if accepted then
        if paper.components.inventoryitem:IsHeld() then return false end
        if rite.kind~="drop" then paperFire(rite) end
        paper:Remove()
    end
    return true
end

function Ritual.Invoke(source,paper,kind)
    local rite=ritualSite(source,kind)
    local fuel=kind=="burn"
    if fuel then paperFire(rite) end -- the native fuel/incinerator action has committed
    local travel=TheWorld.components.wicker_shard_travel
    local point=travel and Ritual.Position(source)
    if not point then return false end
    point.origin={x=rite.x,z=rite.z}
    if not fuel then
        rite.key=tostring(paper.GUID).."/"..tostring(GetTime())
        point.ritual=rite
    end
    local accepted,reason=travel:TrySummon(point)
    if accepted then
        if not fuel then
            if kind~="drop" then paperFire(rite) end
            paper:Remove()
        end
        return true
    elseif reason=="checking" and kind=="drop" then
        -- Allow the cave to answer a loss check while the sheet is on the
        -- ground. Picking it up or moving it cancels this particular use.
        if not paper._wickerLossRetry then
            paper._wickerLossRetry=paper:DoTaskInTime(1,function()
                paper._wickerLossRetry=nil
                if not paper.components.inventoryitem:IsHeld() and not paper.components.wicker_papyrus.key then
                    local x,_,z=paper.Transform:GetWorldPosition()
                    if math.abs(x-rite.x)<.1 and math.abs(z-rite.z)<.1 then Ritual.Invoke(paper,paper,"drop") end
                end
            end)
        end
        return true
    elseif reason=="pending" then
        if not fuel then
            if kind=="adorn" or kind=="guide" then
                paper.components.inventoryitem:RemoveFromOwner(true)
                paper.Transform:SetPosition(point.x,0,point.z)
            end
            paper.components.wicker_papyrus:SetPending(rite.key)
        end
        return true
    end
    return false
end

local function decoratable(target)
    return target and target:IsValid() and target:HasTag("structure")
        and target.prefab ~= "firepit" and target.prefab ~= "dragonflyfurnace"
        and not target:HasTag("burnt") and not target:HasTag("burning")
end

local function decorate(action)
    local paper, builder, target = action.invobject, action.doer, action.target
    if not decoratable(target) or not builder or not builder:HasTag("player")
        or not paper or paper.prefab ~= "wicker_summoning_papyrus"
        or paper.components.inventoryitem:GetGrandOwner() ~= builder then return false end
    return Ritual.Invoke(target,paper,"adorn")
end

function Ritual.Register(env)
    local chinese = require("languages/loc").GetLocaleCode():sub(1, 2) == "zh"
    local function label(zh, en) return chinese and zh or en end
    STRINGS.NAMES.WICKER_SINGULARITY = label("维克巴顿奇点", "Wickerbottom Singularity")
    STRINGS.NAMES.WICKER_GUIDE = label("维克巴顿指南", "Wickerbottom Guide")
    STRINGS.NAMES.WICKER_COMMAND_QUILL = STRINGS.NAMES.WICKER_GUIDE
    STRINGS.NAMES.WICKER_SUMMONING_PAPYRUS = STRINGS.NAMES.WICKER_SINGULARITY
    STRINGS.RECIPE_DESC.WICKER_SINGULARITY = label("释放奇点召唤维克巴顿，并将此地设为她的家。", "Release it to summon Wickerbottom and set her home here.")
    STRINGS.RECIPE_DESC.WICKER_GUIDE = label("全世界只有一本。持书者可以指挥维克巴顿。", "One per world. Its holder commands Wickerbottom.")
    STRINGS.CHARACTERS.GENERIC.ACTIONFAIL.BUILD.WICKER_GUIDE_EXISTS=label(
        "世界里已经有一本指南，或者有人正在制作。","There is already a Guide, or someone is making it.")
    local describe = STRINGS.CHARACTERS.GENERIC.DESCRIBE
    describe.WICKER_COMMAND_QUILL = label("在物品栏右键翻开指南，下达指令。", "Right-click the Guide in your inventory to give orders.")
    describe.WICKER_SUMMONING_PAPYRUS = label("放在地上，在石头火堆或龙鳞火炉中烧掉，或用它装饰建筑，即可召唤奶奶。",
        "Drop it, burn it in a fire pit or scaled furnace, or adorn a structure to summon Wickerbottom.")
    -- The Prestihatitator (researchlab4) supplies MAGIC_TWO in vanilla DST.
    env.AddRecipe2("wicker_singularity", {
        Ingredient("nightmarefuel", 1), Ingredient("papyrus", 1), Ingredient("reviver", 1),
    }, TECH.MAGIC_TWO, {product="wicker_summoning_papyrus", description="wicker_singularity",
        atlas="images/inventoryimages/wicker_summoning_papyrus.xml", image="wicker_summoning_papyrus.tex"}, {"MAGIC"})
    env.AddRecipe2("wicker_guide", {
        Ingredient("nightmarefuel", 1), Ingredient("papyrus", 1), Ingredient("featherpencil", 1),
    }, TECH.MAGIC_TWO, {product="wicker_command_quill", description="wicker_guide",
        canbuild=function(_,player) return TheWorld.components.wicker_guide_registry:CanCraft(player.components.builder) end,
        atlas="images/inventoryimages/wicker_command_book.xml", image="wicker_command_book.tex"}, {"MAGIC"})

    local action = env.AddAction("WICKER_ADORN", label("装饰并召唤维克巴顿", "Adorn and summon Wickerbottom"), decorate)
    action.rmb = true
    action.priority = 2
    env.AddComponentAction("USEITEM", "wicker_papyrus", function(_, _, target, actions, right)
        if right and decoratable(target) then table.insert(actions, action) end
    end)
    for _, sg in ipairs({"wilson", "wilson_client"}) do
        env.AddStategraphActionHandler(sg, ActionHandler(action, "give"))
    end
end

return Ritual
