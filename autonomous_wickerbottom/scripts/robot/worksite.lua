-- Select a real work site with the cost of its missing prerequisites.
-- Observations are refreshed again by the native worker before each hit.
local T=require("robot/transition")
local HTN=require("robot/htn")
local Rule=require("robot/rule")
local Proposal=require("robot/proposal")
local Knowledge=require("wicker_knowledge")
local Work={}
local base={CHOP="axe",MINE="pickaxe",DIG="shovel",HAMMER="hammer",TILL="farm_hoe"}

-- A short line on the map can cross a bay. Price access to the
-- interaction radius from both ends before discarding alternative sites.
-- Misses are transient and local to this worker, never a permanent ban.
function Work.Miss(h,v)
    if not v or not v.GetPosition or not v:IsValid() then return end
    local p=v:GetPosition()
    local recent=h.failedApproaches or {}
    h.failedApproaches=recent
    if #recent>=8 then table.remove(recent,1) end
    recent[#recent+1]={x=p.x,z=p.z,untilTime=GetTime()+60}
end
function Work.Detour(h,s,v)
    local p=v:GetPosition()
    local cost=0
    for _,row in ipairs(h.failedApproaches or {}) do
        if row.untilTime>GetTime() and (p.x-row.x)^2+(p.z-row.z)^2<100 then cost=cost+30 end
    end
    local paths=TheWorld and TheWorld.Pathfinder
    if not paths or not paths.IsClear then return cost end
    local function access(a)
        if not a or not a.x or not a.z then return 0 end
        local dx,dz=p.x-a.x,p.z-a.z
        local length=math.sqrt(dx*dx+dz*dz)
        if length<=2 then return 0 end
        local endX,endZ=p.x-dx/length,p.z-dz/length
        if paths:IsClear(a.x,0,a.z,endX,0,endZ,h.actor.components.locomotor.pathcaps or {}) then return 0 end
        return 10+length/math.max(1,s.speed)
    end
    return cost+access(s.world.actor)+access(s.home)
end

-- found: one decision's lookups. The best tool depends on the work left on
-- the target and its toughness, not on which of forty equal trees it is.
local function findTool(h,act,action,v,found)
    local work=found and v and v.components.workable
    if not work then return Knowledge.FindTool(h,act,v) end
    local key=action.."/"..tostring(work:GetWorkLeft()).."/"..tostring(work.tough)
    local row=found[key]
    if not row then
        row={Knowledge.FindTool(h,act,v)}
        found[key]=row
    end
    return row[1],row[2],row[3],row[4]
end

function Work.Observe(h,action,v,state,toolname,policy,found)
    local act=ACTIONS[action]
    local item,held,ground,blocked=findTool(h,act,action,v,found)
    if item then
        local stats=Knowledge.ToolStats(h.actor,item,act,v)
        if not stats then return end
        if ground then state.q["ground:"..item.prefab]=1 end
        return {tool=item.prefab,item=item,held=held,hand=h.actor.components.inventory:GetEquippedItem(EQUIPSLOTS.HANDS)==item,
            from=ground and "ground" or "store",hits=stats.hits,uses=math.min(1000000,stats.remaining),
            finish=stats.finish,special=stats.special}
    end
    if blocked or v and v.components.workable and v.components.workable.tough and not h.actor:HasTag("toughworker") then return end
    local name=toolname or base[action]
    local product,bill,step
    if policy then product,bill,step=policy(h,action,name)
    else
        step=Knowledge.Plan(h,name)
        if not step or not step.recipe then return end
        product=step.recipe.product
        if product~=name and product~=Knowledge.Golden[name] then return end
        bill={}
        for _,i in ipairs(step.recipe.ingredients) do
            bill[i.type]=math.max(1,RoundBiasedUp(i.amount*h.actor.components.builder.ingredientmod))
        end
    end
    if not product then return end
    -- A second, unapproved tool cannot be built while the resident is
    -- waiting for an answer. Keep the site in the census, not its material
    -- withdrawal. An existing tool above is always eligible for use.
    if not h.playerOrder and require("wicker_craft_permission").Waiting(h,product) then return end
    local hits=v and v.components.workable and math.max(1,math.ceil(v.components.workable:GetWorkLeft())) or 1
    local uses=TUNING[string.upper(name).."_USES"] or 1
    return {tool=product,obtain=bill,hand=false,prepare=step,uses=uses,hits=hits,finish=uses>=hits}
end

function Work.Area(h,s,order,action,rows)
    local state=T.FromWorld(s.world,s)
    local origin=s.provenance(s,"player_order",order,order.kind)
    local tree=HTN.New(origin,state,{["flag:worked"]=1},s.world.reserved)
    local sites={}
    for _,row in ipairs(rows) do
        local v=row.v
        if v:IsValid() and h:available(v) then
            local info=Work.Observe(h,action,v,state)
            if info then
                local step={entity=v,row=row}
                local tool,hand=tree:Tool(info,step)
                local id=action.."/"..v.GUID
                sites[id]=step
                tree:Add(Rule.New(id,v.prefab,action,{seconds=1+math.sqrt(row.d)/math.max(1,s.speed),
                    requires={[hand]=1},consume={[tool]=1},produce={["flag:worked"]=1},
                    penalty=info.finish and 0 or 2,verify="work left decreased or native completion"}),step)
            end
        end
    end
    T.Restrict(state,tree.rules,tree.goal)
    T.Stacks(state,s.world,tree.rules)
    local selected,report,plan=Proposal.Solve(h,s,"landwork",tree)
    if selected then
        h.proposal=report
        return sites[plan.path[#plan.path]].row
    end
    return nil,plan.status
end

-- Timber sites survive across orders and casting delays. Clear known
-- drops and stumps even when the stock deficit disappeared in the meantime.
function Work.Timber(h,s)
    if not s.timber or not s.timberOptions or #s.timberOptions==0 or not s.world
        or s.playerOrder or s.moveOrder or s.orderedCaveTrip or s.standby or s.follow then return end
    local state=T.FromWorld(s.world,s)
    local tree=HTN.New({source="local",reason="finish timber site",exit="recorded grove clear"},
        state,{["flag:cleared"]=1},s.world.reserved)
    local targets,seen,found={},{},{}
    for _,t in ipairs(s.timberOptions) do
        local v=t.entity
        if v:IsValid() and not seen[v] and h:available(v) then
            seen[v]=true
            local id=t.method.."/"..v.GUID
            local seconds=1+t.distance/math.max(1,s.speed)+Work.Detour(h,s,v)
            if t.method=="PICKUP" then
                local drop="ground:log/"..v.GUID
                state.q[drop]=1
                tree:Add(Rule.New(id,v.prefab,"PICKUP",{seconds=seconds,consume={[drop]=1},
                    produce={["bag:log"]=1,["flag:cleared"]=1},verify="pack or stack gained logs"}),t)
            else
                local info=Work.Observe(h,t.method,v,state,nil,nil,found)
                if info then
                    local tool,hand=tree:Tool(info,t)
                    tree:Add(Rule.New(id,v.prefab,t.method,{seconds=seconds,penalty=t.method=="DIG" and 5 or 10,
                        requires={[hand]=1},consume={[tool]=1},produce={["flag:cleared"]=1},
                        verify="native work progressed, rescan the actual drops"}),t)
                end
            end
            targets[id]=t
        end
    end
    T.Restrict(state,tree.rules,tree.goal)
    T.Stacks(state,s.world,tree.rules)
    local step,report,plan=Proposal.Solve(h,s,"timber",tree)
    s.timber=step and targets[plan.path[#plan.path]] or nil
    s.timberPlan=step and report or nil
end

-- Apply the selected acquisition primitive. Keep native crafting permission,
-- current availability and server ingredient modifiers at the boundary.
function Work.Material(h,report,v,valid)
    if not report or not report.first then return end
    local id,count=report.first:match("^FETCH/(.+)/(%d+)$")
    if not id then return end
    local function required()
        if not v:IsValid() or valid and not valid() or not h:available(v) then return false end
        local work=v.components.workable
        if not work or not work:CanBeWorked() then return false end
        local action=work:GetWorkAction()
        if not action or not base[action.id] or Knowledge.FindTool(h,action,v) then return false end
        local info=Work.Observe(h,action.id,v,{q={}})
        return info and info.obtain and info.obtain[id] and not h.actor.components.inventory:Has(id,info.obtain[id])
    end
    local _,held=h.actor.components.inventory:Has(id,1)
    if not required() then return false end
    return h:fetch(id,held+tonumber(count),required,function(x) return not x:HasTag("nocrafting") end)
end
return Work
