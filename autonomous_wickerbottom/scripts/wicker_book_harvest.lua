-- A growth book pays for one native spell. Keep the intended stock and real
-- planting sites, then observe what is actually ready after the spell settles.
local Harvest={}
local defaults={cutgrass=12,twigs=12,log=12,fig=4}
local omit={"INLIMBO","FX","NOCLICK","burnt","fire","outofreach"}
local tags={"pickable","harvestable","CHOP_workable","_inventoryitem"}

function Harvest.Goal(h,product,fallback)
    return math.max(h:reserved(product),h:target(product,defaults[product] or fallback or 6))
end

function Harvest.Product(v)
    if v:HasTag("farm_plant_killjoy") or v.is_oversized then return end
    return v.components.pickable and (v.components.pickable.product or v.plant_def and v.plant_def.product)
end

local function safeApproach(h,v)
    if not v:IsValid() then return false end
    local p,actor=v:GetPosition(),h.actor
    local here=actor:GetPosition()
    local distance=here:Dist(p)
    local near=distance>1 and p+(here-p)*(1/distance) or here
    if not require("wicker_field_safety").SafeAt(actor,near) then return false end
    return require("wicker_dark").WorkAccess(actor,v)
end

function Harvest.Start(owner,growth,point,radius)
    if not (growth and growth.products and growth.targets and next(growth.products)) then return end
    local job={x=point.x,z=point.z,range=radius,products={},sites={},received={},loose={},picked={},
        name=owner.reading and owner.reading.name}
    local active=owner.machine and owner.machine.current
    if active and active.start then job.homeX,job.homeZ=active.start.homeX,active.start.homeZ end
    for name,goal in pairs(growth.products) do job.products[name]=goal end
    for _,v in ipairs(growth.targets) do
        if job.products[v.product] and v.x and v.z then
            job.sites[#job.sites+1]={x=v.x,z=v.z,prefab=v.prefab,product=v.product,action=v.action or "PICK",
                beforeStage=v.beforeStage,beforeProduce=v.beforeProduce}
        end
    end
    if #job.sites>0 then
        owner.bookHarvestSerial=(owner.bookHarvestSerial or 0)+1
        job.id=owner.bookHarvestSerial
        if owner.reading then owner.reading.harvestBatch=job.id end
        owner.bookHarvest=job
    end
end

local function inPlace(v,row)
    local p=v:GetPosition()
    return (p.x-row.x)^2+(p.z-row.z)^2<=.25
end

local function ready(v,row,actor)
    if not v:IsValid() or v:IsInLimbo() or v:HasAnyTag("fire","burnt","withered","barren") or
        v.prefab~=row.prefab or not inPlace(v,row) then return false end
    local c=v.components
    if row.action=="CHOP" then
        if c.combat or v:HasTag("stump") or not c.workable or
            not c.workable:CanBeWorked() or c.workable:GetWorkAction()~=ACTIONS.CHOP or
            not row.beforeStage or not c.growable or c.growable:GetStage()<=row.beforeStage then return false end
        for _,name in ipairs(c.lootdropper and c.lootdropper.loot or {}) do if name==row.product then return true end end
        return false
    end
    if row.action=="HARVEST" then
        return c.harvestable and c.harvestable.product==row.product and c.harvestable:CanBeHarvested()
            and row.beforeProduce~=nil and c.harvestable.produce>row.beforeProduce
    end
    return Harvest.Product(v)==row.product and require("wicker_crop_group").Ready(v,nil,actor) and c.pickable:CanBePicked() and not c.pickable:IsStuck()
end

local function loose(v,row)
    if not (v:IsValid() and v.prefab==row.product and v.components.inventoryitem and
            not v.components.inventoryitem.owner and not v:IsInLimbo()) then return false end
    local p=v:GetPosition()
    return (p.x-row.x)^2+(p.z-row.z)^2<=36
end

local function finish(owner,job,reason,s)
    owner.bookHarvest=nil
    local state=TheWorld.state
    owner:Record("book_harvest_result",{id="harvest_book",goal="restore home stock",confirmed=job.steps or 0},
        reason,{day=state.cycles,time=state.time,book=job.name,batch=job.id,x=job.x,z=job.z,
            received=job.received,loose=job.loose,picked=job.picked,stock=s.counts})
end

function Harvest.Observe(h,s)
    local owner=TheWorld.components.wicker_survivor
    local job=owner.bookHarvest
    if not (job and s.home) then return end
    if job.homeX and ((s.home.x-job.homeX)^2+(s.home.z-job.homeZ)^2>1) then finish(owner,job,"home anchor changed",s);return end
    -- Read confirmation records native before/after conditions before picking
    -- changes those same conditions again.
    if owner.reading and owner.reading.phase~="observed" then return end
    local useful={}
    for name,goal in pairs(job.products) do
        if (s.counts[name] or 0)<Harvest.Goal(h,name,goal) then useful[name]=true end
    end
    if not next(useful) then finish(owner,job,"requested stock is already available",s);return end
    local byPlant,byProduct={},{}
    for _,row in ipairs(job.sites) do
        if useful[row.product] then
            byPlant[row.prefab]=byPlant[row.prefab] or {}
            byProduct[row.product]=byProduct[row.product] or {}
            table.insert(byPlant[row.prefab],row)
            table.insert(byProduct[row.product],row)
        end
    end
    local best,score,blocked
    local rows={}
    local capacity={}
    for _,v in ipairs(TheSim:FindEntities(job.x,0,job.z,job.range+6,nil,omit,tags)) do
        local gathered=v.components.inventoryitem~=nil
        local sites=(gathered and byProduct or byPlant)[v.prefab]
        if sites and (not s.home or v:GetPosition():DistSq(s.home)<=48^2 or require("wicker_home_range").GardenPlant(s.home,v)) then
            for _,site in ipairs(sites) do
                if gathered and loose(v,site) or not gathered and ready(v,site,h.actor) then
                    blocked=true
                    local name=site.product
                    if capacity[name]==nil then capacity[name]=h:canReceive(name) end
                    if capacity[name] and h:available(v) and safeApproach(h,v) and
                        (not gathered or not require("wicker_giant_harvest").LeaveMixed(TheWorld.components.wicker_hearth,v)) then
                        local distance=math.sqrt(h.actor:GetDistanceSqToInst(v))
                        local value=(gathered and 3 or 0)-distance
                        local row={entity=v,site=site,action=gathered and "PICKUP" or site.action,id=job.id,
                            product=name,distance=distance,urgency=76,eta=gathered and 2 or 4,
                            reason=(gathered and "collect loose " or "harvest ")..name.." for home stock",benefit=value+distance}
                        rows[#rows+1]=row
                        if not best or value>score or value==score and v.GUID<best.entity.GUID then
                            best,score=row,value
                        end
                    end
                    break
                end
            end
        end
    end
    if not blocked then finish(owner,job,"no matching ripe plants or loose supplies remain",s) end
    if best then s.harvestOptions=rows end
    return best
end

function Harvest.Work(h,s,plan)
    if s.world then
        local status
        local choices={}
        for _,row in ipairs(s.harvestOptions or {plan}) do
            if safeApproach(h,row.entity) then choices[#choices+1]=row end
        end
        if #choices==0 then return false,"waiting for a lit harvest route",2,"light" end
        plan,status=require("robot/production").Gather(h,s,"book_harvest",choices)
        if status=="budget" then return "continue" end
        if not plan then return false end
    end
    local owner=TheWorld.components.wicker_survivor
    local job,v,name=owner.bookHarvest,plan.entity,plan.product
    local inv=h.actor.components.inventory
    local before
    local function needed()
        local _,count=inv:Has(name,1)
        before=count
        return owner.bookHarvest==job and job and job.id==plan.id and h:available(v)
            and (h:counts()[name] or 0)<Harvest.Goal(h,name,job.products[name])
            and h:canReceive(name) and safeApproach(h,v)
    end
    local function credited(looseItem)
        local _,after=inv:Has(name,1)
        local gained=math.max(0,after-before)
        job.steps=(job.steps or 0)+1
        local bag=looseItem and job.loose or job.received
        bag[name]=(bag[name] or 0)+gained
    end
    if plan.action=="PICKUP" then
        return h:pickup(v,function() return needed() and loose(v,plan.site) end,function() credited(true) end)
    end
    local function allowed()return needed() and ready(v,plan.site) end
    if not allowed() then return false end
    if plan.action=="CHOP" then return h:work(v,ACTIONS.CHOP,"axe",allowed) end
    if plan.action=="HARVEST" then
        local before=v.components.harvestable.produce
        return h:action(v,ACTIONS.HARVEST,nil,allowed,function()
            if not v:IsValid() or v.components.harvestable.produce>=before then return false end
            credited(false)
            return true
        end,"HARVEST_GROWN")
    end
    return h:action(v,ACTIONS.PICK,nil,allowed,function(action)
        if not action.wickerPicked then return false end
        job.picked[name]=(job.picked[name] or 0)+1
        credited(false)
        return true
    end,"PICK_GROWN")
end

return Harvest
