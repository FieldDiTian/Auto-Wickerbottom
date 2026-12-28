-- The live boss bound to the open commitment (robot/commitment), and the
-- event listeners that watch it. A leaf: combat, encounter and the Guide
-- read it without depending on the commitment runtime.
local Live={}
-- The dawn escape can outlive the commitment. Only actors that actually
-- met the Twins need to consult their controller during a retreat.
Live.twinEncounters=setmetatable({},{__mode="k"})
local bound=setmetatable({},{__mode="k"})  -- commitment -> boss entity
local hooks=setmetatable({},{__mode="k"})  -- commitment -> listener records

local function current()
    local s=TheWorld and TheWorld.components and TheWorld.components.wicker_survivor
    return s and s.commitment or nil
end

function Live.Boss()
    local c=current()
    return c and bound[c] or nil
end

-- A final stage that is dead but not yet finished (script.finale: the
-- Umbral Abomination's eye puddle, ended by her own steps through it).
function Live.Finale()
    local c=current()
    return c and c.finale and bound[c] or nil
end

function Live.Bound(v)
    return v~=nil and v==Live.Boss()
end

function Live.SeekingCover(v)
    local c=current()
    return c~=nil and c.seekingCover and bound[c]==v or false
end

-- The script's retreat floor for the committed boss, else nil.
function Live.Floor(v)
    if not Live.Bound(v) then return end
    return require("robot/commitment").Floor(current())
end

function Live.Get(c) return bound[c] end
function Live.Bind(c,v) bound[c]=v end

function Live.Hook(c,source,event,fn)
    hooks[c]=hooks[c] or {}
    table.insert(hooks[c],{source=source,event=event,fn=fn})
    source:ListenForEvent(event,fn)
end

function Live.Unhook(c)
    local list=hooks[c]
    hooks[c]=nil
    for _,row in ipairs(list or {}) do
        if row.source:IsValid() then row.source:RemoveEventCallback(row.event,row.fn) end
    end
end

function Live.Unbind(c)
    Live.Unhook(c)
    bound[c]=nil
end

return Live
