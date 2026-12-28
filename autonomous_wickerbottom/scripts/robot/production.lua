-- Project the actual next observable change of a production task. A cast
-- does not create a fish, a lit tree does not create charcoal, and a mining
-- hit does not create stock. New drops enter only through the next census.
local HTN=require("robot/htn")
local Rule=require("robot/rule")
local T=require("robot/transition")
local Work=require("robot/worksite")
local Proposal=require("robot/proposal")
local Production={}
local verbs={bird_harvest={cage="STORE",check="CHECKTRAP",release="DROP",set="DROP",feather="MURDER",bait="BAIT"},
    stone_fruit={pick="PICK",pickup="PICKUP",salt="RUMMAGE",move_raw="RUMMAGE",fetch="FETCH",
        take="PICKUP",drop="DROP",mine="MINE",store="RUMMAGE"},
    crystal_ice={chill="RUMMAGE",pickup="PICKUP",mine="MINE"},
    light_fuel={pick="PICK",pickup="PICKUP",catch="NET",visit="WALKTO",chill="RUMMAGE"},
    shore_fishing={cast="OCEAN_FISHING_CAST",equip="OCEAN_FISHING_CAST",process="MURDER",pickup="PICKUP"},
    pig_village={prepare="OBSERVE",depart="WALKTO",outbound="WALKTO",collect="PICKUP",unload="RUMMAGE"},
    pasture={pickup="PICKUP",travel="WALKTO",returning="WALKTO"}}
local simple={resume_drop="WALKTO",pick="PICK",pickup="PICKUP",store="RUMMAGE",light="LIGHT",pig_meat="GIVE",pig_bait="DROP",
    pack_pig_bait="FETCH",lead_pig="WALKTO",wait_pig="WAIT",withdraw="WALKTO",honey="HARVEST",
    drying_rack="RUMMAGE",werepig_loot="PICKUP",werepig_hunt="ATTACK"}
local function option(h,s,tree,c)
    local p=c.target
    local v,kind=p.entity,p.kind or p.action
    if v and not v:IsValid() then return end
    local verb=verbs[kind] and verbs[kind][p.stage or p.method] or simple[kind] or kind
    local id=c.id
    local state=tree.state
    local q=state.q
    local edges,need,use={},{},{}
    local function prepend(name,action,seconds,consume,produce,point,verify,slots)
        local key="prep/"..id.."/"..(#edges+1)
        edges[#edges+1]={rule=Rule.New(key,name,action,{seconds=seconds,consume=consume,
            produce=produce,verify=verify,slots=slots}),step={point=point,job=p}}
    end
    local function obtain(name,source,craft)
        local item="tool:input/"..id
        if source or craft then
            local location="source:"..id
            q[location]=1
            prepend(name,craft and "BUILD" or "FETCH",craft and 4 or 2,{[location]=1},{[item]=1},
                source and source:GetPosition(),"reserved item actually in pack",1)
        else q[item]=1 end
        return item
    end
    local function equip(name,item)
        local equipped="tool:worn/"..id
        prepend(name,"EQUIP",1,{[item]=1},{[equipped]=1},nil,"selected item equipped")
        need[equipped]=1
    end
    local function ingredient(name)
        if h:held(name) then use["bag:"..name]=1
        elseif (q["store:"..name] or 0)>0 then
            prepend(name,"FETCH",2,{["store:"..name]=1},{["bag:"..name]=1},nil,"item withdrawn",1)
            use["bag:"..name]=1
        else use[obtain(name,nil,true)]=1 end
    end
    if kind=="fish" then
        local rod=h:held("fishingrod")
        local pole=rod and obtain("fishingrod")
        if not pole then
            pole="bag:fishingrod"
            if (q["store:fishingrod"] or 0)>0 then
                prepend("fishingrod","FETCH",2,{["store:fishingrod"]=1},{[pole]=1},nil,"rod in pack",1)
            else
                if not require("wicker_knowledge").Plan(h,"fishingrod") then return end
                pole=obtain("fishingrod",nil,true)
            end
        end
        if p.point and h.actor:GetPosition():DistSq(p.point)>9 then
            local bank="site:pond/"..id
            prepend("bank","WALKTO",h.actor:GetPosition():Dist(p.point)/math.max(1,s.speed),
                nil,{[bank]=1},p.point,"reached casting position")
            need[bank]=1
        end
        if not rod or not rod.components.equippable:IsEquipped() then equip("fishingrod",pole)
        else need[pole]=1 end
        verb="FISH"
    elseif p.pickSide and h.actor:GetPosition():DistSq(p.pickSide)>.36 then
        local point="site:approach/"..id
        prepend("approach","WALKTO",h.actor:GetPosition():Dist(p.pickSide)/math.max(1,s.speed),
            nil,{[point]=1},p.pickSide,"accessible picking position")
        need[point]=1
    elseif kind=="explore" then verb="WALKTO"
    elseif kind=="water_tree" then
        verb=p.item=="fig" and "PICK" or "ADVANCE_TREE_GROWTH"
        if verb~="PICK" then ingredient(p.item) end
    elseif kind=="drying_rack" then
        if not p.source or not p.source:IsValid() then return end
        if p.stage~="collect" then
            use[obtain(p.item,p.stage=="fetch" and p.source.components.inventoryitem.owner or nil)]=1
        end
    elseif kind=="honey" and p.stage~="harvest" then
        if not p.hat or not p.hat:IsValid() then return end
        equip("beehat",obtain("beehat",p.stage=="fetch" and p.hat.components.inventoryitem.owner or nil))
    elseif kind=="light" then ingredient("torch")
    elseif kind=="light_fuel" and p.gear then
        equip(p.gear.prefab,obtain(p.gear.prefab))
    elseif kind=="shore_fishing" and p.point and (p.stage=="cast" or p.stage=="equip") then
        if not p.targetFish or not p.targetFish:IsValid() then return end
        if p.stage=="equip" then equip(v.prefab,obtain(v.prefab)) end
        if h.actor:GetPosition():DistSq(p.point)>1 then
            local at="site:shore/"..id
            prepend("shore","WALKTO",h.actor:GetPosition():Dist(p.point)/math.max(1,s.speed),nil,{[at]=1},
                p.point,"reachable shore and visible fish")
            need[at]=1
        end
    elseif kind=="bird_harvest" and p.stage=="bait" then ingredient("seeds")
    elseif kind=="bird_harvest" and p.stage=="set" and not h:held(v.prefab) then
        use[obtain(v.prefab,v.components.inventoryitem.owner)]=1
    elseif kind=="pig_meat" or kind=="pig_bait" then ingredient(p.item) end
    if (verb=="CHOP" or verb=="DIG" or verb=="MINE" or verb=="NET") and p.item~="log" then
        if not v or not v.components.workable then return end
        local info=Work.Observe(h,verb,v,state,verb=="NET" and "bugnet" or nil)
        if not info then return end
        local tool,equipped=tree:Tool(info,p)
        use[tool],need[equipped]=1,1
    end
    -- Each resource choice competes for one actor. Shared tools and their
    -- prerequisites remain independent producers outside these routes.
    local site="site:job/"..id
    q[site],use[site]=1,1
    local subject=v and v.prefab or kind
    local outcome="flag:production"
    local verify=verb=="FISH" and "line cast, wait for native bite before reeling"
        or verb=="PICKUP" and "new units in pack" or verb=="PICK" and "plant depleted and product received"
        or use["bag:torch"] and "tree burning, rescan later" or p.reason
    edges[#edges+1]={rule=Rule.New("job/"..id,subject,verb,{consume=use,requires=need,
        seconds=c.seconds,produce={[outcome]=1},penalty=c.penalty,verify=verify}),step=p}
    tree:Route(id,edges,c.origin)
end

function Production.Select(h,s,goal,choices,method)
    local state=T.FromWorld(s.world,s)
    local tree=HTN.New(goal,state,{["flag:production"]=1},s.world.reserved)
    for _,c in ipairs(choices) do option(h,s,tree,c) end
    T.Restrict(state,tree.rules,tree.goal)
    T.Stacks(state,s.world,tree.rules)
    local first,report,plan=Proposal.Solve(h,s,method or "resources",tree)
    if first then return tree.steps[plan.path[#plan.path]],report end
    return nil,report
end
function Production.Gather(h,s,key,rows)
    local choices={}
    for i,p in ipairs(rows) do
        local name=p.kind or p.action
        local id=name.."/"..(p.entity and p.entity.GUID or tostring(p.bearing or i))
        local go=(name=="fish" or p.pickSide) and 0 or (p.distance or 0)
        choices[#choices+1]={target=p,id=id,seconds=(p.eta or 2)+go/math.max(1,s.speed),
            penalty=math.max(0,36-(p.benefit or 0))/math.max(1,s.speed)}
    end
    local row,report=Production.Select(h,s,h.origin or {source="local",reason=key,exit="gathering confirmed"},choices,key)
    if row then h.proposal=report end
    return row,report.status
end
-- Compare live one-action opportunities only inside a goal that is
-- eligible now. A nearer unrequested stack must not hide a requested one.
Production.SITES=24
function Production.Local(h,s)
    if not s.localSites or not s.world then return end
    local function selectSite(field,id,verb)
        local options,top,seen={},-1,{}
        for _,row in ipairs(s.localSites[field]) do
            local v=row.entity
            local rank=row.sitePriority+(row.focus and 10 or 0)
            local origin=rank>=top and v:IsValid() and not seen[v] and s.provenance(s,id,row,field)
            if origin then
                if rank>top then options,top={},rank end
                seen[v]=true
                options[#options+1]={id=verb.."/"..v.GUID,action=verb,entity=v.prefab,origin=origin,
                    seconds=1+row.distance/math.max(1,s.speed),penalty=row.stageLeft and math.min(10,row.stageLeft/10),
                    target=row}
            end
        end
        if #options==0 then s[field],s[field.."Plan"]=nil,nil;return end
        -- 224 twigs under the scythed bushes were each priced a road on every
        -- frame, and the world all but stood still (SV1). The near ones do.
        if #options>Production.SITES then
            table.sort(options,function(a,b)
                local x,y=a.target.focus and 0 or 1,b.target.focus and 0 or 1
                if x~=y then return x<y end
                if a.seconds~=b.seconds then return a.seconds<b.seconds end
                return a.id<b.id
            end)
            for i=#options,Production.SITES+1,-1 do options[i]=nil end
        end
        local row,report=Proposal.Select(h,s,id,options[1].origin,options)
        s[field],s[field.."Plan"]=row,row and report
    end
    selectSite("plant","tend","INTERACT_WITH")
    selectSite("ripe","harvest","PICK")
    selectSite("loot","gather","PICKUP")
    selectSite("litter","tidy_ground","PICKUP")
end
return Production
