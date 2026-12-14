local M={}
local portable=setmetatable({},{__index=function(_,prefab) return require("wicker_light_gear").IsPrefab(prefab) end})
local nearby={"campfire","staffstar","lighter","_inventoryitem","lightsource"}
local exclude={"INLIMBO","NOCLICK"}

local function cell(pos)
    return math.floor(pos.x/3)..","..math.floor(pos.z/3)
end

-- A burning light loses fuel every frame. Only transitions that change the
-- available action (new source, lit, empty, changed position) should wake it.
function M.Signal(actor,s)
    if s.emergencySignature then return s.emergencySignature end
    local pos=actor:GetPosition()
    local parts={s.danger or "-",s.crisisHunger and "hungry" or "fed",cell(pos),
        s.threat and (s.threat.GUID.."@"..cell(s.threat:GetPosition())) or "-"}
    for name,amount in pairs(s.emergencyBag or {}) do
        parts[#parts+1]=name.."="..amount
    end
    parts[#parts+1]=(not s.lightSeconds or s.lightSeconds>0) and "portable light" or "no charged light"
    local pursuedInDark=s.danger=="pursuit" and require("wicker_dark").Unsafe(actor)
    if s.danger=="pursuit" then parts[#parts+1]=pursuedInDark and "pursued in dark" or "pursued in light" end
    if s.danger=="cold" or s.danger=="hot" then
        local t=actor.components.temperature
        parts[#parts+1]="temperature band "..math.floor(t:GetCurrent()/5)
    end
    if pursuedInDark or s.danger=="dark" or s.danger=="cold" or s.danger=="hot" then
        for _,v in ipairs(TheSim:FindEntities(pos.x,0,pos.z,15,nil,exclude,nearby)) do
            if portable[v.prefab] or v:HasTag("campfire") or v:HasTag("staffstar") or v:HasTag("lightsource") then
                local fuel,burn=v.components.fueled,v.components.burnable
                local active=burn and burn:IsBurning() or v.Light and v.Light:IsEnabled()
                parts[#parts+1]=v.GUID.."@"..cell(v:GetPosition())..(active and "+" or "-")..(fuel and fuel:IsEmpty() and "0" or "")
            end
        end
    end
    table.sort(parts)
    s.emergencySignature=table.concat(parts,"/")
    return s.emergencySignature
end

return M
