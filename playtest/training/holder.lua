-- A scripted Guide holder who answers every crafting question with "1"
-- (always allow), through the same Permission.Reply path as a player's
-- chat reply. Sent by train.py --approve. Training servers have no
-- player, so without it every craft times out and is skipped for the day.
local Permission=require("wicker_craft_permission")
local survivor=TheWorld.components.wicker_survivor
local holder={userid="KU_training_holder",IsValid=function() return true end,HasTag=function() return false end}
TheWorld:DoPeriodicTask(1,function()
    local q=survivor and survivor._craftQuestion
    if q and Permission.Reply(survivor,holder,q.id,1) then
        print("[Training] APPROVE "..tostring(q.item))
    end
end)
print("[Training] HOLDER approves crafting")
