-- Executed by the private Wilson client. Feed a repeatable cursor position to
-- DST's mouse ray, leaving the user's desktop mouse and other windows alone.
local player, controller = ThePlayer, ThePlayer.components.playercontroller
local hud, inv = player.HUD, player.replica.inventory
local q, tasks, watchdog = {}, {}, nil
local camera, oldDistance = TheCamera, TheCamera:GetDistance()
local control, oldControl = controller.OnControl, rawget(controller,"OnControl")
local oldWorldMouse = rawget(TheInput,"GetWorldPosition")
local oldHudMouse = rawget(TheInput,"GetHUDEntityUnderMouse")
local function point() return q.point end
local function noHud() return nil end
local function restoreMouse()
    if TheInput.GetWorldPosition == point then TheInput.GetWorldPosition = oldWorldMouse end
    if TheInput.GetHUDEntityUnderMouse == noHud then TheInput.GetHUDEntityUnderMouse = oldHudMouse end
end
local function testControl(self,key,down)
    if key~=CONTROL_PRIMARY and key~=CONTROL_SECONDARY then return control(self,key,down) end
end

function q.release()
    if q.released then return end
    q.released = true
    if q.combatNotice then
        ChatHistory:RemoveChatHistoryListener(q.combatNotice)
        LOC.SetCurrentLocale(q.previousLocale)
    end
    if watchdog then watchdog:Cancel(); watchdog = nil end
    for task in pairs(tasks) do task:Cancel() end
    tasks = {}
    restoreMouse()
    if controller.OnControl == testControl then controller.OnControl = oldControl end
    if camera == TheCamera and camera:GetDistance() == 57 then
        camera:SetDistance(oldDistance)
        camera:Snap()
    end
    if q.quill and controller.reticule and controller.reticule.inst == q.quill then
        controller:CancelAOETargeting()
    end
    if q.quill and hud:GetCurrentOpenSpellBook() == q.quill then hud:CloseSpellWheel() end
    player:RemoveEventCallback("onremove",q.release)
    if WICKER_QUILL_TEST == q then WICKER_QUILL_TEST = nil end
    if rawget(_G,"Q") == q then Q = nil end
end

-- A disconnected proof runner cannot send its normal release command.
local function keepFixtureAlive()
    if watchdog then watchdog:Cancel() end
    watchdog = player:DoStaticTaskInTime(90,q.release)
end

WICKER_QUILL_TEST = q
keepFixtureAlive()
player:ListenForEvent("onremove",q.release)
camera:SetDistance(57)
camera:Snap()
-- This window's native button handlers are driven directly during the checks.
controller.OnControl = testControl

function q.item(prefab)
    local hands=inv:GetEquippedItem(EQUIPSLOTS.HANDS)
    if hands and hands.prefab==prefab then return hands end
    for _, item in pairs(inv:GetItems()) do
        if item.prefab == prefab then return item end
    end
end
function q.checkBuild()
    local paper, guide = q.item("wicker_summoning_papyrus"), q.item("wicker_command_quill")
    if not (paper and guide) then return end
    assert(q.guideOnly, "guide craft also produced a summoning paper")
    for _, material in ipairs({"nightmarefuel","papyrus","featherpencil","reviver"}) do
        assert(not q.item(material), "unexpected leftover ingredient "..material)
    end
    print("[QuillGround] CRAFT guide and paper separately at the Prestihatitator")
    return true
end
function q.dropPaper()
    local paper = assert(q.item("wicker_summoning_papyrus"))
    q.when(function()
        if not q.item("wicker_summoning_papyrus") then return true end
        if controller:IsBusy() or player:HasTag("busy") or (player.sg and player.sg:HasStateTag("busy")) or inv.classified:IsBusy() then return end
        if not q.drop or GetStaticTime()-q.drop>1 then
            q.drop=GetStaticTime()
            inv:DropItemFromInvTile(paper,false)
        end
    end)
end
function q.craft()
    if q.checkBuild() then return true end
    local builder=player.replica.builder
    if builder:GetTechTrees().MAGIC ~= TECH.MAGIC_TWO.MAGIC then return end
    local guide = q.item("wicker_command_quill")
    local recipe = guide and "wicker_singularity" or "wicker_guide"
    if guide and not q.guideOnly then
        assert(q.item("reviver") and not q.item("featherpencil") and not q.item("wicker_summoning_papyrus"))
        q.guideOnly = true
    end
    local t=GetStaticTime()
    if controller:IsEnabled() and not controller:IsBusy() and not (player.sg and player.sg:HasStateTag("busy"))
        and (not q.attempt or t-q.attempt>2) then
        q.attempt=t
        local def=assert(GetValidRecipe(recipe))
        assert(def.level.MAGIC==TECH.MAGIC_TWO.MAGIC)
        print("[QuillGround] CRAFTING "..recipe.." from native recipe menu")
        builder:MakeRecipeFromMenu(def)
    end
end
function q.when(check, timeout)
    if q.released then return end
    keepFixtureAlive()
    local task, start
    start = GetStaticTime()
    task = player:DoStaticPeriodicTask(.1, function()
        local ok, result = pcall(check)
        if not ok or GetStaticTime()-start > (timeout or 10) then
            q.release()
            print("[QuillGround] FAIL "..tostring(result or "operation timed out"))
        elseif result then
            tasks[task] = nil
            task:Cancel()
        end
    end)
    tasks[task] = true
end
function q.selectWater()
    assert(not hud:IsMapScreenOpen())
    local quill = assert(q.item("wicker_command_quill"))
    q.quill = quill
    inv:UseItemFromInvTile(quill)
    q.when(function()
        local wheel = hud.controls.spellwheel
        if not wheel:IsOpen() or not wheel:IsEnabled() then return end
        if wheel.activeitems==wheel.items.root then
            assert(#wheel.items.root==10)
            wheel.items.root[1].widget:onclick()
            return
        end
        assert(wheel.activeitems==wheel.items.wicker_farm and #wheel.activeitems==4)
        print("[QuillGround] WHEEL dragon fruit opens the four farming choices")
        wheel.activeitems[2].widget:onclick()
        return true
    end)
end
function q.aim()
    if not controller:IsAOETargeting() then return end
    assert(not hud:IsMapScreenOpen() and TheFrontEnd:GetActiveScreen()==hud)
    local ret = controller.reticule
    assert(ret.inst == q.item("wicker_command_quill") and ret.reticule and ret.reticule:IsValid())
    local pos = player:GetPosition()
    for i=0,15 do
        local pt = pos + Vector3(4*math.cos(i*PI/8), 0, 4*math.sin(i*PI/8))
        if TheWorld.Map:CanCastAtPoint(pt) then q.point=pt; break end
    end
    assert(q.point)
    TheInput.GetWorldPosition = point
    TheInput.GetHUDEntityUnderMouse = noHud
    ret:OnCameraUpdate(0)
    local spell = ret.inst.components.spellbook
    assert(require("wicker_command_area").Radius("water")==16 and spell:GetSpellName()==spell.items[1].nestedwheel.items[2].label)
    print("[QuillGround] AREA 16 title="..spell:GetSpellName())
    local center=ret.reticule:GetPosition()
    print(string.format("[QuillGround] RETICULE %s %.3f %.3f screen=%s",
        ret.reticule.prefab,center.x,center.z,TheFrontEnd:GetActiveScreen().name))
    return true
end
function q.cancel()
    assert(controller:IsAOETargeting(),"reticle was dismissed before cancellation")
    controller:OnRightClick(true)
    controller:OnRightClick(false)
    restoreMouse()
    assert(not controller:IsAOETargeting() and not hud:IsMapScreenOpen())
    print("[QuillGround] CANCEL reticule dismissed on HUD")
end
function q.confirm()
    local act=controller:GetRightMouseAction()
    if not act or act.action~=ACTIONS.CASTAOE then return end
    local pt=act:GetActionPoint()
    assert(pt and pt:DistSq(q.point)<.04, "cursor/act point mismatch")
    print(string.format("[QuillGround] CONFIRM %s %.3f %.3f",act.action.id,pt.x,pt.z))
    controller:OnLeftClick(true)
    controller:OnLeftClick(false)
    restoreMouse()
    return true
end

-- Click the English or Chinese widget currently rendered for a submenu choice.
-- Tree/field icon positions use the actual visible wheel index; books use the
-- prefab carried by the visible entry so a catalog reorder cannot mask a bug.
-- Select Chinese inside this disposable client before the Guide spawns.
-- Capture the actual chat notification after the server accepts each click.
function q.combatLabels()
    q.previousLocale=LOC.GetLocale()
    LOC.SetCurrentLocale(LOC.GetLocaleByCode("zh"))
    q.combatNotice=function(entry)
        if entry.type==ChatTypes.SystemMessage then print("[GuideFlow] NOTICE "..entry.message) end
    end
    ChatHistory:AddChatHistoryListener(q.combatNotice)
    print("[GuideFlow] LOCALE "..LOC.GetLocaleCode())
end

function q.chooseLeaf(parent,leaf,x,z)
    q.when(function()
        local guide=q.item("wicker_command_quill")
        if not guide or controller:IsBusy() or player:HasTag("busy") then return end
        if x and player:GetPosition():DistSq(Vector3(x,0,z))>64 then return end
        q.quill=guide
        inv:UseItemFromInvTile(guide)
        local lastOpen=GetStaticTime()
        q.when(function()
            local wheel=hud.controls.spellwheel
            if not wheel:IsOpen() then
                if not controller:IsBusy() and GetStaticTime()-lastOpen>1.25 then
                    lastOpen=GetStaticTime()
                    inv:UseItemFromInvTile(guide)
                end
                return
            end
            if not wheel:IsEnabled() then return end
            if wheel.activeitems==wheel.items.root then
                for _,button in ipairs(wheel.activeitems) do
                    if button.nestedwheel and button.nestedwheel.name==parent then
                        button.widget:onclick()
                        return
                    end
                end
                error("missing root "..parent)
            end
            assert(wheel.activeitems==wheel.items[parent])
            if parent=="wicker_battle" then
                local names={}
                for i,entry in ipairs(wheel.activeitems) do names[i]=entry.label end
                print("[GuideFlow] LABELS "..table.concat(names,"|"))
            end
            local target
            if type(leaf)=="string" then
                for _,button in ipairs(wheel.activeitems) do if button.book==leaf then target=button end end
            else
                target=wheel.activeitems[leaf]
            end
            assert(target,"missing leaf")
            print("[GuideFlow] CLICK "..parent.." -> "..target.label)
            target.widget:onclick()
            if x then
                q.point=Vector3(x,0,z)
                TheInput.GetWorldPosition=point
                TheInput.GetHUDEntityUnderMouse=noHud
                q.when(function()
                    if not controller:IsAOETargeting() then return end
                    controller.reticule:OnCameraUpdate(0)
                    local act=controller:GetRightMouseAction()
                    local pos=act and act:GetActionPoint()
                    -- The action picker updates on the next input frame.
                    if act and act.action==ACTIONS.CASTAOE and pos and pos:DistSq(q.point)<.02 then return q.confirm() end
                end)
            end
            return true
        end,20)
        return true
    end,18)
end
