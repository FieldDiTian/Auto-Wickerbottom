-- What a player carries stays awake with them, so it takes on the rain and
-- dries again. With no client by, the engine puts her things to sleep. A tam
-- soaked on day 227 was still wet on day 243, a worn wet thing costs six
-- sanity a minute, and that took all she had (SV1). A sleeping thing is moved
-- on by the time that really passed, with the game's own rule.
local M={}
M.EVERY=5

local function each(inv,fn)
    for _,v in pairs(inv.equipslots or {}) do fn(v) end
    for _,v in pairs(inv.itemslots or {}) do fn(v) end
    local pack=inv.GetOverflowContainer and inv:GetOverflowContainer()
    for _,v in pairs(pack and pack.slots or {}) do fn(v) end
end

function M.Update(actor)
    local inv=actor.components and actor.components.inventory
    if not inv then return end
    local now=GetTime()
    local last=actor._wickerCarried
    local seen=setmetatable({},{__mode="k"})
    each(inv,function(v)
        local m=v:IsValid() and v.components.inventoryitemmoisture
        if not m or m.moistureupdatetask then return end
        seen[v]=true
        -- Only the time she has had it: what it slept through elsewhere is
        -- settled by the game when it wakes.
        if last and last.seen[v] and now>last.at then
            m:UpdateMoisture(now-last.at)
            if m._entitysleeptime then m._entitysleeptime=now end
        end
    end)
    actor._wickerCarried={at=now,seen=seen}
end

return M
