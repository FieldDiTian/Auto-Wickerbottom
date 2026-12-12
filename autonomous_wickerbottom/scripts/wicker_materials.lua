local Forage=require("wicker_foraging")
local Giants=require("wicker_giant_harvest")
local Materials={}
local Yields=require("wicker_yields")
local Storage=require("wicker_storage")

function Materials.IsStaple(name)
    return name=="cutgrass" or name=="twigs"
end

-- A loose blade or twig is worth picking up on a visit to the home garden.
-- It is not a destination for a separate supply run.
function Materials.LocalDrop(actor,home,item)
    if not home or not Materials.IsStaple(item.prefab) then return true end
    return item:IsValid() and require("wicker_home_range").Contains(home,item:GetPosition(),Storage.RADIUS) and actor:GetDistanceSqToInst(item)<=TILE_SCALE^2
end

-- These supplies can be harvested by hand without uprooting the plant.
local handPicked={cutgrass=true,twigs=true,cutreeds=true}
-- These stock plants have a safe hand harvest. The running pickable still
-- decides which product is ready, how many units it gives, and whether to PICK.
local safePlants={flower_cave=true,flower_cave_double=true,flower_cave_triple=true,berrybush=true,
    berrybush2=true,berrybush_juicy=true,bananabush=true,cave_banana_tree=true,rock_avocado_bush=true}

local function canWork(h,v,row)
    local know=require("wicker_knowledge")
    local act=ACTIONS[row.action]
    if know.FindTool(h,act,v) then return true end
    if v.components.workable.tough and not h.actor:HasTag("toughworker") then return false end
    -- Never count a rock as the flint needed to make the very first pickaxe
    -- unless an independent source can already complete the tool recipe.
    h.planningMaterialTool=h.planningMaterialTool or {}
    if h.planningMaterialTool[row.tool] then return false end
    h.planningMaterialTool[row.tool]=true
    local step=know.Plan(h,row.tool)
    h.planningMaterialTool[row.tool]=nil
    return step~=nil
end

local function source(h,v,name,ignoreCapacity)
    if not v:IsValid() or not h:available(v) or v:IsInLimbo() or v:HasOneOfTags("fire","smolder","outofreach","nocrafting") then return end
    local ii=v.components.inventoryitem
    if v.components.tool and v:HasTag("usesdepleted") then return end
    if ii and not ii.owner and ii.canbepickedup~=false and v.prefab==name and not v:HasTag("heavy")
        and Materials.LocalDrop(h.actor,h.materialHome,v)
        and not Giants.LeaveMixed(TheWorld.components.wicker_hearth,v) then
        local n=v.components.stackable and v.components.stackable:StackSize() or 1
        return "material_pickup",ignoreCapacity and n or math.min(n,h.actor.components.inventory:CanAcceptCount(v,n))
    end
    if ii or not h:canReceive(name) then return end
    for _,row in ipairs(Yields.Describe(v)) do
        if row.product==name then
            local kind=Yields.Method(h,v,row,safePlants[v.prefab] or handPicked[name] and v:HasOneOfTags("plant","grass","sapling","silviculture","reeds"))
            if kind and (kind~="material_work" or canWork(h,v,row)) then
                return kind,row.minimum,row.action,row.tool
            end
        end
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

local function accessible(h,v)
    if h.materialHome and h.currentHome then
        local home=h.currentHome()
        if not home or home:DistSq(h.materialHome)>1 then return false end
    end
    if not Forage.SafeAt(h.actor,v:GetPosition()) then return false end
    if v.prefab=="poop" then
        -- Use the pasture job for an enclosed pen. A generic ingredient
        -- pickup cannot open, monitor and close the gate with a cow inside.
        local pen,blocked=require("wicker_beefalo_pen").Find(h,v)
        if pen or blocked or not require("wicker_pasture").SafePickup(h,v) then return false end
    end
    if h.materialHome and h.actor:GetDistanceSqToInst(v)>4^2 then
        local cache=h.materialRoutes
        local previous=cache and cache[v]
        local from=h.actor:GetPosition()
        if previous and GetTime()<previous.untilTime and previous.from:DistSq(from)<4 then return previous.ok end
        local approach=v:GetPosition()
        if v.components.workable and v.Physics then
            -- The center of a boulder is deliberately impassable. Verify a
            -- route to its native interaction side, then let MINE/CHOP approach.
            local distance=from:Dist(approach)
            local reach=v:GetPhysicsRadius(0)+h.actor:GetPhysicsRadius(0)+.2
            if distance>0 then approach=approach+(from-approach)*(math.min(distance,reach)/distance) end
        end
        local ok=Forage.SupplyTrip(h,approach,v.prefab)~=nil
        if cache then cache[v]={ok=ok,untilTime=GetTime()+.5,from=from} end
        return ok
    end
    return true
end

function Materials.EachGroundTool(h,action,visit)
    local _,tools=index(h)
    for _,v in ipairs(tools) do
        if v:IsValid() and v.components.tool and v.components.tool:CanDoAction(action) then
            local kind,n=source(h,v,v.prefab,true)
            if kind=="material_pickup" and n>0 and Forage.SafeAt(h.actor,v:GetPosition())
                and require("wicker_spare_gear").Ground(h,v) then visit(v) end
        end
    end
end

function Materials.Visible(h,name)
    local best,distance,rank,total=nil,nil,nil,0
    for _,v in ipairs(index(h)[name] or {}) do
        if v:IsValid() then
            local kind,n,action,tool=source(h,v,name)
            if kind and n>0 and accessible(h,v) then
                total=total+n
                local d=h.actor:GetDistanceSqToInst(v)
                local priority=kind=="material_pickup" and 1 or kind=="material_work" and 3 or 2
                if not rank or priority<rank or priority==rank and (d<distance or d==distance and v.GUID<best.entity.GUID) then
                    best={kind=kind,prefab=name,entity=v,action=action,tool=tool}
                    rank,distance=priority,d
                end
            end
        end
    end
    return best,total
end

-- Ground fertilizer near home: every pile is checked for reach, safety and
-- pens. The scan does not depend on the field's shortage, so it is reused
-- for two seconds; taking a pile re-validates it before acting.
local SCAN_TTL=2
local function fertilizerScan(h,stock)
    local now=GetTime()
    local memo=h.fertilizerScan
    if memo and now-memo.at<SCAN_TTL and memo.home==h.materialHome then return memo.rows end
    local rows={}
    local itemsByName=index(h)
    for name in pairs(h.materialFertilizers or {}) do
        local heldForTeam=math.max(0,h:reserved(name)-(stock[name] or 0))
        local units,uses,nearest,distance=0,0,nil,nil
        local nutrients
        for _,v in ipairs(itemsByName[name] or {}) do
            local c=v:IsValid() and v.components
            local fert=c and c.fertilizer
            if fert and fert.nutrients and c.deployable and name~="treegrowthsolution" then
                local kind,n=source(h,v,name)
                if kind=="material_pickup" and n>0 and accessible(h,v) then
                    nutrients=fert.nutrients
                    local charges=c.finiteuses and math.ceil(c.finiteuses:GetUses()) or 1
                    -- Reserve whole instances before counting usable field applications.
                    local take=math.max(0,n-heldForTeam)
                    heldForTeam=math.max(0,heldForTeam-n)
                    uses=uses+take*charges
                    units=units+n
                    local d=h.actor:GetDistanceSqToInst(v)
                    if charges>0 and (not nearest or d<distance) then nearest,distance=v,d end
                end
            end
        end
        rows[#rows+1]={name=name,units=units,uses=uses,nearest=nearest,distance=distance,nutrients=nutrients}
    end
    h.fertilizerScan={at=now,home=h.materialHome,rows=rows}
    return rows
end

function Materials.FarmFertilizer(h,shortage,stock)
    local best,bestGain,bestDistance
    local total,groups={0,0,0},{}
    for _,row in ipairs(fertilizerScan(h,stock)) do
        local name,units,uses,nearest,distance,nutrients=row.name,row.units,row.uses,row.nearest,row.distance,row.nutrients
        if nearest and not nearest:IsValid() then nearest=nil end
        if nearest and units>0 and uses>0 then
            local gain=0
            for i=1,3 do
                local n=(nutrients[i] or 0)*uses
                total[i]=total[i]+n
                gain=gain+math.min(shortage[i] or 0,n)
            end
            groups[#groups+1]={nutrients=nutrients,uses=uses}
            if gain>0 and (not best or gain>bestGain or gain==bestGain and (distance<bestDistance
                or distance==bestDistance and nearest.GUID<best.entity.GUID)) then
                best={kind="material_pickup",entity=nearest,prefab=name}
                bestGain,bestDistance=gain,distance
            end
        end
    end
    return best,total,groups
end

function Materials.Take(h,step,needed)
    local v,name=step.entity,step.prefab
    local function valid()
        local kind,n=source(h,v,name)
        return kind==step.kind and n>0 and accessible(h,v) and needed()
    end
    if step.kind=="material_pickup" then return h:pickup(v,valid,nil,"GET_MATERIAL_"..name) end
    if not v:IsValid() then return false end
    if step.kind=="material_work" then return h:work(v,ACTIONS[step.action],step.tool,valid) end
    local function count()
        local _,n=h.actor.components.inventory:Has(name,1)
        return n
    end
    local before=count()
    if step.kind=="material_harvest" then
        local harvest=v.components.harvestable
        if not harvest then return false end
        local produced=harvest.produce
        return h:action(v,ACTIONS.HARVEST,nil,valid,function()
            return count()>before and (not v:IsValid() or harvest.produce<produced)
        end,"HARVEST_MATERIAL_"..name)
    end
    if not v.components.pickable then return false end
    local drops=v.components.pickable.droppicked==true
    return h:action(v,ACTIONS.PICK,nil,valid,function(action)
        return action.wickerPicked==true and (count()>before or drops)
    end,"PICK_MATERIAL_"..name)
end

return Materials
