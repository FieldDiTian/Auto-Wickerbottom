-- Why a check said no. Observation only: a note never changes what the
-- check returns, and nothing here reads the world, plans or tests a route.
--
-- Validity checks are nested closures that answer true or false. The one
-- that refuses leaves a note (Say); whoever asked picks it up (Hear). The
-- actuator keeps it on the action (Deny) beside the unchanged reason
-- string, which other modules compare to choose a retry.
--
-- Block collects what stopped each alternative while a worker looks for its
-- next step, between Open and Close. Outside such a window it does nothing.
local Reasons={LIMIT=8,VALUES=8,TEXT=120}
local note
local open

local function scalar(v)
    local kind=type(v)
    if kind=="number" then
        if v~=v or v==math.huge or v==-math.huge then return end
        return math.floor(v*100+.5)/100
    end
    if kind=="string" then return (v:gsub("%c"," "):sub(1,Reasons.TEXT)) end
    if kind=="boolean" then return v end
    -- An entity is named by its prefab. Anything else is not a value.
    if kind=="table" and type(v.prefab)=="string" then return v.prefab end
end

function Reasons.Values(src)
    if type(src)~="table" then return end
    local keys,out={},{}
    for k in pairs(src) do if type(k)=="string" then keys[#keys+1]=k end end
    table.sort(keys)
    local n=0
    for _,k in ipairs(keys) do
        local v=scalar(src[k])
        if v~=nil and n<Reasons.VALUES then out[k],n=v,n+1 end
    end
    return n>0 and out or nil
end

-- Always false, so a check can end with `return Reasons.Say(...)`.
function Reasons.Say(check,values)
    note={check=scalar(check) or "unknown",values=Reasons.Values(values)}
    return false
end

-- The outer check: keeps the more specific note an inner one left.
function Reasons.Else(check,values)
    if note then return false end
    return Reasons.Say(check,values)
end

function Reasons.Hear()
    local n=note
    note=nil
    return n
end

function Reasons.Deny(action,check,values)
    action.wickerDenied={check=scalar(check) or "unknown",values=Reasons.Values(values)}
    return false
end

-- One bounded line: "dark_path light=0.02 need=0.09".
function Reasons.Text(d)
    if type(d)~="table" or not d.check then return end
    local parts,keys={d.check},{}
    for k in pairs(d.values or {}) do keys[#keys+1]=k end
    table.sort(keys)
    for _,k in ipairs(keys) do parts[#parts+1]=k.."="..tostring(d.values[k]) end
    return table.concat(parts," "):sub(1,Reasons.TEXT*2)
end

function Reasons.Open() open,note={},nil end

function Reasons.Block(check,target,values)
    if not open or #open>=Reasons.LIMIT then return end
    local name=scalar(target)
    for _,row in ipairs(open) do
        if row.check==check and row.target==name then return end
    end
    open[#open+1]={check=scalar(check) or "unknown",target=name,values=Reasons.Values(values)}
end

-- What the whole task lacks comes before the single refusals.
function Reasons.Lead(check,target,values)
    if not open then return end
    if #open>=Reasons.LIMIT then open[#open]=nil end
    table.insert(open,1,{check=scalar(check) or "unknown",target=scalar(target),values=Reasons.Values(values)})
end

-- A worker that listed nothing: the last check that refused it, if any.
function Reasons.Close()
    local rows=open
    open=nil
    if rows and #rows==0 and note then rows[1]={check=note.check,values=note.values} end
    note=nil
    return rows and #rows>0 and rows or nil
end

return Reasons
