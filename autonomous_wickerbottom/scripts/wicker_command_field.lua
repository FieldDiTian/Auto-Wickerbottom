local Books=require("wicker_books")
local Farm=require("wicker_farm")
local Moisture=require("wicker_field_moisture")
local Dark=require("wicker_dark")
local Forage=require("wicker_field_safety")
local Area=require("wicker_command_area")
local Field={}
local specificSeeds={}
for _,def in pairs(require("prefabs/farm_plant_defs").PLANT_DEFS) do
    if not def.is_randomseed then specificSeeds[def.seed]=true end
end

function Field.IsSeed(item)
    return item and specificSeeds[item.prefab]==true and item.components.farmplantable~=nil
end
function Field.IsBook(prefab) return Books.Rules[prefab]~=nil end

local function canStand(h,p)
    return TheWorld.Map:IsPassableAtPoint(p:Get()) and Forage.SafeAt(h.actor,p)
end

local function light(h,p)
    local ok,lamp=Dark.WorkAccess(h.actor,nil,p)
    if ok then return end
    if lamp then return require("wicker_light_control").Equip(h,lamp,nil,p,nil,"EQUIP_QUILL_LIGHT") end
    return false,"waiting for a lit route to the marked area"
end

Field.TillPoint=Farm.TillPoint

local function isFarmSeed(item)
    return item.components.farmplantable~=nil and item:HasTag("deployedfarmplant")
        and not item.components.inventoryitem.islockedinslot
end

-- Seed kinds for the marked plot: whatever she carries first (most first),
-- then home stock, best crop for the season first.
local function seedKinds(h)
    local carried,order={},{}
    h:eachStock(function(v,own)
        if own and isFarmSeed(v) then
            carried[v.prefab]=(carried[v.prefab] or 0)+(v.components.stackable and v.components.stackable:StackSize() or 1)
        end
    end)
    for name in pairs(carried) do order[#order+1]=name end
    table.sort(order,function(a,b) return carried[a]>carried[b] or carried[a]==carried[b] and a<b end)
    local stock=h:counts()
    for _,choice in ipairs(Farm.SeedChoices(h,stock)) do
        local name=choice.def.seed
        if not carried[name] then order[#order+1]=name end
    end
    return order,carried,stock
end

-- When the plot is done, leftover seeds go back to the ice box.
local function returnSeeds(h)
    local Storage=require("wicker_inventory")
    local inv=h.actor.components.inventory
    for _,src in ipairs({inv,inv:GetOverflowContainer()}) do
        for slot=1,src:GetNumSlots() do
            local item=src:GetItemInSlot(slot)
            if item and isFarmSeed(item) then
                local n=item.components.stackable and item.components.stackable:StackSize() or 1
                local store=Storage.Destination(h,item,n,"icebox") or Storage.Destination(h,item,n)
                if store then
                    return h:atContainer(store,function()
                        return src:GetItemInSlot(slot)==item and Storage.Put(h,src,slot,item,store,n)>0
                    end,nil,"RETURN_SEEDS")
                end
            end
        end
    end
end

local function plant(h,s,order,center)
    local radius=Area.Radius("plant")
    local safe=function(p) return canStand(h,p) end
    local kinds,carried,stock=seedKinds(h)
    local site,name,waiting,full
    local options,wanted=s.world and {},{}
    for rank,kind in ipairs(kinds) do
        local first=options and #options+1
        local candidate,hasWork,isFull=Farm.OrderSlot(h,s.home,center,radius,kind,safe,options)
        if options then
            wanted[kind]=math.min(9,(stock[kind] or 0)-h:reserved(kind))
            for i=first,#options do
                options[i].preference=(carried[kind] and 0 or 60)+rank-1
            end
        elseif candidate then site,name=candidate,kind;break end
        waiting=waiting or hasWork
        full=full or isFull
    end
    if options and #options>0 then
        local step,status=require("robot/field").Plant(h,s,order,options,wanted)
        if not step then return status=="budget" and "continue" or false,"rechecking seed and plot" end
        site,name=step.site,step.site.name
        if step.kind=="fetch" then
            return h:fetch(name,step.total,function() return Farm.OrderSlotReady(site,name) end)
        end
    end
    if not site then
        if waiting then return false,"waiting for safe access to the remaining planting sites","home_access" end
        -- A blocked spot may clear; only a full plot or no seed at all ends the order.
        if #kinds>0 and not full then return false,"no open spot for the seeds in stock yet" end
        if full and not order.plotFull then
            local walking,reason=Field.VisitForInspection(h,center,radius)
            if walking~=nil then return walking,reason end
            order.plotFull=true -- seen full up close; no need to walk back after the ice box
        end
        if returnSeeds(h) then return true end
        local sown=order.sown or 0
        if full then return "done",string.format("标记田地已种满，种下 %d 颗 / Marked plot full, %d planted",sown,sown) end
        return "done",string.format("没有种子了，种下 %d 颗 / Out of seeds, %d planted",sown,sown),"skipped"
    end
    if site.clear then
        local lighting,reason=light(h,site.point)
        if lighting~=nil then return lighting,reason end
        return Farm.ClearSite(h,site.point,function() return safe(site.point) end,center,radius)
    end
    if not carried[name] then
        -- Bring enough of this kind from home for the rest of the plot.
        local want=math.min(9,(stock[name] or 0)-h:reserved(name))
        return h:fetch(name,want,function() return Farm.OrderSlotReady(site,name) end)
    end
    local seed=h:held(name)
    local function supplied()
        return seed and seed:IsValid() and not seed.components.inventoryitem.islockedinslot
            and seed.components.inventoryitem:GetGrandOwner()==h.actor
    end
    local p=site.point
    local function needed()
        return supplied() and Farm.OrderSlotReady(site,name) and canStand(h,p)
    end
    if not needed() then return false,"planting site is occupied or unsafe" end
    local lighting,reason=light(h,p)
    if lighting~=nil then return lighting,reason end
    if site.hole then
        return h:action(site.hole,ACTIONS.PLANTSOIL,seed,needed,function()
            if not Farm.OrderSown(h,p,name) then return false end
            order.sown=(order.sown or 0)+1
            return true
        end,"PLANT_ORDER_SEED")
    end
    return Field.TillPoint(h,p,needed,"TILL_QUILL_PLOT")
end

local exclude={"INLIMBO","FX","NOCLICK","fire","burnt","weed","farm_plant_killjoy","rotten","outofreach"}
local farmTags={"farm_plant"}
local harvestTags={"pickable","harvestable"}
local watchHarvest=require("wicker_crop_pick")

local function looseHarvest(h,s,order,center,cropDistanceSq)
    local best,dist,blocked
    for _,v in ipairs(TheSim:FindEntities(center.x,0,center.z,Area.Radius("harvest")+6,{"wicker_harvest_drop"},{"INLIMBO","FX"})) do
        local claim=v.components.wicker_harvest_drop
        if claim and claim.order==order.id and not v.components.inventoryitem.owner then
            blocked=true
            local d=h.actor:GetDistanceSqToInst(v)
            if (not cropDistanceSq or d<=cropDistanceSq) and (not best or d<dist) and h:available(v)
                and h.actor.components.inventory:CanAcceptCount(v,1)>0 and canStand(h,v:GetPosition()) then best,dist=v,d end
        end
    end
    if best then
        local lighting,reason=light(h,best:GetPosition())
        if lighting~=nil then return lighting,reason end
        return h:pickup(best,function()
            local claim=best.components.wicker_harvest_drop
            return claim and claim.order==order.id and canStand(h,best:GetPosition())
        end,nil,"COLLECT_MARKED_HARVEST")
    end
    if blocked and not cropDistanceSq then
        if s.home and h:deposit() then return true end
        return false,"waiting for room or safe access to harvested produce"
    end
end

local function harvestable(v)
    local c=v.components
    if v.prefab=="mushroom_farm" and c.harvestable and c.harvestable:CanBeHarvested() then
        return c.harvestable.product,ACTIONS.HARVEST
    end
    local p=c.pickable
    if not p or not p.caninteractwith or p.stuck or not p:CanBePicked() then return end
    if v.plant_def then
        return v.is_oversized and v.plant_def.product_oversized or v.plant_def.product,ACTIONS.PICK
    end
    -- Pick renewable cultivated plants, leaving traps, structures, critters,
    -- decorative flowers and unrelated items in the selected circle alone.
    if not c.health and not c.combat and not v:HasTag("thorny") and (v:HasTag("silviculture") or
        v:HasTag("plant") and (p.useexternaltimer or (p.baseregentime or 0)>0) or v:HasTag("kelp") or
        v:HasTag("oceanvine") or v.prefab=="rock_avocado_bush" or v.prefab=="bananabush" or v.prefab=="monkeytail") then
        return p.product,ACTIONS.PICK
    end
end

local function visitForInspection(h,center,radius)
    if h.actor:GetPosition():DistSq(center)<=radius^2 then return end
    local p=center
    if not canStand(h,p) then
        p=nil
        for i=0,7 do
            local a=i*math.pi/4
            local q=center+Vector3(math.cos(a)*4,0,math.sin(a)*4)
            if canStand(h,q) then p=q;break end
        end
    end
    if not p then return false,"no safe observation point in the marked area" end
    local lighting,reason=light(h,p)
    if lighting~=nil then return lighting,reason end
    local walk=BufferedAction(h.actor,nil,ACTIONS.WALKTO,nil,p)
    walk.wickerStep="VISIT_MARKED_FIELD"
    walk.validfn=function() return canStand(h,p) and Dark.WorkAccess(h.actor,nil,p) end
    h.submit(walk)
    return true
end

local function workArea(h,s,order,center)
    local kind=order.kind
    local radius=Area.Radius(kind)
    if kind=="harvest" then
        order.waitingForRipeness=nil
        watchHarvest(h)
        local giants=require("wicker_giant_harvest")
        local hearth=TheWorld.components.wicker_hearth
        giants.ClaimMarked(hearth,order.id,center,radius)
        if giants.Pending(hearth,order.id) then
            local rows=s.world and {}
            local plan=giants.Observe(h,center,s.counts,nil,function(_,item) h:needRoom(item) end,nil,nil,order.id,rows)
            if plan and rows then
                local status
                plan,status=require("robot/field").Select(h,s,rows,order)
                if status=="budget" then return "continue" end
            end
            if plan then
                local lighting,why=light(h,plan.tile)
                if lighting~=nil then return lighting,why end
                if giants.Work(h,center,plan,function(v) return canStand(h,v:GetPosition()) and Dark.WorkAccess(h.actor,v) end) then return true end
            end
            if s.home and h:deposit() then return true end
            return false,"等候锤子、空位或通路 / Waiting to finish the giant crop"
        end
    end
    local map=TheWorld.Map
    if kind=="water" and TheWorld.state.iswinter and not Farm.CanWater(h) then
        return "done","家附近没有可用温泉，冬季跳过浇水 / Skipping winter watering without a usable hot spring near home","skipped"
    end
    if kind=="water" and not TheWorld.components.farming_manager then return false,"waiting for field moisture observations" end
    local group=require("wicker_crop_group")
    -- Ripe crops follow the same rule as her own harvest: each waits only
    -- for neighbours ripening within the group window. The order itself
    -- waits only while a crop in the area ripens soon.
    local waitingForCrops=kind=="harvest" and group.WaitAt(center,radius)
    local readiness={}
    local function pending(v,sampledTiles,recheck)
        if not v:IsValid() or v:HasOneOfTags(unpack(exclude)) or center:DistSq(v:GetPosition())>radius^2 then return end
        if kind=="harvest" then
            if v.plant_def and v:HasTag("pickable") and not group.Ready(v,not recheck and readiness or nil) then
                waitingForCrops=true
                return
            end
            return harvestable(v)
        end
        if not v.plant_def or not v:HasTag("farm_plant") or v:HasTag("pickable") then return end
        if kind=="tend" then return v:HasTag("tendable_farmplant") end
        local pos=v:GetPosition()
        if not sampledTiles then return Moisture.Needs(pos) end
        local tx,tz=map:GetTileCoordsAtPoint(pos:Get())
        local key=tx..","..tz
        local sample=sampledTiles[key]
        if not sample then
            sample={Moisture.Needs(pos)}
            sampledTiles[key]=sample
        end
        return sample[1],sample[2]
    end
    local v,dist,hasWork,full,waitingForRain
    local choices={}
    local sampledTiles=kind=="water" and {}
    for _,candidate in ipairs(TheSim:FindEntities(center.x,0,center.z,radius,nil,exclude,
        kind=="harvest" and harvestTags or farmTags)) do
        local needed,raining=pending(candidate,sampledTiles)
        waitingForRain=waitingForRain or kind=="water" and raining
        if needed then
            hasWork=true
            local room=kind~="harvest" or candidate.is_oversized or h:canReceive(needed)
            full=full or not room
            local d=h.actor:GetDistanceSqToInst(candidate)
            if room and h:available(candidate) and canStand(h,candidate:GetPosition()) then
                local native=kind=="harvest" and select(2,harvestable(candidate))
                choices[#choices+1]={entity=candidate,distance=math.sqrt(d),action=kind,native=native and native.id}
                if not v or d<dist or d==dist and candidate.GUID<v.GUID then v,dist=candidate,d end
            end
        end
    end
    if v and s.world then
        local chosen,status=require("robot/field").Select(h,s,choices,order)
        if not chosen then return status=="budget" and "continue" or false,"rechecking marked crops" end
        v,dist=chosen.entity,chosen.distance^2
    end
    if kind=="harvest" then
        local handled,reason=looseHarvest(h,s,order,center,dist)
        if handled~=nil then return handled,reason end
    end
    if not v then
        if not hasWork then
            local travel,reason=visitForInspection(h,center,radius)
            if travel~=nil then return travel,reason end
            if waitingForCrops then
                order.waitingForRipeness=true
                return false,"等待整片作物成熟 / Waiting for the crop group to ripen"
            end
            if waitingForRain then return false,"waiting for rain to water the marked field" end
            return "done","已检查标记区域，没有剩余目标 / Checked the area, no remaining "..kind.." work","skipped"
        end
        if full and s.home and h:deposit() then return true end
        if full then return false,"no room for the crop harvest" end
        return false,"waiting for safe access to the crops","home_access"
    end
    local pos=v:GetPosition()
    local function needed() return pending(v,nil,true) and canStand(h,v:GetPosition()) end
    if kind=="water" then
        local x,z=map:GetTileCoordsAtPoint(pos:Get())
        return Farm.Work(h,s.home,{action="water",tile=Vector3(map:GetTileCenterPoint(x,z)),entity=v,orderNeeded=needed})
    end
    local lighting,reason=light(h,pos)
    if lighting~=nil then return lighting,reason end
    if kind=="tend" then
        return h:action(v,ACTIONS.INTERACT_WITH,nil,needed,function() return Farm.Tended(h,v) end,"TEND_MARKED_CROP")
    end
    local product,act=harvestable(v)
    local giant=v.is_oversized and v.plant_def
    local amount=act==ACTIONS.HARVEST and v.components.harvestable.produce
    return h:action(v,act,nil,function()
        return needed() and not require("wicker_giant_harvest").Pending(TheWorld.components.wicker_hearth,order.id)
            and (giant or h:canReceive(product))
    end,function(a)
        if act==ACTIONS.PICK then
            if not a.wickerPicked then return false end
            for _,drop in ipairs(a.wickerDropped or {}) do
                if giant then require("wicker_giant_harvest").CommandPicked(h,giant,drop,order.id) end
                local c=drop:IsValid() and drop.components
                if c and c.inventoryitem and not c.inventoryitem.owner and not drop:HasTag("heavy")
                    and (drop.prefab==product or Field.IsSeed(drop))
                    and (not c.stackable or c.stackable:StackSize()==1) then
                    if not c.wicker_harvest_drop then drop:AddComponent("wicker_harvest_drop") end
                    c.wicker_harvest_drop.order=order.id
                end
            end
            return true
        end
        return v:IsValid() and v.components.harvestable.produce<amount
    end,"HARVEST_MARKED_CROP")
end

function Field.Work(h,s,order)
    if s.danger or s.retreat or s.raid then return false,"waiting for danger to pass" end
    if order.kind=="read" then return Books.Order(h,s,order) end
    local center=order.x and order.z and Vector3(order.x,0,order.z)
    if order.kind=="plant" then return plant(h,s,order,center) end
    if not center then return false,"no marked field position" end
    return workArea(h,s,order,center)
end
Field.LightAt=light
Field.VisitForInspection=visitForInspection
return Field
