-- Read live yield declarations. Native callbacks and random draws are never
-- executed for discovery. Possible products are distinct from a usable minimum.
local Yields={}
local nativeRocks={rock1=true,rock2=true,rock_flintless=true,rock_flintless_med=true,rock_flintless_low=true,
    rock_moon=true,rock_moon_shell=true,moonglass_rock=true,rock_petrified_tree=true,
    rock_petrified_tree_med=true,rock_petrified_tree_tall=true,rock_petrified_tree_short=true,rock_petrified_tree_old=true}
local timber={evergreen=true,evergreen_sparse=true,twiggytree=true,deciduoustree=true}
Yields.NativeRocks=nativeRocks

local function listedLoot(ld)
    local products={}
    local function add(name,n)
        if type(name)=="string" then products[name]=(products[name] or 0)+n end
    end
    for _,name in pairs(ld.loot or {}) do add(name,1) end
    for _,row in pairs(ld.chanceloot or {}) do add(row.prefab,row.chance>=1 and 1 or 0) end
    local shared=ld.chanceloottable and LootTables and LootTables[ld.chanceloottable]
    for _,row in ipairs(shared or {}) do add(row[1],row[2]>=1 and 1 or 0) end
    for _,row in ipairs(ld.randomloot or {}) do add(row.prefab,0) end
    for _,row in ipairs(ld.randomhauntedloot or {}) do add(row.prefab,0) end
    for _,row in ipairs(ld.ifnotchanceloot or {}) do add(row.prefab,0) end
    if ld.lootsetupfn then for name in pairs(products) do products[name]=0 end end
    return products
end

function Yields.Describe(v)
    local rows={}
    if not v or not v:IsValid() then return rows end
    local c=v.components
    local function add(action,product,minimum,ready,tool,conditional)
        if product then rows[#rows+1]={action=action,product=product,minimum=minimum,ready=ready==true,
            tool=tool,conditional=conditional==true} end
    end
    local function loot(action,ready,tool,unknownWork)
        if not c.lootdropper then return end
        for name,n in pairs(listedLoot(c.lootdropper)) do
            add(action,name,unknownWork and 0 or n,ready,tool,unknownWork or n<=0)
        end
    end
    local p=c.pickable
    if p then
        local ready=p:CanBePicked() and p.caninteractwith and not p.stuck
        if p.use_lootdropper_for_product then loot("PICK",ready)
        else add("PICK",p.product,p.numtoharvest or 1,ready) end
    end
    local h=c.harvestable
    if h then add("HARVEST",h.product,math.floor(h.produce or 0),h:CanBeHarvested(),nil,h.can_harvest_fn~=nil) end
    if c.dryer then add("HARVEST",c.dryer.product,1,c.dryer:IsDone()) end
    if c.stewer then add("HARVEST",c.stewer.product,1,c.stewer:IsDone()) end
    local work=c.workable
    if work and c.lootdropper then
        local act=work:GetWorkAction()
        if act then
            local tool=act==ACTIONS.CHOP and "axe" or act==ACTIONS.MINE and "pickaxe" or act==ACTIONS.DIG and "shovel"
                or act==ACTIONS.HAMMER and "hammer" or nil
            local stockFinish=act==ACTIONS.CHOP and timber[v.prefab] or act==ACTIONS.MINE and nativeRocks[v.prefab]
            -- Attaching a lootdropper alone does not make a custom onfinish
            -- callback drop it. Keep those declarations informational.
            loot(act.id,work:CanBeWorked(),tool,not stockFinish)
        end
    end
    if c.health and c.lootdropper then
        -- A declaration for a creature is useful for knowledge queries. This
        -- method is informational and is never an acquisition action.
        loot("ON_DEATH",false)
    end
    rows.dynamic=c.lootdropper and (c.lootdropper.lootsetupfn~=nil or c.lootdropper.chanceloottable~=nil
        and not (LootTables and LootTables[c.lootdropper.chanceloottable])) or false
    return require("robot/causes").Apply(v,rows)
end

-- Shared by the workload estimate and the worker's final site check.
-- A random extra is never a guaranteed completion of a material deficit.
function Yields.Outputs(v,action)
    local out={}
    for _,row in ipairs(Yields.Describe(v)) do
        if row.action==action and row.ready and not row.conditional and row.minimum>0 then
            out[row.product]=row.minimum
        end
    end
    return out
end

-- Pick the reason to work this site from products it actually yields.
-- Prefer a higher priority deficit, then the greatest useful quantity.
function Yields.Product(v,action,need)
    local best,score,amount
    for name,n in pairs(Yields.Outputs(v,action)) do
        local missing,priority=need(name)
        if missing and missing>0 then
            local useful=math.min(missing,n)
            priority=priority or 0
            if not best or priority>score or priority==score and
                (useful>amount or useful==amount and name<best) then
                best,score,amount=name,priority,useful
            end
        end
    end
    return best,amount
end

local function wildWork(h,v,name)
    if not h.materialHome or v:GetPosition():DistSq(h.materialHome)<=28^2 or v:HasOneOfTags("structure","wall","DECOR",
        "player","farm_plant","stump","burnt","playerowned","planted","irreplaceable","event_trigger") then return false end
    local c=v.components
    if c.health or c.inventoryitem or c.container or c.writeable or c.follower or c.domesticatable or
        c.lootdropper and c.lootdropper.lootsetupfn then return false end
    local recipe=GetValidRecipe and GetValidRecipe(v.prefab)
    if recipe and recipe.placer then return false end
    if name=="CHOP" and not timber[v.prefab] or name=="MINE" and not nativeRocks[v.prefab] then return false end
    local p=v:GetPosition()
    -- Protect other settlements and planted groves beyond this hearth.
    return #TheSim:FindEntities(p.x,0,p.z,12,{"structure"},{"INLIMBO","FX"})==0
end

local function naturalPick(v,known)
    local c=v.components
    if v:HasOneOfTags("thorny","intense","fire","weed","farm_plant_killjoy","structure","DECOR","smallcreature")
        or c.health or c.combat or c.trap or c.container or v.is_oversized then return false end
    if known then return true end
    local p=c.pickable
    -- Crops can drop a heavy giant or a loot list; they already have a
    -- dedicated harvest and ownership flow. Only take ordinary ready crops.
    if v:HasTag("farm_plant") then return not v.is_oversized and not v:HasTag("rotten") end
    return v:HasOneOfTags("plant","lichen","kelp","oceanvine","mushroom","silviculture") and
        (p.useexternaltimer or type(p.baseregentime)=="number" and p.baseregentime>0)
end

function Yields.Method(h,v,row,knownPick)
    if not row.ready or row.minimum<=0 or row.conditional then return end
    local c=v.components
    if row.action=="PICK" and naturalPick(v,knownPick) then return "material_pick" end
    if row.action=="HARVEST" and c.harvestable and not c.stewer and not c.dryer and
        (v.prefab=="mushroom_farm" or not c.harvestable.onharvestfn and not c.health and not c.combat
            and not v:HasOneOfTags("structure","DECOR","beehive","trap","playerowned")) then return "material_harvest" end
    if (row.action=="CHOP" or row.action=="MINE") and wildWork(h,v,row.action) then return "material_work" end
end

return Yields
