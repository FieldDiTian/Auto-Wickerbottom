-- Observe the branches of prefabs/books.lua's trygrowth without running
-- a growth callback. A treeguard can fall asleep, but cannot gain a stage.
local Targets={}
Targets.anyTags={"leif","silviculture","tree","winter_tree"}
Targets.excludeTags={"magicgrowth","player","FX","pickable","stump","withered","barren","INLIMBO","ancienttree"}

local function ancientType(v)
    return v.type and v.prefab=="ancienttree_"..v.type.."_sapling" and v.type
end

local function ancientCanGrow(v,g,kind)
    -- The native callback rechecks the *current* turf and season. A seed
    -- needs either condition; a sprouted sapling needs both. Checking them
    -- here avoids pausing or resuming a real growable while scoring a site.
    local def=require("prefabs/ancienttree_defs").TREE_DEFS[kind]
    if not def or not def.GROW_CONSTRAINT then return false end
    local constraint=def.GROW_CONSTRAINT
    local tile=TheWorld.Map:GetTileAtPoint(v.Transform:GetWorldPosition())
    local goodTile=type(constraint.TILE)=="table" and constraint.TILE[tile] or constraint.TILE==tile
    local goodSeason=constraint.SEASON==TheWorld.state.season
    if v.statedata and v.statedata.name=="seed" then
        if not goodTile and not goodSeason then return false end
    elseif not goodTile or not goodSeason then return false end
    if g.targettime~=nil then return true end
    if g.pausedremaining==nil then return false end
    for reason in pairs(g.pausereasons) do
        if reason~="WRONG_TILE" and reason~="WRONG_SEASON" then return false end
    end
    return true
end

function Targets.CanGrow(v)
    if not v or not v:IsValid() or v:IsInLimbo() or v:HasTag("leif") or
        v:HasOneOfTags(unpack(Targets.excludeTags)) or not v:HasOneOfTags(unpack(Targets.anyTags)) then return false end
    local c=v.components
    if c.witherable and c.witherable:IsWithered() then return false end
    local g=c.growable
    if g and (g.magicgrowable or v:HasOneOfTags("tree","winter_tree")) then
        if g.targettime==nil and g.pausedremaining==nil then return false end
        if c.simplemagicgrower then
            local last=c.simplemagicgrower.last_stage
            return last~=nil and g:GetStage()<last and g:GetNextStage()>g:GetStage()
        end
        if g.domagicgrowthfn then
            local kind=ancientType(v)
            if kind then return ancientCanGrow(v,g,kind) end
        end
        return g:GetNextStage()>g:GetStage()
    end
    local p=c.pickable
    if p then
        if p:CanBePicked() and p.caninteractwith then return false end
        if not p.canbepicked and (not p.useexternaltimer and p.task~=nil
            or p.useexternaltimer and p.regentimerexists(v)) then return true end
    end
    local crop=c.crop
    if crop and (crop.rate or 0)>0 and not crop.matured and crop.growthpercent<1
        and crop:GetWorldGrowthRateMultiplier()>0 then return true end
    local h=c.harvestable
    return h~=nil and v:HasTag("mushroom_farm") and h:CanBeHarvested() and h.produce<h.maxproduce
end

function Targets.Successor(v)
    if not v:IsValid() then return end
    local kind=ancientType(v)
    local g=v.components.growable
    if kind and g and g:GetNextStage()==#g.stages then return "ancienttree_"..kind end
end

function Targets.Snapshot(v)
    if not v or not v:IsValid() then return end
    local c=v.components
    return {name=v.prefab,stage=c.growable and c.growable:GetStage() or 0,
        ready=c.pickable and c.pickable:CanBePicked() or false,
        produce=c.harvestable and c.harvestable.produce or 0,
        cropProgress=c.crop and c.crop.growthpercent,successor=Targets.Successor(v)}
end

function Targets.Advanced(before,after)
    if not before or not after then return false end
    if before.name~=after.name then return before.successor==after.name end
    return after.ready and not before.ready or (after.stage or 0)>(before.stage or 0)
        or (after.produce or 0)>(before.produce or 0)
        or before.cropProgress~=nil and after.cropProgress~=nil and after.cropProgress>before.cropProgress
end

return Targets
