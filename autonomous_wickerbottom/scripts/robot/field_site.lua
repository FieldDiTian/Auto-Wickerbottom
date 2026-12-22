-- Where to open a new farm tile (E05). Pure: the live side passes a tile
-- reader, so the choice is tested without a world.
--
-- A Garden Digamajig turns one whole tile into farm soil (prefabs/farm_plow
-- can_plow_tile): the tile must take plants (Map:CanPlantAtPoint), must not
-- already be farm soil, and nothing but walkers, effects and decor may stand
-- on it. On top of that, her own rules:
--   * inside the home's managed square (wicker_farm ManagedPlant: 6 tiles
--     each way), never the home tile itself;
--   * outside protected areas (wicker_keepout);
--   * no player structure on the tile or touching it: she opens fields
--     beside a base, never inside one, and never removes anything to do it;
--   * next to an existing farm tile when there is one, so beds form a block
--     the watering and care rounds already walk.
local Site={}

Site.SPAN=5 -- tiles each way from home; ManagedPlant allows 6, one spare.

local function key(x,z) return x..","..z end

-- read(x,z) returns a table describing tile (x,z):
--   plantable  Map:CanPlantAtPoint at its centre
--   farm       already FARMING_SOIL
--   occupied   something on it that blocks the plow
--   protected  inside a keep-out area
--   structure  a player structure on it
-- home is {x,z} in tile coordinates. Returns the chosen {x,z,score,adjacent}
-- or nil and the reasons each rejected tile gave, counted.
function Site.Pick(read,home,opts)
    opts=opts or {}
    local span=opts.span or Site.SPAN
    local cache={}
    local function tile(x,z)
        local k=key(x,z)
        local t=cache[k]
        if t==nil then t=read(x,z) or false;cache[k]=t end
        return t or nil
    end
    local function nearStructure(x,z)
        for dx=-1,1 do for dz=-1,1 do
            local t=tile(x+dx,z+dz)
            if t and t.structure then return true end
        end end
        return false
    end
    local function farmNeighbours(x,z)
        local n=0
        for _,d in ipairs({{1,0},{-1,0},{0,1},{0,-1}}) do
            local t=tile(x+d[1],z+d[2])
            if t and t.farm then n=n+1 end
        end
        return n
    end
    local anyFarm=false
    for x=home.x-span,home.x+span do for z=home.z-span,home.z+span do
        local t=tile(x,z)
        if t and t.farm then anyFarm=true end
    end end
    local best,why=nil,{}
    local function reject(r) why[r]=(why[r] or 0)+1 end
    for x=home.x-span,home.x+span do for z=home.z-span,home.z+span do
        local t=tile(x,z)
        if not t then reject("unknown")
        elseif x==home.x and z==home.z then reject("home tile")
        elseif t.farm then reject("already farm")
        elseif not t.plantable then reject("hard or not land")
        elseif t.protected then reject("protected")
        elseif t.occupied then reject("occupied")
        elseif nearStructure(x,z) then reject("beside a structure")
        else
            local adjacent=farmNeighbours(x,z)
            if anyFarm and adjacent==0 and opts.contiguous then
                reject("not beside the field")
            else
                local dx,dz=x-home.x,z-home.z
                -- Closer is better; beside the existing field is much better.
                local score=-(dx*dx+dz*dz)+adjacent*20
                if not best or score>best.score or score==best.score and (x<best.x or x==best.x and z<best.z) then
                    best={x=x,z=z,score=score,adjacent=adjacent}
                end
            end
        end
    end end
    return best,why
end

-- How many farm tiles to keep, by what she must feed. One tile holds up to
-- nine crops (TUNING.FARM_PANT_OVERCROWDING_MAX_PLANTS is 10). Two tiles
-- grew 33 plants in the spring trial, enough for her alone; each player
-- she also feeds adds one.
function Site.Wanted(mouths)
    return 1+math.max(1,mouths or 1)
end

-- The materials one Garden Digamajig needs, as raw stock (recipes.lua:
-- 3 boards, 2 rope, 2 flint; a board is 4 logs, a rope 3 cut grass).
Site.RAW={log=12,cutgrass=6,flint=2}

return Site
