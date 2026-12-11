local Ritual = require("wicker_summoning")
local GuideAnimation = require("wicker_guide_animation")
local assets = {
    Asset("ANIM", "anim/waxwell_minion_spawn.zip"),
    Asset("ANIM", "anim/books.zip"),
    Asset("ANIM", "anim/wicker_command_book.zip"),
    Asset("ANIM", "anim/wicker_summoning_papyrus.zip"),
    Asset("ANIM", "anim/ds_pig_basic.zip"),
    Asset("ANIM", "anim/pig_build.zip"),
    Asset("ANIM", "anim/beefalo_basic.zip"),
    Asset("ANIM", "anim/beefalo_build.zip"),
    Asset("ANIM", "anim/beefalo_domesticated.zip"),
    Asset("ANIM", "anim/beefalo_personality_ornery.zip"),
    Asset("ANIM", "anim/beefalo_personality_docile.zip"),
    Asset("ANIM", "anim/beefalo_personality_pudgy.zip"),
    Asset("ANIM", "anim/saddle_war.zip"),
    Asset("ANIM", "anim/saddle_race.zip"),
    Asset("ATLAS", "images/inventoryimages/wicker_command_book.xml"),
    Asset("IMAGE", "images/inventoryimages/wicker_command_book.tex"),
    Asset("ATLAS", "images/wickerbottom_folio_rim.xml"),
    Asset("IMAGE", "images/wickerbottom_folio_rim.tex"),
    Asset("ATLAS", "images/wicker_order_lens.xml"),
    Asset("IMAGE", "images/wicker_order_lens.tex"),
    Asset("ATLAS", GuideAnimation.atlas),
    Asset("IMAGE", "images/inventoryimages/wicker_guide_turn.tex"),
    Asset("ATLAS", "images/inventoryimages/wicker_summoning_papyrus.xml"),
    Asset("IMAGE", "images/inventoryimages/wicker_summoning_papyrus.tex"),
}

local function clearShadow(inst)
    if inst._itemShadow and inst._itemShadow:IsValid() then
        inst._itemShadow:Remove()
    end
    inst._itemShadow = nil
end

local function showShadow(inst)
    local fx = inst._itemShadow
    if not (fx and fx:IsValid()) then
        fx = SpawnPrefab("tophat_shadow_fx")
        inst._itemShadow = fx
    end
    local scale = .52
    -- Compress the vertical plume and anchor its front layer over the lower pages.
    fx.Transform:SetScale(scale, scale * .72, scale)
    fx.entity:SetParent(inst.entity)
    fx.Follower:FollowSymbol(inst.GUID, "page", 14, 24, 0)
end

local function refreshShadow(inst)
    if inst:IsInLimbo() then
        clearShadow(inst)
    else
        showShadow(inst)
    end
end

local function physicalItem(build, floatSize)
    local inst = CreateEntity()
    inst.entity:AddTransform()
    inst.entity:AddAnimState()
    inst.entity:AddNetwork()
    MakeInventoryPhysics(inst)
    inst.AnimState:SetBank(build)
    inst.AnimState:SetBuild(build)
    inst.AnimState:PlayAnimation("idle")
    MakeInventoryFloatable(inst, "med", .1, floatSize)
    return inst
end

-- The Guide lies on the ground like Wickerbottom's own books: the vanilla
-- "books" bank supplies the angle, size and float, and the Guide's build
-- supplies a books01 frame drawn on the same pivot with the baked ink shadow.
local GUIDE_GROUND_ANIM = "book_brimstone"
local function groundBook()
    local inst = CreateEntity()
    inst.entity:AddTransform()
    inst.entity:AddAnimState()
    inst.entity:AddNetwork()
    MakeInventoryPhysics(inst)
    inst.AnimState:SetBank("books")
    inst.AnimState:SetBuild("wicker_command_book")
    inst.AnimState:PlayAnimation(GUIDE_GROUND_ANIM)
    MakeInventoryFloatable(inst, "med", nil, .75, nil, nil, {bank = "books", anim = GUIDE_GROUND_ANIM})
    return inst
end

local function inventoryItem(inst, image, atlas, shadow)
    inst:AddComponent("inspectable")
    inst:AddComponent("inventoryitem")
    inst.components.inventoryitem.atlasname = atlas or "images/inventoryimages/"..image..".xml"
    inst.components.inventoryitem:ChangeImageName(image)
    if not shadow then return end
    inst:ListenForEvent("enterlimbo", refreshShadow)
    inst:ListenForEvent("exitlimbo", refreshShadow)
    inst:ListenForEvent("onremove", clearShadow)
    inst:DoTaskInTime(0, refreshShadow)
end

-- Keep the original prefab ID so previously crafted quills load as guides.
local function guide()
    local inst = groundBook()
    require("wicker_quill_ui").Configure(inst)
    -- The stock bookcase holds it like any other book.
    inst:AddTag("bookcabinet_item")
    inst.entity:SetPristine()
    if not TheWorld.ismastersim then return inst end
    inventoryItem(inst, "wicker_command_book", GuideAnimation.atlas, false)
    local registry=TheWorld.components.wicker_guide_registry
    inst.onPreBuilt=function(book,builder) registry:Built(book,builder.components.builder) end
    inst.OnSave=function(book,data)
        book._wickerGuideKey=book._wickerGuideKey or registry:NewKey()
        data.wickerGuideKey=book._wickerGuideKey
        local owner=book.components.inventoryitem:GetGrandOwner()
        if owner and not owner._wickerDeletingSession then book._wickerSavedInPack=GetTick() end
    end
    inst.OnLoad=function(book,data) book._wickerGuideKey=data and data.wickerGuideKey end
    inst:ListenForEvent("wrappeditem",function(book) book._wickerStored=true end)
    inst:ListenForEvent("onremove",function(book) registry:Removed(book) end)
    inst:DoTaskInTime(0,function(book) registry:Track(book) end)
    return inst
end

local function paper()
    local inst = physicalItem("wicker_summoning_papyrus", .75)
    inst.pickupsound = "paper"
    inst.entity:SetPristine()
    if not TheWorld.ismastersim then return inst end
    inventoryItem(inst, "wicker_summoning_papyrus", nil, true)
    -- A full inventory can spill the freshly crafted sheet onto the ground.
    -- Only suppress the drop during the builder's own item delivery.
    inst.onPreBuilt = function(sheet) sheet._wickerCraftDelivery = true end
    inst.OnBuiltFn = function(sheet) sheet._wickerCraftDelivery = nil end
    inst:AddComponent("wicker_papyrus")
    inst:AddComponent("fuel")
    inst.components.fuel.fuelvalue = TUNING.SMALL_FUEL
    inst.components.fuel:SetOnTakenFn(function(_, target)
        if target.prefab == "firepit" then Ritual.Invoke(target,inst,"burn") end
    end)
    inst:ListenForEvent("onincinerated", function(_, data)
        if data and data.incinerator and data.incinerator.prefab == "dragonflyfurnace" then
            Ritual.Invoke(data.incinerator,inst,"burn")
        end
    end)
    inst:ListenForEvent("ondropped",Ritual.Dropped)
    return inst
end

local function burningPaper()
    local inst = CreateEntity()
    inst.entity:AddTransform()
    inst.entity:AddAnimState()
    inst.entity:AddNetwork()
    inst:AddTag("FX")
    inst:AddTag("NOCLICK")
    inst.AnimState:SetBank("wicker_summoning_papyrus")
    inst.AnimState:SetBuild("wicker_summoning_papyrus")
    inst.AnimState:PlayAnimation("idle")
    inst.AnimState:SetFinalOffset(2)
    inst.Transform:SetScale(.85,.85,.85)
    inst.entity:SetPristine()
    if not TheWorld.ismastersim then return inst end
    showShadow(inst)
    inst:ListenForEvent("onremove", clearShadow)
    -- This burns only the paper image. Nearby crops and structures are safe.
    local stages={
        {0,    1,    1,    1,    1,   1,   .55},
        {.80,  .83,  .56,  .36,  1,   .96, .72},
        {1.55, .56,  .33,  .19,  1,   .84, .65},
        {2.25, .34,  .19,  .12,  .95, .68, .50},
        {2.85, .17,  .11,  .09,  .73, .47, .38},
        {3.17, .11,  .08,  .07,  .39, .27, 0},
    }
    local function applyStage(_,stage)
        inst.AnimState:SetMultColour(stage[2],stage[3],stage[4],stage[5])
        inst.AnimState:SetScale(stage[6],stage[6])
        if stage[7]>0 then
            local ember=SpawnPrefab("halloween_firepuff_1")
            ember.entity:SetParent(inst.entity)
            ember.Transform:SetScale(stage[7],stage[7],stage[7])
        end
    end
    function inst:StartBurn(remaining)
        remaining=remaining or Ritual.BURN_SECONDS
        local elapsed=Ritual.BURN_SECONDS-remaining
        local current=stages[1]
        for _,stage in ipairs(stages) do
            if stage[1]<=elapsed then
                current=stage
            else
                self:DoTaskInTime(stage[1]-elapsed,applyStage,stage)
            end
        end
        applyStage(self,current)
        self:DoTaskInTime(remaining,self.Remove)
    end
    inst.persists = false
    return inst
end

return Prefab("wicker_command_quill", guide, assets, {
        "reticuleaoesummon", "reticuleaoesummonping", "reticuleaoe_1d2_12", "reticuleaoeping_1d2_12"}),
    Prefab("wicker_summoning_papyrus", paper, assets, {"tophat_shadow_fx", "wicker_papyrus_burning_fx", "shadow_despawn", "shadow_glob_fx"}),
    Prefab("wicker_papyrus_burning_fx", burningPaper, assets, {"tophat_shadow_fx", "halloween_firepuff_1"})
