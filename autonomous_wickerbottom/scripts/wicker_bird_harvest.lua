local Spend=require("robot/resource_spend")
local Claims=require("wicker_fauna_claims")
local Birds={}
local feather={crow="feather_crow",puffin="feather_crow",robin="feather_robin",robin_winter="feather_robin_winter",canary="feather_canary"}
local function shortage(h,s,name,n)
    return (s.counts[name] or 0)<math.max(h:reserved(name),h:target(name,n or 0))
end
local function safe(h,v)
    return v:IsValid() and h:available(v) and require("wicker_field_safety").SafeAt(h.actor,v:GetPosition())
end
local function cage(h,s,bird,rows)
    if not shortage(h,s,"bird_egg",2) and not shortage(h,s,"goldnugget",6) then return end
    local first
    for _,v in ipairs(h.nearby or {}) do
        local c=v.components.occupiable
        if v.prefab=="birdcage" and c and not c:IsOccupied() and safe(h,v) and (not bird or c:CanOccupy(bird)) then
            if not rows then return v end
            first=first or v
            rows[#rows+1]=v
        end
    end
    return first
end
local function demand(h,s,site,eggCost)
    local feed=math.max(0,(s.counts.monstermeat or 0)-h:reserved("monstermeat"))
        +math.max(0,(s.counts.cookedmonstermeat or 0)-h:reserved("cookedmonstermeat"))
    if feed>(eggCost or 0) and cage(h,s) then return true end
    if shortage(h,s,"feather_canary") and TheSim:CountEntities(site.x,0,site.z,TUNING.BIRD_CANARY_LURE_DISTANCE,{"scarecrow"})>0 then return true end
    local robin=TheWorld.state.iswinter and "feather_robin_winter" or "feather_robin"
    local tile=TheWorld.Map:GetTileAtPoint(site:Get())
    local grass=tile==WORLD_TILES.GRASS
    return not grass and shortage(h,s,"feather_crow") or
        (grass or tile==WORLD_TILES.SAVANNA or tile==WORLD_TILES.FOREST) and shortage(h,s,robin)
end
local function ours(h,v)
    return v:IsValid() and v.components.inventoryitem and v.components.inventoryitem:GetGrandOwner()==h.actor
end
local function trapReady(h,v)
    local c=v:IsValid() and v.components.trap
    return c and not v:IsInLimbo() and not v.components.inventoryitem.owner and c.isset and not c.issprung and safe(h,v)
end
function Birds.Points(h)
    local points={}
    for v,kind in pairs(Claims.Items()) do
        if kind=="trap" and trapReady(h,v) then
            local p=v:GetPosition()
            -- Native magical birds glide to a ring 6–12 units from the reader.
            for i=0,3 do
                local a=i*math.pi/2
                points[#points+1]=p+Vector3(8*math.cos(a),0,8*math.sin(a))
            end
        end
    end
    return points
end
function Birds.CanRead(h,s,p,eggCost)
    if s.hounds or s.danger or not Claims.Ready("birds") or TheWorld.state.isnight or not s.home then return false end
    local claims=Claims.Items()
    for v,k in pairs(claims) do if k=="bird" and ours(h,v) then return false end end
    for v,k in pairs(claims) do
        if k=="trap" and trapReady(h,v) and not v:IsAsleep() and v.components.trap:IsBaited() and v:GetPosition():DistSq(s.home)<=28^2 then
            local d=v:GetDistanceSqToPoint(p)
            if d>=36 and d<=144 and demand(h,s,v:GetPosition(),eggCost) and require("wicker_field_safety").SafeAt(h.actor,p) then
                return h:canReceive("crow") and #TheSim:FindEntities(p.x,0,p.z,15,{"bird"},{"INLIMBO"})==0
            end
        end
    end
    return false
end
local function seed(h,s)
    if (s.counts.seeds or 0)>Spend.Hold(h,"seeds") then return "seeds" end
end
local function plan(v,stage,urgency,why,item)
    return {entity=v,stage=stage,kind="bird_harvest",urgency=urgency,seconds=4,reason=why,item=item}
end
function Birds.Observe(h,s,choices)
    if not s.home or s.hounds or s.danger then return end
    choices=choices or {}
    local armed
    for v,k in pairs(Claims.Items()) do
        if k=="bird" and ours(h,v) and (s.counts[v.prefab] or 0)>h:reserved(v.prefab) then
            local cages={}
            local dest=cage(h,s,v,cages)
            local product=feather[v.prefab]
            if dest then
                for _,box in ipairs(cages) do
                    choices[#choices+1]=plan(box,"cage",78,"put captured bird in the empty home cage",v)
                end
            elseif product and shortage(h,s,product) and h:canReceive(product) then
                choices[#choices+1]=plan(v,"feather",73,"process captured "..v.prefab.." for "..product,product)
            elseif safe(h,h.actor) then choices[#choices+1]=plan(v,"release",51,"release the unneeded captured bird") end
        elseif k=="trap" and v:IsValid() and not v:IsInLimbo() and v:GetPosition():DistSq(s.home)<=28^2 and safe(h,v) then
            armed=true
            local c=v.components.trap
            local loot=c and c:HasLoot() and c.lootprefabs and c.lootprefabs[1]
            if loot and h:canReceive(loot) then
                choices[#choices+1]=plan(v,"check",75,"collect actual catch before trap starvation",loot)
            elseif c and c:AcceptingBait() and trapReady(h,v) then
                local bait=seed(h,s)
                if bait and demand(h,s,v:GetPosition()) then choices[#choices+1]=plan(v,"bait",54,"bait the home bird trap",bait) end
            end
        end
    end
    if not armed and #choices==0 and seed(h,s) and demand(h,s,s.home) and (s.counts.birdtrap or 0)>Spend.Hold(h,"birdtrap") then
        local function consider(v)
            if v.prefab=="birdtrap" and h:available(v) then
                choices[#choices+1]=plan(v,"set",52,"set an available bird trap near home")
            end
        end
        local stock=h:held("birdtrap")
        if stock then consider(stock) else h:eachStock(consider) end
    end
    return choices[1]
end
function Birds.Work(h,s,chosen)
    local v,stage,name=chosen.entity,chosen.stage,chosen.item
    local function valid()
        local live={home=s.home,hounds=s.hounds,danger=s.danger,counts=h:counts()}
        local rows={}
        Birds.Observe(h,live,rows)
        for _,current in ipairs(rows) do
            if current.entity==v and current.stage==stage and current.item==name then return true end
        end
        return false
    end
    if not valid() then return false end
    local owner=TheWorld.components.wicker_survivor
    if stage=="check" then
        local inv=h.actor.components.inventory
        local before={}
        for _,item in ipairs(inv:FindItems(function(x)return x.prefab==name end)) do before[item]=true end
        return h:action(v,ACTIONS.CHECKTRAP,nil,valid,function()
            for _,item in ipairs(inv:FindItems(function(x)return x.prefab==name end)) do
                if not before[item] then
                    if item.components.occupier then Claims.Mark(owner,item,"bird") end
                    return true
                end
            end
            return false
        end,"CHECK_OWN_BIRD_TRAP")
    elseif stage=="cage" then
        return h:action(v,ACTIONS.STORE,name,valid,function()
            local bird=v:IsValid() and v.components.occupiable and v.components.occupiable:GetOccupant()
            if bird==name then Claims.Items()[name]=nil;return true end
            return false
        end,"HOUSE_CAPTURED_BIRD")
    elseif stage=="feather" then
        return Birds.Process(h,v,valid,name,"PROCESS_CAPTURED_BIRD")
    elseif stage=="bait" then
        local item=h:held(name)
        if not item then return h:fetch(name,1,valid) end
        return h:action(v,ACTIONS.BAIT,item,valid,function()return v:IsValid() and v.components.trap:IsBaited() end,"BAIT_OWN_BIRD_TRAP")
    elseif stage=="set" and not ours(h,v) then
        return h:fetch("birdtrap",1,valid,function(x)return x==v end)
    end
    local p=h.actor:GetPosition()
    if stage=="set" and p:DistSq(s.home)>20^2 then return h:homeward(s.home) end
    if not require("wicker_field_safety").SafeAt(h.actor,p) then return false end
    return h:point(p,v,ACTIONS.DROP,valid,function()
        if stage=="set" and v:IsValid() and not v.components.inventoryitem.owner and v.components.trap.isset then
            Claims.Mark(owner,v,"trap");return true
        end
        return stage=="release" and not ours(h,v)
    end,stage=="set" and "SET_HOME_BIRD_TRAP" or "RELEASE_CAPTURED_BIRD")
end
-- The original MURDER rolls the loot. One input consumed is not proof that
-- the desired feather (or a meat product) was received.
function Birds.Process(h,v,valid,product,label)
    -- Homeostasis tracks naughtiness. Near the Krampus threshold, killing a
    -- caged bird for feathers is optional and waits for the count to decay.
    local brain=TheWorld.components.wicker_survivor and TheWorld.components.wicker_survivor.robotBrain
    if brain and brain.drives and brain.drives.noOptionalKills then return false end
    local a=h.findAction(h.actor.components.playeractionpicker:GetInventoryActions(v,true),ACTIONS.MURDER)
        or h.findAction(h.actor.components.playeractionpicker:GetInventoryActions(v,false),ACTIONS.MURDER)
    if not a then return false end
    local inv=h.actor.components.inventory
    local _,before=inv:Has(product,1)
    local native=a.validfn
    a.validfn=function(act)return (not native or native(act)) and ours(h,v) and valid() end
    a.wickerStep=label
    a:AddSuccessAction(function()
        local _,after=inv:Has(product,1)
        a.wickerEffect=after>before
        if not a.wickerEffect and not v:IsValid() then a.wickerMissingEffect="native loot roll did not yield "..product end
        if not v:IsValid() then Claims.Items()[v]=nil end
    end)
    h.submit(a)
    return true
end
return Birds
