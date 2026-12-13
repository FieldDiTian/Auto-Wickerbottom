-- lua5.1 playtest/unit/cookbook_screen.lua
-- The real cookbook screen on stand-in widgets: numbered lists, move up,
-- explicit remove, bookmarks, Save only when changed, ask before discarding,
-- the ingredient picker's guard and merging another player's menu edit.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path

function Class(base, ctor)
    if type(base) == "function" then base, ctor = nil, base end
    local c = {_ctor=ctor, _base=base}
    c.__index = c
    setmetatable(c, {__index=base, __call=function(_, ...)
        local o = setmetatable({}, c)
        if ctor then ctor(o, ...) end
        return o
    end})
    return c
end

-- One stand-in widget that remembers what the screen asked of it.
local Widget = Class(function(self, name)
    self.name, self.shown, self.enabled, self.children = name, true, true, {}
end)
local function noop() end
for _,name in ipairs({"SetPosition","SetClickable","SetScale","SetScaleMode","SetHAnchor","SetVAnchor",
    "ScaleToSize","SetTint","SetHAlign","SetRegionSize","ResetRegionSize","SetVRegPoint","SetHRegPoint",
    "SetHelpTextMessage","SetFocusChangeDir","ForceImageSize","SetHoverText","OnWidgetFocus","SetOnGainFocus",
    "SetOnLoseFocus","ScrollToScrollPos"}) do
    Widget[name] = noop
end
function Widget:AddChild(w) self.children[#self.children+1] = w; w.parent = self; return w end
function Widget:Show() self.shown = true end
function Widget:Hide() self.shown = false end
function Widget:Enable() self.enabled = true end
function Widget:Disable() self.enabled = false end
function Widget:IsEnabled() return self.enabled end
function Widget:SetOnClick(fn) self.onclick = fn end
function Widget:Click() assert(self.shown and self.enabled, "clicked a hidden or disabled widget"); self.onclick() end
function Widget:SetString(s) self.text = s end
function Widget:SetText(s) self.text = s end
function Widget:SetTruncatedString(s) self.text = s end
function Widget:SetMultilineTruncatedString(s) self.text = s end
function Widget:SetColour(r) self.colour = r end
function Widget:SetTexture(_, tex) self.tex = tex end
function Widget:SetTextures(_, tex) self.image_normal = tex end
-- As in the game, the focused widget and all its parents are marked.
local focusPath = {}
function Widget:SetFocus()
    for _,w in ipairs(focusPath) do w.focus = nil end
    focusPath = {}
    local w = self
    while w do w.focus = true; focusPath[#focusPath+1] = w; w = w.parent end
end
local function Text(_, _, str) local t = Widget("text"); t.text = str; return t end
local function Image(_, tex) local i = Widget("image"); i.tex = tex; return i end
local function ImageButton(_, tex)
    local b = Widget("button")
    b.image_normal = tex
    b.image = Widget("image")
    return b
end
local function ScrollingGrid(_, spec)
    local g = Widget("grid")
    g.items, g.cells, g.end_pos, g.current_scroll_pos = {}, {}, 1, 1
    g.up_button, g.down_button = ImageButton(), ImageButton()
    g.scroll_bar_line, g.position_marker = Widget("line"), ImageButton()
    g.position_marker.image = Widget("image")
    function g:SetItemsData(items)
        self.items = items
        for i = 1, math.max(#items, #self.cells) do
            self.cells[i] = self.cells[i] or spec.item_ctor_fn()
            spec.apply_fn(nil, self.cells[i], items[i])
        end
    end
    function g:GetListWidgets() return self.cells end
    function g:ScrollToDataIndex() end
    return g
end
package.loaded["widgets/screen"] = Class(Widget, function(self, name) Widget._ctor(self, name) end)
package.loaded["widgets/screen"].OnControl = function() return false end
package.loaded["widgets/screen"].OnUpdate = noop
package.loaded["widgets/widget"] = Widget
package.loaded["widgets/text"] = Text
package.loaded["widgets/image"] = Image
package.loaded["widgets/imagebutton"] = ImageButton
package.loaded["widgets/redux/templates"] = {ScrollingGrid=ScrollingGrid, StandardButton=function(fn, text)
    local b = Widget("standard"); b.onclick, b.text = fn, text; return b
end}

LOC = {GetLocaleCode=function() return "en" end}
UICOLOURS = {BROWN_DARK={0,0,0,1}, GOLD={1,1,0,1}}
HEADERFONT = "font"
RESOLUTION_Y = 720
ANCHOR_MIDDLE, ANCHOR_LEFT, SCALEMODE_PROPORTIONAL, SCALEMODE_FILLSCREEN = 0, 1, 2, 3
MOVE_LEFT, MOVE_RIGHT, MOVE_UP, MOVE_DOWN = 1, 2, 3, 4
CONTROL_CANCEL, CONTROL_MENU_BACK, CONTROL_ACCEPT, CONTROL_MENU_MISC_1, CONTROL_MENU_MISC_2, CONTROL_MENU_L2, CONTROL_MENU_R2 = 1, 2, 3, 4, 5, 6, 7
STRINGS = {NAMES={}, UI={HELP={BACK="Back"}}}
TheSim = {GetScreenSize=function() return 1280, 720 end}
local controller = false
TheInput = {ControllerAttached=function() return controller end,
    GetLocalizedControl=function(_, c) return "k"..c end, GetControllerID=function() return 0 end}
local popped
TheFrontEnd = {PopScreen=function(_, s) popped = s end}
function GetInventoryItemAtlas() return "images/inventoryimages.xml" end

-- A tiny cookbook: the stew needs four meat, the sweet needs four honey.
local recipes = {cookpot={
    stew={name="stew", priority=1, test=function(_, n) return (n.meat or 0) == 4 end},
    sweet={name="sweet", priority=1, test=function(_, n) return (n.honey or 0) == 4 end},
    goop={name="goop", priority=-9, test=function() return true end},
}}
package.loaded.cooking = {ingredients={meat={tags={meat=1}}, honey={tags={sweetener=1}}}, recipes=recipes}
function GetCandidateRecipes(cooker, data)
    local found, best = {}, -math.huge
    for _,r in pairs(recipes[cooker] or {}) do
        if r.test(cooker, data.names, data.tags) and r.priority >= best then
            if r.priority > best then found, best = {}, r.priority end
            found[#found+1] = r
        end
    end
    return found
end

local Cookbook = require("screens/wicker_order_cookbook")
local function rows()
    return {
        {id="stew", label="Stew", hunger=75, health=10, sanity=5},
        {id="sweet", label="Sweet", hunger=25, health=-3, sanity=15},
        {id="salad", label="Salad", hunger=12, health=30, sanity=5},
        {id="special", label="Special", hunger=25, health=0, sanity=33, cookable=false},
    }
end
local sent
local function open(extra)
    local options = {favorites={}, diet={sweet=true, stew=true, salad=true}, dietOrder={"sweet","stew"},
        playerOrder={"stew"}, playerPins={stew={"meat"}}, onFavorite=noop,
        onConfirm=function(order, menu) sent = {order=order, menu=menu}; return true end}
    for k,v in pairs(extra or {}) do options[k] = v end
    popped, sent = nil, nil
    return Cookbook(rows(), options)
end
local function ids(s, which) return table.concat(s.lists[which], ",") end
local function cell(s, id)
    for _,c in ipairs(s.selected_grid.cells) do if c.data and c.data.id == id then return c end end
end
local function tile(s, id)
    for _,c in ipairs(s.catalog_grid.cells) do if c.data and c.data.id == id then return c end end
end

-- Opening: both menus in their saved order; an unranked saved dish is kept.
local s = open()
assert(ids(s, "diet") == "sweet,stew,salad", ids(s, "diet"))
assert(ids(s, "task") == "stew" and s.pins.stew[1] == "meat")
assert(s.list == "task" and s.filter == "all" and s.tabs.all.image_normal:find("active"))
assert(not s.confirm_button.enabled and s.confirm_button.text == "Save", "nothing to save yet")
assert(s.back_button.text == "Close" and s.status.text == "")
assert(cell(s, "stew").label.text == "1. Stew · 1 set" and cell(s, "stew").pin.shown)
assert(not cell(s, "stew").up.shown, "the first dish cannot move up")

-- Adding from the left page appends; the row body never removes a dish.
tile(s, "sweet").button:Click()
assert(ids(s, "task") == "stew,sweet" and s.confirm_button.enabled)
assert(s.status.text:find("player’s menu", 1, true))
cell(s, "sweet").button.onclick()
assert(ids(s, "task") == "stew,sweet", "a mouse click on the row is not a removal")
-- Move up and remove are explicit buttons.
cell(s, "sweet").up:Click()
assert(ids(s, "task") == "sweet,stew" and cell(s, "sweet").label.text == "1. Sweet")
cell(s, "stew").remove:Click()
assert(ids(s, "task") == "sweet" and s.pins.stew == nil, "removing a dish drops its ingredients")
-- A dish her pots cannot make stays off the player's menu but may go on hers.
tile(s, "special").button:Click()
assert(ids(s, "task") == "sweet" and s.recipe_hint.text:find("can't make", 1, true))
s.destinations.diet:Click()
assert(s.list == "diet" and not cell(s, "sweet").pin.shown, "her menu has no ingredient button")
tile(s, "special").button:Click()
assert(ids(s, "diet") == "sweet,stew,salad,special")

-- Bookmarks select; selecting the active one again keeps it.
s.tabs.sanity:Click()
assert(s.filter == "sanity" and #s.catalog_grid.items == 2 and s.catalog_grid.items[1].id == "special")
s.tabs.sanity:Click()
assert(s.filter == "sanity")
s.tabs.all:Click()
assert(#s.catalog_grid.items == 4)

-- Closing with unsaved edits asks once.
s.back_button:Click()
assert(not popped and s.discard_armed and s.back_button.text == "Discard" and s.selected_hint.colour[1] > .5)
tile(s, "salad").button:Click()
assert(not s.discard_armed and s.back_button.text == "Close", "an edit withdraws the question")
s.back_button:Click(); s.back_button:Click()
assert(popped == s and not sent, "second press discards")

-- Save sends only what changed: her menu here, not the player's.
s = open()
s.destinations.diet:Click()
cell(s, "stew").up:Click()
s.confirm_button:Click()
assert(sent.order == nil and table.concat(sent.menu, ",") == "stew,sweet,salad")
assert(s.confirm_button.text == "Saving…" and not s.confirm_button.enabled)
s:CompleteSubmission(true)
assert(popped == s)
-- Clearing the player's menu sends an empty list.
s = open()
cell(s, "stew").remove:Click()
s.confirm_button:Click()
assert(#sent.order == 0 and sent.menu == nil)

-- Four ingredients that do not make the dish keep the picker open and block
-- switching lists and saving until fixed.
s = open()
tile(s, "sweet").button:Click()
cell(s, "stew").pin:Click()
assert(s.picking == "stew" and s.picker.shown and not s.catalog_grid.shown)
for _ = 1, 3 do s:PinIngredient("honey") end
assert(#s.draft == 4 and s.picker.preview.text:find("Won't make it", 1, true))
assert(not s:ClosePins(true) and s.picking == "stew")
s.destinations.diet:Click()
assert(s.list == "task", "an invalid set blocks switching lists")
s.confirm_button:Click()
assert(not sent and s.picking == "stew", "an invalid set blocks saving")
for _ = 1, 3 do s:UnpinSlot(2) end
for _ = 1, 3 do s:PinIngredient("meat") end
assert(s.picker.preview.text == "This pot makes the dish")
s.picker.done:Click()
assert(not s.picking and s.catalog_grid.shown and #s.pins.stew == 4)

-- Another player saved her menu meanwhile: theirs is merged with this
-- player's own additions and removals.
s = open()
s.destinations.diet:Click()
cell(s, "salad").remove:Click()           -- this player removes salad
tile(s, "special").button:Click()         -- and adds special
s.confirm_button:Click()
s:CompleteSubmission(false, "x / Her menu changed", {stew=true, salad=true, fresh=true})
-- Rows know no "fresh", so only catalog dishes come back: sweet was removed
-- by the other player, salad stays removed, special stays added.
assert(ids(s, "diet") == "stew,special", ids(s, "diet"))
assert(s.list == "diet" and s.confirm_button.enabled and s.selected_hint.text:find("merged", 1, true))

-- Controller: A on a row removes, Y moves it up, X opens its ingredients.
controller = true
s = open()
tile(s, "sweet").button:Click()
cell(s, "sweet").button:SetFocus()
assert(s:GetHelpText():find("Move up", 1, true))
s:OnControl(CONTROL_MENU_MISC_1, false)
assert(ids(s, "task") == "sweet,stew")
s:OnControl(CONTROL_MENU_MISC_2, false)
assert(s.picking == "sweet")
s:OnControl(CONTROL_CANCEL, false)
assert(not s.picking and not popped, "back first closes the picker")
cell(s, "sweet").button.onclick()
assert(ids(s, "task") == "stew")
controller = false

print("PASS cookbook screen: numbered lists, move up, explicit remove, bookmarks, save when changed, discard prompt, picker guard, merge, controller")
