-- Forecast only. The native spell owns target order, growth, uses and sanity.
local Growth={}
local Harvest=require("wicker_book_harvest")
local Silviculture=require("wicker_silviculture_targets")
local Sites=require("wicker_silviculture_sites")
local HOME_RANGE=48
local tags={
    crops={"plant","lichen","oceanvine","mushroom_farm","kelp"},
    trees=Silviculture.anyTags,
}
local excluded={
    garden={"pickable","stump","withered","barren","INLIMBO"},
    trees=Silviculture.excludeTags,
    crops={"magicgrowth","player","FX","leif","pickable","stump","withered","barren","INLIMBO","silviculture","tree","winter_tree"},
}
local defaults={twigs=12,cutgrass=12,log=12,lightbulb=6,fig=4}
local timber={evergreen=true,evergreen_sparse=true,deciduoustree=true}
local logs={short=1,normal=2,tall=3,old=1}
local function key(name,p) return string.format("%s@%.2f/%.2f",name,p.x,p.z) end
function Growth.IsFamily(f) return excluded[f]~=nil end

local function spellsOn(v,family)
    if not v:IsValid() or v:IsInLimbo() or v:HasOneOfTags(unpack(excluded[family])) then return false end
    return not tags[family] or v:HasOneOfTags(unpack(tags[family]))
end

local function responsive(v)
    local c=v.components
    if c.witherable and c.witherable:IsWithered() then return false end
    local g,p,h=c.growable,c.pickable,c.harvestable
    return v:HasTag("leif") and c.sleeper~=nil
        or g and (g.magicgrowable or v:HasOneOfTags("tree","winter_tree")) and
            (c.simplemagicgrower or g.domagicgrowthfn or g:GetNextStage()~=g:GetStage())
        or p and not p.canbepicked and (p.useexternaltimer and p.regentimerexists(v) or not p.useexternaltimer and p.task~=nil)
        or c.crop and (c.crop.rate or 0)>0
        or h and v:HasTag("mushroom_farm") and h:CanBeHarvested() and (h:IsMagicGrowable() or h.produce<h.maxproduce)
end

local function protectsGiant(v)
    if not v:HasTag("farm_plant") then return false end
    local hearth=TheWorld.components.wicker_hearth
    local plans=hearth and hearth.farmPlans and hearth.farmPlans.active
    if plans then
        local x,z=TheWorld.Map:GetTileCoordsAtPoint(v.Transform:GetWorldPosition())
        local batch=plans[x..","..z]
        return batch and (batch.mode=="giant" or batch.protectGiant) and not v.no_oversized
    end
    return false
end

local function source(v,ctx)
    local c=v.components
    if c.inventoryitem and not c.inventoryitem.owner and c.inventoryitem.canbepickedup~=false and not v:HasTag("heavy") then
        return v.prefab,0,c.stackable and c.stackable:StackSize() or 1
    end
    if v.is_oversized or v:HasOneOfTags("withered","barren","stump","rotten","weed","farm_plant_killjoy","fire","burnt","outofreach") then return end
    if v:HasTag("mushroom_farm") then
        local h=c.harvestable
        if h and h.product and h:CanBeHarvested() then
            local n=h.produce
            return h.product,math.max(0,(h:IsMagicGrowable() and h.maxproduce or math.min(h.maxproduce,n+1))-n),n,"HARVEST",h.targettime
        end
        return
    end
    local p=c.pickable
    if p and p.product and not p.stuck and p.caninteractwith then
        local n=p.numtoharvest or 1
        if p:CanBePicked() then return p.product,0,n end
        local due=p.targettime
        if p.useexternaltimer and p.getregentimertime and p.regentimerexists(v) then
            local remaining=p.getregentimertime(v)
            due=remaining and GetTime()+remaining or due
        end
        return p.product,n,0,"PICK",due
    end
    if v.plant_def and v.plant_def.product and not v.plant_def.is_randomseed and c.growable then
        -- Farm plants grow repeatedly to maturity after one native spell. A
        -- stage timer only predicts the harvest time for the last stage.
        local nextStage=c.growable.stages[c.growable:GetNextStage()]
        return v.plant_def.product,1,0,"PICK",nextStage and nextStage.name=="full" and c.growable.targettime or nil
    end
    if timber[v.prefab] and ctx.home and not c.combat and c.workable
        and c.workable:CanBeWorked() and c.workable:GetWorkAction()==ACTIONS.CHOP and c.growable then
        local g=c.growable
        local stage=c.simplemagicgrower and c.simplemagicgrower.last_stage or g:GetNextStage()
        local nextStage=stage and stage>g:GetStage() and g.stages[stage]
        local n=logs[g:GetCurrentStageData().name] or 0
        local after=nextStage and logs[nextStage.name] or 0
        if n>0 and ctx.canChop==nil then
            local know=require("wicker_knowledge")
            ctx.canChop=know.FindTool(ctx.house,ACTIONS.CHOP,v)~=nil or know.Plan(ctx.house,"axe")~=nil
        end
        if ctx.canChop then return "log",math.max(0,after-n),n,"CHOP",g.targettime end
    end
end

local function walkable(actor,p)
    if not require("wicker_land_navigation").Ground(p) then return false end
    local q=actor:GetPosition()
    if p:DistSq(q)>1 and not TheWorld.Pathfinder:IsClear(q.x,0,q.z,p.x,0,p.z,actor.components.locomotor.pathcaps or {}) then return false end
    return require("wicker_field_safety").SafeAt(actor,p)
end

Growth.CanStand=walkable

local function sameGrove(cache,ctx)
    if not cache or #ctx.points~=cache.size or ctx.home:DistSq(cache.home)>0 then return false end
    for _,row in ipairs(ctx.points) do
        local old=cache.rows[row.v]
        if not old or old.needed~=row.needed or old.p:DistSq(row.p)>0 then return false end
    end
    return true
end

function Growth.Context(h,s,r)
    local ctx={house=h,home=s.home,ready={},goals={},points={},reachable={},counts=s.counts or {},family=r.family}
    if not s.home then return ctx end
    local p=s.home
    -- Stay within the normal base/short forage area when estimating supplies.
    local scene=require("wicker_home_range").Entities(p,HOME_RANGE,{"INLIMBO","FX","NOCLICK"})
    local ready={}
    local function reachable(v)
        if not h:available(v) then return false end
        local pos,actor=v:GetPosition(),h.actor:GetPosition()
        local length=pos:Dist(actor)
        return walkable(h.actor,length>1 and pos+(actor-pos)*(1/length) or actor)
    end
    for _,v in ipairs(scene) do
        local name,gain,n=source(v,ctx)
        if name and (v:GetPosition():DistSq(s.home)<=HOME_RANGE^2 or require("wicker_home_range").GardenPlant(s.home,v)) then
            if n>0 then ready[#ready+1]={v=v,product=name,units=n} end
            if gain>0 and spellsOn(v,r.family) and responsive(v) then
                local goal=ctx.goals[name] or Harvest.Goal(h,name,defaults[name] or 6)
                ctx.goals[name]=goal
                if (ctx.counts[name] or 0)<goal and reachable(v) then
                    ctx.reachable[v]=true
                    if r.family~="trees" then ctx.points[#ctx.points+1]={p=v:GetPosition(),name=name} end
                end
            end
        end
    end
    -- Deduct available units before spending a scarce use. Only examine
    -- travel for ready resources that actually compete with a spell target.
    for _,row in ipairs(ready) do
        local name=row.product
        if ctx.goals[name] and (ctx.counts[name] or 0)+(ctx.ready[name] or 0)<ctx.goals[name] and reachable(row.v) then
            ctx.ready[name]=(ctx.ready[name] or 0)+row.units
        end
    end
    if r.family=="trees" then
        ctx.needed={}
        local missing={}
        for product,goal in pairs(ctx.goals) do
            if goal>(ctx.counts[product] or 0)+(ctx.ready[product] or 0) then missing[product]=true end
        end
        if not next(ctx.reachable) or not next(missing) then
            h.forestrySites=nil
            return ctx
        end
        local plants=require("wicker_home_range").Entities(p,HOME_RANGE+r.range,excluded.trees,nil,tags.trees,r.range)
        for _,v in ipairs(plants) do
            if Silviculture.CanGrow(v) then
                local row={v=v,p=v:GetPosition()}
                if ctx.reachable[v] then
                    local name,gain,_,action,due=source(v,ctx)
                    if missing[name] and gain>0 and (not due or due-GetTime()>7+(r.delay or 0)) then
                        row.needed,row.name,row.gain,row.action,row.due=true,name,gain,action,due
                        ctx.needed[#ctx.needed+1]=row
                    end
                end
                ctx.points[#ctx.points+1]=row
            end
        end
        if sameGrove(h.forestrySites,ctx) then ctx.grove=h.forestrySites
        else h.forestrySites=nil end
    end
    return ctx
end

local function timeToEffect(ctx,r,p)
    local actor=ctx.house.actor
    return 5+(r.delay or 0)+actor:GetPosition():Dist(p)/math.max(1,actor.components.locomotor:GetRunSpeed())
end

local function needsSpell(row,p,r,seconds)
    return row.p:DistSq(p)<r.range*r.range and (not row.due or row.due-GetTime()>seconds+2)
end

function Growth.Points(ctx,r)
    local actor=ctx.house.actor
    local here=actor:GetPosition()
    if r.family=="trees" then
        if #ctx.needed==0 then return {} end
        if ctx.sites then return ctx.sites end
        local function qualifies(p)
            local seconds=timeToEffect(ctx,r,p)
            for _,row in ipairs(ctx.needed) do
                if needsSpell(row,p,r,seconds) then return true end
            end
            return false
        end
        local function safe(p)
            return walkable(actor,p) and require("wicker_dark").WorkAccess(actor,nil,p)
        end
        local grove=ctx.grove
        if grove and here:DistSq(grove.origin)<=.25 then
            local valid={}
            for _,p in ipairs(grove.sites) do
                if qualifies(p) and safe(p) then valid[#valid+1]=p end
            end
            if #valid>0 then ctx.sites=valid;return valid end
        end
        local sites,upper=Sites.Points(ctx.points,here,ctx.home,r.range,safe,qualifies)
        ctx.sites=sites
        -- Only reuse positions known to attain the geometric upper bound.
        -- A previously blocked better site may become reachable at any time.
        if upper and sites[1] then
            local best=Growth.Plan(ctx,r,sites[1])
            if best and best.coverage==upper then
                local rows={}
                for _,row in ipairs(ctx.points) do rows[row.v]=row end
                ctx.grove={home=ctx.home,origin=here,rows=rows,size=#ctx.points,upper=upper,sites=sites}
                ctx.house.forestrySites=ctx.grove
            end
        end
        return sites
    end
    local points,seen={},{}
    local function add(p)
        local k=math.floor(p.x/2).."/"..math.floor(p.z/2)
        if not seen[k] and walkable(actor,p) then seen[k]=true;points[#points+1]=p end
    end
    add(here)
    if not ctx.home then return points end
    add(ctx.home)
    local clusters={}
    local x,z,n=0,0,0
    for _,row in ipairs(ctx.points) do
        if ctx.goals[row.name]>(ctx.counts[row.name] or 0)+(ctx.ready[row.name] or 0) then
            local p=row.p
            x,z,n=x+p.x,z+p.z,n+1
            local k=math.floor(p.x/12).."/"..math.floor(p.z/12)
            local group=clusters[k]
            if not group then group={x=0,z=0,n=0};clusters[k]=group end
            group.x,group.z,group.n=group.x+p.x,group.z+p.z,group.n+1
        end
    end
    if n>0 then add(Vector3(x/n,0,z/n)) end
    local hearth=TheWorld.components.wicker_hearth
    local managed=hearth and hearth.farmPlans and hearth.farmPlans.active or {}
    for _,group in pairs(clusters) do
        local p=Vector3(group.x/group.n,0,group.z/group.n)
        local distance=p:Dist(here)
        if distance>0 then
            add(p+(here-p)*(math.min(r.range-2,distance)/distance))
            add(p+(here-p)*(math.min(2,distance)/distance))
        end
        if r.family~="trees" then
            for _,batch in pairs(managed) do
                if batch.mode=="giant" or batch.protectGiant then
                    local plot=Vector3(batch.x,0,batch.z)
                    local separation=p:Dist(plot)
                    if separation>.1 and separation<r.range then
                        local edge=p+(p-plot)*((r.range-1)/separation)
                        if require("wicker_home_range").Contains(ctx.home,edge,48) then add(edge) end
                    end
                end
            end
        end
    end
    return points
end

local function forecastHarvest(forecast,ctx,v,name,gain,action,due,seconds)
    local missing=ctx.goals[name]-(ctx.counts[name] or 0)-(ctx.ready[name] or 0)-(forecast.expected[name] or 0)
    local amount=math.min(missing,gain)
    if amount<=0 or due and due-GetTime()<=seconds+2 then return end
    local pos=v:GetPosition()
    forecast.targets[#forecast.targets+1]={prefab=v.prefab,x=pos.x,z=pos.z,product=name,amount=amount,action=action,
        beforeStage=action=="CHOP" and v.components.growable:GetStage() or nil,
        beforeProduce=action=="HARVEST" and v.components.harvestable.produce or nil}
    forecast.products[name]=ctx.goals[name]
    forecast.expected[name]=(forecast.expected[name] or 0)+amount
    forecast.units=forecast.units+amount
    if due then forecast.secondsSaved=math.max(forecast.secondsSaved,due-GetTime()-seconds) end
end

function Growth.Plan(ctx,r,p)
    if #ctx.points==0 then return end
    local forecast={products={},targets={},expected={},units=0,secondsSaved=0}
    local hits=0
    local seconds=timeToEffect(ctx,r,p)
    if r.family=="trees" then
        if not require("wicker_home_range").Contains(ctx.home,p,HOME_RANGE) then return end
        for _,row in ipairs(ctx.needed) do
            if needsSpell(row,p,r,seconds) then
                forecastHarvest(forecast,ctx,row.v,row.name,row.gain,row.action,row.due,seconds)
            end
        end
        if forecast.units==0 then return end
        forecast.coverage=0
        local farthest=0
        for _,row in ipairs(ctx.points) do
            local d=row.p:DistSq(p)
            if d<r.range*r.range then
                forecast.coverage=forecast.coverage+1
                farthest=math.max(farthest,d)
            end
        end
        forecast.clearance=r.range-math.sqrt(farthest)
        return forecast
    end
    for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,r.range,nil,excluded[r.family],tags[r.family])) do
        if responsive(v) then
            if protectsGiant(v) then return end
            hits=hits+1
            if ctx.reachable[v] then
                local name,gain,_,action,due=source(v,ctx)
                if name and gain>0 then
                    forecastHarvest(forecast,ctx,v,name,gain,action,due,seconds)
                end
            end
            -- Horticulture's native GrowNext consumes the ordered queue; only
            -- successful native growths consume one of its 10/15 slots.
            if r.limit and hits>=r.limit then break end
        end
    end
    if forecast.units==0 then return end
    return forecast
end

-- WALKTO can finish just short of the requested spot. Check the actor's real
-- spell radius before consuming a use, including changes made by teammates.
function Growth.CoversBest(ctx,r,forecast)
    if not forecast then return false end
    if not forecast.coverage or forecast.coverage==#ctx.points or ctx.grove and forecast.coverage==ctx.grove.upper then return true end
    if ctx.bestCoverage==nil then
        ctx.bestCoverage=0
        for _,candidate in ipairs(Growth.Points(ctx,r)) do
            local alternative=Growth.Plan(ctx,r,candidate)
            if alternative then ctx.bestCoverage=math.max(ctx.bestCoverage,alternative.coverage) end
        end
    end
    return forecast.coverage>=ctx.bestCoverage
end

function Growth.Capture(r,p,forecast,before)
    if r.family=="trees" and forecast.coverage then
        local out={targets={},count=0}
        if not before then
            for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,r.range,nil,excluded.trees,tags.trees)) do
                if Silviculture.CanGrow(v) then
                    local wood=require("wicker_timber").Sample(v)
                    if wood then
                        out.timber=out.timber or {}
                        out.timber[#out.timber+1]=wood
                    end
                    local sample=Silviculture.Snapshot(v)
                    sample.silviculture=true
                    out.targets[key(v.prefab,v:GetPosition())]=sample
                end
            end
        else
            -- A mature plant can lose the book's search tags. Keep looking at
            -- its original spot, including a native prefab replacement there.
            local aliases={}
            for id,row in pairs(before.targets) do
                if row.successor then aliases[row.successor..id:match("(@.*)$")]=id end
            end
            for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,r.range,nil,{"INLIMBO","FX"})) do
                local id=key(v.prefab,v:GetPosition())
                local original=before.targets[id] and id or aliases[id]
                if original then out.targets[original]=Silviculture.Snapshot(v) end
            end
        end
        return out
    end
    local expected={}
    for _,t in ipairs(forecast.targets) do expected[key(t.prefab,t)]=true end
    local out={targets={},count=0}
    for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,r.range,nil,{"INLIMBO","FX"})) do
        local id=key(v.prefab,v:GetPosition())
        if expected[id] then
            local c=v.components
            out.targets[id]={name=v.prefab,stage=c.growable and c.growable:GetStage() or 0,
                ready=c.pickable and c.pickable:CanBePicked() or false,produce=c.harvestable and c.harvestable.produce or 0}
        end
    end
    return out
end

function Growth.Advanced(before,after)
    if before.silviculture then return Silviculture.Advanced(before,after) end
    return before.name==after.name and (after.ready and not before.ready or after.stage>before.stage or after.produce>before.produce)
end

return Growth
