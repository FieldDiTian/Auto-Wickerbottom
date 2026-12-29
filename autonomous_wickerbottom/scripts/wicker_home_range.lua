-- Destinations are independent circles on this shard. The road between them
-- stays wilderness. Save coordinates so rebuilt structures are discovered too.
local Range={StorageRadius=28,FieldRadius=44}
local Keep=require("wicker_keepout")
local function reach(a) return a.r or 4*TILE_SCALE end
local function areas()
    local hearth=TheWorld and TheWorld.components and TheWorld.components.wicker_hearth
    return hearth and hearth.areas or {}
end

function Range.InExtension(p,markedOnly,margin)
    for _,a in ipairs(areas()) do
        if (not markedOnly or a.marked) and (p.x-a.x)^2+(p.z-a.z)^2<=(reach(a)+(margin or 0))^2 then return true end
    end
    return false
end

-- Old move destinations include the places she visited to recover gear.
-- Those plots may contain a farm, spring or bookcase, but walking there
-- once does not make the surrounding wild plants a garden.
function Range.GardenPlant(home,v)
    local Garden=require("wicker_garden")
    if not home or not Garden.Plants[v.prefab] then return true end
    local p=v:GetPosition()
    local d=p:DistSq(home)
    if d<=Range.StorageRadius^2 or Range.InExtension(p,true) then return true end
    local plant=v.components.pickable
    return plant and plant.transplanted and d<=Garden.Reach^2 or Garden.InPatch(v,home)
end

function Range.Contains(home,p,radius,margin)
    return home and (p:DistSq(home)<=(radius+(margin or 0))^2 or Range.InExtension(p,false,margin))
end

-- Signed distance to the limiting home circle. A warning may need
-- several short legs before the whole pack can be kept outside.
function Range.Clearance(home,p)
    local gap=home:Dist(p)-Range.StorageRadius
    for _,a in ipairs(areas()) do
        gap=math.min(gap,math.sqrt((p.x-a.x)^2+(p.z-a.z)^2)-reach(a))
    end
    return gap
end

function Range.Entities(home,radius,exclude,must,oneOf,margin)
    local list=TheSim:FindEntities(home.x,0,home.z,radius,must,exclude,oneOf)
    local extra=areas()
    if #extra>0 then
        local seen={}
        for _,v in ipairs(list) do seen[v]=true end
        for _,a in ipairs(extra) do
            for _,v in ipairs(TheSim:FindEntities(a.x,0,a.z,reach(a)+(margin or 0),must,exclude,oneOf)) do
                if not seen[v] then seen[v]=true; list[#list+1]=v end
            end
        end
    end
    -- Nothing inside ground she keeps out of is home work.
    if not Keep.Any() then return list end
    local kept={}
    for _,v in ipairs(list) do
        if not Keep.Contains(v:GetPosition()) then kept[#kept+1]=v end
    end
    return kept
end

-- Keep the whole turf when its planting space overlaps the home circle.
-- This also works after the last crop has been picked.
function Range.FieldAtHome(home,pt)
    local half=TILE_SCALE/2
    local dx=math.max(0,math.abs(pt.x-home.x)-half)
    local dz=math.max(0,math.abs(pt.z-home.z)-half)
    return dx*dx+dz*dz<Range.StorageRadius^2
end

function Range.FieldTiles(home)
    local map,tiles,seen=TheWorld.Map,{},{}
    local function scan(p,span,extension)
        local cx,cz=map:GetTileCoordsAtPoint(p.x,0,p.z)
        for x=cx-span,cx+span do for z=cz-span,cz+span do
            local key=x..","..z
            if not seen[key] and map:GetTile(x,z)==WORLD_TILES.FARMING_SOIL then
                local pt=Vector3(map:GetTileCenterPoint(x,z))
                -- Farm turf touching a marked spot counts: one turf beyond it.
                local inside=Range.FieldAtHome(home,pt) or
                    extension and (pt.x-p.x)^2+(pt.z-p.z)^2<=(reach(p)+(p.marked and TILE_SCALE or 0))^2
                if extension and not inside then
                    -- A boundary turf may have a crop inside the circle even
                    -- though its centre falls outside it.
                    for _,v in ipairs(map:GetEntitiesOnTileAtPoint(pt:Get())) do
                        if v.plant_def and Range.InExtension(v:GetPosition()) then inside=true;break end
                    end
                end
                if inside then
                    seen[key]=true
                    tiles[#tiles+1]=pt
                end
            end
        end end
    end
    scan(home,math.ceil(Range.StorageRadius/TILE_SCALE),false)
    -- A bed that starts inside the home circle is hers to its far edge. The
    -- circle cut one in two, and fifteen crops ripened and rotted in the outer
    -- half beside bindweed nobody dug (winter days 233-312, SV1).
    local i=1
    while tiles[i] do
        local cx,cz=map:GetTileCoordsAtPoint(tiles[i]:Get())
        for x=cx-2,cx+2 do for z=cz-2,cz+2 do
            local key=x..","..z
            -- One turf of path between beds does not part them.
            if not seen[key] and (x-cx)^2+(z-cz)^2<=4 and map:GetTile(x,z)==WORLD_TILES.FARMING_SOIL then
                local pt=Vector3(map:GetTileCenterPoint(x,z))
                if pt:DistSq(home)<=Range.FieldRadius^2 then seen[key]=true; tiles[#tiles+1]=pt end
            end
        end end
        i=i+1
    end
    for _,a in ipairs(areas()) do scan(a,math.ceil(reach(a)/TILE_SCALE)+(a.marked and 2 or 1),true) end
    table.sort(tiles,function(a,b) return a:DistSq(home)<b:DistSq(home) end)
    return tiles
end

-- Whether this turf belongs to a home bed. The tiles are kept for a few seconds:
-- every plant in the yard asks.
local beds={}
function Range.InField(home,pt)
    if Range.FieldAtHome(home,pt) then return true end
    if pt:DistSq(home)>Range.FieldRadius^2 then return false end
    if not beds.home or beds.home:DistSq(home)>1 or GetTime()>=beds.untilTime then
        beds={home=home,untilTime=GetTime()+8,keys={}}
        for _,tile in ipairs(Range.FieldTiles(home)) do
            local x,z=TheWorld.Map:GetTileCoordsAtPoint(tile:Get())
            beds.keys[x..","..z]=true
        end
    end
    local x,z=TheWorld.Map:GetTileCoordsAtPoint(pt:Get())
    return beds.keys[x..","..z]==true
end

-- Whether this turf belongs to a home bed. The answer is kept a few seconds:
-- every plant in the yard asks.
local beds={}
function Range.InField(home,pt)
    if Range.FieldAtHome(home,pt) then return true end
    if pt:DistSq(home)>Range.FieldRadius^2 then return false end
    if not beds.home or beds.home:DistSq(home)>1 or GetTime()>=beds.untilTime then
        beds={home=home,untilTime=GetTime()+8,keys={}}
        for _,tile in ipairs(Range.FieldTiles(home)) do
            local x,z=TheWorld.Map:GetTileCoordsAtPoint(tile:Get())
            beds.keys[x..","..z]=true
        end
    end
    local x,z=TheWorld.Map:GetTileCoordsAtPoint(pt:Get())
    return beds.keys[x..","..z]==true
end

return Range
