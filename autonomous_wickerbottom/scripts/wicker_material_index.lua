local Forage=require("wicker_field_safety")
local Giants=require("wicker_giant_harvest")
local Materials={}
local Yields=require("wicker_yields")
local Storage=require("wicker_inventory")

function Materials.IsStaple(name)
    return name=="cutgrass" or name=="twigs"
end

-- A loose blade or twig is worth picking up on a visit to the home garden.
-- It is not a destination for a separate supply run.
function Materials.LocalDrop(actor,home,item)
    if not home then return true end
    if not item:IsValid() then return false end
    local range=require("wicker_home_range")
    local p=item:GetPosition()
    if Materials.IsStaple(item.prefab) then
        return range.Contains(home,p,Storage.RADIUS) and actor:GetDistanceSqToInst(item)<=TILE_SCALE^2
    end
    -- The scene includes every past move destination, even a recovery
    -- site on another island. Keep the two normal material scans below
    -- and the Guide's explicit home marks for loose supplies.
    return p:DistSq(home)<=48^2 or actor:GetDistanceSqToInst(item)<=18^2 or range.InExtension(p,true)
end

function Materials.Accessible(h,v)
    return v:IsValid() and h:available(v) and not v:IsInLimbo()
        and not v:HasOneOfTags("fire","smolder","outofreach","nocrafting")
        and not (v.components.tool and v:HasTag("usesdepleted"))
end

local function pickup(h,v,name,ignoreCapacity,bootstrap)
    if not Materials.Accessible(h,v) then return end
    local ii=v.components.inventoryitem
    if ii and not ii.owner and ii.canbepickedup~=false and v.prefab==name and not v:HasTag("heavy")
        and (bootstrap or Materials.LocalDrop(h.actor,h.materialHome,v))
        and not Giants.LeaveMixed(TheWorld.components.wicker_hearth,v) then
        local n=v.components.stackable and v.components.stackable:StackSize() or 1
        return "material_pickup",ignoreCapacity and n or math.min(n,h.actor.components.inventory:CanAcceptCount(v,n))
    end
end

local function index(h)
    if h.materialScene==h.nearby and h.materialIndex then return h.materialIndex,h.materialTools end
    local groups,seen,tools,fertilizers={},{},{},{}
    local function add(list)
        for _,v in ipairs(list) do
            if not seen[v] and v:IsValid() then
                seen[v]=true
                local ii=v.components.inventoryitem
                local names={}
                if ii then
                    names[v.prefab]=true
                    if not ii.owner and v.components.fertilizer and v.components.deployable then fertilizers[v.prefab]=true end
                    if not ii.owner and v.components.tool then tools[#tools+1]=v end
                elseif v.components.pickable or v.components.harvestable or v.components.workable then
                    for _,row in ipairs(Yields.Describe(v)) do
                        if row.minimum>0 and row.ready then names[row.product]=true end
                    end
                end
                for name in pairs(names) do
                    groups[name]=groups[name] or {}
                    groups[name][#groups[name]+1]=v
                end
            end
        end
    end
    add(h.nearby or {})
    if h.materialHome and h.currentHome then
        local p=h.materialHome
        add(TheSim:FindEntities(p.x,0,p.z,48,nil,{"INLIMBO","FX","NOCLICK"},{"pickable","harvestable","CHOP_workable","MINE_workable","_inventoryitem"}))
    end
    if h.materialHome and h.actor:GetPosition():DistSq(h.materialHome)>12*12 then
        local p=h.actor:GetPosition()
        add(TheSim:FindEntities(p.x,0,p.z,18,nil,{"INLIMBO","FX","NOCLICK"},{"_inventoryitem","pickable"}))
    end
    h.materialScene,h.materialIndex,h.materialTools,h.materialFertilizers=h.nearby,groups,tools,fertilizers
    h.materialRoutes={}
    return groups,tools
end

function Materials.EachGroundTool(h,action,visit)
    local _,tools=index(h)
    for _,v in ipairs(tools) do
        if v:IsValid() and v.components.tool and v.components.tool:CanDoAction(action) then
            local kind,n=pickup(h,v,v.prefab,true)
            if kind=="material_pickup" and n>0 and Forage.SafeAt(h.actor,v:GetPosition())
                and require("wicker_spare_gear").Ground(h,v) then visit(v) end
        end
    end
end

Materials.Index,Materials.Pickup=index,pickup
return Materials
