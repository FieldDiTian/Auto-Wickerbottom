local Screen = require("widgets/screen")
local Widget = require("widgets/widget")
local Text = require("widgets/text")
local Image = require("widgets/image")
local ImageButton = require("widgets/imagebutton")
local Templates = require("widgets/redux/templates")
local cooking = require("cooking")
local Pins = require("wicker_dish_pins")

local atlas = "images/quagmire_recipebook.xml"
local stars = "images/global_redux.xml"
local scrapbook = "images/scrapbook.xml"
local thresholds = {hunger=60, health=20, sanity=15}
local bookmarks = {
    {"favorites", "我的收藏", "Favorites"},
    {"hunger", "高饱食", "High hunger"},
    {"health", "高回血", "High health"},
    {"sanity", "高理智", "High sanity"},
    {"other", "其他料理", "Other dishes"},
}
local destinations = {{"diet","奶奶的菜单","Her menu"}, {"task","当前任务","Current task"}}
local function tr(zh, en)
    return LOC.GetLocaleCode():sub(1, 2) == "zh" and zh or en
end

local function copySet(source)
    local result = {}
    for id, value in pairs(source or {}) do
        if value then result[id] = true end
    end
    return result
end

local function ink(parent, x, y, size, str)
    local text = parent:AddChild(Text(HEADERFONT, size, str or "", UICOLOURS.BROWN_DARK))
    text:SetPosition(x, y)
    text:SetClickable(false)
    return text
end

local function plate(parent, tex, x, y, width, height, imageAtlas)
    local image = parent:AddChild(Image(imageAtlas or atlas, tex))
    image:ScaleToSize(width, height)
    image:SetPosition(x, y)
    image:SetClickable(false)
    return image
end

local function fixedButton(parent, imageAtlas, tex, hilite, width, height)
    local button = parent:AddChild(ImageButton(imageAtlas, tex, hilite))
    button.scale_on_focus = false
    button.move_on_click = false
    button:ForceImageSize(width, height)
    return button
end

local function show(widget, visible)
    if visible then widget:Show() else widget:Hide() end
end

local function foodImage(image, row, size)
    image:SetTexture(row.icon_atlas, row.icon_tex)
    image:ScaleToSize(size, size)
end

local function scrollGrid(parent, x, y, spec)
    local grid = parent:AddChild(Templates.ScrollingGrid({}, spec))
    grid:SetPosition(x, y)
    grid.up_button:SetTextures(atlas, "quagmire_recipe_scroll_arrow_hover.tex")
    grid.up_button:SetScale(.45)
    grid.down_button:SetTextures(atlas, "quagmire_recipe_scroll_arrow_hover.tex")
    grid.down_button:SetScale(-.45)
    grid.scroll_bar_line:SetTexture(atlas, "quagmire_recipe_scroll_bar.tex")
    grid.scroll_bar_line:SetScale(.7)
    grid.position_marker:SetTextures(atlas, "quagmire_recipe_scroll_handle.tex")
    grid.position_marker.image:SetTexture(atlas, "quagmire_recipe_scroll_handle.tex")
    grid.position_marker:SetScale(.55)
    return grid
end

local Cookbook = Class(Screen, function(self, rows, options)
    Screen._ctor(self, "WickerOrderCookbook")
    self.rows = rows
    self.options = options
    self.favorites = copySet(options.favorites)
    self.diet = copySet(options.diet)
    self.saved_diet = copySet(options.diet)
    self.order = {}
    self.pins = {}
    self.selected_scroll = {task=1, diet=1}
    self.filter = "all"
    self.editing_diet = false
    self.by_id = {}
    for _,row in ipairs(rows) do
        local definition
        for _,recipes in pairs(cooking.cookbook_recipes or {}) do
            definition = recipes[row.id]
            if definition then break end
        end
        local tex = definition and definition.cookbook_tex or row.id..".tex"
        local source = definition and definition.cookbook_atlas or GetInventoryItemAtlas(tex, true)
        row.icon_atlas = source or atlas
        row.icon_tex = source and tex or "cookbook_missing.tex"
        self.by_id[row.id] = row
    end

    local shade = self:AddChild(ImageButton("images/global.xml", "square.tex"))
    shade.image:SetVRegPoint(ANCHOR_MIDDLE)
    shade.image:SetHRegPoint(ANCHOR_MIDDLE)
    shade.image:SetVAnchor(ANCHOR_MIDDLE)
    shade.image:SetHAnchor(ANCHOR_MIDDLE)
    shade.image:SetScaleMode(SCALEMODE_FILLSCREEN)
    shade.image:SetTint(0, 0, 0, .55)
    shade:SetOnClick(function() self:Close() end)
    shade:SetHelpTextMessage("")

    self.book = self:AddChild(Widget("OrderBook"))
    self.book:SetScaleMode(SCALEMODE_PROPORTIONAL)
    self.book:SetHAnchor(ANCHOR_MIDDLE)
    self.book:SetVAnchor(ANCHOR_MIDDLE)
    self:FitBook()
    local tabroot = self.book:AddChild(Widget("Bookmarks"))
    local paper = plate(self.book, "quagmire_recipe_menu_bg.tex", 0, 0, 900, 550)
    paper:SetClickable(true)
    plate(self.book, "quagmire_recipe_menu_block.tex", 218, 0, 360, 500)
    plate(self.book, "quagmire_recipe_line.tex", -200, 165, 404, 9)
    plate(self.book, "quagmire_recipe_line.tex", -200, -205, 404, -9)
    plate(self.book, "quagmire_recipe_line_break.tex", 218, 152, 275, 9)
    self.catalog_title = ink(self.book, -200, 219, 27)
    self.recipe_hint = ink(self.book, -200, 184, 17)
    self.selected_title = ink(self.book, 218, 216, 28)
    self.selected_hint = ink(self.book, 218, 181, 17)
    self.counts = ink(self.book, 218, -175, 17)
    self.empty = ink(self.book, 218, 9, 18)
    self.no_recipes = ink(self.book, -205, -8, 19)
    self.tabs = {}
    self.tab_caption = {}
    for i,def in ipairs(bookmarks) do
        local id, caption = def[1], tr(def[2], def[3])
        self.tab_caption[id] = caption
        local tab = fixedButton(tabroot, atlas, "quagmire_recipe_tab_inactive.tex",
            "quagmire_recipe_tab_active.tex", 157, 57)
        tab:SetPosition((i-3)*150, 284)
        local label = tab:AddChild(Text(HEADERFONT, 18, caption, UICOLOURS.GOLD))
        label:SetPosition(0, 4)
        label:SetClickable(false)
        tab:SetOnClick(function() self:SetBookmark(id) end)
        self.tabs[id] = tab
    end
    self.destinations = {}
    for i,def in ipairs(destinations) do
        local id = def[1]
        local y = 133-(i-1)*53
        -- The stock scrapbook ribbon attaches on its left. Mirror the artwork
        -- under the paper; only the exposed strip receives input and lettering.
        local ribbon = tabroot:AddChild(Widget("Ribbon"))
        ribbon:SetPosition(-476, y)
        local tab = fixedButton(self.book, "images/ui.xml", "blank.tex", nil, 118, 37)
        tab:SetPosition(-490, y-11)
        tab.ribbon = plate(ribbon, "tab.tex", 0, 0, -158, 66, scrapbook)
        tab.selected_edge = plate(ribbon, "tab_selected.tex", 0, 0, -158, 66, scrapbook)
        tab.focus_edge = plate(ribbon, "tab_over.tex", 0, 0, -158, 66, scrapbook)
        tab.focus_edge:Hide()
        tab:SetOnGainFocus(function() tab.focus_edge:Show() end)
        tab:SetOnLoseFocus(function() tab.focus_edge:Hide() end)
        tab.caption = tab:AddChild(Text(HEADERFONT, 17, tr(def[2], def[3]), UICOLOURS.GOLD))
        tab.caption:SetPosition(id == "diet" and 12 or 0, 0)
        tab.caption:SetClickable(false)
        if id == "diet" then
            plate(tab, "avatar_wickerbottom.tex", -42, 1, 26, 26, "images/avatars.xml")
        end
        tab:SetOnClick(function() self:SetDestination(id) end)
        self.destinations[id] = tab
    end

    self.catalog_grid = self:BuildCatalog()
    self.selected_grid = self:BuildSelected()
    self.picker = self:BuildPicker()
    self.confirm_button = self.book:AddChild(Templates.StandardButton(function() self:Submit() end, "", {173,42}))
    self.confirm_button:SetPosition(157, -215)
    self.back_button = self.book:AddChild(Templates.StandardButton(function() self:Close() end,
        tr("合上","Close"), {103,42}))
    self.back_button:SetPosition(312, -215)

    self.catalog_hint = ink(self.book, -200, -228, 16)
    for i,def in ipairs(bookmarks) do
        local tab = self.tabs[def[1]]
        tab:SetFocusChangeDir(MOVE_LEFT, self.tabs[bookmarks[(i-2) % #bookmarks+1][1]])
        tab:SetFocusChangeDir(MOVE_RIGHT, self.tabs[bookmarks[i % #bookmarks+1][1]])
        tab:SetFocusChangeDir(MOVE_DOWN, function()
            return #self.catalog_grid.items > 0 and self.catalog_grid or self.back_button
        end)
    end
    self.tabs.favorites:SetFocusChangeDir(MOVE_LEFT, self.destinations.diet)
    self.destinations.diet:SetFocusChangeDir(MOVE_UP, self.tabs.favorites)
    self.destinations.diet:SetFocusChangeDir(MOVE_DOWN, self.destinations.task)
    self.destinations.task:SetFocusChangeDir(MOVE_UP, self.destinations.diet)
    for _,tab in pairs(self.destinations) do
        tab:SetFocusChangeDir(MOVE_RIGHT, function()
            return #self.catalog_grid.items > 0 and self.catalog_grid or self.back_button
        end)
    end
    self.catalog_grid:SetFocusChangeDir(MOVE_LEFT, function()
        return self.editing_diet and self.destinations.diet or self.destinations.task
    end)
    self.catalog_grid:SetFocusChangeDir(MOVE_UP, self.tabs.favorites)
    self.catalog_grid:SetFocusChangeDir(MOVE_RIGHT, function()
        return #self.selected_grid.items > 0 and self.selected_grid or self.back_button
    end)
    self.selected_grid:SetFocusChangeDir(MOVE_LEFT, self.catalog_grid)
    self.selected_grid:SetFocusChangeDir(MOVE_UP, self.tabs.health)
    self.selected_grid:SetFocusChangeDir(MOVE_DOWN, self.confirm_button)
    self.confirm_button:SetFocusChangeDir(MOVE_RIGHT, self.back_button)
    self.back_button:SetFocusChangeDir(MOVE_LEFT, function()
        return self.confirm_button:IsEnabled() and self.confirm_button or self.catalog_grid
    end)
    for _,button in ipairs({self.confirm_button, self.back_button}) do
        button:SetFocusChangeDir(MOVE_UP, function()
            return #self.selected_grid.items > 0 and self.selected_grid or self.destinations.task
        end)
    end
    self:Refresh(true)
    self.default_focus = #self.catalog_grid.items > 0 and self.catalog_grid or self.tabs.favorites
end)

function Cookbook:FitBook()
    local w,h = TheSim:GetScreenSize()
    if h <= 0 or w <= 0 or (self.screen_w == w and self.screen_h == h) then return end
    self.screen_w, self.screen_h = w,h
    -- The extended cover and ribbons occupy 1,005 design units together.
    local fit = math.min(1, (RESOLUTION_Y*w/h - 24)/1005)
    self.book:SetScale(fit)
    self.book:SetPosition(50*fit, -22*fit)
end

function Cookbook:OnUpdate(dt)
    self:FitBook()
    return Cookbook._base.OnUpdate(self, dt)
end

function Cookbook:BuildCatalog()
    local function make()
        local cell = Widget("RecipeTile")
        cell.button = fixedButton(cell, atlas, "cookbook_known.tex", "cookbook_known_selected.tex", 65, 65)
        cell.food = plate(cell.button, "cookbook_missing.tex", 0, 0, 53, 53)
        cell.check = plate(cell.button, "checkmark.tex", -20, -19, 22, 22, "images/ui.xml")
        cell.star = fixedButton(cell, stars, "star_uncheck.tex", "star_checked.tex", 22, 22)
        cell.star:SetPosition(22, 21)
        cell.button:SetOnClick(function() if cell.data then self:ToggleDish(cell.data.id) end end)
        cell.star:SetOnClick(function() if cell.data then self:ToggleFavorite(cell.data.id) end end)
        local function focus()
            if cell.data and self.catalog_grid then
                self.catalog_grid:OnWidgetFocus(cell)
                self:Describe(cell.data)
            end
        end
        cell.button:SetOnGainFocus(focus)
        cell.star:SetOnGainFocus(focus)
        cell.focus_forward = cell.button
        return cell
    end
    local function update(_, cell, row)
        cell.data = row
        show(cell.button, row ~= nil)
        show(cell.star, row ~= nil)
        if not row then cell:Disable(); return end
        cell:Enable()
        foodImage(cell.food, row, 54)
        local muted = not self.editing_diet and row.cookable == false
        cell.food:SetTint(1, 1, 1, muted and .46 or 1)
        show(cell.check, self:Selection()[row.id])
        local texture = self.favorites[row.id] and "star_checked.tex" or "star_uncheck.tex"
        if cell.star.image_normal ~= texture then
            cell.star:SetTextures(stars, texture)
        end
        if cell.focus then self:Describe(row) end
    end
    return scrollGrid(self.book, -211, -20, {
        widget_width=71, widget_height=69, num_columns=5, num_visible_rows=5,
        force_peek=true, peek_percent=.18, scrollbar_offset=17, scrollbar_height_offset=-38,
        item_ctor_fn=make, apply_fn=update,
    })
end

function Cookbook:BuildSelected()
    local function make()
        local cell = Widget("SelectedDish")
        cell.button = fixedButton(cell, "images/ui.xml", "blank.tex", nil, 276, 41)
        cell.food = plate(cell.button, "cookbook_missing.tex", -116, 1, 43, 43)
        cell.label = ink(cell.button, -14, 2, 19)
        cell.label:SetHAlign(ANCHOR_LEFT)
        cell.remove = ink(cell.button, 125, 3, 24, "×")
        -- Pin crock-pot ingredients for this dish.
        cell.pin = fixedButton(cell, "images/ui.xml", "blank.tex", nil, 36, 36)
        cell.pin:SetPosition(94, 1)
        local potAtlas = GetInventoryItemAtlas("cookpot.tex", true)
        cell.pin.icon = potAtlas and plate(cell.pin, "cookpot.tex", 0, 0, 32, 32, potAtlas)
            or ink(cell.pin, 0, 0, 15, tr("食材","Ingr."))
        cell.pin:SetHoverText(tr("指定食材","Choose ingredients"))
        cell.pin:SetOnClick(function() if cell.data then self:OpenPins(cell.data.id) end end)
        plate(cell.button, "quagmire_recipe_line_short.tex", 0, -19, 273, 4)
        cell.button:SetOnClick(function() if cell.data then self:ToggleDish(cell.data.id) end end)
        cell.button:SetOnGainFocus(function()
            if cell.data and self.selected_grid then
                self.selected_grid:OnWidgetFocus(cell)
                cell.label:SetColour(.5, .18, .03, 1)
                self:Describe(cell.data)
            end
        end)
        cell.button:SetOnLoseFocus(function() cell.label:SetColour(UICOLOURS.BROWN_DARK) end)
        cell.focus_forward = cell.button
        return cell
    end
    local function update(_, cell, row)
        cell.data = row
        show(cell.button, row ~= nil)
        if not row then cell:Disable(); return end
        cell:Enable()
        foodImage(cell.food, row, 43)
        local pinned = not self.editing_diet and self.pins[row.id]
        show(cell.pin, not self.editing_diet)
        cell.label:ResetRegionSize()
        cell.label:SetTruncatedString(row.label..(pinned and string.format(tr(" · 指定%d样"," · %d pinned"), #pinned) or ""), 168, nil, true)
        cell.label:SetRegionSize(168, 32)
    end
    return scrollGrid(self.book, 209, -5, {
        widget_width=285, widget_height=47, num_columns=1, num_visible_rows=6,
        force_peek=true, peek_percent=.10, scrollbar_offset=9, scrollbar_height_offset=-32,
        item_ctor_fn=make, apply_fn=update,
    })
end

-- Four crock-pot slots over an ingredient grid. Four pins fix the pot; fewer
-- pins go in first and she fills the rest from home stock.
function Cookbook:BuildPicker()
    local panel = self.book:AddChild(Widget("IngredientPicker"))
    panel:SetPosition(-200, -12)
    local bg = plate(panel, "quagmire_recipe_menu_block.tex", 0, 0, 430, 480)
    bg:SetClickable(true)
    panel.title = ink(panel, 0, 206, 22)
    panel.slots = {}
    for i = 1, Pins.MAX do
        local slot = fixedButton(panel, atlas, "cookbook_known.tex", "cookbook_known_selected.tex", 58, 58)
        slot:SetPosition(-108 + (i-1)*72, 152)
        slot.food = plate(slot, "cookbook_missing.tex", 0, 0, 46, 46)
        slot:SetHoverText(tr("点一下移除","Select to remove"))
        slot:SetOnClick(function() self:UnpinSlot(i) end)
        panel.slots[i] = slot
    end
    panel.preview = ink(panel, 0, 104, 16)
    local rows = {}
    for _,prefab in ipairs(Pins.Ingredients()) do
        local tex = prefab..".tex"
        local source = GetInventoryItemAtlas(tex, true)
        if source then
            rows[#rows+1] = {prefab=prefab, atlas=source, tex=tex, label=STRINGS.NAMES[string.upper(prefab)] or prefab}
        end
    end
    table.sort(rows, function(a, b) if a.label ~= b.label then return a.label < b.label end return a.prefab < b.prefab end)
    panel.rows = rows
    local function make()
        local cell = Widget("Ingredient")
        cell.button = fixedButton(cell, atlas, "cookbook_known.tex", "cookbook_known_selected.tex", 54, 54)
        cell.food = plate(cell.button, "cookbook_missing.tex", 0, 0, 44, 44)
        cell.button:SetOnClick(function() if cell.data then self:PinIngredient(cell.data.prefab) end end)
        cell.button:SetOnGainFocus(function()
            if cell.data and panel.grid then
                panel.grid:OnWidgetFocus(cell)
                self.recipe_hint:SetTruncatedString(cell.data.label, 390, nil, true)
            end
        end)
        cell.focus_forward = cell.button
        return cell
    end
    local function update(_, cell, row)
        cell.data = row
        show(cell.button, row ~= nil)
        if not row then cell:Disable(); return end
        cell:Enable()
        cell.food:SetTexture(row.atlas, row.tex)
        cell.food:ScaleToSize(44, 44)
        cell.button:SetHoverText(row.label)
    end
    panel.grid = scrollGrid(panel, -10, -52, {
        widget_width=58, widget_height=58, num_columns=6, num_visible_rows=4,
        force_peek=true, peek_percent=.18, scrollbar_offset=14, scrollbar_height_offset=-34,
        item_ctor_fn=make, apply_fn=update,
    })
    panel.grid:SetItemsData(rows)
    panel.clear = panel:AddChild(Templates.StandardButton(function()
        self.draft = {}
        self:RefreshPicker()
    end, tr("清空","Clear"), {118,40}))
    panel.clear:SetPosition(-72, -206)
    panel.done = panel:AddChild(Templates.StandardButton(function() self:ClosePins(true) end, tr("完成","Done"), {118,40}))
    panel.done:SetPosition(72, -206)
    panel:Hide()
    return panel
end

function Cookbook:OpenPins(id)
    if self.submitting or self.editing_diet or not self.order[id] then return end
    self.picking = id
    self.draft = {unpack(self.pins[id] or {})}
    self.catalog_grid:Hide()
    self.picker:Show()
    self:RefreshPicker()
    self.picker.grid:SetFocus()
end

function Cookbook:ClosePins(save)
    local id = self.picking
    if not id then return end
    if save then
        if #self.draft == Pins.MAX and not Pins.Makes(self.draft, id) then
            self.picker.preview:SetColour(.54, .12, .07, 1)
            return
        end
        self.pins[id] = #self.draft > 0 and {unpack(self.draft)} or nil
    end
    self.picking, self.draft = nil, nil
    self.picker:Hide()
    self.catalog_grid:Show()
    self:Refresh(false)
    if #self.selected_grid.items > 0 then self.selected_grid:SetFocus() end
end

function Cookbook:PinIngredient(prefab)
    if not self.picking or #self.draft >= Pins.MAX then return end
    self.draft[#self.draft+1] = prefab
    self:RefreshPicker()
end

function Cookbook:UnpinSlot(i)
    if not self.picking or not self.draft[i] then return end
    table.remove(self.draft, i)
    self:RefreshPicker()
end

function Cookbook:RefreshPicker()
    local panel, id = self.picker, self.picking
    if not id then return end
    local row = self.by_id[id]
    panel.title:SetTruncatedString(string.format(tr("为「%s」指定食材","Ingredients for %s"), row and row.label or id), 390, nil, true)
    for i, slot in ipairs(panel.slots) do
        local prefab = self.draft[i]
        local source = prefab and GetInventoryItemAtlas(prefab..".tex", true)
        if source then slot.food:SetTexture(source, prefab..".tex") else slot.food:SetTexture(atlas, "cookbook_missing.tex") end
        slot.food:ScaleToSize(46, 46)
        slot.food:SetTint(1, 1, 1, prefab and 1 or .25)
    end
    local text
    panel.preview:SetColour(UICOLOURS.BROWN_DARK)
    if #self.draft == 0 then
        text = tr("点下方食材放进锅里；留空则由奶奶自己配","Pick ingredients below; leave empty to let her choose")
    elseif #self.draft < Pins.MAX then
        text = string.format(tr("已指定 %d 样，其余由奶奶用家里的食材补齐","%d pinned; she fills the rest from home stock"), #self.draft)
    else
        local outcomes = Pins.Outcomes(self.draft)
        local names = {}
        for _,dish in ipairs(outcomes) do names[#names+1] = STRINGS.NAMES[string.upper(dish)] or dish end
        if Pins.Makes(self.draft, id) then
            text = #outcomes > 1 and string.format(tr("可能做成：%s","May cook: %s"), table.concat(names, " / "))
                or tr("这锅会做成这道菜","This pot makes the dish")
        else
            text = #names > 0 and string.format(tr("做不出这道菜，会变成：%s","Won't make it; would cook: %s"), table.concat(names, " / "))
                or tr("做不出这道菜","These four don't make the dish")
            panel.preview:SetColour(.54, .12, .07, 1)
        end
    end
    panel.preview:SetMultilineTruncatedString(text, 2, 400, nil, true)
end

-- Rows in pick order: dishes already on her menu first, then each dish in
-- the order it was picked.
function Cookbook:PickOrder()
    local rows, at = {}, self.picked_at or {}
    for i,row in ipairs(self.rows) do rows[i] = row end
    local index = {}
    for i,row in ipairs(rows) do index[row] = i end
    table.sort(rows, function(a, b)
        local x, y = at[a.id] or 0, at[b.id] or 0
        if x ~= y then return x < y end
        return index[a] < index[b]
    end)
    return rows
end

function Cookbook:Selection()
    return self.editing_diet and self.diet or self.order
end

function Cookbook:DietChanged()
    for _,row in ipairs(self.rows) do
        if self.diet[row.id] ~= self.saved_diet[row.id] then return true end
    end
    return false
end

function Cookbook:Matches(row)
    local filter = self.filter
    if filter == "all" then return true end
    if filter == "favorites" then return self.favorites[row.id] end
    if thresholds[filter] then return (row[filter] or 0) >= thresholds[filter] end
    for stat, cutoff in pairs(thresholds) do
        if (row[stat] or 0) >= cutoff then return false end
    end
    return true
end

function Cookbook:Describe(row)
    if row.cookable == false and not self.editing_diet then
        self.recipe_hint:SetTruncatedString(row.label.."  ·  "..tr("当前炊具做不了","Unavailable with her cookers"), 390, nil, true)
        return
    end
    self.recipe_hint:SetTruncatedString(string.format(tr("%s   饱食 %s   生命 %s   理智 %s",
        "%s   Hunger %s   Health %s   Sanity %s"), row.label, row.hunger or "?", row.health or "?", row.sanity or "?"), 390, nil, true)
end

function Cookbook:Refresh(reset)
    local catalog, selected = {}, {}
    local orderCount, dietCount = 0, 0
    local picks = self:Selection()
    for _,row in ipairs(self:PickOrder()) do
        if self:Matches(row) then catalog[#catalog+1] = row end
        if picks[row.id] then selected[#selected+1] = row end
        if self.order[row.id] then orderCount = orderCount + 1 end
        if self.diet[row.id] then dietCount = dietCount + 1 end
    end
    local stat = thresholds[self.filter] and self.filter
    table.sort(catalog, function(a, b)
        if self.favorites[a.id] ~= self.favorites[b.id] then return self.favorites[a.id] == true end
        if stat and (a[stat] or 0) ~= (b[stat] or 0) then return (a[stat] or 0) > (b[stat] or 0) end
        if a.label ~= b.label then return a.label < b.label end
        return a.id < b.id
    end)
    local title = self.tab_caption[self.filter] or tr("全部食谱","All recipes")
    if stat then title = title.." ≥ "..thresholds[stat] end
    self.catalog_title:SetString(title.."  ·  "..#catalog)
    self.catalog_hint:SetString(self.filter == "all"
        and tr("点菜品选择，先选的先做；点星标收藏","Select dishes; she cooks them in the order picked. Star one to keep it first.")
        or tr("再点当前书签可查看全部食谱","Select this bookmark again to see all recipes."))
    self.selected_title:SetString((self.editing_diet and tr("奶奶的菜单","Wickerbottom’s menu")
        or tr("当前任务","Current task")).."  ·  "..#selected)
    local hint = self.waiting_for_server and tr("仍在等待服务器，可合上后查看当前任务。",
        "Still waiting. You can close the book and check the current order.")
        or self.submitting and tr("正在提交，可以先合上食谱。","Sending. You can close the book.")
        or self.submission_error or (self.editing_diet
        and tr("需要用餐时，优先做或吃这些菜","Her first choices when she needs a meal")
        or tr("每道一锅，成品放入家中冰箱","One batch of each for the home ice box"))
    self.selected_hint:SetColour(self.submission_error and {.54, .12, .07, 1} or UICOLOURS.BROWN_DARK)
    self.selected_hint:SetMultilineTruncatedString(hint, 2, 318, nil, true)
    self.counts:SetString(string.format(tr("当前任务 %d 道  ·  自用菜单 %d 道","Current task %d  ·  Her menu %d"), orderCount, dietCount))
    self.empty:SetString(self.editing_diet and tr("从左页选择奶奶爱吃的菜","Choose her meals on the left")
        or tr("从左页选择要做的菜","Choose dishes on the left"))
    show(self.empty, #selected == 0)
    self.no_recipes:SetString(self.filter == "favorites" and tr("点菜品上的星标即可收藏","Star a recipe to add it here")
        or tr("这个分类中还没有料理","No dishes in this category"))
    show(self.no_recipes, #catalog == 0)
    if reset then self.recipe_hint:SetString("") end
    self.catalog_grid:SetItemsData(catalog)
    self.selected_grid:SetItemsData(selected)
    if reset then
        self.catalog_grid:ScrollToDataIndex(1)
        self.selected_grid:ScrollToDataIndex(1)
    end
    if #catalog == 0 then self.recipe_hint:SetString("") end
    self.confirm_button:SetText(self.submitting and tr("提交中…","Sending…") or tr("确定","Confirm"))
    if not self.submitting and (orderCount > 0 or self:DietChanged()) then
        self.confirm_button:Enable()
    else
        self.confirm_button:Disable()
    end
    for id, tab in pairs(self.tabs) do
        local tex = self.filter == id and "quagmire_recipe_tab_active.tex" or "quagmire_recipe_tab_inactive.tex"
        if tab.image_normal ~= tex then tab:SetTextures(atlas, tex, "quagmire_recipe_tab_active.tex") end
    end
    for id, tab in pairs(self.destinations) do
        local active = (id == "diet") == self.editing_diet
        show(tab.selected_edge, active)
        if active then
            tab.ribbon:SetTint(.84,.66,.42,1)
            tab.caption:SetColour(UICOLOURS.BROWN_DARK)
        else
            tab.ribbon:SetTint(.39,.27,.17,1)
            tab.caption:SetColour(UICOLOURS.GOLD)
        end
    end
end

function Cookbook:SetBookmark(id)
    if self.submitting or not self.tabs[id] then return end
    self.filter = self.filter == id and "all" or id
    self:Refresh(true)
end

function Cookbook:SetDestination(id)
    if self.picking then self:ClosePins(true) end
    if self.submitting or not self.destinations[id] or self.editing_diet == (id == "diet") then return end
    self.selected_scroll[self.editing_diet and "diet" or "task"] = self.selected_grid.current_scroll_pos
    self.editing_diet = id == "diet"
    self:Refresh(false)
    self.selected_grid:ScrollToScrollPos(math.min(self.selected_scroll[id], self.selected_grid.end_pos))
end

function Cookbook:ToggleFavorite(id)
    if self.submitting or not self.by_id[id] then return end
    local on = not self.favorites[id]
    self.favorites[id] = on or nil
    self.options.onFavorite(id, on)
    self:Refresh(false)
end

function Cookbook:ToggleDish(id)
    local row = self.by_id[id]
    if self.submitting or not row then return end
    local picks = self:Selection()
    if not self.editing_diet and not picks[id] and row.cookable == false then
        self:Describe(row)
        return
    end
    picks[id] = not picks[id] or nil
    -- The order she cooks in is the order dishes were picked.
    if picks[id] then
        self.pick_serial = (self.pick_serial or 0) + 1
        self.picked_at = self.picked_at or {}
        self.picked_at[id] = self.pick_serial
    end
    if not self.editing_diet and not picks[id] then
        self.pins[id] = nil
        if self.picking == id then self:ClosePins(false) end
    end
    self.submission_error = nil
    self:Refresh(false)
end

function Cookbook:Close()
    TheFrontEnd:PopScreen(self)
end

function Cookbook:Submit()
    if self.submitting then return end
    if self.options.isValid and not self.options.isValid() then self:Close(); return end
    local order = {}
    local menu = self:DietChanged() and {} or nil
    for _,row in ipairs(self:PickOrder()) do
        if self.order[row.id] then order[#order+1] = Pins.Encode(row.id, self.pins[row.id]) end
        if menu and self.diet[row.id] then menu[#menu+1] = row.id end
    end
    if #order == 0 and not menu then return end
    if self.picking then self:ClosePins(true) end
    self.submitting = true
    self.waiting_for_server = false
    self.submission_error = nil
    self:Refresh(false)
    if not self.options.onConfirm(order, menu) then self:CompleteSubmission(false) end
end

function Cookbook:WaitingForServer()
    if not self.submitting or self.waiting_for_server then return end
    self.waiting_for_server = true
    self:Refresh(false)
    if TheInput:ControllerAttached() then self.back_button:SetFocus() end
end

function Cookbook:CompleteSubmission(ok, message, latestDiet)
    if not self.submitting then return end
    self.submitting = false
    self.waiting_for_server = false
    if ok then
        self:Close()
        return
    end
    if latestDiet then
        local rebased = copySet(latestDiet)
        for _,row in ipairs(self.rows) do
            local id = row.id
            if self.saved_diet[id] ~= self.diet[id] then rebased[id] = self.diet[id] end
        end
        self.saved_diet = copySet(latestDiet)
        self.diet = rebased
        self.submission_error = tr("菜单已更新，请核对后再确定。","Her menu changed. Review it and confirm again.")
        self:SetDestination("diet")
    else
        local zh, en = (message or ""):match("^(.-) / (.+)$")
        self.submission_error = zh and tr(zh, en) or message or tr("提交失败，请重试。","Could not submit. Please try again.")
    end
    self:Refresh(false)
end

function Cookbook:OnControl(control, down)
    if self.submitting then
        if not down and (control == CONTROL_MENU_BACK or control == CONTROL_CANCEL) then
            self:Close()
        elseif self.back_button.focus then
            self.back_button:OnControl(control, down)
        end
        return true
    end
    if Cookbook._base.OnControl(self, control, down) then return true end
    if down then return false end
    if control == CONTROL_CANCEL or control == CONTROL_MENU_BACK then
        if self.picking then self:ClosePins(false) else self:Close() end
    elseif control == CONTROL_MENU_MISC_1 then
        for _,cell in ipairs(self.catalog_grid:GetListWidgets()) do
            if cell.focus and cell.data then self:ToggleFavorite(cell.data.id); return true end
        end
        return false
    elseif control == CONTROL_MENU_L2 or control == CONTROL_MENU_R2 then
        local index = 0
        for i, def in ipairs(bookmarks) do if self.tabs[def[1]].focus then index = i end end
        local nextIndex = (index + (control == CONTROL_MENU_R2 and 0 or -2)) % #bookmarks + 1
        self.tabs[bookmarks[nextIndex][1]]:SetFocus()
    else
        return false
    end
    return true
end

function Cookbook:GetHelpText()
    local function key(control) return TheInput:GetLocalizedControl(TheInput:GetControllerID(), control) end
    return key(CONTROL_MENU_MISC_1).." "..tr("收藏","Favorite").."    "
        ..key(CONTROL_MENU_L2).."/"..key(CONTROL_MENU_R2).." "..tr("书签","Bookmarks").."    "
        ..key(CONTROL_CANCEL).." "..STRINGS.UI.HELP.BACK
end

return Cookbook
