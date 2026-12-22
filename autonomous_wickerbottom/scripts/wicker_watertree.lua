local Spend=require("robot/resource_spend")
local Knowledge=require("wicker_knowledge")
local WaterTree={}
local solution="treegrowthsolution"

local function mature(v)
    if v.prefab~="oceantree" or not v.override_treegrowthsolution_fn or
        v:HasAnyTag("stump","fire","burnt","no_force_grow") then return false end
    local growth,timer=v.components.growable,v.components.timer
    return ((v.supertall_growth_progress or 0)>0 or growth and growth.stage==3)
        and timer and not timer:TimerExists("enriched_cooldown")
end

local function ripe(v)
    local pick=v.components.pickable
    return v.prefab=="oceanvine" and pick and pick.product=="fig" and pick:CanBePicked()
        and pick.caninteractwith and not pick.stuck
end

-- Locomotor:GoToEntity uses the two physics radii, a .15-unit arrival step
-- and any action-specific native reach (PICK grants extra reach over water).
local function reach(actor,v,action)
    local extra=action.extra_arrive_dist
    local dest={GetPoint=function() return v.Transform:GetWorldPosition() end}
    return .15+actor:GetPhysicsRadius(0)+v:GetPhysicsRadius(0)+(extra and extra(actor,dest,{target=v}) or 0)
end

local Nav=require("wicker_land_navigation")
local surface,connected=Nav.Surface,Nav.Connected

-- Approach a point on the usable side of the target. Sending WALKTO to
-- the trunk/vine itself can send the player's locomotor into the ocean.
local function approach(actor,v,action)
    local center,origin=v:GetPosition(),actor:GetPosition()
    local distance=reach(actor,v,action)
    if origin:DistSq(center)<=distance^2 and surface(origin)~=nil then return origin end
    local heading=math.atan2(origin.z-center.z,origin.x-center.x)
    for i=0,15 do
        local angle=heading+(i%2==0 and 1 or -1)*math.ceil(i/2)*math.pi/8
        local r=math.max(.05,distance-.08)
        local p=center+Vector3(r*math.cos(angle),0,r*math.sin(angle))
        local at=surface(p)
        if at~=nil and connected(actor,p,at) then return p end
    end
end

local function inGarden(h,s,v)
    if v:GetPosition():DistSq(s.home)<=28^2 then return true end
    if v.prefab~="oceanvine" then return false end
    local canopy=TUNING.SHADE_CANOPY_RANGE_SMALL+TUNING.WATERTREE_PILLAR_CANOPY_BUFFER
    for _,tree in ipairs(h.nearby or {}) do
        if tree.prefab=="oceantree_pillar" and tree:IsValid() and tree:GetPosition():DistSq(s.home)<=28^2
            and v:GetPosition():DistSq(tree:GetPosition())<=canopy^2 then return true end
    end
    return false
end

local function figCost(h)
    local recipe=GetValidRecipe(solution)
    for _,ing in ipairs(recipe and recipe.ingredients or {}) do
        if ing.type=="fig" then return math.max(1,RoundBiasedUp(ing.amount*h.actor.components.builder.ingredientmod)) end
    end
    return 0
end

function WaterTree.Observe(h,s,area,offer)
    local counts=s.counts
    local treeNeedsFigs,vines
    for _,v in ipairs(area) do
        if v:IsValid() and v.prefab=="oceanvine" and ripe(v) and not v:IsInLimbo() and h:available(v) and inGarden(h,s,v) then
            vines=vines or {}
            vines[#vines+1]=v
        elseif v:IsValid() and mature(v) and not v:IsInLimbo() and h:available(v) and inGarden(h,s,v)
                and approach(h.actor,v,ACTIONS.ADVANCE_TREE_GROWTH) then
            local free=(counts[solution] or 0)>Spend.Hold(h,solution)
            local cost=Spend.Hold(h,"fig")+figCost(h)
            if not free and (counts.fig or 0)<cost then
                treeNeedsFigs=v
            elseif free or Knowledge.Plan(h,solution) then
                offer(v,"water_tree",solution,58,5,"feed mature home water tree")
            end
        end
    end
    if not vines or (counts.fig or 0)>=h:target("fig",4) and not treeNeedsFigs or not h:canReceive("fig") then return end
    for _,v in ipairs(vines) do
        if approach(h.actor,v,ACTIONS.PICK) then
            offer(v,"water_tree","fig",57,3,"pick a ripe fig from the home canopy",{supplyTree=treeNeedsFigs})
        end
    end
end

function WaterTree.Work(h,s,plan)
    local v,actor=plan.entity,h.actor
    local picking=plan.item=="fig"
    local action=picking and ACTIONS.PICK or ACTIONS.ADVANCE_TREE_GROWTH
    local function wanted()
        if h.currentHome then
            local live=h.currentHome()
            if not live or live:DistSq(s.home)>1 then return false end
        end
        if not v:IsValid() or v:IsInLimbo() or not h:available(v) or not inGarden(h,s,v) then return false end
        if not picking then return mature(v) end
        if not ripe(v) or not h:canReceive("fig") then return false end
        local counts=h:counts()
        if (counts.fig or 0)<h:target("fig",4) then return true end
        local tree=plan.supplyTree
        return tree and tree:IsValid() and mature(tree) and (counts[solution] or 0)<=Spend.Hold(h,solution)
            and (counts.fig or 0)<Spend.Hold(h,"fig")+figCost(h)
    end
    if not wanted() then return false end
    local point=approach(actor,v,action)
    if not point then return false,"no reachable side of the home water tree",12 end
    local item
    if not picking then
        local function spare() return (h:counts()[solution] or 0)>Spend.Hold(h,solution) end
        if not spare() then
            if (h:counts().fig or 0)<Spend.Hold(h,"fig")+figCost(h) then return false end
            return h:craft(solution)
        end
        item=actor.components.inventory:FindItem(function(v)
            return v.prefab==solution and not v.components.inventoryitem.islockedinslot
        end)
        if not item then return h:fetch(solution,1,function() return wanted() and spare() end) end
    end
    if actor:GetPosition():DistSq(point)>.20^2 then
        local platform=surface(point)
        local boat=platform or actor:GetCurrentPlatform()
        local boatStart=boat and boat:GetPosition()
        local leg=BufferedAction(actor,nil,ACTIONS.WALKTO,nil,point)
        leg.wickerStep="APPROACH_WATER_TREE"
        leg.validfn=function()
            local p=leg:GetActionPoint()
            return p and wanted() and (not boat or boat:IsValid() and boat:GetPosition():DistSq(boatStart)<.25^2)
                and surface(p)==platform and p:DistSq(v:GetPosition())<=reach(actor,v,action)^2
        end
        h.submit(leg,function() h:failed(v) end)
        return true
    end
    local inv=actor.components.inventory
    local _,before=inv:Has(plan.item,1)
    local progress=v.supertall_growth_progress or 0
    local function valid()
        if not wanted() or actor:GetPosition():DistSq(v:GetPosition())>(reach(actor,v,action)+.18)^2 then return false end
        return not item or item:IsValid() and not item.components.inventoryitem.islockedinslot and item.components.inventoryitem:GetGrandOwner()==actor
            and (h:counts()[solution] or 0)>Spend.Hold(h,solution)
    end
    return h:action(v,action,item,valid,function(a)
        local _,after=inv:Has(plan.item,1)
        if picking then return a.wickerPicked==true and after>before end
        return after<before and v:IsValid() and (v.supertall_growth_progress or 0)>progress
    end)
end
return WaterTree
