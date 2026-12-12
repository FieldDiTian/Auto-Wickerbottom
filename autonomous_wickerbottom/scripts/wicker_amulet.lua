-- She never puts on or uses an amulet herself; only the player may.
local Amulet={}
function Amulet.Is(item)
    local name=type(item)=="table" and item.prefab or item
    return type(name)=="string" and name:find("amulet",1,true)~=nil
end
return Amulet
