local Meals = require("wicker_meals")
local Storage = require("wicker_storage")
local Resources = require("wicker_resources")
local Farm = require("wicker_farm")
local BookHarvest = require("wicker_book_harvest")
local Giants = require("wicker_giant_harvest")
local Materials = require("wicker_materials")
local plants = require("prefabs/farm_plant_defs").PLANT_DEFS
local Perception=require("robot/perception")
local Stock=require("wicker_stock")
local Actions=require("wicker_native_actions")

-- A worker receives one house context. The stock index and action adapter
-- operate on that same context without knowing which planner selected it.
local House = {
    StockChanged=Stock.StockChanged,
    eachStock=Stock.eachStock,
    eachStockOf=Stock.eachStockOf,
    counts=Stock.counts,
    held=Stock.held,
    reserved=Stock.reserved,
    target=Stock.target,
    available=Stock.available,
    failed=Stock.failed,
    calledOff=Stock.calledOff,
    wasCalledOff=Stock.wasCalledOff,
    freeSlots=Stock.freeSlots,
    canReceive=Stock.canReceive,
    needRoom=Stock.needRoom,
    action=Actions.action,
    inventoryAction=Actions.inventoryAction,
    point=Actions.point,
    work=Actions.work,
    craft=Actions.craft,
    walkOut=Actions.walkOut,
    homeward=Actions.homeward,
    atContainer=Actions.atContainer,
    pickup=Actions.pickup,
    fetch=Actions.fetch,
}
House.materialSources=Materials.Visible
House.__index = House
local EXCLUDE = {"INLIMBO", "FX", "NOCLICK", "fire", "burnt"}
local Garden=require("wicker_garden")
local GARDEN=Garden.Plants
local Thorns=require("wicker_thorns")
-- Fruit bushes at home are picked whenever ripe, whatever the stock: the
-- player planted them to be harvested, and a picked bush regrows sooner.
-- Grass, saplings and the rest of the home garden are picked whenever ripe
-- too, as long as home storage can take the product.
local ORCHARD=Garden.Orchard
House.Orchard=ORCHARD
local produce={cutgrass=true,twigs=true,cutreeds=true,berries=true,berries_juicy=true,cave_banana=true,rock_avocado_fruit=true}
House.Produce = produce
-- Loose building materials lying around home are tidied into its chests.
local LITTER={cutgrass=true,twigs=true,cutreeds=true,log=true,rocks=true,flint=true}
House.Litter = LITTER
local STOCK = { cutgrass=true, twigs=true, cutreeds=true, berries=true, berries_juicy=true, lunarplant_husk=true,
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

local storedMaterials=setmetatable({}, {__index=function(_,id) return STOCK[id] or Resources.Stock[id] end})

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
        -- Count those up to Garden.Reach from home as home plants too.
        if home then
            local listed={}
            for _,v in ipairs(self.nearby) do listed[v]=true end
            for _,v in ipairs(TheSim:FindEntities(home.x,0,home.z,Garden.PatchReach,nil,EXCLUDE,{"plant","bush","renewable"})) do
                local d=v:GetPosition():DistSq(home)
                if not listed[v] and d>Storage.RADIUS^2 and (ORCHARD[v.prefab] and d<=Garden.Reach^2 or Garden.InPatch(v,home)) then self.nearby[#self.nearby+1]=v end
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
        hounds=require("wicker_raid_response").Wave(),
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
    s.localSites={plant={},ripe={},loot={},litter={}}
    local function offer(field,v,priority)
        local row=target(v)
        row.sitePriority=priority
        row.focus=v.GUID==focus
        local list=s.localSites[field]
        list[#list+1]=row
        return row
    end
    -- A home chest still has room for this product (checked once per scan).
    local stashRoom={}
    local thornTool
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
            if home and v.prefab=="beefalo" and Feed.Hungry(v,self) then
                local cow=target(v)
                cow.hunger=v.components.hunger:GetPercent()
                cow.threshold=require("wicker_beefalo_training").MealThreshold(v)
                s.cowOptions=s.cowOptions or {}
                s.cowOptions[#s.cowOptions+1]=cow
                s.cow=s.cow or cow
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
                local row=offer("plant",v,1)
                row.stageLeft=left
                if not s.plant or s.plant.entity.GUID~=focus and (left or math.huge)<(s.plant.stageLeft or math.huge) then
                    s.plant=row
                end
            end
            if (GARDEN[v.prefab] and require("wicker_home_range").GardenPlant(home,v) or v:HasTag("farm_plant") and not v:HasTag("farm_plant_killjoy"))
                and v:HasTag("pickable") then
                local food=v:HasTag("farm_plant") or Garden.Berries[v.prefab]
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
                -- The outer plot is for daylight.
                local outer=home and Garden.Patch[v.prefab] and v:GetPosition():DistSq(home)>Storage.RADIUS^2
                    and not require("wicker_home_range").InExtension(v:GetPosition(),true)
                if outer and not TheWorld.state.isday then needed=false end
                -- Under a kept Brightshade: only once it is frozen, or when a
                -- shot is worth it.
                local Frost=needed and home and require("wicker_brightshade").Present() and require("wicker_frost_harvest")
                local frost=Frost and Frost.Over(v)
                if frost then
                    if Frost.Ready(self,frost) then room=true else needed=false end
                end
                if needed and Thorns.Sharp(v) then
                    if thornTool==nil then thornTool=Thorns.Hours() and Thorns.Tool(self) or false end
                    if not thornTool then needed=false end
                end
                if outer and (counts[product] or 0)>=Garden.PatchStock then staple,priority=false,0 end
                -- Her pack is off for the bushes: those first, then the rest.
                if self.packDown and needed and Thorns.Sharp(v) then priority=priority+.5 end
                local pickable=needed and not fieldCrop and (home or food)
                    and not (home and not food and (counts[product] or 0)>=20 and require("wicker_flingomatic").Keep(self,home,v))
                    and (not crop or require("wicker_crop_group").Ready(v,maturity,actor))
                -- Ripe plants that only wait for a free pack slot send the
                -- harvest home first, then the round continues.
                if pickable and not room and home and GetTime()>=(actor._wickerFrostDash or 0) then s.ripeBlocked=true end
                if room and pickable then
                    local row=offer("ripe",v,priority)
                    row.food,row.crop,row.product,row.staple=not not food,crop,product,staple
                    row.orchard=orchard
                    row.garden=home~=nil and GARDEN[v.prefab] or nil
                    row.frost=frost or nil
                    if (priority>ripePriority or nearer and priority==ripePriority or priority==ripePriority and v.GUID==focus)
                        and (not s.ripe or s.ripe.entity.GUID~=focus) then
                        ripePriority,s.ripe=priority,row
                    end
                end
            end
            local item=v.components.inventoryitem
            local food=item and not item.owner and Meals.SafeFood(actor,v) and v.components.edible:GetHunger(actor)>0
            local wantsLoose=not home or not produce[v.prefab] or need=="hunger" and food or
                (counts[v.prefab] or 0)<BookHarvest.Goal(self,v.prefab)
            if home and LITTER[v.prefab] and item and not item.owner and item.canbepickedup and not v:HasTag("NOCLICK")
                and require("wicker_home_range").Contains(home,v:GetPosition(),Storage.RADIUS)
                and (Materials.IsStaple(v.prefab) or Materials.LocalDrop(actor,home,v))
                and not require("wicker_pig_claims").IsFieldStock(v)
                and not Giants.LeaveMixed(TheWorld.components.wicker_hearth,v)
                and inv:CanAcceptCount(v,1)>0 and Storage.Destination(self,v,1)~=nil then
                local row=offer("litter",v,1)
                if not (s.litter and s.litter.wildfire) and (not s.litter or row.distance<s.litter.distance) then s.litter=row end
            end
            if home and item and TheWorld.state.issummer and TheWorld.state.isday and require("wicker_flingomatic").Loose(self,home,v)
                and not require("wicker_pig_claims").IsFieldStock(v) and inv:CanAcceptCount(v,1)>0
                and (Garden.FertilizerSet[v.prefab] or Storage.Destination(self,v,1)~=nil) then
                local row=offer("litter",v,3)
                row.wildfire=true
                if not (s.litter and s.litter.wildfire) or row.distance<s.litter.distance then s.litter=row end
            end
            local husk=v.prefab=="lunarplant_husk"
            if wantsLoose and item and not item.owner and Materials.LocalDrop(actor,home,v)
                and not require("wicker_pig_claims").IsFieldStock(v)
                and not Giants.LeaveMixed(TheWorld.components.wicker_hearth,v) and (home and STOCK[v.prefab] or
                not home and (STOCK[v.prefab] or food)) and inv:CanAcceptCount(v,1)>0 then
                local row=offer("loot",v,husk and 2 or 1)
                row.husk=husk
                row.food=not not food
                row.stockProduct=produce[v.prefab] and v.prefab or nil
                if not s.loot or husk and not s.loot.husk then s.loot=row end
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
    if home then
        s.field,self.farmStatus,s.fieldOptions,s.tillDemand=Spread.Run(self,"farm",fresh.farm,function()
            local options={}
            local plan=Farm.Observe(self,home,counts,options)
            return plan,self.farmStatus,options,self.tillDemand
        end,self.farmSubject)
    end
    s.partialOptions,s.stolenOptions={},{}
    s.partialPot=home and require("wicker_partial_pot").Observe(self,home,s.partialOptions)
    s.stolen=require("wicker_stolen").Observe(self,s.stolenOptions)
    s.corpse=require("wicker_corpse_fire").Observe(self,s)
    s.storm=require("wicker_lightning").Guard(self,s)
    s.kitchen=home and require("wicker_cooking").Leftover(self,need)~=nil
    s.cookAhead=home and require("wicker_cooking").AheadDue(self,s) or nil
    if home then
        s.foodStorage=Spread.Run(self,"food_storage",fresh.food_storage,function() return require("wicker_food_storage").Observe(self) end)
        -- The storage plan takes its turn with the other costly observers;
        -- while she is putting things away it follows every step.
        s.unloading=(self.unloadUntil or 0)>GetTime()
        local crowded=slots<=2 or self.spaceFor~=nil
        s.storage=Spread.Run(self,"storage",fresh.storage or crowded or s.unloading,function()
            local plan=self:storagePlan((crowded or s.unloading) and "tidy" or nil)
            -- With no harvest or home stock left to carry, tidy the pack only
            -- while she is already inside the home range.
            if not plan and not crowded and not s.unloading and require("wicker_home_range").Contains(home,actor:GetPosition(),Storage.RADIUS) then
                plan=self:storagePlan("tidy")
            end
            return plan
        end)
        s.storageVersion=Storage.Signature(self)
        s.surplus=s.storage~=nil
        s.capacityBlocked=self.spaceFor~=nil or s.full
        s.spaceNeeded=self.spaceFor~=nil
    end
    local parts={}
    for name,units in pairs(counts) do parts[#parts+1]=name.."="..units end
    table.sort(parts)
    s.stockVersion=table.concat(parts,",")
    s.thornBatch=require("wicker_backpack").Batch(self,s) or nil
    return s
end

return House
