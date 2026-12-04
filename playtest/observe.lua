-- Loaded through the stock client console after the world download.
-- The launcher supplies cluster and survivor as local variables.
if not TheWorld or TheWorld.ismastersim or TheNet:GetServerName() ~= cluster then
    print("[WickerTest] ERROR unexpected world")
    return
end
local selected, ready, replica, origin, moved, interacted, identified
local task
task = TheWorld:DoPeriodicTask(.1, function()
    local player = ThePlayer
    if player and player.HUD and player:IsValid() then
        if not ready then
            ready = true
            if not manual then TheCamera:SetDistance(44) end
            print("[WickerTest] IN_WORLD " .. player.prefab)
        end
        if not identified and survivor=="wilson" and player.prefab=="wilson" then
            local id=player.Network:GetNetworkID()
            if id and id>0 then
                identified=true
                local user=player.userid or ""
                if user=="" then user=player.Network:GetUserID() or "" end
                print(string.format("[WickerTest] OBSERVER_ID %d %s",id,user~="" and user or "-"))
            end
        end
        if manual and identified then task:Cancel(); return end
        for _, bot in ipairs(AllPlayers) do
            if bot ~= player and bot.prefab == "wickerbottom" then
                local pos = bot:GetPosition()
                if not replica then
                    replica, origin = bot.Network:GetNetworkID(), pos
                    print("[WickerTest] REPLICA " .. replica)
                end
                if not moved and origin:DistSq(pos) > 4 then
                    moved = true
                    print("[WickerTest] MOVED " .. tostring(pos))
                end
                if not interacted then
                    for _, anim in ipairs({"build_loop", "pickup", "give"}) do
                        if bot.AnimState:IsCurrentAnimation(anim) then
                            interacted = true
                            print("[WickerTest] ANIMATION " .. anim .. " " .. tostring(pos))
                            break
                        end
                    end
                end
                if moved and interacted then task:Cancel() end
                return
            end
        end
        return
    end
    local screen = TheFrontEnd:GetActiveScreen()
    if selected or not screen or screen.name ~= "LobbyScreen" or not screen.panel then return end
    local picker = screen.panel.character_scroll_list
    if picker then
        if not table.contains(GetSelectableCharacterList(), survivor) or not IsCharacterOwned(survivor) then
            task:Cancel()
            print("[WickerTest] ERROR unavailable survivor " .. survivor)
            return
        end
        picker:RefocusCharacter(survivor)
        if picker:GetCharacter() == survivor then screen.next_button:onclick() end
    elseif screen.panel.loadout and screen.panel.loadout.currentcharacter == survivor then
        selected = true
        print("[WickerTest] SELECT " .. survivor)
        screen.next_button:onclick()
    end
end)
