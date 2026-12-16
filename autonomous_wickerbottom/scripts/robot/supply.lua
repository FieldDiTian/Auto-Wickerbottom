-- Plan one deliverable unit, then recompute the outstanding quantity. A
-- predicted ground drop cannot be picked up until it is actually observed.
local Rule=require("robot/rule")
local T=require("robot/transition")
local HTN=require("robot/htn")
local K=require("robot/knowledge")
local Supply={}

function Supply.Tree(origin,state,claims,sites,product,returnSeconds)
    local bag,store="bag:"..product,"store:"..product
    local tree=HTN.New(origin,state,{[store]=(state.q[store] or 0)+1},claims)
    local prepared={}
    state.q["flag:one_source"]=1
    for _,site in ipairs(sites) do
        local order=site.target
        local tag=site.id
        local source="flag:one_source"
        local seconds=site.seconds
        if site.action=="PICKUP" then
            tree:Add(Rule.New("take/"..tag,product,"PICKUP",{consume={[source]=1},
                produce={[bag]=1},seconds=seconds,slots=site.slots}),order)
        else
            local tool="tool:"..site.tool
            if not prepared[tool] then
                prepared[tool]=true
                if site.held then state.q[tool]=site.uses or 1
                elseif site.obtain then
                    local ingredients={}
                    for id,n in pairs(site.obtain) do
                        ingredients["bag:"..id]=n
                        tree:Acquire(id,n,order)
                    end
                    tree:Add(Rule.New("build/"..site.tool,site.tool,"BUILD",{seconds=3,
                        consume=ingredients,produce={[tool]=1}}),order)
                elseif site.from then
                    local stock=site.from..":"..site.tool
                    tree:Add(Rule.New("get/"..site.tool,site.tool,site.from=="ground" and "PICKUP" or "FETCH",
                        {seconds=2,consume={[stock]=1},produce={[tool]=site.uses or 1}}),order)
                else tree.unknown[tool]=true end
            end
            local drop="ground:"..tag.."/"..product
            tree:Add(Rule.New("work/"..tag,site.prefab,site.action,{seconds=seconds,
                consume={[source]=1,[tool]=1},produce={[drop]=1},
                verify="work finished, inspect actual loot"}),order)
            tree:Add(Rule.New("loot/"..tag,product,"PICKUP",{seconds=1,consume={[drop]=1},
                produce={[bag]=1},slots=site.slots}),order)
        end
    end
    tree:Add(Rule.New("return/"..product,product,"WALKTO",{seconds=returnSeconds or 1,once="flag:home",
        requires={[bag]=1},produce={["flag:home"]=1}}),{kind="return"})
    tree:Add(Rule.New("deposit/"..product,product,"RUMMAGE",{seconds=1,
        consume={[bag]=1},requires={["flag:home"]=1},reuse={["facility:storage"]=1},
        produce={[store]=1},verify="pack loss and matching storage increase"}),{kind="deposit"})
    return tree
end

local function toolInfo(h,kind,v,state)
    local knowledge=require("wicker_knowledge")
    local name=kind=="DIG" and "shovel" or "axe"
    local item,held,ground=knowledge.FindTool(h,ACTIONS[kind],v)
    if item then
        local uses=item.components.finiteuses
        if ground then state.q["ground:"..item.prefab]=1 end
        return {tool=item.prefab,held=held or item==h.actor.components.inventory:GetEquippedItem(EQUIPSLOTS.HANDS),
            from=ground and "ground" or "store",uses=uses and math.max(1,uses:GetUses()) or 1}
    end
    local step=knowledge.Plan(h,name)
    if not step or not step.recipe then return end
    local ingredients={}
    for _,i in ipairs(step.recipe.ingredients) do
        ingredients[i.type]=math.max(1,RoundBiasedUp(i.amount*h.actor.components.builder.ingredientmod))
    end
    return {tool=name,obtain=ingredients}
end

function Supply.Wood(h,s,options,goal)
    local state=T.FromWorld(s.world,s)
    -- Only surplus actually offered by storage is a deliverable stack.
    local carry=s.storage and s.storage.item and s.storage.item.prefab=="log"
    state.q["bag:log"]=carry and s.storage.count or 0
    if s.homeDistance<=4 then state.q["flag:home"]=1 end
    for _,v in ipairs(h.stores or {}) do
        local c=v:IsValid() and v.components.container
        if c and h:available(v) and not c:IsOpenedByOthers(h.actor) and not v:HasTag("fridge") and v.prefab~="saltbox" then
            if not c:IsFull() or c:Has("log",1) then state.q["facility:storage"]=1;break end
        end
    end
    local sites,tools={},{}
    for _,t in ipairs(options) do
        local v=t.entity
        if t.item=="log" and v and v:IsValid() and not v:IsInLimbo() and h:available(v) then
            local kind=t.kind=="pickup" and "PICKUP" or t.kind
            local site
            if kind=="PICKUP" then
                if v.prefab=="log" and not v.components.inventoryitem.owner then site={} end
            elseif kind=="CHOP" or kind=="DIG" then
                for _,row in ipairs(K.Observe(v)) do
                    if row.product=="log" and row.action==kind and row.ready and row.minimum>0 and row.certainty=="certain" then
                        tools[kind]=tools[kind] or toolInfo(h,kind,v,state)
                        if tools[kind] then
                            site={}
                            for k,x in pairs(tools[kind]) do site[k]=x end
                        end
                        break
                    end
                end
            end
            if site then
                site.id,site.target,site.prefab,site.action=tostring(v.GUID),t,v.prefab,kind
                site.slots=(s.world.bag.log or 0)>0 and 0 or 1
                site.seconds=(t.seconds or 1)+(t.distance or 0)/math.max(1,s.speed)
                sites[#sites+1]=site
            end
        end
    end
    -- Ignore unrelated kitchen timers and vitals when resuming this
    -- search. Real shelf/pack counts and the tool bill remain in the key.
    local needed={["flag:home"]=true,["facility:storage"]=true,["bag:log"]=true,["store:log"]=true}
    for _,info in pairs(tools) do
        if info.from then needed[info.from..":"..info.tool]=true end
        for id in pairs(info.obtain or {}) do
            needed["store:"..id],needed["bag:"..id]=true,true
        end
    end
    for k in pairs(state.q) do if not needed[k] then state.q[k]=nil end end
    state.expires,state.untilDark,state.night={},nil,nil
    local tree=Supply.Tree(goal,state,s.world.reserved,sites,"log",s.homeDistance/math.max(1,s.speed))
    return require("robot/proposal").Solve(h,s,"supply",tree)
end
return Supply
