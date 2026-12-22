local Spend=require("robot/resource_spend")
-- A trip can spend only the useful work carried to its destination.
-- A tool in storage or on the ground is a preparation step, never free work.
local Kit={}
local K=require("wicker_knowledge")
local Plan=require("robot/resource_plan")
local Index=require("wicker_material_index")

function Kit.Carried(h,action,target,hits)
    local groups,seen,protected={},{},{}
    local inv=h.actor.components.inventory
    local cursor=inv.GetActiveItem and inv:GetActiveItem()
    local function inspect(v)
        if v==cursor or seen[v] or not v.components.tool or not h:available(v) then return end
        seen[v]=true
        local stats=K.ToolStats(h.actor,v,action,target)
        if not stats or not K.ToolUsable(h,v,action,target) then return end
        local rows=groups[v.prefab] or {}
        groups[v.prefab]=rows
        -- Convert mixed tool effectiveness to fractions of this target.
        local remaining,keep=Spend.ToolBudget(h,v,stats)
        protected[v.prefab]=math.max(protected[v.prefab] or 0,keep)
        rows[#rows+1]=remaining/(target and stats.hits or hits)
    end
    for _,v in pairs(inv.equipslots or {}) do inspect(v) end
    for _,v in ipairs(inv:FindItems(function(item) return item.components.tool~=nil end)) do inspect(v) end
    return Plan.Capacity(groups,function(k)
        local keep=protected[k]
        if keep>0 then
            h:eachStock(function(v,held)
                if not held and v.prefab==k and not v:HasTag("usesdepleted") then keep=keep-1 end
            end,true)
        end
        return math.max(0,keep)
    end)
end

-- Match each new stack to a distinct native slot. A restricted bag may
-- accept only one ingredient even when the main inventory accepts both.
function Kit.Fits(inv,items,first)
    if #items==0 then return true end
    local slots={}
    for _,src in ipairs({inv,inv:GetOverflowContainer()}) do
        for i=1,src:GetNumSlots() do
            if not src:GetItemInSlot(i) then slots[#slots+1]={src=src,index=i} end
        end
    end
    if #items>#slots then return false end
    -- Native pickup fills the first compatible pocket before overflow.
    -- Hold that exact slot fixed when comparing the next ground pickup.
    local skip
    if first then
        for i,v in ipairs(items) do
            if v.prefab==first.prefab then
                for j,slot in ipairs(slots) do
                    if slot.src:CanTakeItemInSlot(first,slot.index) then
                        table.remove(slots,j)
                        skip=i
                        break
                    end
                end
                if not skip then return false end
                break
            end
        end
    end
    local function place(v,seen)
        for _,slot in ipairs(slots) do
            if not seen[slot] and slot.src:CanTakeItemInSlot(v,slot.index) then
                seen[slot]=true
                if not slot.item or place(slot.item,seen) then slot.item=v;return true end
            end
        end
        return false
    end
    for i,item in ipairs(items) do if i~=skip and not place(item,{}) then return false end end
    return true
end

-- Only visible loose stacks are admissible for a bootstrap. Do not use
-- the products of the proposed tool as evidence that we can already make it.
local function loose(h,recipe)
    local raw,bag=require("robot/resource_account").Live(h,function(v) return not v:HasTag("nocrafting") end)
    local claims=h.resourcePlanFacts
    local protect=claims and Plan.ProtectedFor(claims,recipe.product,nil,false,h.resourceWorker) or {}
    local need={}
    for _,i in ipairs(recipe.ingredients) do
        local n=math.max(1,RoundBiasedUp(i.amount*h.actor.components.builder.ingredientmod))
        need[i.type]=(need[i.type] or 0)+n
    end
    local candidates,seen={},{}
    local required={}
    for k,n in pairs(need) do
        local reserve=h:reserved(k)+(protect[k] or 0)
        local missing=n+reserve-(raw[k] or 0)
        local incoming=math.max(0,n-(bag[k] or 0),missing)
        local sample
        if missing>0 then
            for _,v in ipairs(h.nearby or {}) do
                if v.prefab==k and v:IsValid() and not seen[v] and not v.components.wicker_harvest_drop then
                    seen[v]=true
                    local _,units=Index.Pickup(h,v,k,true,true)
                    local d=h.actor:GetDistanceSqToInst(v)
                    if units and units>0 and d<=18^2 and not require("wicker_pig_claims").IsFieldStock(v)
                        and require("wicker_field_safety").SafeLeg(h.actor,h.actor:GetPosition(),v:GetPosition(),TheWorld.state.isnight) then
                        if h.actor.components.inventory:CanAcceptCount(v,1)<=0 then return nil,"no capacity" end
                        sample=v
                        missing=missing-units
                        if not candidates[k] or d<candidates[k].d then candidates[k]={v=v,d=d} end
                    end
                end
            end
            if missing>0 then return end
        end
        -- All ingredient types share the same empty slots. Count room
        -- in compatible carried stacks once, including future withdrawals.
        if incoming>0 then
            local carried={}
            h:eachStock(function(v,held)
                if v.prefab==k then
                    if held then carried[#carried+1]=v else sample=sample or v end
                end
            end,true)
            if not sample then return end
            local stack=sample.components.stackable
            for _,v in ipairs(carried) do
                local c=v.components.stackable
                if c and not v.components.inventoryitem.islockedinslot and c:CanStackWith(sample) then
                    incoming=math.max(0,incoming-c:RoomLeft())
                end
            end
            local extra=math.ceil(incoming/(stack and stack.maxsize or 1))
            if #required+extra>h:freeSlots() then return nil,"no capacity" end
            for i=1,extra do required[#required+1]=sample end
        end
    end
    local best
    for _,row in pairs(candidates) do
        if (not best or row.d<best.d) and Kit.Fits(h.actor.components.inventory,required,row.v) then best=row end
    end
    if best then return best.v end
    if next(candidates) then return nil,"no capacity" end
end

function Kit.Plan(h,action,name,target,hits)
    if target and (not target:IsValid() or not target.components.workable
        or not target.components.workable:CanBeWorked() or target.components.workable:GetWorkAction()~=action) then
        return nil,"work site changed"
    end
    local coverage=Kit.Carried(h,action,target,hits)
    if coverage>=1 then return {kind="ready",coverage=coverage} end
    local inv=h.actor.components.inventory
    local best,score,full
    local function inspect(v,held,ground)
        if held or not v.components.tool or not h:available(v) then return end
        local stats=K.ToolStats(h.actor,v,action,target)
        if not stats or not K.ToolUsable(h,v,action,target) then return end
        if inv:CanAcceptCount(v,1)<=0 then full=v;return end
        local value=Spend.ToolBudget(h,v,stats)/(target and stats.hits or hits)
        if not score or value>score then
            best,score={kind=ground and "pickup" or "fetch",entity=v,name=v.prefab},value
        end
    end
    h:eachStock(inspect,true)
    if h.materialSources then Index.EachGroundTool(h,action,function(v) inspect(v,false,true) end) end
    if best then return best end
    if full then return nil,"no capacity" end
    if target and target.components.workable.tough and not h.actor:HasTag("toughworker") then return nil,"requires stronger tool" end
    local recipe=GetValidRecipe(name)
    if not recipe or require("wicker_craft_permission").Blocked(h,recipe) then return nil,"tool recipe unavailable" end
    local craft,reason=K.Plan(h,name)
    if craft then
        if not h:canReceive(name) then return nil,"no capacity" end
        return {kind="craft",name=name}
    end
    local item,blocked=loose(h,recipe)
    if blocked then return nil,blocked end
    if item then return {kind="pickup",entity=item,name=item.prefab} end
    local missing=reason and reason:match("^missing:(.+)")
    local issue=coverage>0 and "insufficient durability" or "missing independent tool supply"
    if missing then
        local facts=h.resourcePlanFacts
        local keep=facts and Plan.ProtectedFor(facts,recipe.product,nil,false,h.resourceWorker)
        if (h:reserved(missing)>0 or keep and (keep[missing] or 0)>0) and (h:counts()[missing] or 0)>0 then
            return nil,issue.." (reserved:"..missing..")"
        end
    end
    return nil,missing and issue.." ("..reason..")" or issue
end

function Kit.Work(h,step,recheck)
    local function needed()
        local fresh=recheck()
        return fresh and fresh.kind==step.kind and fresh.name==step.name and fresh.entity==step.entity
    end
    if step.kind=="craft" then return h:craft(step.name,needed) end
    if step.kind=="pickup" then return h:pickup(step.entity,needed,nil,"PREPARE_TRIP_TOOL") end
    if step.kind=="fetch" then
        local _,held=h.actor.components.inventory:Has(step.name,1)
        return h:fetch(step.name,held+1,needed,function(v) return v==step.entity end)
    end
    return false
end

return Kit
