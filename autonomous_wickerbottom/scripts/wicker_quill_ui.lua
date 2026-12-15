-- The native USESPELLBOOK wheel runs on the client. Area orders commit only
-- when the issuing player actually performs the stock ground CASTAOE action.
local Quill = {}
local Feedback=require("wicker_feedback")
local Target = require("wicker_quill_target")
local namespace = "wicker_player_orders"
-- A colon cannot be part of a recipe ID. Empty string means clear the menu.
-- The game's mod RPC transport decodes a boolean false as a nil argument.
local noDietChange = ":"
-- The cookbook's "clear the player's menu"; an empty list means no change,
-- as it did when the list was a one-off order.
local clearPlayerMenu = "-"
local function wheelAtlas()
    return "images/wickerbottom_folio_rim.xml"
end

-- The native wheel starts at twelve o'clock and proceeds clockwise.
local commands = {
    {"farm_menu", "农务", "Farm work", "dragonfruit.tex"},
    {"harvest", "采收这片作物", "Harvest this area", "wickerbottom_harvest_twigs.tex", wheelAtlas},
    {"cook_menu", "做饭", "Cooking", "meatballs.tex"},
    {"beefalo_menu", "照料皮弗娄牛", "Train a beefalo", "beef_bell.tex"},
    {"manure_menu", "粪肥", "Manure", "poop.tex"},
    {"bulbs", "补充荧光果", "Restock light bulbs", "lightbulb.tex"},
    {"axe_menu", "开采、砍伐和挖掘", "Mining, chopping and digging", "axe.tex"},
    {"battle_menu", "战斗", "Combat", "spear.tex"},
    {"read_menu", "读书", "Read a book", "book_silviculture.tex"},
    {"manage_menu", "查看或撤回指令", "View or cancel order", "papyrus.tex"},
}
local needsPoint = Target.Kinds
local dollOutfit = {
    beef_body="beefalo_body_doll", beef_head="beefalo_head_doll", beef_horn="beefalo_horn_doll",
    beef_feet="beefalo_feet_doll", beef_tail="beefalo_tail_doll",
}
local function beefalo(tendency, saddle, outfit)
    return {bank="beefalo", build="beefalo_domesticated", hide={"HEAT"},
        override=tendency and "beefalo_personality_"..tendency, saddle=saddle, outfit=outfit}
end
local submenus = {
    manage_menu = {
        {"status", "查看当前指令和进度", "View current order and progress", "wicker_order_lens.tex", atlas="images/wicker_order_lens.xml"},
        {"cancel", "撤回当前指令", "Cancel current order", "close.tex", atlas="images/global_redux.xml", tint={1,.23,.24,1}},
        {"move", "走到指定地点", "Move to point", "cane.tex"},
        {"standby", "待机：到指定地点等候", "Stand by at a point", "tent.tex"},
        {"online", "召唤奶奶（玩家上线）", "Summon Wickerbottom (log in)", "lifeinjector.tex"},
        {"offline", "到指定地点下线（身上物品掉在那里）", "Log out at a point (drops belongings there)", "bedroll_straw.tex"},
        {"map_move", "在地图上选目的地，让她过去", "Pick a destination on the map", "compass.tex"},
        {"swap", "交换控制权：你操控奶奶，她操控你的角色", "Swap control: you play Wickerbottom, she plays your character", "waxwelljournal.tex"},
        {"home_area", "把这里也当作家来维护（半径一格地皮，再标一次取消）", "Look after this spot as home (one turf; mark again to clear)", "homesign.tex"},
        {"avoid_area", "以后干活和走路都避开这里（半径一格地皮，再标一次取消）", "Keep out of this spot for work and walking (one turf; mark again to clear)", "trap_teeth.tex"},
        {"collect", "收纳并整理这里的物品（半径一格地皮；背包直接背上）", "Collect and put away the items here (one turf; a backpack is worn)", "backpack.tex"},
        {"report", "报告异常（保存奶奶的决策记录）", "Report issue (save her decision trace)", "featherpencil.tex"},
        {"follow", "跟随：跟着你走，你打什么她帮着打", "Follow: she walks with you and joins your fights", "torch.tex"},
    },
    -- Combat: gear up, the stance every fight follows, and a hunt order.
    battle_menu = {
        {"battle", "做好战斗准备（备齐武器和护甲）", "Prepare for combat (weapons and armor)", "spear.tex"},
        {"stance", "坚守阵地：遇敌就地迎战，血量低于两成才撤", "Hold ground: stand and fight; leave only below 20% health", "wall_stone_item.tex", choice="hold"},
        {"stance", "标准：打得过就打，打不过就撤", "Balanced: fight what she can beat, leave the rest", "armorwood.tex", choice="normal"},
        {"stance", "优先存活：能跑就跑，每口都躲", "Survival first: run whenever she can, dodge every bite", "bandage.tex", choice="survive"},
        {"hunt", "讨伐目标：标记一只敌对生物，她去把它打死", "Hunt a target: mark a hostile creature for her to kill", "spear_wathgrithr.tex"},
    },
    farm_menu = {
        {"till", "锄这片田", "Till this area", "golden_farm_hoe.tex"},
        {"water", "给这片作物浇水", "Water these crops", "wateringcan.tex"},
        {"plant", "在这片田播种（先用她背包里的种子）", "Sow this plot (her pack's seeds first)", "dragonfruit_seeds.tex"},
        {"tend", "照料这片作物", "Tend these crops", "friendlyfruitfly.png", GetMinimapAtlas},
    },
    axe_menu = {
        {"mine", "开采矿物", "Mine this area", "pickaxe.tex"},
        {"chop", "砍这片树", "Chop trees here", "axe.tex"},
        {"dig", "挖掘", "Dig this area", "shovel.tex"},
    },
    beefalo_menu = {
        {"beefalo", "战牛", "Ornery", beefalo("ornery","saddle_war"), choice="ornery"},
        {"beefalo", "行牛", "Rider", beefalo("docile","saddle_race"), choice="rider"},
        {"beefalo", "宠物牛", "Pudgy", beefalo("pudgy",nil,dollOutfit), choice="pudgy"},
        {"beefalo", "普通牛", "Default", beefalo(), choice="default"},
    },
    cook_menu = {
        {"cook", "自定义食谱（奶奶的菜单与玩家的菜单）", "Custom recipes (her menu and the player’s menu)", "cookbook.tex"},
        {"cook_now", "按玩家的菜单做饭，用完多余的食材", "Cook the player’s menu with the spare ingredients", "meatballs.tex"},
    },
    manure_menu = {
        {"manure", "喂疯猪换便便", "Feed a werepig for manure", {bank="pigman",build="pig_build",hide={"hat","ARM_carry_up","ARM_carry"}}},
        {"pasture_manure", "去草原捡便便", "Collect manure on the savanna", {bank="beefalo",build="beefalo_build",hide={"HEAT"}}},
        {"fertilize", "给这片农田或植株施肥", "Fertilize crops or plants here", "fertilizer.tex"},
    },
}
local api
local standingBy, relabelStandby, following
local function label(zh, en)
    return LOC.GetLocaleCode():sub(1, 2) == "zh" and zh or en
end

local function isQuillOf(inst, player)
    return require("wicker_guide_inventory").HeldBy(inst,player)
end

local function feedback(player, text)
    if player and player.userid and text then
        api.SendModRPCToClient(api.GetClientModRPC(namespace, "feedback"), player.userid, text)
    end
end

local function orderArgs(player,kind,quantity,book,item)
    local args = {}
    if kind == "bulbs" or kind == "manure" then
        if type(quantity) ~= "number" or quantity < 1 or quantity > 2147483647 or quantity ~= math.floor(quantity)
            or (kind == "bulbs" and quantity > 999) then
            return nil,"数量无效。 / Invalid quantity."
        end
        args.quantity = quantity
    end
    if kind == "manure" then
        if type(item) ~= "table" or not item.IsValid or not item:IsValid() or not item.components.inventoryitem
            or item.components.inventoryitem:GetGrandOwner() ~= player then
            return nil,"物资已不在你的背包里。 / The selected stack is no longer in your pack."
        end
        args.item = item
    elseif kind == "cook" then
        args.dishes, args.pins = require("wicker_dish_pins").Split(require("wicker_command_recipes").Decode(book))
        if not args.dishes then return nil,"请选择至少一道料理 / Select at least one dish" end
    elseif kind == "read" then
        if type(book) ~= "string" or not require("wicker_books").Rules[book] then
            return nil,"请选择可用的魔法书 / Choose a supported spellbook"
        end
        args.book = book
    elseif kind == "beefalo" and book and book ~= "" then
        args.tendency = book
    elseif kind == "stance" then
        if not require("wicker_combat_stance").Valid(book) then
            return nil,"请选择战斗姿态 / Choose a combat stance"
        end
        args.mode = book
    end
    return args
end

local function commit(player,quill,kind,args,pos)
    if not isQuillOf(quill,player) then return false end
    if needsPoint[kind] then
        if not pos or not Target.ValidPoint(pos.x,pos.z) then
            Feedback.Refused(player,kind,"请选择可通行的地面 / Choose passable ground")
            return false
        end
        args.x,args.z = pos.x,pos.z
    end
    local ok,message = require("wicker_player_orders").Issue(player,quill,kind,args)
    if ok then feedback(player,message) end
    return ok
end

local function issue(player,quill,kind,quantity,book,x,z,item)
    if not player or not isQuillOf(quill,player) or type(kind)~="string" or needsPoint[kind] then return end
    -- Cook the player's saved menu: the order reads it on the server.
    if kind == "cook_now" then return commit(player,quill,"cook",{fromMenu=true}) end
    -- A destination picked on the map: the same move order, from any distance.
    if kind == "map_move" then
        if type(x) ~= "number" or type(z) ~= "number" or not Target.ValidPoint(x,z) then
            return Feedback.Refused(player,"move","请在地图上选可通行的陆地 / Pick passable land on the map")
        end
        return commit(player,quill,"move",{},{x=x,z=z})
    end
    local args,reason = orderArgs(player,kind,quantity,book,item)
    if not args then return Feedback.Refused(player,kind,reason) end
    return commit(player,quill,kind,args)
end

local function aim(player,quill,kind,quantity,book,x,z,item)
    if not player or not isQuillOf(quill,player) or not needsPoint[kind] then return end
    quill._wickerAim = nil
    if not Target.ValidPoint(x,z) then return Feedback.Refused(player,kind,"请选择可通行的地面 / Choose passable ground") end
    local args,reason = orderArgs(player,kind,quantity,book,item)
    if not args then return Feedback.Refused(player,kind,reason) end
    Target.Stage(player,quill,kind,args,x,z)
end

local function supplies(player,quill,kind,ticket)
    if not player or type(ticket)~="number" then return end
    local slots=require("wicker_player_orders").SupplyList(player,quill,kind)
    if slots then
        api.SendModRPCToClient(api.GetClientModRPC(namespace,"supply_list"),player.userid,ticket,kind,slots)
    end
end

local function visibleBooks(player, quill, ticket)
    if not player or not player.userid or not isQuillOf(quill,player) or type(ticket) ~= "number" then return end
    local world = TheWorld.components
    local actor = world.wicker_survivor and world.wicker_survivor.actor
    local eligible, names = {}, {}
    local books = require("wicker_books")
    if actor and actor:IsValid() then
        local function inspect(src)
            if not src then return end
            for slot = 1, src:GetNumSlots() do
                local item = src:GetItemInSlot(slot)
                if item and not item.components.inventoryitem.islockedinslot and books.HasSpareUse(item) then
                    eligible[item.prefab] = true
                end
            end
        end
        local inventory = actor.components.inventory
        inspect(inventory)
        inspect(inventory:GetOverflowContainer())
        local home = world.wicker_hearth and world.wicker_hearth:GetHome()
        if home then
            local radius = require("wicker_home_range").StorageRadius
            for _, station in ipairs(TheSim:FindEntities(home.x,0,home.z,radius,{"structure"},{"INLIMBO","burnt","fire"})) do
                if station.prefab == "bookstation" then inspect(station.components.container) end
            end
        end
    end
    -- The shelf determines whether she can read now. The catalog covers every
    -- loaded vanilla spellbook, including a legacy copy preserved in a save.
    for name in pairs(books.Rules) do
        if Prefabs==nil or Prefabs[name] then names[#names+1]=name end
    end
    table.sort(names)
    local ranges,ready={},{}
    for i,name in ipairs(names) do
        ranges[i]=tostring(books.Rules[name].range)
        if eligible[name] then ready[#ready+1]=name end
    end
    api.SendModRPCToClient(api.GetClientModRPC(namespace,"book_list"), player.userid, ticket,
        table.concat(names,","),table.concat(ranges,","),table.concat(ready,","))
end

local function visibleDishes(player,quill,ticket)
    if not player or not player.userid or not isQuillOf(quill,player) or type(ticket)~="number" then return end
    local open=player._wickerCookbook
    if not open or open.ticket~=ticket or open.guide~=quill then
        player._wickerCookbook={guide=quill,ticket=ticket,generation=quill._wickerAimGeneration}
    end
    local recipes=require("wicker_command_recipes")
    local state=TheWorld.components.wicker_survivor
    local available,cookers=recipes.Available()
    local pages=recipes.CatalogPages(available,state and state.preferredDishes,
        state and state.playerDishes,state and state.playerPins)
    for i,page in ipairs(pages) do
        api.SendModRPCToClient(api.GetClientModRPC(namespace,"dish_list"),player.userid,ticket,i,#pages,
            table.concat(page.ids,","),table.concat(page.diet,","),table.concat(page.stats,","),table.concat(page.player,","),table.concat(cookers,","))
    end
end

local function validateDiet(wire,baseline)
    local state=TheWorld.components.wicker_survivor
    local travel=TheWorld.components.wicker_shard_travel
    if not state or travel and (not travel:OwnsPlayer() or travel.leaving or travel.incoming or travel.outbox and not state.actor) then
        return nil,"请在奶奶所在的分片设置菜单 / Set her menu on her current shard"
    end
    local recipes=require("wicker_command_recipes")
    local available=recipes.Catalog(recipes.Available())
    local selected=wire=="" and {} or recipes.Selection(recipes.Decode(wire),available)
    if not selected then return nil,"菜单中有无效料理 / Unavailable dish in the menu" end
    -- A second player may have edited the same shared menu while the book was open.
    local previous,unavailable={},{}
    for _,id in ipairs(state.preferredDishes or {}) do
        local dest=available[id] and previous or unavailable
        dest[#dest+1]=id
    end
    table.sort(previous)
    local current=table.concat(previous,",")
    if baseline~=current then
        return nil,"菜单已更新，请核对后再确定 / Her menu changed. Review it and confirm again.",current
    end
    if #selected>0 then
        for _,id in ipairs(unavailable) do selected[#selected+1]=id end
    end
    return selected
end

local function saveDiet(selected)
    TheWorld.components.wicker_survivor.preferredDishes=selected
    return #selected==0 and "已清空奶奶的菜单 / Her menu was cleared" or "已保存奶奶的菜单 / Her menu was saved"
end

-- Older open books can finish a diet-only edit through their existing handler.
local function setDiet(player,quill,wire,baseline)
    if not player or not player.userid or player:HasTag("playerghost") or not isQuillOf(quill,player) then return end
    local selected,reason=validateDiet(wire,baseline)
    if selected then feedback(player,saveDiet(selected)) else Feedback.Refused(player,"cookbook",reason) end
end

local function submitCookbook(player,quill,ticket,orderWire,dietWire,baseline,attempt)
    if not player or not player.userid or type(ticket)~="number" then return end
    local function reply(ok,message,latest)
        if not ok then Feedback.Refused(player,"cookbook",message) end
        api.SendModRPCToClient(api.GetClientModRPC(namespace,"cookbook_result"),player.userid,ticket,
            ok and "ok" or "error",message,latest or noDietChange,attempt)
    end
    local open=player._wickerCookbook
    if not open or open.ticket~=ticket or open.guide~=quill or open.generation~=quill._wickerAimGeneration
        or not isQuillOf(quill,player) or player:HasTag("playerghost") then
        return reply(false,"请重新打开自己的指南 / Reopen your Guide")
    end
    if dietWire==nil or dietWire==false then dietWire=noDietChange end
    if orderWire==nil or orderWire==false or orderWire=="" then orderWire=noDietChange end
    if open.receipt then
        if open.orderWire==orderWire and open.dietWire==dietWire then return reply(true,open.receipt) end
        return reply(false,"这本食谱已提交，请重开指南 / This cookbook was submitted. Reopen the Guide.")
    end
    local menu,reason,latest
    if dietWire~=noDietChange then
        menu,reason,latest=validateDiet(dietWire,baseline)
        if not menu then return reply(false,reason,latest) end
    end
    -- One server callback commits both menus. Cooking starts from the wheel.
    local message
    if orderWire~=noDietChange then
        local state=TheWorld.components.wicker_survivor
        if orderWire==clearPlayerMenu then
            state.playerDishes,state.playerPins={},nil
            message="已清空玩家的菜单 / The player’s menu was cleared"
        else
            local dishes,pins=require("wicker_dish_pins").Split(require("wicker_command_recipes").Decode(orderWire))
            local available,cookers=require("wicker_command_recipes").Available()
            dishes=dishes and require("wicker_command_recipes").Selection(dishes,available)
            if not dishes then return reply(false,"请选择她的锅能做的料理 / Choose dishes her crock pots can make") end
            local clean,why=require("wicker_dish_pins").Validate(pins,dishes,cookers)
            if not clean then return reply(false,why) end
            state.playerDishes,state.playerPins=dishes,next(clean) and clean or nil
            message="已保存玩家的菜单 / The player’s menu was saved"
        end
    elseif not menu then
        return reply(false,"菜单没有变化 / Nothing changed")
    end
    if menu then
        local saved=saveDiet(menu)
        message=message and (saved.." · "..message) or saved
    end
    open.receipt,open.orderWire,open.dietWire=message,orderWire,dietWire
    reply(true,message)
end

local function send(quill, kind, args)
    args = args or {}
    if kind=="supplies" then
        api.SendModRPCToServer(api.GetModRPC(namespace,kind),quill,args.kind,args.ticket)
        return
    end
    if kind=="cookbook_submit" then
        api.SendModRPCToServer(api.GetModRPC(namespace,kind),quill,args.ticket,
            args.dishes and (#args.dishes>0 and table.concat(args.dishes,",") or clearPlayerMenu) or noDietChange,
            args.diet and table.concat(args.diet,",") or noDietChange,args.baseline,args.attempt)
        return
    end
    if kind=="diet" then
        api.SendModRPCToServer(api.GetModRPC(namespace,"diet"),quill,table.concat(args.dishes,","),args.baseline)
        return
    end
    if needsPoint[kind] and TheWorld.ismastersim then
        -- A listen-server's own CASTAOE can begin in this same input callback.
        aim(ThePlayer,quill,kind,args.quantity,args.book,args.x,args.z,args.item)
    else
        local rpc = needsPoint[kind] and "aim" or "issue"
        api.SendModRPCToServer(api.GetModRPC(namespace,rpc), quill, kind, args.quantity or 0,
            kind=="cook" and table.concat(args.dishes,",") or args.book or args.tendency or "", args.x or 0, args.z or 0, args.item)
    end
end

local function catalog(quill, ticket)
    api.SendModRPCToServer(api.GetModRPC(namespace,"dishes"), quill, ticket)
end

local GuideAnimation = require("wicker_guide_animation")
-- Stock sprite size and centering offsets in unscaled wheel-button coordinates.
local iconDrop = 3
local iconFit = {
    till = {67, 0, 6},
    plant = {63, -4, 1},
    water = {69, -4, 0},
    tend = {73, -6, 3},
    harvest = {81, 0, 5},
    cook = {64, -2, 4},
    cook_now = {72, -2, 10},
    map_move = {66, -2, 4},
    swap = {70, 0, 3},
    home_area = {70, 0, 3},
    avoid_area = {70, 0, 3},
    collect = {70, 0, 3},
    cook_menu = {72, -2, 10},
    beefalo_menu = {75, -1, 4},
    farm_menu = {78, -2, 5},
    mine = {76, -1, 5},
    dig = {76, -1, 5},
    manure_menu = {77, -3, 15},
    fertilize = {73, 0, 5},
    bulbs = {101, -2, 9},
    chop = {82, -1, 9},
    battle = {61, -1, 2},
    battle_menu = {61, -1, 2},
    stance = {68, 0, 3},
    hunt = {70, 0, 3},
    read = {79, -3, 2},
    manage_menu = {69, -2, 6},
    move = {74, 0, 4},
    online = {70, 0, 3},
    offline = {70, 0, 3},
    standby = {70, 0, 3},
    follow = {70, 0, 3},
    status = {82, 0, 3},
    cancel = {70, 0, 3},
    report = {72, 0, 3},
}

-- The idle builds include invisible equipment symbols in GetVisualBB().
-- Position their visible silhouettes relative to the feet in this frozen pose.
local portraitFit={
    pigman={scale=.24,x=1,y=-40},
    beefalo={scale=.118,x=-2,y=-31},
}
iconFit.axe_menu = iconFit.chop
iconFit.read_menu = iconFit.read

local function creaturePortrait(parent,model)
    local UIAnim=require("widgets/uianim")
    local portrait=parent:AddChild(UIAnim())
    portrait:SetFacing(model.saddle and FACING_RIGHT or FACING_DOWN)
    local anim=portrait:GetAnimState()
    anim:SetBank(model.bank)
    anim:SetBuild(model.build)
    if model.override then anim:AddOverrideBuild(model.override) end
    if model.outfit then
        require("components/skinner_beefalo")
        SetBeefaloSkinsOnAnim(anim,model.outfit)
    end
    if model.saddle then anim:OverrideSymbol("swap_saddle",model.saddle,"swap_saddle") end
    anim:SetPercent("idle_loop",0)
    for _,symbol in ipairs(model.hide) do anim:Hide(symbol) end
    local fit=portraitFit[model.bank]
    portrait:SetScale(fit.scale)
    portrait:SetPosition(fit.x,fit.y)
    portrait:SetClickable(false)
end

local function wheelButton(row)
    local kind, icon = row[1], row[4]
    local getAtlas = row[5] or GetInventoryItemAtlas
    local title = label(row[2],row[3])
    local training = kind=="beefalo"
    local entry = {
        label=title, atlas=wheelAtlas(), normal="wickerbottom_folio_rim.tex",
        widget_scale=training and .80 or .50, hit_radius=68,
        postinit=function(button)
            if type(icon)=="table" then
                creaturePortrait(button.image,icon)
            else
                local fit = iconFit[kind]
                local Image = require("widgets/image")
                local item = button.image:AddChild(Image(row.atlas or getAtlas(icon), icon))
                if row.tint then item:SetTint(unpack(row.tint)) end
                item:SetSize(fit[1], fit[1])
                item:SetPosition(fit[2], fit[3] - iconDrop)
                item:SetClickable(false)
            end
            if training then
                local Text = require("widgets/text")
                local caption = button:AddChild(Text(CHATFONT_OUTLINE,30,title))
                caption:SetPosition(0,-82)
                caption:SetClickable(false)
            end
            button:SetImageNormalColour(1, 1, 1, 1)
            button:SetFocusScale(1.05, 1.05, 1)
        end,
    }
    if training then
        entry.onfocus = function()
            entry.widget:MoveTo(entry.pos,entry.focus_pos,.1)
            return true -- this button already displays its name
        end
    end
    return entry
end

local bookNotes = {
    book_moon={" · 全地表"," · Entire surface"},
    book_rain={" · 分片天气与局部湿田"," · Shard weather and local watering"},
    book_fish={" · 鱼群生成中心"," · School spawn centers"},
}
local function bookCommands()
    local rows = {}
    for i,id in ipairs(require("wicker_book_catalog").Ordered) do
        if Prefabs[id] then
            local title = STRINGS.NAMES[id:upper()] or id
            rows[#rows+1] = {"read", title, title, id..".tex", choice=id, catalogIndex=i}
        end
    end
    return rows
end

-- Opening a library shows the full catalog immediately. Refresh stock labels
-- from this shard without delaying a click or filtering out absent books.
local libraryTicket, openLibrary = 0, nil
local function refreshLibrary(ticket, names, ranges, ready)
    if not openLibrary or ticket ~= libraryTicket or not ThePlayer or not ThePlayer.HUD then return end
    local stocked = {}
    for id in (ready or ""):gmatch("[^,]+") do stocked[id] = true end
    local bookRanges = {}
    local nextRange = ranges:gmatch("[^,]+")
    for id in names:gmatch("[^,]+") do bookRanges[id] = tonumber((nextRange())) end
    openLibrary.quill._wickerBookRanges = bookRanges
    local wheel = ThePlayer.HUD.controls.spellwheel
    for _,child in ipairs(openLibrary.items) do
        local missing = GetValidRecipe(child.book) and label("（无书，先制作）", " (no copy; she makes one first)")
            or label("（待备书）", " (awaiting a copy)")
        child.label = child.description .. (stocked[child.book] and "" or missing)
        if wheel.selected_label._currentwidget == child.widget then wheel.selected_label:SetString(child.label) end
    end
end

-- The Guide replicates the combat stance (1 hold, 2 balanced, 3 survival
-- first); the menu marks the current one.
local function relabelStance(inst)
    local buttons = inst._wickerStanceButtons
    if not buttons then return end
    local i = inst._wickerStance and inst._wickerStance:value() or 0
    local current = require("wicker_combat_stance").Order[i] or "normal"
    for mode,child in pairs(buttons) do
        child.label = child.title .. (mode==current and label("（当前）"," (current)") or "")
    end
end

-- The Guide replicates whether she is standing by. Its button then reads
-- End stand-by and ends it without aiming.
standingBy = function(inst)
    return inst._wickerStandby ~= nil and inst._wickerStandby:value()
end
following = function(inst)
    return inst._wickerFollow ~= nil and inst._wickerFollow:value()
end
relabelStandby = function(inst)
    local swap = inst._wickerSwapButton
    if swap then
        local swapped = ThePlayer ~= nil and ThePlayer:HasTag(require("wicker_control_swap").TAG)
        swap.label = swapped and label("换回控制权，回到你自己的角色", "Swap back to your own character")
            or label("交换控制权：你操控奶奶，她操控你的角色", "Swap control: you play Wickerbottom, she plays your character")
    end
    local follow = inst._wickerFollowButton
    if follow then
        follow.label = following(inst) and label("停止跟随，恢复日常活动", "Stop following and resume her routine")
            or label("跟随：跟着你走，你打什么她帮着打", "Follow: she walks with you and joins your fights")
    end
    local button = inst._wickerStandbyButton
    if not button then return end
    button.label = standingBy(inst) and label("解除待机，恢复日常活动", "End stand-by and resume her routine")
        or label("待机：到指定地点等候", "Stand by at a point")
end

local function attachMenu(button, parent, rows, inst, index, casts)
    local wheel = inst.components.spellbook
    local children = {}
    local radius = parent=="beefalo_menu" and 136 or 92
    if parent=="read_menu" or parent=="manage_menu" then radius = math.max(92, #rows*11) end
    button.nestedwheel = {name="wicker_"..parent:gsub("_menu$",""),items=children,r=radius,f=radius+5}
    for i,row in ipairs(rows) do
        local kind, choice = row[1], row.choice
        local child = wheelButton(row)
        children[#children+1] = child
        if kind=="read" then
            child.book,child.title = choice,child.label
            local note = bookNotes[choice]
            child.description = child.title .. (note and label(unpack(note)) or "")
            child.label = child.description
        end
        local spellId = index
        if needsPoint[kind] then
            -- Leave a gap after the root array. Use the full catalog position so
            -- filtering a missing prefab never changes the IDs of later books.
            spellId = index + #commands*(1 + (row.catalogIndex or i))
            casts[spellId] = {wickerOrder=kind, book=choice, onselect=function(quill)
                Target.Select(quill,child.title or child.label)
            end}
        end
        child.execute = function()
            if kind=="standby" and standingBy(inst) then
                -- While she stands by, the same button ends it at once.
                wheel:SelectSpell(index)
                wheel:SetSpellName(child.label)
                require("wicker_quill_dialogs").Choose(inst,"end_standby",send,catalog)
                return
            end
            if kind=="follow" and following(inst) then
                wheel:SelectSpell(index)
                wheel:SetSpellName(child.label)
                require("wicker_quill_dialogs").Choose(inst,"end_follow",send,catalog)
                return
            end
            wheel:SelectSpell(spellId)
            wheel:SetSpellName(child.title or child.label)
            require("wicker_quill_dialogs").Choose(inst,kind,send,catalog,choice)
        end
        if kind=="standby" then inst._wickerStandbyButton = child end
        if kind=="follow" then inst._wickerFollowButton = child end
        if kind=="stance" then
            child.title = child.label
            inst._wickerStanceButtons = inst._wickerStanceButtons or {}
            inst._wickerStanceButtons[choice] = child
        end
        if kind=="swap" then inst._wickerSwapButton = child end
    end
    if parent=="manage_menu" then
        local draw = button.postinit
        button.postinit = function(widget)
            draw(widget)
            local nativeClick = widget.onclick
            widget.onclick = function(...)
                relabelStandby(inst)
                return nativeClick(...)
            end
        end
    end
    if parent=="battle_menu" then
        relabelStance(inst)
        local draw = button.postinit
        button.postinit = function(widget)
            draw(widget)
            local nativeClick = widget.onclick
            widget.onclick = function(...)
                relabelStance(inst)
                return nativeClick(...)
            end
        end
    end
    if parent=="read_menu" then
        local draw = button.postinit
        button.postinit = function(widget)
            draw(widget)
            local nativeClick = widget.onclick
            widget.onclick = function(...)
                nativeClick(...)
                libraryTicket = libraryTicket+1
                openLibrary = {quill=inst,items=children}
                api.SendModRPCToServer(api.GetModRPC(namespace,"books"),inst,libraryTicket)
            end
        end
    end
end

function Quill.Configure(inst)
    inst._wickerStandby = net_bool(inst.GUID, "wicker_quill.standby", "wickerstandbydirty")
    inst._wickerFollow = net_bool(inst.GUID, "wicker_quill.follow", "wickerfollowdirty")
    inst._wickerStance = net_tinybyte(inst.GUID, "wicker_quill.stance", "wickerstancedirty")
    if TheWorld.ismastersim then
        inst:DoTaskInTime(0, function(quill) require("wicker_player_orders").TrackGuide(quill) end)
    end
    inst:AddComponent("spellbook")
    Target.Configure(inst,commit)
    local wheel = inst.components.spellbook
    wheel:SetRadius(148)
    wheel:SetFocusRadius(153)
    -- SpellBook:SelectSpell indexes this table by ID. The native HUD enumerates
    -- its array to draw the ten root buttons; submenu cast records stay off the wheel.
    local casts = {}
    local items = setmetatable({}, {__index=casts})
    for i,row in ipairs(commands) do
        local kind = row[1]
        local button = wheelButton(row)
        items[i] = button
        button.wickerOrder = needsPoint[kind] and kind or nil
        button.onselect = function(quill) Target.Select(quill,button.label) end
        local rows = kind=="read_menu" and bookCommands() or submenus[kind]
        if rows then
            attachMenu(button,kind,rows,inst,i,casts)
        else
            button.execute = function(quill)
                require("wicker_quill_dialogs").Choose(quill,kind,send,catalog)
            end
        end
    end
    wheel:SetItems(items)
    wheel.opensound = "dontstarve/common/together/book_maxwell/use"
    wheel.closesound = "dontstarve/common/together/book_maxwell/close"
    if not TheNet:IsDedicated() then
        wheel:SetOnOpenFn(function(book)
            require("wicker_quill_dialogs").Reset()
            GuideAnimation.SetIcon(book, true)
        end)
        wheel:SetOnCloseFn(function(book)
            if openLibrary and openLibrary.quill==book then openLibrary=nil end
            GuideAnimation.SetIcon(book, false)
        end)
    end
end

function Quill.Register(env)
    api = env
    env.AddComponentPostInit("playercontroller",Target.Bind)
    env.AddModRPCHandler(namespace,"aim",aim)
    env.AddModRPCHandler(namespace,"issue",issue)
    env.AddModRPCHandler(namespace,"supplies",supplies)
    env.AddClientModRPCHandler(namespace,"supply_list",function(ticket,kind,slots)
        require("wicker_quill_dialogs").SupplyList(ticket,kind,slots)
    end)
    env.AddModRPCHandler(namespace,"books",visibleBooks)
    env.AddModRPCHandler(namespace,"dishes",visibleDishes)
    env.AddModRPCHandler(namespace,"diet",setDiet)
    env.AddModRPCHandler(namespace,"cookbook_submit",submitCookbook)
    env.AddClientModRPCHandler(namespace,"feedback",function(message)
        if type(message) == "string" then ChatHistory:OnSystemMessage(message) end
    end)
    env.AddClientModRPCHandler(namespace,"book_list",refreshLibrary)
    env.AddClientModRPCHandler(namespace,"dish_list",function(ticket,index,total,data,diet,stats,player,cookers)
        require("wicker_quill_dialogs").DishList(ticket,index,total,data,diet,stats,player,cookers)
    end)
    env.AddClientModRPCHandler(namespace,"cookbook_result",function(ticket,ok,message,latest,attempt)
        if ok=="ok" then ok=true elseif ok=="error" or ok==nil then ok=false end
        if latest==noDietChange then latest=nil end
        require("wicker_quill_dialogs").CookbookResult(ticket,ok,message,latest,attempt)
    end)
end
return Quill
