local Animation = { atlas = "images/inventoryimages/wicker_guide_turn.xml" }
local OPEN = 9

-- Opening the wheel only changes this copy's inventory image. Reversing the
-- wheel mid-turn uses the current page as its starting pose.
function Animation.SetIcon(book, opened)
    local state = book._wickerGuideIcon
    if not state then
        if not opened then return end
        state = { frame = 0 }
        book._wickerGuideIcon = state
    end
    state.goal = opened and OPEN or 0
    if state.goal == state.frame then
        if state.timer then state.timer:Cancel(); state.timer = nil end
        return
    end
    if state.timer then return end
    state.timer = book:DoPeriodicTask(2 * FRAMES, function()
        state.frame = state.frame + (state.goal > state.frame and 1 or -1)
        local replica = book.replica.inventoryitem
        if replica then
            local image
            if state.frame == OPEN then image = "wicker_command_book_open"
            elseif state.frame > 0 then image = "wicker_guide_turn_" .. state.frame end
            replica:OverrideImage(image)
        end
        if not replica or state.frame == state.goal then
            state.timer:Cancel()
            state.timer = nil
        end
    end, 2 * FRAMES)
end

return Animation
