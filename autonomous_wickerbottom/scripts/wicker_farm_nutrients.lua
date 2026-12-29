local Spend=require("robot/resource_spend")
-- Native soil uses formula, compost, manure (in that order). Keep the three
-- components separate: another eight points of manure cannot replace compost.
local Nutrients={}

local function soil(tile)
    local x,z=TheWorld.Map:GetTileCoordsAtPoint(tile:Get())
    return {TheWorld.components.farming_manager:GetTileNutrients(x,z)}
end

function Nutrients.Shortfall(tile,crops)
    local deficit={0,0,0}
    local map=TheWorld.Map
    if map:GetTileAtPoint(tile:Get())~=WORLD_TILES.FARMING_SOIL then return deficit end
    local tx,tz=map:GetTileCoordsAtPoint(tile:Get())
    local balance=soil(tile)
    local transitions={}
    for _,v in ipairs(crops or map:GetEntitiesOnTileAtPoint(tile:Get())) do
        local def=v.plant_def
        if v:IsValid() and def and def.nutrient_consumption and not v:HasTag("pickable")
            and not v:HasTag("farm_plant_killjoy") and not v:HasTag("weed") then
            local vx,vz=map:GetTileCoordsAtPoint(v:GetPosition():Get())
            if vx==tx and vz==tz then
                local grow=v.components.growable
                -- Order distinct, scheduled stage transitions; for ties, do not
                -- count another plant's restoration before it actually grows.
                local at=grow and grow.targettime and math.floor(grow.targettime) or math.huge
                local row=transitions[at] or {use={0,0,0},restore={0,0,0}}
                transitions[at]=row
                local used,types=0,0
                for i=1,3 do
                    local n=def.nutrient_consumption[i] or 0
                    row.use[i]=row.use[i]+n;used=used+n
                    if def.nutrient_restoration and def.nutrient_restoration[i] then types=types+1 end
                end
                -- Native CycleNutrientsAtPoint distributes its remainder at
                -- random. Only rely on the guaranteed floor for later plants.
                for i=1,3 do
                    if types>0 and def.nutrient_restoration[i] then row.restore[i]=row.restore[i]+math.floor(used/types) end
                end
            end
        end
    end
    local times={}
    for at in pairs(transitions) do times[#times+1]=at end
    table.sort(times)
    for _,at in ipairs(times) do
        local row=transitions[at]
        for i=1,3 do
            local missing=math.max(0,row.use[i]-balance[i])
            deficit[i]=deficit[i]+missing
            balance[i]=math.min(100,balance[i]+missing-row.use[i]+row.restore[i])
        end
    end
    return deficit
end

local function nonempty(t) return t[1]+t[2]+t[3]>0 end

local function charges(item)
    local c=item.components
    local n=c.stackable and c.stackable:StackSize() or 1
    local uses=c.finiteuses and math.max(0,math.ceil(c.finiteuses:GetUses())) or 1
    return n,uses
end

local function supplies(h)
    local byName,all,seen={},{},{}
    local function add(item,held)
        if seen[item] then return end
        seen[item]=true
        local f=item.components.fertilizer
        if not item:IsValid() or not f or not f.nutrients or not item.components.deployable or
            not item:HasTag("tile_deploy") or not nonempty(f.nutrients) then return end
        local n,uses=charges(item)
        if uses<=0 then return end
        local name=item.prefab
        local group=byName[name] or {}
        byName[name]=group
        group[#group+1]={item=item,held=held,units=n,each=uses,nutrients=f.nutrients}
    end
    h:eachStock(add)
    local hand=h.actor.components.inventory:GetEquippedItem(EQUIPSLOTS.HANDS)
    if hand then add(hand,true) end
    for name,rows in pairs(byName) do
        table.sort(rows,function(a,b)
            if a.each~=b.each then return a.each<b.each end
            if a.held~=b.held then return a.held end
            return a.item.GUID<b.item.GUID
        end)
        local n=0
        for _,r in ipairs(rows) do n=n+r.units end
        local spare=math.max(0,n-Spend.Hold(h,name))
        -- With no twig, tuft or log in store she fed the field the goop she had
        -- fetched for the fire (SV1).
        if name=="glommerfuel" and h.counts then
            local held=h:counts()
            if (held.log or 0)+(held.charcoal or 0)+((held.twigs or 0)+(held.cutgrass or 0))/3<20 then spare=0 end
        end
        -- Reserve whole items across their stacks. Use partly spent buckets first.
        for _,r in ipairs(rows) do
            local free=math.min(spare,r.units)
            if free>0 then
                r.uses=free*r.each
                spare=spare-free
                all[#all+1]=r
            end
        end
    end
    return all
end

function Nutrients.Stock(h)
    local values={0,0,0}
    for _,r in ipairs(supplies(h)) do
        for i=1,3 do values[i]=values[i]+r.nutrients[i]*r.uses end
    end
    return values
end

local function match(remaining,r)
    local gain,waste=0,0
    for i=1,3 do
        local n=r.nutrients[i]
        gain=gain+math.min(remaining[i],n)
        waste=waste+math.max(0,n-remaining[i])
    end
    return gain,waste
end

local function doseCount(r,missing)
    local need=0
    for i=1,3 do
        if r.nutrients[i]>0 and missing[i]>0 then need=math.max(need,math.ceil(missing[i]/r.nutrients[i])) end
    end
    return need
end

function Nutrients.Best(h,tile,crops,rows)
    local missing=Nutrients.Shortfall(tile,crops)
    if not nonempty(missing) then return nil,false end
    local best,bestGain,bestWaste=nil,0,math.huge
    for _,r in ipairs(supplies(h)) do
        local gain,waste=match(missing,r)
        if rows and h:available(r.item) and gain>0 then
            r.gain,r.waste=gain,waste
            rows[#rows+1]=r
        end
        if h:available(r.item) and gain>0 and (gain>bestGain or gain==bestGain and
            (waste<bestWaste or waste==bestWaste and (r.held and not best.held or r.held==best.held and r.item.GUID<best.item.GUID))) then
            best,bestGain,bestWaste=r,gain,waste
        end
    end
    return best,true,best and best.held and doseCount(best,missing) or nil
end

-- Doses of one fertilizer that the listed beds still lack. One trip to the
-- store then carries enough for the whole field, not one unit per tile.
local function doses(r,plots)
    local n=0
    for _,plot in ipairs(plots) do
        local missing=Nutrients.Shortfall(plot.tile,plot.crops)
        n=n+doseCount(r,missing)
    end
    return n
end

-- plots: the beds this work covers, {tile=,crops=} each; defaults to the
-- household farm.
function Nutrients.Apply(h,tile,onApplied,markedCrops,plots)
    local rows=h.context and h.context.world and {}
    local best,status=Nutrients.Best(h,tile,markedCrops and markedCrops(),rows)
    if rows and best then
        best,status=require("robot/field").Dose(h,h.context,tile,rows)
        if status=="budget" then return "continue" end
    end
    if not best then return false end
    local item=best.item
    local function chosen()
        local options={}
        Nutrients.Best(h,tile,markedCrops and markedCrops(),options)
        for _,r in ipairs(options) do if r.item==item and r.held==best.held then return true end end
        return false
    end
    if not best.held then
        if not plots then
            plots={}
            for _,t in ipairs(h.farmTiles or {}) do plots[#plots+1]={tile=t} end
            if #plots==0 then plots[1]={tile=tile} end
        end
        local items=math.ceil(math.max(1,doses(best,plots))/best.each)
        items=math.max(1,math.min(items,math.floor(best.uses/best.each)))
        local _,owned=h.actor.components.inventory:Has(item.prefab,1)
        return h:fetch(item.prefab,owned+items,chosen,function(v)return v==item end)
    end
    local before,units
    local function valid()
        if not item:IsValid() or not chosen() then return false end
        before=soil(tile)
        local n,u=charges(item)
        units=n*u
        return true
    end
    return h:point(tile,item,ACTIONS.DEPLOY_TILEARRIVE,valid,function()
        if not before then return false end
        if item:IsValid() then
            local n,u=charges(item)
            if n*u>=units then return false end
        end
        local after=soil(tile)
        for i=1,3 do
            if best.nutrients[i]>0 and after[i]>before[i] then
                if onApplied then onApplied(item.prefab) end
                return true
            end
        end
        return false
    end,"FERTILIZE_TILE")
end

local function fieldManure(h,counts)
    local tiles,need={},{0,0,0}
    for _,tile in ipairs(h.farmTiles) do
        local missing=Nutrients.Shortfall(tile)
        if nonempty(missing) then
            tiles[#tiles+1]=missing
            for i=1,3 do need[i]=need[i]+missing[i] end
        end
    end
    if need[3]==0 then return 0 end
    local groups=supplies(h)
    local _,_,loose=require("wicker_materials").FarmFertilizer(h,need,counts)
    for _,r in ipairs(loose or {}) do groups[#groups+1]={uses=r.uses,nutrients=r.nutrients} end
    -- A dose lands on exactly one tile. A single eight-point dropping
    -- cannot supply two separate plots that need four points each.
    while true do
        local best,where,bestGain,bestWaste=nil,nil,0,math.huge
        for _,r in ipairs(groups) do
            if r.uses>0 then
                for _,t in ipairs(tiles) do
                    local gain,waste=match(t,r)
                    if gain>0 and (gain>bestGain or gain==bestGain and waste<bestWaste) then
                        best,where,bestGain,bestWaste=r,t,gain,waste
                    end
                end
            end
        end
        if not best then break end
        local doses=0
        for i=1,3 do
            if best.nutrients[i]>0 then doses=math.max(doses,math.ceil(where[i]/best.nutrients[i])) end
        end
        doses=math.min(best.uses,doses)
        for i=1,3 do where[i]=math.max(0,where[i]-best.nutrients[i]*doses) end
        best.uses=best.uses-doses
    end
    local outstanding=false
    for _,t in ipairs(tiles) do if t[3]>0 then outstanding=true;break end end
    if not outstanding then return 0 end
    local fert=require("prefabs/fertilizer_nutrient_defs").FERTILIZER_DEFS.poop
    local dose=fert and fert.nutrients and fert.nutrients[3]
    if not dose or dose<=0 then return 0 end
    local n=0
    for _,t in ipairs(tiles) do n=n+math.ceil(t[3]/dose) end
    return n
end

function Nutrients.ManureGap(h,counts)
    if not h.farmTiles or #h.farmTiles==0 then return 0 end
    local cache=h.manureObservation
    if cache and cache.counts==counts and cache.at==GetTime() and cache.tiles==h.farmTiles then return cache.n end
    local n=fieldManure(h,counts)
    h.manureObservation={counts=counts,at=GetTime(),tiles=h.farmTiles,n=n}
    return n
end

function Nutrients.ManureSupplyGap(h,counts)
    local pantry=math.max(h:target("poop",0),h:reserved("poop"))-(counts.poop or 0)
    return math.max(0,pantry,Nutrients.ManureGap(h,counts))
end

-- A paid journey to a village replenishes the household in batches. Ordinary
-- local pickups still follow the immediate field and pantry demand above.
function Nutrients.VillageSupplyGap(h,counts)
    if h.playerOrder and h.playerOrder.kind=="manure" then return h.playerOrder.remaining end
    local target=h:target("poop",80)
    local stock=counts.poop or 0
    local deficit=target-stock
    local trigger=math.min(40,math.max(1,math.ceil(target/2)))
    return math.max(0,h:reserved("poop")-stock,Nutrients.ManureGap(h,counts),
        deficit>=trigger and deficit or 0)
end

return Nutrients
