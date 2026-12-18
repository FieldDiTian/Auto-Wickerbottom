-- Both the ground preview and native task executor use the host's turf settings.
local Area={}
local defaultTiles={tend=4,water=4,plant=4,till=4,harvest=4,chop=4,mine=4,dig=4}
local tiles={}
Area.Targeted={move=true,read=true,fertilize=true,standby=true,offline=true,home_area=true,avoid_area=true,collect=true,hunt=true,hold=true,summon_eye=true,summon_twins=true,hunt_eye=true,hunt_twins=true}
for kind in pairs(defaultTiles) do Area.Targeted[kind]=true end

function Area.Configure(getConfig)
    for kind,default in pairs(defaultTiles) do
        local n=getConfig("radius_"..kind)
        tiles[kind]=type(n)=="number" and n>=1 and n<=8 and n==math.floor(n) and n or default
    end
end

function Area.Radius(kind)
    if kind=="fertilize" then return 4*TILE_SCALE end
    -- Home and keep-out marks cover one turf around the mark.
    if kind=="home_area" or kind=="avoid_area" or kind=="collect" then return TILE_SCALE end
    local n=tiles[kind] or defaultTiles[kind]
    return n and n*TILE_SCALE
end

function Area.Tile(x,z)
    local cx,_,cz=TheWorld.Map:GetTileCenterPoint(x,0,z)
    return cx,cz
end

function Area.InTile(mark,point)
    local x,z=Area.Tile(point.x,point.z)
    return mark.x==x and mark.z==z
end

function Area.IsGround(x,z)
    return type(x)=="number" and type(z)=="number" and math.abs(x)<=65535 and math.abs(z)<=65535
        and TheWorld.Map:CanCastAtPoint(Vector3(x,0,z),false,false,0)
end

return Area
