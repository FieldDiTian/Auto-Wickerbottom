local Field=require("wicker_command_field")
local Farm=require("wicker_farm")
local Forage=require("wicker_field_safety")
local Area=require("wicker_command_area")
local Landwork={}

local function safe(h,p)
    return TheWorld.Map:IsPassableAtPoint(p:Get()) and Forage.SafeAt(h.actor,p)
end

local function inspectOrFinish(h,center,radius,why)
    local walking,reason=Field.VisitForInspection(h,center,radius)
    if walking~=nil then return walking,reason end
    return "done",why,"skipped"
end

local function till(h,s,center)
    local radius=Area.Radius("till")
    local function available(p)
        local retry=h.pointRetry and h.pointRetry[string.format("TILL:%.2f,%.2f",p.x,p.z)]
        return (not retry or retry<=GetTime()) and safe(h,p)
    end
    local rows=s.world and {}
    local site,hasWork=Farm.OrderSlot(h,s.home,center,radius,nil,available,rows)
    if rows and site then
        local status
        site,status=require("robot/field").Till(h,s,rows,Farm.Hoe(h))
        if status=="budget" then return "continue" end
    end
    if not site then
        if hasWork then return false,"剩余耕点暂时被占用或无法到达 / Waiting for the remaining till sites to clear or become reachable" end
        return inspectOrFinish(h,center,radius,"标记区域没有可耕的空地 / Checked the area, no vacant tillable spots remain")
    end
    local p=site.point
    local function needed()
        return center:DistSq(p)<=radius^2 and available(p) and Farm.OrderSlotReady(site,nil)
    end
    local lighting,reason=Field.LightAt(h,p)
    if lighting~=nil then return lighting,reason end
    if site.clear then return Farm.ClearSite(h,p,function() return available(p) end,center,radius) end
    local acted=Field.TillPoint(h,p,needed,"TILL_MARKED_PLOT")
    return acted,not acted and "waiting for a usable hoe, materials or access to the marked plot" or nil
end

local excluded={"INLIMBO","FX","NOCLICK","burnt","fire","smolder","burning","outofreach","hostile","monster","structure","wall","DECOR","irreplaceable"}
local nativeRocks=require("wicker_yields").NativeRocks
local minerals={rock_ice=true,rock_ice_temperature=true,marbletree=true,
    stalagmite=true,stalagmite_full=true,stalagmite_med=true,stalagmite_low=true,
    stalagmite_tall=true,stalagmite_tall_full=true,stalagmite_tall_med=true,stalagmite_tall_low=true,
    cavein_boulder=true}
local wildPlants={marsh_bush=true,red_mushroom=true,green_mushroom=true,blue_mushroom=true}
for name in pairs(require("wicker_garden").Transplants) do wildPlants[name]=true end

local function mine(v)
    if nativeRocks[v.prefab] or minerals[v.prefab] then return true end
    if v.prefab=="marbleshrub" then
        local growth=v.components.growable
        return growth and growth.stage==#growth.stages
    end
    return v.prefab=="rock_avocado_fruit" and not require("wicker_pig_claims").IsFieldStock(v)
end

local function dig(v)
    if v:HasOneOfTags("stump","farm_debris","weed") then return true end
    if not wildPlants[v.prefab] or v:HasOneOfTags("withered","wicker_test_garden_plant") then return false end
    local pickable=v.components.pickable
    return pickable and not pickable.transplanted
end

local workKinds={
    chop={action="CHOP",tool="axe",tag="tree",eligible=function(v) return not v:HasTag("stump") end},
    mine={action="MINE",tool="pickaxe",tag="MINE_workable",eligible=mine},
    dig={action="DIG",tool="shovel",tag="DIG_workable",eligible=dig},
}

local function workArea(h,s,o,center,rule)
    local radius=Area.Radius(o.kind)
    local action=ACTIONS[rule.action]
    local function eligible(v)
        if o.cancel or not v:IsValid() or not v:HasTag(rule.tag) or v:HasOneOfTags(unpack(excluded))
            or center:DistSq(v:GetPosition())>radius^2 then return false end
        local c=v.components
        return not c.combat and not c.container and not (c.inventoryitem and c.inventoryitem.owner)
            and c.workable and c.workable:GetWorkAction()==action and c.workable:CanBeWorked() and rule.eligible(v)
    end
    local function work(v)
        local lighting,reason=Field.LightAt(h,v:GetPosition())
        if lighting~=nil then return lighting,reason end
        local function needed() return eligible(v) and safe(h,v:GetPosition()) end
        if h.proposal and h.proposal.method=="landwork" then
            local prepared=require("robot/worksite").Material(h,h.proposal,v,needed)
            if prepared~=nil then return prepared end
        end
        local acted=h:work(v,action,rule.tool,needed,o.kind~="chop" and o or nil)
        return acted,not acted and ("等候可用工具、材料或通路 / Waiting for a usable "..rule.tool..", materials or access") or nil
    end
    -- Some rocks drop loot on intermediate hits. Finish the active target
    -- before changing tools or walking away to gather its drops.
    local active=h.workTool
    local machine=active and TheWorld.components.wicker_survivor.machine
    if active and machine and active.task==machine.current and active.action==action and eligible(active.target)
        and h:available(active.target) and safe(h,active.target:GetPosition()) then
        return work(active.target)
    end
    -- Preserve an active swing and unfinished drops. Send every other
    -- eligible site to the work planner before choosing a subject.
    local pending
    if o.kind~="chop" then
        local collecting,reason=require("wicker_landwork_loot").Collect(h,s,o,center,radius,safe,Field.LightAt)
        if collecting~=nil then return collecting,reason end
    end
    local best,distance,hasWork
    local choices={}
    for _,v in ipairs(TheSim:FindEntities(center.x,0,center.z,radius,{rule.tag},excluded)) do
        if eligible(v) then
            hasWork=true
            local d=h.actor:GetDistanceSqToInst(v)
            if h:available(v) and safe(h,v:GetPosition()) then
                choices[#choices+1]={v=v,d=d}
                if not best or d<distance or d==distance and v.GUID<best.GUID then best,distance=v,d end
            end
        end
    end
    if best and not o.toolsChecked then
        o.toolSteps=(o.toolSteps or 0)+1
        if o.toolSteps<=6 and Landwork.PackTools(h,o.kind) then return true end
        o.toolsChecked=true
    end
    if best and s.world then
        local row,status=require("robot/schedule").Site(h,s,o,rule.action,choices)
        if not row then return status=="budget" and "continue" or false,"rechecking area" end
        best,distance=row.v,row.d
    end
    local stumpsWaiting
    if o.kind=="chop" then
        local timber=require("wicker_timber")
        local cleanup
        cleanup,pending=timber.Scan(h,{x=center.x,z=center.z,radius=radius,grove=true,skipDig=best~=nil})
        if cleanup and (not best or cleanup.distance^2<distance) then
            local lighting,reason=Field.LightAt(h,cleanup.entity:GetPosition())
            if lighting~=nil then return lighting,reason end
            if timber.Work(h,cleanup) then return true end
            stumpsWaiting=cleanup.method=="DIG"
        end
    end
    if best then return work(best) end
    if not best then
        if hasWork then return false,"等候安全通路，继续处理圈内目标 / Waiting for safe access to the remaining targets" end
        -- Stumps are left and no shovel came along: get one now.
        if stumpsWaiting and Landwork.PackTools(h,o.kind) then return true end
        if pending then return false,"waiting for tools, pack space or safe access to finish collecting logs and digging stumps" end
        return inspectOrFinish(h,center,radius,"已检查选区，当前作业完成 / No remaining work in the marked area")
    end
    return work(best)
end

-- The second tool a chop order needs: a shovel for the stumps. Fetch it
-- from home or craft it before the first tree, instead of a trip per stump.
function Landwork.PackTools(h,kind)
    if kind~="chop" then return false end
    local Knowledge=require("wicker_knowledge")
    -- Any shovel digs a stump. Asking about a tree would rule them all out.
    local tool,held,ground=Knowledge.FindTool(h,ACTIONS.DIG,nil)
    if tool and (held or h.actor.components.inventory:GetEquippedItem(EQUIPSLOTS.HANDS)==tool) then return false end
    if tool and h.context and h.context.world then
        local step,status=require("robot/equipment").Choose(h,h.context,"stumps",
            {{kind=ground and "pickup" or "fetch",item=tool,carry=true}})
        if not step then return status=="budget" and "continue" or false end
        if ground then
            return h:pickup(tool,function() return Knowledge.FindTool(h,ACTIONS.DIG,nil)==tool end,nil,"GET_TOOL")
        end
    end
    if tool and not ground then
        local _,already=h.actor.components.inventory:Has(tool.prefab,1)
        return h:fetch(tool.prefab,already+1,nil,function(v) return v==tool end)
    end
    if not tool then return h:craft("shovel") end
    return false
end

function Landwork.Work(h,s,o)
    if s.danger or s.retreat or s.raid then return false,"waiting for danger to pass" end
    if not o.x or not o.z then return "failed","no marked work area" end
    local center=Vector3(o.x,0,o.z)
    if o.kind=="till" then return till(h,s,center) end
    if workKinds[o.kind] then return workArea(h,s,o,center,workKinds[o.kind]) end
end

return Landwork
