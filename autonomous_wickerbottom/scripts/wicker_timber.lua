-- Reobserve the working grove after every native swing, pickup or interruption.
-- Persist positions so a teammate taking the loot or digging the stump settles it too.
local Timber={}
local exclude={"INLIMBO","FX","NOCLICK","outofreach","fire","burnt","smolder","hostile","monster","structure"}
local tags={"_inventoryitem","DIG_workable","CHOP_workable"}
local timberTrees={evergreen=true,evergreen_sparse=true,deciduoustree=true,twiggytree=true}

local function key(x,z) return string.format("%.2f/%.2f",x,z) end

function Timber.Note(point,radius,grove,trees)
    local owner=TheWorld.components.wicker_survivor
    owner.timberSites=owner.timberSites or {}
    local id=(grove and "grove/" or "tree/")..key(point.x,point.z)
    local site=owner.timberSites[id] or {x=point.x,z=point.z,radius=radius,grove=grove}
    owner.timberSites[id]=site
    for _,row in ipairs(trees or {}) do
        site.trees=site.trees or {}
        site.trees[key(row.x,row.z)]=row
    end
end

function Timber.Sample(tree)
    local c=tree.components
    if timberTrees[tree.prefab] and c.growable and not c.combat and not tree:HasTag("stump") then
        local p=tree:GetPosition()
        return {prefab=tree.prefab,x=p.x,z=p.z,stage=c.growable:GetStage()}
    end
end

local function actionAt(v,site,needsWood)
    if not v:IsValid() or v:IsInLimbo() or v:HasOneOfTags(unpack(exclude)) then return end
    local p=v:GetPosition()
    local d=(p.x-site.x)^2+(p.z-site.z)^2
    if d>site.radius^2 then return end
    local c=v.components
    if v.prefab=="log" and c.inventoryitem and not c.inventoryitem.owner and c.inventoryitem.canbepickedup~=false then
        return "PICKUP"
    end
    if not c.workable or not c.workable:CanBeWorked() or c.combat then return end
    if v:HasTag("stump") and (site.grove or d<.5^2) and c.workable:GetWorkAction()==ACTIONS.DIG then return "DIG" end
    local row=site.trees and site.trees[key(p.x,p.z)]
    if row and row.prefab==v.prefab and c.growable and c.growable:GetStage()>row.stage
        and c.workable:GetWorkAction()==ACTIONS.CHOP then
        if not needsWood() then return end
        for _,drop in ipairs(c.lootdropper and c.lootdropper.loot or {}) do
            if drop=="log" then return "CHOP" end
        end
    end
end

local rank={PICKUP=1,DIG=2,CHOP=3}
local function better(p,best)
    if not best then return true end
    if p.method~=best.method then return rank[p.method]<rank[best.method] end
    if p.distance~=best.distance then return p.distance<best.distance end
    return p.entity.GUID<best.entity.GUID
end

local function belowTarget(h)
    return (h:counts().log or 0)<require("wicker_book_harvest").Goal(h,"log")
end

function Timber.Scan(h,site,options)
    local best,pending,missing
    local function needsWood()
        if missing==nil then missing=belowTarget(h) end
        return missing
    end
    for _,v in ipairs(TheSim:FindEntities(site.x,0,site.z,site.radius,nil,exclude,tags)) do
        local method=actionAt(v,site,needsWood)
        -- An area chop leaves the stumps for one shovel pass at the end.
        if method=="DIG" and site.skipDig then pending=true;method=nil end
        if method then
            pending=true
            if h:available(v) and require("wicker_field_safety").SafeAt(h.actor,v:GetPosition()) then
                if method=="PICKUP" and not h:canReceive("log") then h:needRoom(v)
                else
                    local p={entity=v,site=site,method=method,distance=math.sqrt(h.actor:GetDistanceSqToInst(v))}
                    if options then options[#options+1]=p end
                    if better(p,best) then best=p end
                end
            end
        end
    end
    return best,pending
end

function Timber.Observe(h,options)
    local owner=TheWorld.components.wicker_survivor
    local best
    for id,site in pairs(owner.timberSites or {}) do
        -- Magic growth can take several seconds. Do not retire it mid-spell.
        if not (site.grove and owner.reading and owner.reading.phase~="observed") then
            local p,pending=Timber.Scan(h,site,options)
            if p and better(p,best) then best=p end
            if not pending then owner.timberSites[id]=nil end
        end
    end
    return best
end

function Timber.Work(h,p)
    local v,method=p.entity,p.method
    local function needed()
        return actionAt(v,p.site,function() return belowTarget(h) end)==method and h:available(v)
            and require("wicker_field_safety").SafeAt(h.actor,v:GetPosition())
    end
    if method=="PICKUP" then return h:pickup(v,needed,nil,"COLLECT_FELLED_LOG") end
    if h.proposal and h.proposal.method=="timber" then
        local prepared=require("robot/worksite").Material(h,h.proposal,v,needed)
        if prepared~=nil then return prepared end
    end
    return h:work(v,ACTIONS[method],method=="DIG" and "shovel" or "axe",needed)
end

return Timber
