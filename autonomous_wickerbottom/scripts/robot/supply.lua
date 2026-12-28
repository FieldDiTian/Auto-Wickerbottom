-- Plan one deliverable unit, then recompute the outstanding quantity. A
-- predicted ground drop cannot be picked up until it is actually observed.
local Rule=require("robot/rule")
local T=require("robot/transition")
local HTN=require("robot/htn")
local K=require("robot/knowledge")
local Proposal=require("robot/proposal")
local Supply={}

-- packOnly: a home with no storage at all (a new base before its first
-- chest, wicker_settle) keeps its stock in her pack, as a player does: a
-- unit is delivered once it is carried.
function Supply.Tree(origin,state,claims,sites,product,returnSeconds,packOnly)
    local bag,store="bag:"..product,"store:"..product
    local goal=packOnly and bag or store
    local tree=HTN.New(origin,state,{[goal]=(state.q[goal] or 0)+1},claims)
    state.q["flag:one_source"]=1
    for _,site in ipairs(sites) do
        local order=site.target
        local tag=site.id
        local source="flag:one_source"
        local seconds=site.seconds
        if site.action=="PICKUP" then
            tree:Add(Rule.New("take/"..tag,product,"PICKUP",{consume={[source]=1},
                produce={[bag]=1},seconds=seconds,slots=site.slots,penalty=site.detour}),order)
        else
            local tool,hand=tree:Tool(site,order)
            local drop="ground:"..tag.."/"..product
            tree:Add(Rule.New("work/"..tag,site.prefab,site.action,{seconds=seconds,penalty=(site.switch or 0)+(site.detour or 0),
                requires=hand and {[hand]=1} or {},consume={[source]=1,[tool]=site.hits or 1},produce={[drop]=1},
                verify="work finished, inspect actual loot"}),order)
            tree:Add(Rule.New("loot/"..tag,product,"PICKUP",{seconds=1,consume={[drop]=1},
                produce={[bag]=1},slots=site.slots}),order)
        end
    end
    if packOnly then return tree end
    if (state.q[bag] or 0)==0 then state.q["flag:home"]=nil end
    tree:Deliver(product,1,{kind="deposit"},{travel={kind="return"},seconds=returnSeconds})
    return tree
end

function Supply.Wood(h,s,options,goal)
    local state=T.FromWorld(s.world,s)
    -- Only surplus actually offered by storage is a deliverable stack.
    local carry=s.storage and s.storage.entity and not s.storage.ground and s.storage.item
        and s.storage.item.prefab=="log" and s.storage.item:IsValid()
    state.q["bag:log"]=carry and math.min(s.world.bag.log or 0,s.storage.count) or 0
    local packOnly=not carry and #(h.stores or {})==0
    if packOnly then state.q["bag:log"]=s.world.bag.log or 0 end
    if s.homeDistance<=8 then state.q["flag:home"]=1 end
    for _,v in ipairs(h.stores or {}) do
        local c=require("wicker_inventory").Usable(h,v)
        if c and not v:HasTag("fridge") and v.prefab~="saltbox" then
            local space=not c:IsFull()
            if not space then
                for i=1,c:GetNumSlots() do
                    local log=c:GetItemInSlot(i)
                    if log and log.prefab=="log" and log.components.stackable and log.components.stackable:RoomLeft()>0 then
                        space=true;break
                    end
                end
            end
            if space then state.q["facility:storage"]=1;break end
        end
    end
    local sites,tools,seen,bills,found={},{},{},{},{}
    local function bill(house,kind,name)
        local key=kind.."/"..(name or "")
        if not bills[key] then bills[key]={K.WoodTool(house,kind,name)} end
        local r=bills[key]
        return r[1],r[2],r[3]
    end
    for _,t in ipairs(options) do
        local v=t.entity
        if not carry and t.item=="log" and v and not seen[v] and v:IsValid() and not v:IsInLimbo() and h:available(v) then
            local kind=t.kind=="pickup" and "PICKUP" or t.kind
            local site
            if kind=="PICKUP" then
                local item=v.components.inventoryitem
                if v.prefab=="log" and item and not item.owner and item.canbepickedup and h:canReceive("log") then site={} end
            elseif kind=="CHOP" or kind=="DIG" then
                for _,row in ipairs(K.Observe(v)) do
                    if row.product=="log" and row.action==kind and row.ready and row.minimum>0 and row.certainty=="certain" then
                        site=require("robot/worksite").Observe(h,kind,v,state,row.tool,bill,found)
                        if site and not site.finish then site=nil end
                        if site then tools[site.tool]=site end
                        break
                    end
                end
            end
            if site then
                seen[v]=true
                site.id,site.target,site.prefab,site.action=tostring(v.GUID),t,v.prefab,kind
                site.slots=((s.world.bag.log or 0)>0 or s.full and t.woodShort) and 0 or 1
                local travel=(t.distance or 0)/math.max(1,s.speed)
                local homeward=v:GetPosition():Dist(s.home)/math.max(1,s.speed)
                site.seconds=math.max(t.seconds or 1,site.hits or 1)+travel+homeward
                local pos=v:GetPosition()
                site.group=table.concat({kind,site.tool or "-",site.item and site.item.GUID or "-",site.slots},":")
                site.detour=require("robot/worksite").Detour(h,s,v)
                site.cost=Proposal.Cost(s,kind,site.prefab,site.seconds,pos)+site.detour
                site.continuing=s.resourceSubject==kind.."/"..v.GUID
                if kind~="PICKUP" then site.cost=site.cost+Proposal.Cost(s,"PICKUP","log",1,pos) end
                sites[#sites+1]=site
            end
        end
    end
    -- The stock goal survives a small change in approach cost. A valid
    -- current tree keeps the value of its setup. A vanished, unsafe or
    -- unworkable tree never enters sites and cannot lock the next choice.
    local active
    for _,v in ipairs(sites) do if v.continuing then active=v end end
    if active then
        for _,v in ipairs(sites) do
            if v.action==active.action and v~=active then
                v.switch=math.min(12,active.seconds)
                v.cost=v.cost+v.switch
            end
        end
    end
    sites=require("robot/goap").Frontier(sites)
    -- Other chores do not invalidate this frontier. Exposure and vitals do.
    local needed={["flag:home"]=true,["facility:storage"]=true,["bag:log"]=true,["store:log"]=true}
    for _,info in pairs(tools) do
        if info.from then needed[info.from..":"..info.tool]=true end
        for id in pairs(info.obtain or {}) do
            needed["store:"..id],needed["bag:"..id]=true,true
        end
    end
    for k in pairs(needed) do
        local place,name=k:match("^(%a+):(.+)$")
        if not state.q[k] and (place=="bag" or place=="store" or place=="ground") then
            local _,status=require("robot/world").Count(s.world,place,name,GetTime())
            if status=="unknown" or status=="expired" then state.unknown[k]=status end
        end
    end
    for k in pairs(state.q) do
        if not needed[k] and not k:match("^actor:") then state.q[k],state.expires[k]=nil,nil end
    end
    for k in pairs(state.unknown) do if not needed[k] then state.unknown[k]=nil end end
    state.exposed=true
    local tree=Supply.Tree(goal,state,s.world.reserved,sites,"log",carry and s.homeDistance/math.max(1,s.speed) or 0,packOnly)
    if carry then
        tree.steps["deposit/log"].entity=s.storage.entity
        tree.byID["deposit/log"].entity=s.storage.entity.prefab
        tree.steps["return/log"].point=s.home
    end
    T.Stacks(state,s.world,tree.rules)
    local target,report,plan=Proposal.Solve(h,s,"supply",tree)
    if target then
        for _,id in ipairs(plan.path) do
            if id:match("^work/") then target=tree.steps[id];break end
        end
    end
    return target,report,plan
end
return Supply
