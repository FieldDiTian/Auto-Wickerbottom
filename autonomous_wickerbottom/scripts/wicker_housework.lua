local Meals = require("wicker_meals")
local Storage = require("wicker_storage")
local Knowledge = require("wicker_knowledge")
local Resources = require("wicker_resources")
local Farm = require("wicker_farm")
local BookHarvest = require("wicker_book_harvest")
local Giants = require("wicker_giant_harvest")
local Dark = require("wicker_dark")
local Rain = require("wicker_rain")
local Materials = require("wicker_materials")
local plants = require("prefabs/farm_plant_defs").PLANT_DEFS
local House = {}
House.materialSources=Materials.Visible
House.__index = House
local EXCLUDE = {"INLIMBO", "FX", "NOCLICK", "fire", "burnt"}
local GARDEN = { grass=true, depleted_grass=true, sapling=true, sapling_moon=true, monkeytail=true, bananabush=true,
    rock_avocado_bush=true, berrybush=true, berrybush2=true, berrybush_juicy=true }
-- Fruit bushes at home are picked whenever ripe, whatever the stock: the
-- player planted them to be harvested, and a picked bush regrows sooner.
-- Grass, saplings and the rest of the home garden are picked whenever ripe
-- too, as long as home storage can take the product.
local ORCHARD = { bananabush=true, rock_avocado_bush=true, berrybush=true, berrybush2=true, berrybush_juicy=true }
House.Orchard = ORCHARD
local ORCHARD_REACH = 40
local produce={cutgrass=true,twigs=true,cutreeds=true,berries=true,berries_juicy=true,cave_banana=true,rock_avocado_fruit=true}
House.Produce = produce
-- Loose building materials lying around home are tidied into its chests.
local LITTER={cutgrass=true,twigs=true,cutreeds=true,log=true,rocks=true,flint=true}
House.Litter = LITTER
local STOCK = { cutgrass=true, twigs=true, cutreeds=true, berries=true, berries_juicy=true,
    cave_banana=true, rock_avocado_fruit=true, seeds=true, beefalofeed=true, bird_egg=true, goldnugget=true }
for _, plant in pairs(plants) do
    if plant.product then STOCK[plant.product],produce[plant.product]=true,true end
    if plant.seed then STOCK[plant.seed] = true end
end

function House.new(actor, submit, findAction)
    local hearth=TheWorld.components.wicker_hearth
    return setmetatable({actor=actor, submit=submit, findAction=findAction,
        openGate=hearth.openGate,exitPoint=hearth.exitPoint,
        retry=setmetatable({}, {__mode="k"})}, House)
end

local function hands(actor)
    local inv = actor.components.inventory
    local result = {inv}
    if inv:GetOverflowContainer() then table.insert(result,inv:GetOverflowContainer()) end
    return result
end

-- Home stock as per-container tallies (the way the Show Me mod tracks chest
-- contents). Each container's rows (items, units per prefab, ready meals) are
-- rebuilt only after that container reports a change. The game pushes these
-- events on the container itself whoever causes the change (another player,
-- her, a mod, food spoiling): itemget and itemlose for a slot, stacksizechange
-- for a partial stack (forwarded by the item to its owner), onopen/onclose.
-- Decisions read the tallies; freshness, the exact stack and current access
-- are read at the chest when she opens it. Safety nets: a container without
-- events is re-read on every use, a failed transfer at a chest re-reads that
-- chest, and every tally is re-read at least every SAFETY_SECONDS.
local Perception=require("robot/perception")
local SAFETY_SECONDS=10
local TALLY_EVENTS={"itemget","itemlose","stacksizechange","onopen","onclose","onremove","equip","unequip"}
local tallies=setmetatable({},{__mode="k"})
local tallyVersion=0

local function tallyFor(ent)
    local t=tallies[ent]
    if t then return t end
    t={dirty=true}
    tallies[ent]=t
    -- Only a real game entity (engine userdata behind it) is trusted to push
    -- container events; anything else is re-read on every use.
    if ent.ListenForEvent and type(ent.entity)=="userdata" then
        t.evented=true
        local function changed() t.dirty=true; tallyVersion=tallyVersion+1 end
        for _,e in ipairs(TALLY_EVENTS) do ent:ListenForEvent(e,changed) end
    end
    return t
end

-- Mark one container's tally stale (a transfer at the chest did not match).
function House.StockChanged(ent)
    local t=ent and tallies[ent]
    if t then t.dirty=true end
    tallyVersion=tallyVersion+1
end

local function readTally(t,owner,held,actor,now)
    if not t.dirty and t.evented and now>=t.at and now-t.at<SAFETY_SECONDS then return t end
    local list,byPrefab,counts,ready={},{},{},0
    for i=1,owner:GetNumSlots() do
        local item=owner:GetItemInSlot(i)
        if item and not Storage.IsPlayerSupply(item.prefab) then
            local name=item.prefab
            list[#list+1]=item;list[#list+1]=held
            local rows=byPrefab[name]
            if not rows then rows={};byPrefab[name]=rows end
            rows[#rows+1]=item;rows[#rows+1]=held
            local units=item.components.stackable and item.components.stackable:StackSize() or 1
            counts[name]=(counts[name] or 0)+units
            if Meals.IsReady(actor,item) then ready=ready+units end
        end
    end
    t.list,t.byPrefab,t.counts,t.ready,t.at,t.dirty=list,byPrefab,counts,ready,now,false
    return t
end

-- The containers that make up the stock this moment: her pockets, her
-- backpack, and every home store inside the home radius that no one else
-- holds open. Kept until a watched container changes, and at most one second.
local function stockIndex(self)
    local now=GetTime()
    local memo=self._stockMemo
    if memo and memo.version==tallyVersion and memo.stores==self.stores and memo.home==self.materialHome
        and now>=memo.at and now-memo.at<1 and memo.allEvented then return memo end
    local actor=self.actor
    local inv=actor.components.inventory
    local sources,allEvented={},true
    local function add(ent,owner,held)
        local t=readTally(tallyFor(ent),owner,held,actor,now)
        allEvented=allEvented and t.evented
        sources[#sources+1]=t
    end
    add(actor,inv,true)
    local pack=inv:GetOverflowContainer()
    if pack then add(pack.inst or pack,pack,true) end
    for _,store in ipairs(self.stores or {}) do
        local c=Storage.AtHome(self,store,self.materialHome) and store.components.container
        if c and not c:IsOpenedByOthers(actor) then add(store,c,false) end
    end
    local counts={preparedfood=0}
    for _,t in ipairs(sources) do
        for name,n in pairs(t.counts) do counts[name]=(counts[name] or 0)+n end
        counts.preparedfood=counts.preparedfood+t.ready
    end
    memo={version=tallyVersion,at=now,stores=self.stores,home=self.materialHome,sources=sources,counts=counts,allEvented=allEvented}
    self._stockMemo=memo
    return memo
end

function House:eachStock(visit)
    for _,t in ipairs(stockIndex(self).sources) do
        local list=t.list
        for i=1,#list,2 do
            local item=list[i]
            if item:IsValid() then visit(item,list[i+1]) end
        end
    end
end

-- The same stock, one prefab only, without walking every chest slot.
function House:eachStockOf(prefab,visit)
    for _,t in ipairs(stockIndex(self).sources) do
        local rows=t.byPrefab[prefab]
        if rows then
            for i=1,#rows,2 do
                local item=rows[i]
                if item:IsValid() and item.prefab==prefab then visit(item,rows[i+1]) end
            end
        end
    end
end

-- Units of each prefab across the stock, read from the tallies. Callers may
-- change the table they get, so each gets its own copy.
function House:counts()
    local b={}
    for k,v in pairs(stockIndex(self).counts) do b[k]=v end
    return b
end

function House:countStock()
    return self:counts()
end

function House:held(name)
    local inv = self.actor.components.inventory
    for _, item in pairs(inv.equipslots) do
        if item.prefab == name then return item end
    end
    return inv:FindItem(function(item) return item.prefab == name end)
end

function House:reserved(prefab)
    local hearth = TheWorld.components.wicker_hearth
    return hearth and hearth.reserves[prefab] or 0
end

function House:target(prefab, default)
    local hearth = TheWorld.components.wicker_hearth
    return hearth and hearth.targets[prefab] or default
end

function House:available(target)
    return not Storage.IsPlayerSupply(target.prefab) and (self.retry[target] or 0) <= GetTime()
end

function House:failed(target,delay)
    self.retry[target] = GetTime() + (delay or 12)
end

local function keepStockValidity(action,valid)
    if not valid then return end
    local native=action.validfn
    action.validfn=function(a) return (not native or native(a)) and valid(a) end
end

function House:action(target, wanted, item, valid, settled, label)
    -- The Guide worker supplies its marked-area maturity and loot checks.
    -- Autonomous picking uses the connected planting around the crop.
    if wanted==ACTIONS.PICK and target.plant_def and label~="HARVEST_MARKED_CROP" then
        local original=valid
        valid=function()
            return not Giants.Pending(TheWorld.components.wicker_hearth)
                and require("wicker_crop_group").Ready(target) and (not original or original())
        end
    end
    if not self:available(target) or (valid and not valid()) then return false end
    local picker = self.actor.components.playeractionpicker
    local action
    for _, right in ipairs({false, true}) do
        local candidates = item and picker:GetUseItemActions(target, item, right) or picker:GetSceneActions(target, right)
        action = self.findAction(candidates, wanted)
        if action then break end
    end
    if not action then return false end
    keepStockValidity(action,valid)
    action.wickerStep = label
    local name = target.prefab
    action:AddFailAction(function() if not action.wickerCancelled then self:failed(target) end end)
    local function confirm()
        if action.wickerCancelled then return false end
        if settled then
            action.wickerEffect = settled(action) ~= false
            if not action.wickerEffect then return false end
        end
        print("[Wickerbot] HOUSEWORK " .. wanted.id .. " " .. name .. " succeeded")
        return true
    end
    if wanted == ACTIONS.RUMMAGE and settled then
        action.wickerContainerTransfer = confirm
    else
        action:AddSuccessAction(confirm)
    end
    self.submit(action, function() self:failed(target) end)
    return true
end

function House:inventoryAction(item, wanted, valid, label)
    -- She never puts on or uses an amulet herself; only the player may.
    if require("wicker_amulet").Is(item) then return false end
    local function allowed()
        if not item:IsValid() or not self:available(item) or valid and not valid() then return false end
        if wanted==ACTIONS.EQUIP then
            -- Worn-out sewables stay off until mended.
            if require("wicker_worn_out").Is(item) then return false end
            local worn=self.actor.components.inventory:GetEquippedItem(item.components.equippable.equipslot)
            if Dark.NeedsEquippedLight(self.actor,worn,item) and
                not (label=="EQUIP_RAIN_GEAR" and Dark.AtRainRefuge(self.actor)) then return false end
            local machine=TheWorld.components.wicker_survivor.machine
            if not (machine and machine.current and machine.current.tier==5) then
                if Rain.KeepCover(self.actor,worn,item) then return false end
                local head=self.actor.components.inventory:GetEquippedItem(EQUIPSLOTS.HEAD)
                if item.components.tool and worn and (worn.prefab=="umbrella" or worn.prefab=="grass_umbrella")
                    and not (head and head.prefab=="eyebrellahat") and require("wicker_climate").NeedsCover(self,worn) then return false end
            end
        end
        return true
    end
    if not allowed() then return false end
    if wanted==ACTIONS.EQUIP and GetTime then item._wickerEquippedAt=GetTime() end
    local picker = self.actor.components.playeractionpicker
    local action = self.findAction(picker:GetInventoryActions(item, false), wanted)
        or self.findAction(picker:GetInventoryActions(item, true), wanted)
    if not action then return false end
    local stockValid=action.validfn
    action.validfn=function(a) return allowed() and (not stockValid or stockValid(a)) end
    action.wickerStep=label
    self.submit(action, function() self:failed(item) end)
    return true
end

function House:point(pt, item, wanted, valid, settled, label)
    if valid and not valid() then return false end
    local key = string.format("%s:%.2f,%.2f", wanted.id, pt.x, pt.z)
    self.pointRetry = self.pointRetry or {}
    if (self.pointRetry[key] or 0) > GetTime() then return false end
    local picker = self.actor.components.playeractionpicker
    local action = self.findAction(picker:GetPointActions(pt, item, true), wanted)
        or self.findAction(picker:GetPointActions(pt, item, false), wanted)
    if not action then return false end
    keepStockValidity(action,valid)
    local function failed() self.pointRetry[key] = GetTime() + 15 end
    action:AddFailAction(function() if not action.wickerCancelled then failed() end end)
    action.wickerStep = label
    action:AddSuccessAction(function()
        if action.wickerCancelled then return end
        self.pointRetry[key] = nil
        if settled then action.wickerEffect=settled()==true end
    end)
    self.submit(action, failed)
    return true
end

function House:work(target, wanted, toolname, valid, lootOrder)
    local function workable()
        local w = target:IsValid() and target.components.workable
        return w and w:CanBeWorked() and w:GetWorkAction() == wanted
    end
    local function allowed() return workable() and (not valid or valid()) end
    if not self:available(target) or not allowed() then return false end
    local inv=self.actor.components.inventory
    local hand=inv:GetEquippedItem(EQUIPSLOTS.HANDS)
    local tool,held,ground,blocked=Knowledge.FindTool(self,wanted,target)
    if not tool then
        if blocked then self:needRoom(blocked); return false end
        if target.components.workable.tough and not self.actor:HasTag("toughworker") then return false end
        return self:craft(toolname,function()
            if not allowed() then return false end
            local ready,_,_,needsSpace=Knowledge.FindTool(self,wanted,target)
            return not ready and not needsSpace
        end)
    end
    local machine=TheWorld.components.wicker_survivor.machine
    if machine and machine.current and (held or tool==hand) then
        self.workTool={item=tool,target=target,task=machine.current,action=wanted,valid=valid}
    end
    if tool~=hand then
        local function stillChosen() return allowed() and Knowledge.FindTool(self,wanted,target)==tool end
        if ground then return self:pickup(tool,stillChosen,nil,"GET_TOOL") end
        if held then return self:inventoryAction(tool,ACTIONS.EQUIP,stillChosen) end
        local _,already=inv:Has(tool.prefab,1)
        return self:fetch(tool.prefab,already+1,stillChosen,function(v) return v==tool end)
    end
    local picker = self.actor.components.playeractionpicker
    local action = self.findAction(picker:GetEquippedItemActions(target, hand, false), wanted)
        or self.findAction(picker:GetEquippedItemActions(target, hand, true), wanted)
    if not action then return false end
    local work=target.components.workable
    local before=work:GetWorkLeft()
    local woodSite=(wanted==ACTIONS.CHOP and target:HasTag("tree") or wanted==ACTIONS.DIG and target:HasTag("stump")) and target:GetPosition()
    local nativeValid=action.validfn
    action.validfn=function(a)
        if not allowed() or target.components.workable~=work or inv:GetEquippedItem(EQUIPSLOTS.HANDS)~=hand
            or not Knowledge.ToolUsable(self,hand,wanted,target) or nativeValid and not nativeValid(a) then return false end
        before=work:GetWorkLeft()
        return true
    end
    action:AddSuccessAction(function()
        if action.wickerCancelled then return end
        action.wickerWorkFinished=work.lastworker==self.actor and not workable()
        action.wickerEffect=action.wickerWorkFinished or work.lastworker==self.actor and work:GetWorkLeft()<before
        if woodSite and action.wickerWorkFinished then require("wicker_timber").Note(woodSite,6) end
        if not action.wickerEffect and workable() then self:failed(target) end
    end)
    local function failed()
        if allowed() and inv:GetEquippedItem(EQUIPSLOTS.HANDS)==hand and Knowledge.ToolUsable(self,hand,wanted,target) then
            self:failed(target)
        end
    end
    action:AddFailAction(function() if not action.wickerCancelled then failed() end end)
    if lootOrder then require("wicker_landwork_loot").Track(self.actor,action,lootOrder) end
    self.submit(action, failed)
    return true
end

function House:craft(name,neededFor)
    return Knowledge.Craft(self,name,nil,neededFor)
end

function House:walkOut(gate, point, valid)
    if not self:available(gate) or not TheWorld.Map:IsPassableAtPoint(point:Get()) then return false end
    local action=BufferedAction(self.actor,nil,ACTIONS.WALKTO,nil,point)
    action.validfn=function() return gate:IsValid() and (not valid or valid()) end
    self.submit(action,function() self:failed(gate) end)
    return true
end

function House:homeward(home,submit)
    local origin=self.actor:GetPosition()
    local heading=math.atan2(origin.z-home.z,origin.x-home.x)
    for _,offset in ipairs({0,1,-1,2,-2,3,-3,4}) do
        local a=heading+offset*math.pi/4
        local p=Vector3(home.x+3.5*math.cos(a),0,home.z+3.5*math.sin(a))
        local map=TheWorld.Map
        if map:IsPassableAtPoint(p:Get()) and not require("wicker_land_navigation").NearHole(map,p) and not map:IsGroundTargetBlocked(p) then
            local send=submit or self.submit
            send(BufferedAction(self.actor,nil,ACTIONS.WALKTO,nil,p))
            return true
        end
    end
    return false,"no open ground beside the hearth",4
end

-- Opening and closing use the same native container interface as a player.
-- A queued walk may span several ticks, so re-read the inventory when it opens.
function House:atContainer(target, operate, valid, label)
    local actor, container = self.actor, target:IsValid() and target.components.container
    if not container then return false end
    -- The emergency lamp fetch has its own shorter Grue deadline and route.
    local function safeAccess()
        if label=="WITHDRAW_LIGHT" then return true end
        return Dark.WorkAccess(actor,target)
    end
    local home=self.materialHome
    local shared=false
    for _,store in ipairs(self.stores or {}) do
        if store==target then shared=true; break end
    end
    local function stillNeeded()
        return target:IsValid() and target.components.container==container and not container:IsOpenedByOthers(actor)
            and (not shared or Storage.AtHome(self,target,home)) and (not valid or valid())
    end
    if not self:available(target) or not stillNeeded() then return false end
    local safe,lamp=safeAccess()
    if not safe then
        return lamp and self:inventoryAction(lamp,ACTIONS.EQUIP,function()
            if not stillNeeded() then return false end
            local _,needed=safeAccess()
            return needed==lamp
        end,"EQUIP_FOR_DARK_ROUTE") or false
    end
    local function allowed() return stillNeeded() and safeAccess() end
    local function transfer(action)
        if target:IsValid() and container:IsOpenedBy(actor) then
            local moved = allowed() and actor:IsNear(target, 4) and operate(action)
            if not moved then
                print(string.format("[Wickerbot] CONTAINER_IDLE %s step=%s allowed=%s near=%s",target.prefab,tostring(label),
                    tostring(allowed()),tostring(actor:IsNear(target,4))))
                -- What she counted did not hold at the chest: re-read it.
                House.StockChanged(target)
                self:failed(target)
            end
            container:Close(actor)
            return moved == true
        end
        return false
    end
    if container:IsOpenedBy(actor) then
        return transfer()
    end
    return self:action(target, ACTIONS.RUMMAGE, nil, allowed, transfer, label)
end

function House:pickup(item, needed, collected, label)
    if not item:IsValid() or Storage.IsPlayerSupply(item.prefab) or not item.components.inventoryitem then return false end
    if item==self.chillingAtPit and TheWorld.state.issummer and label~="RECOVER_CHILLED_STONE" then return false end
    local fieldPickup=label=="COLLECT_VILLAGE_MANURE" or label=="RECOVER_VILLAGE_BAIT" or label=="COLLECT_WEREPIG_LOOT"
    local inventory, prefab = self.actor.components.inventory, item.prefab
    local function collectable()
        return item:IsValid() and not (item.prefab=="pondfish" and not item.persists) and (fieldPickup or not require("wicker_pig_village").IsFieldStock(item))
            and not Giants.LeaveMixed(TheWorld.components.wicker_hearth,item) and not item.components.inventoryitem.owner
            and not item:IsInLimbo() and TheWorld.Map:IsAboveGroundAtPoint(item.Transform:GetWorldPosition())
            and inventory:CanAcceptCount(item, 1) > 0 and (not needed or needed())
    end
    if not collectable() then
        if not item.components.inventoryitem.owner and inventory:CanAcceptCount(item,1)<=0
            and (fieldPickup or not require("wicker_pig_village").IsFieldStock(item)) and (not needed or needed()) then self:needRoom(item) end
        return false
    end
    local _, before = inventory:Has(prefab, 1)
    return self:action(item, ACTIONS.PICKUP, nil, collectable, function()
        local gained=Storage.PickupGain(inventory,item,before)
        if gained<=0 then
            self:failed(item)
            print("[Wickerbot] PICKUP no inventory gain: " .. prefab)
            return false
        end
        if collected then collected(gained) end
        print(string.format("[Wickerbot] PICKUP %s +%d",prefab,gained))
    end,label)
end

-- also: optional {{prefab=,total=},...} taken from the same store while it
-- is open (the other ingredients of one recipe), so one opening is enough.
function House:fetch(prefab, desiredTotal, valid, eligible, also)
    if Storage.IsPlayerSupply(prefab) then return false end
    local actor = self.actor
    local inventory = actor.components.inventory
    local function shortfall()
        local _, held = inventory:Has(prefab, desiredTotal)
        return desiredTotal - held
    end
    local function needed() return shortfall() > 0 and (not valid or valid()) end
    if not needed() then return false end
    for _, target in ipairs(self.stores) do
        local container = target:IsValid() and target.components.container
        local function source()
            if not target:IsValid() or not container or container:IsOpenedByOthers(actor) then return end
            local chosen, found, freshness
            for slot = 1, container:GetNumSlots() do
                local item = container:GetItemInSlot(slot)
                if item and item.prefab == prefab and (not eligible or eligible(item)) and not self:needRoom(item) then
                    local value = item.components.perishable and item.components.perishable:GetPercent() or 1
                    if not freshness or value < freshness then chosen, found, freshness = slot, item, value end
                end
            end
            return chosen, found
        end
        local function canFetch() return needed() and source() ~= nil end
        if canFetch() and self:atContainer(target, function()
            local slot, item = source()
            if not slot then return false end
            local missing = shortfall()
            local count = inventory:CanAcceptCount(item, missing)
            if count <= 0 then return false end
            container:MoveItemFromCountOfSlot(slot, actor, count, actor)
            local taken = missing - shortfall()
            if taken > 0 then
                print(string.format("[Wickerbot] WITHDRAW %s x%d target_total=%d",prefab,taken,desiredTotal))
                for _,extra in ipairs(also or {}) do
                    for s2=1,container:GetNumSlots() do
                        local _,have=inventory:Has(extra.prefab,extra.total)
                        local want=extra.total-have
                        if want<=0 then break end
                        local v=container:GetItemInSlot(s2)
                        if v and v.prefab==extra.prefab and (not eligible or eligible(v)) then
                            local n=inventory:CanAcceptCount(v,want)
                            if n>0 then
                                container:MoveItemFromCountOfSlot(s2,actor,n,actor)
                                local _,after=inventory:Has(extra.prefab,extra.total)
                                if after>have then print(string.format("[Wickerbot] WITHDRAW %s x%d target_total=%d (same visit)",extra.prefab,after-have,extra.total)) end
                            end
                        end
                    end
                end
            end
            return taken > 0
        end, canFetch,"WITHDRAW_"..prefab) then return true end
    end
    for _, item in ipairs(self.nearby) do
        if item.prefab == prefab and Materials.LocalDrop(actor,self.materialHome,item) and
            (not eligible or eligible(item)) and self:pickup(item, needed) then return true end
    end
    return false
end

local storedMaterials=setmetatable({}, {__index=function(_,id) return STOCK[id] or Resources.Stock[id] end})

function House:freeSlots()
    return Storage.FreeSlots(self.actor)
end

function House:canReceive(prefab)
    return Storage.CanReceive(self,prefab)
end

function House:needRoom(item)
    if item and item:IsValid() and self.actor.components.inventory:CanAcceptCount(item,1)==0 then
        self.spaceFor,self.spaceOwner=item,item.components.inventoryitem and item.components.inventoryitem.owner
        return true
    end
    return false
end

-- mode "tidy" also puts away ordinary carried items while she is at home.
function House:storagePlan(mode)
    return Storage.Plan(self,storedMaterials,mode)
end

function House:deposit(mode)
    return Storage.Deposit(self,storedMaterials,mode)
end

-- The home scene: everything inside the home radius.
--
-- The full entity search runs once every SCENE_SECONDS. In between she keeps
-- that list, drops anything removed, picked up, burnt or burning, and adds
-- whatever a small search around her finds each pass (a harvest drop, a
-- fresh build, an item put down next to her). The list keeps its identity
-- while nothing changes, so observers that cache per scene keep their cache.
--
-- Her own chores read only the entities she maintains (self.maintained):
-- beefalo, cookpots, farm plants, the home garden (grass, saplings, bananas,
-- berries, stone fruit, monkey tails) and loose items on the ground.
House.SCENE_SECONDS=60
House.SCENE_LOCAL=8
House.SCENE_CHECK=5     -- full validity sweep of the kept list
House.SCENE_RESORT=4    -- re-sort the kept list after she moves this far
-- Something new may have appeared at home out of her sight (a player built
-- or planted it): the next scan searches again.
function House:RefreshScene() self.sceneList=nil end

local function maintained(v)
    if v.prefab=="beefalo" or GARDEN[v.prefab] or v.components.stewer then return true end
    local item=v.components.inventoryitem
    if item then return not item.owner end
    return v:HasTag("farm_plant") or v:HasTag("tendable_farmplant")
end
House.Maintained=maintained

local function gone(v)
    return not v:IsValid() or v.components.inventoryitem~=nil and v:IsInLimbo()
end

local function lost(v)
    return gone(v) or v:IsInLimbo() or v:HasTag("burnt") or v:HasTag("fire")
end

-- Rebuilds everything derived from the list itself: the maintained list,
-- the fruit fly, the home stores and the structures the hearth watches.
local function derive(self,home)
    local list=self.nearby
    local keep={}
    self.flyTends=false
    for _,v in ipairs(list) do
        if v.prefab=="friendlyfruitfly" then self.flyTends=true end
        if maintained(v) then keep[#keep+1]=v end
    end
    self.maintainedBase=keep
    self.stores={}
    if not home then return end
    local cold,dry,chests={},{},{}
    local hearth=TheWorld.components.wicker_hearth
    for _,ent in ipairs(list) do
        hearth:WatchStructure(ent)
        if ent.components.container then
            if ent.prefab=="icebox" or ent:HasTag("structure") and ent:HasTag("fridge") then cold[#cold+1]=ent
            elseif ent.prefab=="saltbox" then dry[#dry+1]=ent
            elseif ent.prefab=="treasurechest" or ent:HasTag("structure") and ent:HasTag("chest") then chests[#chests+1]=ent end
        end
    end
    for _,group in ipairs({cold,dry,chests}) do
        for _,ent in ipairs(group) do
            self.stores[#self.stores+1]=ent
            Perception.Watch(ent)
        end
    end
end

local function sortByDistance(actor,list,guid)
    -- Measure each distance once; the sort compares many pairs.
    local dist={}
    for _,v in ipairs(list) do dist[v]=actor:GetDistanceSqToInst(v) end
    table.sort(list,function(a,b)
        if guid and (a.GUID==guid or b.GUID==guid) then return a~=b and a.GUID==guid end
        local da,db=dist[a],dist[b]
        if da~=db then return da<db end
        return a.GUID<b.GUID
    end)
end

function House:scan(home)
    self.materialHome=home
    local actor = self.actor
    local center = home or actor:GetPosition()
    local now=GetTime()
    local p=actor:GetPosition()
    local bound=self.chore and self.chore.binding
    local guid=bound and bound.guid
    local cached=self.sceneList
    local changed=false
    if home and cached and self.sceneHome==home and now>=self.sceneAt and now-self.sceneAt<House.SCENE_SECONDS then
        local sweep=now-(self.sceneCheckedAt or 0)>=House.SCENE_CHECK or now<(self.sceneCheckedAt or 0)
        local test=sweep and lost or gone
        local seen,dirty={},false
        for _,v in ipairs(cached) do
            seen[v]=true
            if test(v) then dirty=true end
        end
        if sweep then self.sceneCheckedAt=now end
        local added={}
        for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,House.SCENE_LOCAL,nil,EXCLUDE)) do
            if not seen[v] and require("wicker_home_range").Contains(home,v:GetPosition(),Storage.RADIUS) then added[#added+1]=v end
        end
        if dirty or #added>0 then
            local list={}
            for _,v in ipairs(cached) do if not test(v) then list[#list+1]=v end end
            for _,v in ipairs(added) do list[#list+1]=v end
            self.sceneList=list
            changed=true
        end
        self.nearby=self.sceneList
    else
        -- Marked home spots reach one more turf, so crops at their edge
        -- are looked after too.
        self.nearby = home and require("wicker_home_range").Entities(home,Storage.RADIUS,EXCLUDE,nil,nil,TILE_SCALE)
            or TheSim:FindEntities(center.x,0,center.z,12,nil,EXCLUDE)
        -- Players often plant fruit bushes in a ring just outside the base.
        -- Count those up to ORCHARD_REACH from home as home plants too.
        if home then
            for _,v in ipairs(TheSim:FindEntities(home.x,0,home.z,ORCHARD_REACH,nil,EXCLUDE,{"plant","bush"})) do
                if ORCHARD[v.prefab] and v:GetPosition():DistSq(home)>Storage.RADIUS^2 then self.nearby[#self.nearby+1]=v end
            end
        end
        -- Only real game entities are kept between passes; test scenes and
        -- trips away from home search every pass.
        if home and type(actor.entity)=="userdata" then
            self.sceneList,self.sceneHome,self.sceneAt,self.sceneCheckedAt=self.nearby,home,now,now
        else
            self.sceneList=nil
        end
        changed=true
    end
    -- Other observers read the full list nearest first; re-sort it after she
    -- has moved a few steps or the chore's target changed.
    local last=self.sceneSortedAt
    if changed or not last or guid~=self.sceneSortedGuid
        or (p.x-last.x)^2+(p.z-last.z)^2>=House.SCENE_RESORT^2 then
        sortByDistance(actor,self.nearby,guid)
        self.sceneSortedAt,self.sceneSortedGuid=p,guid
    end
    if changed then derive(self,home) end
    -- The maintained list is small: check it and sort it on every pass.
    -- (A list fresh from the search needs no check.)
    local list={}
    local kept=self.sceneList~=nil and not changed
    for _,v in ipairs(self.maintainedBase or {}) do
        if not kept or not lost(v) then list[#list+1]=v end
    end
    sortByDistance(actor,list,guid)
    self.maintained=list
    Perception.Watch(actor)
    local pack=actor.components.inventory:GetOverflowContainer()
    if pack and pack.inst then Perception.Watch(pack.inst) end
end

function House:observe(home)
    self:scan(home)
    Meals.Observe(self,home)
    local actor, inv = self.actor, self.actor.components.inventory
    local stats = actor.components
    local need = Meals.NeedsFood(actor)
    local slots=self:freeSlots()
    local s = {home=home, homeDistance=home and actor:GetPosition():Dist(home) or 0,
        speed=math.max(1,stats.locomotor:GetRunSpeed()), need=need,
        foodSeconds=Meals.HungerSeconds(actor),
        hounds=TheWorld.components.hounded and (TheWorld.components.hounded:GetWarning() or TheWorld.components.hounded:GetAttacking()),
        packSlots=slots,full=slots==0,pen=self.openGate~=nil}
    local function target(v)
        return {entity=v, distance=math.sqrt(actor:GetDistanceSqToInst(v))}
    end
    for name in pairs(self.tidiedLitter or {}) do
        if not actor.components.inventory:Has(name,1) then self.tidiedLitter[name]=nil end
    end
    s.inExtension=home and require("wicker_home_range").InExtension(actor:GetPosition())
    s.backpack=require("wicker_backpack").Observe(self)
    local feedInPot = nil
    local flyTends=self.flyTends
    local bound=self.chore and self.chore.binding
    local focus=bound and bound.guid
    local maturity={}
    local ripePriority=-1
    -- A home chest still has room for this product (checked once per scan).
    local stashRoom={}
    local function storable(product)
        if stashRoom[product]==nil then
            local sample
            self:eachStockOf(product,function(item) if not sample then sample=item end end)
            stashRoom[product]=not sample or Storage.Destination(self,sample,1)~=nil
        end
        return stashRoom[product]
    end
    local potStates={}
    local Feed=require("wicker_beefalo_feed")
    local counts=self:counts()
    if self.openGate and (not self.openGate:IsValid() or not self.openGate._isopen:value()) then
        TheWorld.components.wicker_hearth:SetPen(nil,nil)
        self.openGate,self.exitPoint,s.pen=nil,nil,false
    end
    for _,v in ipairs(self.maintained or self.nearby) do
        if self:available(v) then
            if home and not s.cow and v.prefab=="beefalo" and Feed.Hungry(v,self) then
                s.cow=target(v)
                s.cow.hunger=v.components.hunger:GetPercent()
                s.cow.threshold=require("wicker_beefalo_training").MealThreshold(v)
            end
            if Meals.IsCooker(actor,v) then
                local stew,c=v.components.stewer,v.components.container
                local phase=stew:IsDone() and "ready" or stew:IsCooking() and "cooking" or c:IsEmpty() and "empty" or "partly_filled"
                potStates[#potStates+1]=table.concat({v.GUID,phase,stew.product or "-",c:IsOpenedByOthers(actor) and 1 or 0},"/")
                if stew.product=="dragonpie" and (stew:IsCooking() or stew:IsDone()) then
                    local receipts=TheWorld.components.wicker_survivor.meals
                    local row=receipts and receipts.pending and receipts.pending[tostring(v.GUID)]
                    if row and row.intent=="dragonpie" then s.piePending=true end
                end
                if stew.product=="beefalofeed" then feedInPot=stew:GetTimeToCook()
                    s.feedPotState=stew:IsDone() and "ready" or "cooking"
                end
            end
            if v:HasTag("tendable_farmplant") and not v:HasTag("weed") and not Farm.ManagedPlant(home,v) and not flyTends then
                local growing=v.components.growable
                local left=growing and growing.targettime and math.max(0,growing.targettime-GetTime())
                if not s.plant or s.plant.entity.GUID~=focus and (left or math.huge)<(s.plant.stageLeft or math.huge) then
                    s.plant=target(v)
                    s.plant.stageLeft=left
                end
            end
            if (GARDEN[v.prefab] or v:HasTag("farm_plant") and not v:HasTag("farm_plant_killjoy"))
                and v:HasTag("pickable") then
                local food=v:HasTag("farm_plant") or string.find(v.prefab,"berrybush",1,true)
                    or v.prefab=="bananabush"
                local crop=v:HasTag("farm_plant")
                local product=BookHarvest.Product(v)
                local staple=home~=nil and Materials.IsStaple(product)
                local priority=need=="hunger" and food and 4 or crop and 3 or staple and 2 or food and 1 or 0
                local orchard=ORCHARD[v.prefab]
                local needed=not home or not product or orchard or need=="hunger" and food or
                    (counts[product] or 0)<BookHarvest.Goal(self,product) or GARDEN[v.prefab] and storable(product)
                local room=not s.full or product and self:canReceive(product)
                -- The field observer owns managed crops for the entire visit.
                -- Keep an immediately needed food harvest available to survival.
                local fieldCrop=crop and Farm.ManagedPlant(home,v)
                -- Among plants of the same kind of value, the nearest goes next,
                -- so a patch is cleared in one sweep instead of crisscrossing.
                local nearer=priority==ripePriority and s.ripe and v.GUID~=s.ripe.entity.GUID
                    and actor:GetDistanceSqToInst(v)<s.ripe.distance^2
                local pickable=needed and not fieldCrop and (not crop or require("wicker_crop_group").Ready(v,maturity)) and (home or food)
                -- Ripe plants that only wait for a free pack slot send the
                -- harvest home first, then the round continues.
                if pickable and not room and home then s.ripeBlocked=true end
                if room and pickable
                    and (priority>ripePriority or nearer or priority==ripePriority and v.GUID==focus) and (not s.ripe or s.ripe.entity.GUID~=focus) then
                    ripePriority=priority
                    s.ripe=target(v)
                    s.ripe.food,s.ripe.crop,s.ripe.product,s.ripe.staple=not not food,crop,product,staple
                    s.ripe.orchard=orchard
                    s.ripe.garden=home~=nil and GARDEN[v.prefab] or nil
                end
            end
            local item=v.components.inventoryitem
            local food=item and not item.owner and Meals.SafeFood(actor,v) and v.components.edible:GetHunger(actor)>0
            local wantsLoose=not home or not produce[v.prefab] or need=="hunger" and food or
                (counts[v.prefab] or 0)<BookHarvest.Goal(self,v.prefab)
            if home and LITTER[v.prefab] and item and not item.owner and item.canbepickedup and not v:HasTag("NOCLICK")
                and (not s.litter or actor:GetDistanceSqToInst(v)<s.litter.distance^2)
                and require("wicker_home_range").Contains(home,v:GetPosition(),Storage.RADIUS)
                and not require("wicker_pig_village").IsFieldStock(v)
                and not Giants.LeaveMixed(TheWorld.components.wicker_hearth,v)
                and inv:CanAcceptCount(v,1)>0 and Storage.Destination(self,v,1)~=nil then
                s.litter=target(v)
            end
            if wantsLoose and not s.loot and item and not item.owner and Materials.LocalDrop(actor,home,v)
                and not require("wicker_pig_village").IsFieldStock(v)
                and not Giants.LeaveMixed(TheWorld.components.wicker_hearth,v) and (home and STOCK[v.prefab] or
                not home and (STOCK[v.prefab] or food)) and inv:CanAcceptCount(v,1)>0 then
                s.loot=target(v)
                s.loot.food=not not food
                s.loot.stockProduct=produce[v.prefab] and v.prefab or nil
            end
        end
    end
    table.sort(potStates)
    s.potAccess=table.concat(potStates,",")
    self.needsFodder=s.cow~=nil
    if self.needsFodder and self:held("beefalofeed") then s.pen=false end
    s.counts=counts
    s.beefaloCare=require("wicker_beefalo_care").Observe(self,s)
    local care=s.beefaloCare
    if care and care.method=="use" and care.pen and care.pen.gate==self.openGate then s.pen=false end
    s.feedSeconds=(counts.beefalofeed or 0)>0 and 3 or feedInPot and feedInPot+3 or TUNING.BASE_COOK_TIME+6
    local Spread=require("wicker_observe_spread")
    local fresh=self.observeFresh or {}
    s.field=home and Spread.Run(self,"farm",fresh.farm,function() return Farm.Observe(self,home,counts) end,
        function() return self.farmStatus end,function(status) self.farmStatus=status end)
    s.partialPot=home and require("wicker_partial_pot").Observe(self,home)
    s.kitchen=home and require("wicker_cooking").Leftover(self,need)~=nil
    if home then
        s.foodStorage=Spread.Run(self,"food_storage",fresh.food_storage,function() return require("wicker_food_storage").Observe(self) end)
        -- The storage plan takes its turn with the other costly observers;
        -- while she is putting things away it follows every step.
        s.storage=Spread.Run(self,"storage",fresh.storage,function()
            local plan=self:storagePlan()
            -- With no harvest or home stock left to carry, tidy the pack only
            -- while she is already inside the home range.
            if not plan and require("wicker_home_range").Contains(home,actor:GetPosition(),Storage.RADIUS) then
                plan=self:storagePlan("tidy")
            end
            return plan
        end)
        s.unloading=(self.unloadUntil or 0)>GetTime()
        s.storageVersion=Storage.Signature(self)
        s.surplus=s.storage~=nil
        s.capacityBlocked=self.spaceFor~=nil or s.full
        s.spaceNeeded=self.spaceFor~=nil
    end
    local parts={}
    for name,units in pairs(counts) do parts[#parts+1]=name.."="..units end
    table.sort(parts)
    s.stockVersion=table.concat(parts,",")
    return s
end

return House
