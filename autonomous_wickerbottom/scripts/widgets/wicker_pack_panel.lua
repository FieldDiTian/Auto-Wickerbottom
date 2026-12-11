-- Wickerbottom's carried items, shown like a vanilla chest: the same chest
-- art, slot frames, stack numbers, freshness meters and open/close animation.
-- It lives on the HUD's container root, so the game keeps running and the
-- player's own inventory and cursor work as with any open chest.
--
-- The items themselves stay on the server; the panel draws the snapshot the
-- server sends and reports clicks back. Left click swaps with the cursor
-- (take, place, stack or swap). Shift+left click moves the stack straight
-- into the player's inventory.
local Widget = require("widgets/widget")
local UIAnim = require("widgets/uianim")
local ItemSlot = require("widgets/itemslot")
local Image = require("widgets/image")
local Text = require("widgets/text")
local containers = require("containers")

local zh = LOC.GetLocaleCode():sub(1, 2) == "zh"
local function tr(c, e) return zh and c or e end
local SCALE = .6  -- vanilla ContainerWidget scale

local function layout(name, fallback)
    local p = containers.params[name]
    return p and p.widget or fallback
end

-- Fifteen slots: the Sunken Chest / Super Tackle Box panel.
local MAIN = layout("supertacklecontainer", (function()
    local w = {animbank = "ui_tacklecontainer_3x5", animbuild = "ui_tacklecontainer_3x5", slotpos = {}}
    for y = 1, -3, -1 do for x = 0, 2 do table.insert(w.slotpos, Vector3(80 * x - 80, 80 * y - 45, 0)) end end
    return w
end)())
local EQUIP = {animbank = "ui_chest_3x1", animbuild = "ui_chest_3x1",
    slotpos = {Vector3(-76, 0, 0), Vector3(0, 0, 0), Vector3(76, 0, 0)}}
local EQUIP_ORDER = {
    {slot = EQUIPSLOTS.HANDS, bg = "equip_slot.tex"},
    {slot = EQUIPSLOTS.BODY, bg = "equip_slot_body.tex"},
    {slot = EQUIPSLOTS.HEAD, bg = "equip_slot_head.tex"},
}

local function name(prefab)
    return STRINGS.NAMES[string.upper(prefab)] or prefab
end

-- One slot: vanilla frame, hover scale and click handling.
local Slot = Class(ItemSlot, function(self, atlas, bg, owner, onClick)
    ItemSlot._ctor(self, atlas, bg, owner)
    self.onClick = onClick
end)

function Slot:OnControl(control, down)
    if Slot._base.OnControl(self, control, down) then return true end
    if down and control == CONTROL_ACCEPT and self.onClick then
        self.onClick(TheInput:IsControlPressed(CONTROL_FORCE_TRADE))
        TheFocalPoint.SoundEmitter:PlaySound("dontstarve/HUD/click_object")
        return true
    end
end

-- The look of a vanilla ItemTile, drawn from the server's snapshot.
local function tile(entry)
    local w = Widget("WickerPackTile")
    local prefab, stack, tex, pct, perish = entry[2], entry[3], entry[4], entry[5], entry[6]
    if perish then
        w:AddChild(Image(HUD_ATLAS, "inv_slot_spoiled.tex")):SetClickable(false)
        local meter = w:AddChild(UIAnim())
        meter:GetAnimState():SetBank("spoiled_meter")
        meter:GetAnimState():SetBuild("spoiled_meter")
        meter:GetAnimState():AnimateWhilePaused(false)
        meter:GetAnimState():SetPercent("anim", math.clamp(1 - perish, 0, .99))
        meter:SetClickable(false)
    end
    local atlas = GetInventoryItemAtlas(tex, true)
    if not atlas then tex = prefab .. ".tex"; atlas = GetInventoryItemAtlas(tex, true) end
    if atlas then
        w:AddChild(Image(atlas, tex)):SetClickable(false)
    else
        local label = w:AddChild(Text(UIFONT, 20, name(prefab):sub(1, 9)))
        label:SetClickable(false)
    end
    if stack > 1 then
        local q = w:AddChild(Text(NUMBERFONT, 42, stack > 999 and "999+" or tostring(stack)))
        q:SetPosition(2, 16, 0)
        q:SetClickable(false)
    end
    if pct and not perish then
        local shown = pct * 100
        if shown > 0 and shown < 1 then shown = 1 end
        local p = w:AddChild(Text(NUMBERFONT, 42, string.format("%2.0f%%", shown)))
        p:SetPosition(5, -17, 0)
        p:SetClickable(false)
    end
    return w
end

-- One chest-style panel with the vanilla background animation.
local Panel = Class(Widget, function(self, widget, pos)
    Widget._ctor(self, "WickerPackPanel")
    self:SetScale(SCALE, SCALE, SCALE)
    self:SetPosition(pos)
    self.bganim = self:AddChild(UIAnim())
    local anim = self.bganim:GetAnimState()
    anim:SetBank(widget.animbank)
    anim:SetBuild(widget.animbuild)
    anim:AnimateWhilePaused(false)
    anim:PlayAnimation("open")
    self.slots = {}
end)

function Panel:Fill(widget, owner, atlasFor, bgFor, entries, hint, onClick)
    for i, pos in ipairs(widget.slotpos) do
        local slot = self.slots[i]
        if not slot then
            slot = self:AddChild(Slot(atlasFor(i), bgFor(i), owner, onClick and function(shift) onClick(i, shift) end))
            slot:SetPosition(pos)
            self.slots[i] = slot
        end
        -- Each snapshot brings new item ids: clicks must report the current one.
        slot.onClick = onClick and function(shift) onClick(i, shift) end or nil
        local entry = entries[i]
        local key = entry and table.concat({entry[1], entry[3], entry[5] or "", entry[6] or ""}, "/") or ""
        if slot.key ~= key then
            slot.key = key
            slot:SetTile(entry and tile(entry) or nil)
            if entry then slot:SetHoverText(name(entry[2]) .. "\n" .. hint) else slot:ClearHoverText() end
        end
        slot.entry = entry
    end
end

function Panel:Shut()
    for _, slot in ipairs(self.slots) do slot:Kill() end
    self.slots = {}
    self.bganim:GetAnimState():PlayAnimation("close")
    self.inst:DoSimTaskInTime(.3, function() self:Kill() end)
end

-- The whole view: her fifteen slots, her equipment and her backpack.
local View = Class(Widget, function(self, owner, send)
    Widget._ctor(self, "WickerPackView")
    self.owner, self.send = owner, send
    self.main = self:AddChild(Panel(MAIN, Vector3(0, 280, 0)))
    self.equip = self:AddChild(Panel(EQUIP, Vector3(-190, 200, 0)))
    TheFocalPoint.SoundEmitter:PlaySound("dontstarve/wilson/chest_open")
end)

local TAKE = tr("左键：拿到鼠标上 · Shift+左键：放进你的物品栏",
    "Click: pick up · Shift+click: move to your inventory")
local WORN = tr("奶奶正在使用 · 左键：取下 · Shift+左键：放进你的物品栏 · 背包直接背到你身上",
    "Worn by Wickerbottom · Click: take off · Shift+click: move to your inventory · A backpack goes on your back")

local function hud() return "images/hud.xml" end

function View:Refresh(data)
    local send = self.send
    self.main:Fill(MAIN, self.owner, hud, function() return "inv_slot.tex" end, data.main or {}, TAKE,
        function(i, shift) local e = data.main[i]; send(1, i, e and e[1] or 0, shift) end)
    local worn = {}
    for i, row in ipairs(EQUIP_ORDER) do worn[i] = data.equip and data.equip[row.slot] or nil end
    self.equip:Fill(EQUIP, self.owner, hud, function(i) return EQUIP_ORDER[i].bg end, worn, WORN,
        function(i, shift) local e = worn[i]; send(3, i, e and e[1] or 0, shift) end)
    local pack = data.pack
    if self.packName and (not pack or pack.prefab ~= self.packName) then
        self.pack:Shut()
        self.pack, self.packName, self.packWidget = nil, nil, nil
    end
    if pack and not self.pack then
        local widget = layout(pack.prefab, nil)
        if not (widget and widget.animbank and widget.slotpos) then widget = layout("backpack") end
        -- Centre the side-bag art to the right of the main chest.
        local sx, sy = 0, 0
        for _, p in ipairs(widget.slotpos) do sx, sy = sx + p.x, sy + p.y end
        sx, sy = sx / #widget.slotpos, sy / #widget.slotpos
        self.pack = self:AddChild(Panel(widget, Vector3(200 - sx * SCALE, 230 - sy * SCALE, 0)))
        self.packName, self.packWidget = pack.prefab, widget
    end
    if self.pack then
        self.pack:Fill(self.packWidget, self.owner, hud, function() return "inv_slot.tex" end, pack.slots or {}, TAKE,
            function(i, shift) local e = pack.slots[i]; send(2, i, e and e[1] or 0, shift) end)
    end
end

function View:Shut()
    TheFocalPoint.SoundEmitter:PlaySound("dontstarve/wilson/chest_close")
    self.main:Shut()
    self.equip:Shut()
    if self.pack then self.pack:Shut() end
    self.inst:DoSimTaskInTime(.35, function() self:Kill() end)
end

return View
