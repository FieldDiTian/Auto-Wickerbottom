local UI = {}
local rpc = "permanent_player_swap"

-- Tab and View Player are independent front-end screens. Removing the
-- outgoing HUD alone leaves its skill tree and camera offset on the stack.
local function closeOutgoingScreens(player)
    local hud = player.HUD
    if not hud or not player.isseamlessswapsource then return end
    local status = hud.playerstatusscreen
    if status then
        status:CloseUserCommandPickerScreen()
        if status.shown then status:Close() end
    end
    hud:ClosePlayerInfoScreen()
end

function UI.Install(env, swap)
    if not TheNet:IsDedicated() then
        env.AddPlayerPostInit(function(player)
            player:ListenForEvent("playerdeactivated", closeOutgoingScreens)
        end)
    end
    local zh = require("languages/loc").GetLocaleCode():sub(1, 2) == "zh"
    env.AddClientModRPCHandler(rpc, "notice", function(cn, en)
        if ChatHistory then ChatHistory:SendCommandResponse(zh and cn or en) end
    end)
    swap.Notice = function(id, cn, en)
        env.SendModRPCToClient(env.GetClientModRPC(rpc, "notice"), id, cn, en)
    end

    -- Resolve the selected player on the client once. Server authority comes from
    -- the RPC sender, never a caller ID or a character supplied by the client.
    env.AddModRPCHandler(rpc, "request", swap.Request)
    local description = zh and "双方确认后交换角色、位置、物品和状态。下线或进出洞穴都不会换回。"
        or "Both players must confirm. Characters, positions, items and stats stay swapped after cave travel or logout."
    function UI.Confirm(target)
        -- A numeric player-list index can change while this dialog is open.
        local id = target.userid
        local title = zh and "与 "..target.name.." 永久换人？" or "Swap with "..target.name.." permanently?"
        local popup = require("screens/redux/popupdialog")
        TheFrontEnd:PushScreen(popup(title, description, {
            {text = zh and "确认换人" or "Confirm", cb = function()
                TheFrontEnd:PopScreen()
                env.SendModRPCToServer(env.GetModRPC(rpc, "request"), id)
            end},
            {text = zh and "取消" or "Cancel", cb = function() TheFrontEnd:PopScreen() end},
        }, nil, "big"))
    end
    env.AddUserCommand("swapbody", {
        prettyname = zh and "永久换人" or "Permanent swap",
        desc = description, permission = COMMAND_PERMISSION.USER,
        slash = true, usermenu = true, cantargetadmin = true, cantargetself = false,
        params = {"user"},
        localfn = function(params)
            local target = UserToClient(params.user)
            if target then UI.Confirm(target) end
        end,
    })
    env.AddUserCommand("swapcancel", {
        prettyname = zh and "取消换人邀请" or "Cancel swap invitation",
        permission = COMMAND_PERMISSION.USER, slash = true, params = {},
        serverfn = function(_, player) swap.Cancel(player) end,
    })
end

-- Adapted from wicker_control_swap.lua. The stock client leaves gear listeners
-- and sometimes a first-frame task alive after removing the old HUD.
local function fromHearing(fn)
    local info = type(fn) == "function" and debug and debug.getinfo and debug.getinfo(fn, "S")
    return info and info.source and info.source:find("playerhearing", 1, true) ~= nil
end
function UI.GuardHearing(self, inst)
    local remove = self.OnRemoveFromEntity
    function self:OnRemoveFromEntity()
        for _, event in ipairs({"equip", "unequip", "inventoryclosed"}) do
            local listeners = inst.event_listeners
            local fns = listeners and listeners[event] and listeners[event][inst]
            if fns then
                for i = #fns, 1, -1 do
                    if fromHearing(fns[i]) then inst:RemoveEventCallback(event, fns[i]) end
                end
            end
        end
        for task in pairs(inst.pendingtasks or {}) do
            if fromHearing(task.fn) then task:Cancel() end
        end
        if remove then return remove(self) end
    end
end
return UI
