-- Trial observer: deaths, damage by cause, orders and a daily farm census.
-- resident.lua summons her first; the shard owns her survival rules,
-- controller, task policy and save record.
local world = TheWorld
local survivor = world.components.wicker_survivor
local model = world.components.wicker_experience
assert(TheNet:IsDedicatedOfflineCluster() and model.enabled, "offline learning required")


world:WatchWorldState("cycles", function(_, cycles)
    print("[Training] DAY " .. tostring(cycles+1))
end)

-- Health lost per cause since the last report, and since the start of this
-- life. healthdelta names the native cause: a prefab for an attacker, or
-- "hunger", "cold", "hot", "darkness", "fire" and similar for the rest.
local losses, lifeLosses = {}, {}
local function vitals(actor)
    local c = actor.components
    local x, _, z = actor.Transform:GetWorldPosition()
    return {hp=c.health.currenthealth, hunger=c.hunger.current, sanity=c.sanity.current,
        temperature=c.temperature:GetCurrent(), wetness=c.moisture and c.moisture:GetMoisture(),
        ambient=GetTemperatureAtXZ(x,z), phase=world.state.phase, season=world.state.season,
        in_light=actor:IsInLight(), x=x, z=z,
        task=survivor.machine and survivor.machine.current and survivor.machine.current.id,
        order=survivor.playerOrder and survivor.playerOrder.kind, move=survivor.moveOrder~=nil}
end

local deaths, watched = 0, nil
-- Monotone counters allow the report to difference consecutive samples.
-- Never infer gross intake from a change in the stomach or a forage forecast.
local totals, dusk, mind, shadowContacts
-- Each shard keeps its own night exposure across departures and returns.
-- This observer never changes the survivor or her travel record.
local shardDark=0
local observedOwner,pending,receipt
local darkDamage=0
-- Measurements belong to the offline observer. Record native results, never
-- the planner's intention, and keep the clocks separate across shard changes.
local wetBands={0,0,0}
local function score(kind,v,extra)
    print("[Training] SCORE "..json.encode({kind=kind,sim=GetTime(),tick=GetTick(),
        guid=v and v.GUID,name=v and v.prefab,extra=extra}))
end
if rawget(_G,"WICKER_SV_HOME") and BufferedAction then
    local perform=BufferedAction.Do
    function BufferedAction:Do()
        local actor,target,id=self.doer,self.target,self.action.id
        if not actor or actor~=survivor.actor or not target then return perform(self) end
        local crop=id=="PICK" and target:HasTag("farm_plant") and not target:HasTag("farm_plant_killjoy")
        local picked=false
        local function pickedBy(_,data) picked=data and data.picker==actor end
        if crop then target:ListenForEvent("picked",pickedBy) end
        local can=id=="FILL" and target.prefab and target.prefab:match("^pond") and self.invobject
        local uses=can and can.components.finiteuses
        local water=uses and uses:GetUses()
        local pot=id=="COOK" and target.components.stewer
        local ok,reason=perform(self)
        if crop and target:IsValid() then target:RemoveEventCallback("picked",pickedBy) end
        if ok then
            if id=="PLANTSOIL" then score("plant",target)
            elseif picked then score("harvest",target)
            elseif water and can:IsValid() and uses:GetUses()>water then score("fill",target)
            elseif pot and pot:IsCooking() then
                -- The pot finishes before collection even if she is away.
                local finished=pot.ondonecooking
                pot.ondonecooking=function(inst)
                    pot.ondonecooking=finished
                    if finished then finished(inst) end
                    if pot.product and pot.product~=pot.spoiledproduct then score("cook",inst,pot.product) end
                end
            end
        end
        return ok,reason
    end
    local Growable=require("components/growable")
    local grow=Growable.DoGrowth
    function Growable:DoGrowth(...)
        local v=self.inst
        local check=v:HasTag("farm_plant") and not v.is_oversized
        local ok=grow(self,...)
        if check and v.is_oversized then
            local home=world.components.wicker_hearth:GetHome()
            local range=require("wicker_home_range")
            if home and range.Contains(home,v:GetPosition(),range.StorageRadius) then score("giant_crop",v) end
        end
        return ok
    end
end
local defense,giant
local function account(actor)
    defense,giant={},nil
    totals={ate=0, spent=0, combat=0, other=0, cold=0, hot=0, dark=0, insane=0, starving=0, wet=0}
    mind={longest=0,current=0,zero=false,fights=0,kills=0}
    shadowContacts={}
    local function contact(v,killed)
        if actor~=watched or not v or not v:HasTag("shadowcreature") then return end
        local id=v.GUID
        if not shadowContacts[id] then
            shadowContacts[id]="fighting"
            mind.fights=mind.fights+1
        end
        if killed and shadowContacts[id]=="fighting" then
            shadowContacts[id]="killed"
            mind.kills=mind.kills+1
            print("[Training] SHADOW_KILL "..v.prefab.." "..tostring(id))
        end
    end
    world:ListenForEvent("attacked",function(_,data) contact(data and data.attacker) end,actor)
    world:ListenForEvent("onhitother",function(_,data) contact(data and data.target) end,actor)
    world:ListenForEvent("killed",function(_,data)
        local victim=data and data.victim
        contact(victim,true)
        if actor==watched and victim then score("kill",victim,victim:HasTag("epic")) end
        if actor==watched and victim and victim==giant then
            local home=world.components.wicker_hearth:GetHome()
            if home and require("wicker_raid").Outside({home=home},victim:GetPosition()) then
                defense.killed=GetTime()
            end
        end
    end,actor)
    local fed
    world:ListenForEvent("oneat",function(_,data)
        if actor==watched and fed==GetTick() then
            score("eat",data and data.food)
            fed=nil
        end
    end,actor)
    world:ListenForEvent("hungerdelta", function(_, data)
        if actor~=watched then return end
        local d=data.delta
        if d>0 then fed=GetTick() end
        totals.ate=totals.ate+math.max(0,d)
        totals.spent=totals.spent+math.max(0,-d)
    end,actor)
end

-- Read-only per-shard receipts. A stack can move or merge without
-- rotting, so only the native perished event counts as spoilage.
local underground=world.HasTag and world:HasTag("cave")
local tracked=setmetatable({},{__mode="k"})
local spoiled=0
local function watchBulbs(item)
    if tracked[item] then return end
    tracked[item]=true
    item:ListenForEvent("perished",function(v)
        local owner=v.components.inventoryitem and v.components.inventoryitem.owner
        if not owner then return end
        local actor=survivor.actor
        if owner.prefab=="icebox" or actor and v.components.inventoryitem:GetGrandOwner()==actor then
            spoiled=spoiled+(v.components.stackable and v.components.stackable:StackSize() or 1)
        end
    end)
end

local function homeStores()
    local stores={}
    -- Match House:scan's stores without starting a chore or a brain.
    local home=world.components.wicker_hearth:GetHome()
    if not home then return end
    local range=require("wicker_home_range")
    local exclude={"INLIMBO","FX","NOCLICK","fire","burnt"}
    for _,v in ipairs(range.Entities(home,range.StorageRadius,exclude)) do
        if v.components.container and (v.prefab=="icebox" or v.prefab=="saltbox"
            or v.prefab=="treasurechest" or v:HasTag("structure") and
            (v:HasTag("chest") or v:HasTag("fridge"))) then
            stores[#stores+1]=v
        end
    end
    return home,stores
end

-- No actor exists on the surface while the cave owns the resident.
-- Count the fuel in available stores at the transition itself. This is
-- a lower bound, with no credit for her pockets or the last sample.
local function unattendedDusk()
    if underground or not rawget(_G,"WICKER_EXISTING_HOME") or survivor.actor then return end
    local travel=world.components.wicker_shard_travel
    if not travel or not travel.epoch or travel.epoch<=0 or travel:OwnsPlayer() then return end
    local home,stores=homeStores()
    if not home then return end
    local storage=require("wicker_inventory")
    local fuel,n=0,0
    local h={materialHome=home}
    for _,v in ipairs(stores) do
        local c=storage.AtHome(h,v,home) and v.components.container
        if c and c.canbeopened~=false and not c.readonlycontainer and not c:IsOpenedByOthers(nil) then
            n=n+1
            for i=1,c:GetNumSlots() do
                local item=c:GetItemInSlot(i)
                local f=item and item:IsValid() and item.components.fuel
                if f and (f.fueltype==FUELTYPE.BURNABLE or f.fueltype=="BURNABLE")
                    and not storage.IsPlayerSupply(item.prefab)
                    and not (item.components.inventoryitem and item.components.inventoryitem.islockedinslot) then
                    local stack=item.components.stackable
                    fuel=fuel+(f.fuelvalue or 0)*(stack and stack:StackSize() or 1)
                end
            end
        end
    end
    local st={segs=require("wicker_strategy").SEGS,segTime=TUNING.SEG_TIME,fireShare=.5}
    return {fuel=fuel,night=require("robot/ledger").FirePerNight(st,world.state.season),
        storesOnly=true,scanned_stores=n,epoch=travel.epoch}
end

local function stocks(actor)
    local brain=actor._wickerBrain
    local house=brain and brain.house
    local home=brain and brain:Home()
    local imported=rawget(_G,"WICKER_EXISTING_HOME")
    if not (house and house.eachStock and home) or imported and not house.stores then
        if not imported and actor.sg.currentstate.name~="wicker_shadow_arrival" then return end
        local settlement=survivor.atlas and survivor.atlas.settle
        local stores={}
        if imported then
            home,stores=homeStores()
            if not home then return end
        elseif survivor.soloPlayer and world.state.cycles==0 and (not settlement or settlement.stage=="scout") then
            home=actor:GetPosition()
        else
            return
        end
        house={actor=actor,materialHome=home,stores=stores,eachStock=require("wicker_stock").eachStock}
    end
    local state,food=require("wicker_strategy").Read(house,home)
    local cold
    if imported and not underground then
        cold=0
        for _,store in ipairs(house.stores) do
            if store.prefab=="icebox" and store:IsValid() and store.components.container then
                local c=store.components.container
                for i=1,c:GetNumSlots() do
                    local item=c:GetItemInSlot(i)
                    if item and item.prefab=="lightbulb" then
                        cold=cold+(item.components.stackable and item.components.stackable:StackSize() or 1)
                        watchBulbs(item)
                    end
                end
            end
        end
    end
    return {food=food, demand=state.hungerPerDay, fuel=state.fuel, coldBulbs=cold,
        scanned_stores=imported and #house.stores or nil,
        night=require("robot/ledger").FirePerNight(state,state.season)}
end

local function atDusk()
    local actor=survivor.actor
    if actor and actor:IsValid() and not actor:HasTag("playerghost") then
        dusk=stocks(actor)
    else
        dusk=unattendedDusk()
    end
    if dusk then dusk.sim,dusk.day=GetTime(),world.state.cycles+1 end
end
world:WatchWorldState("isdusk",function(_,value) if value then atDusk() end end)
-- Preserve the raw counter. Only a continuous emitter from the first
-- arrival frame through native registration can produce a receipt.
local function equipped(owner,slot,name)
    local inv=owner.components.inventory
    local lamp=inv and inv:GetEquippedItem(slot)
    if not (lamp and lamp.prefab==name and lamp:IsValid() and lamp.components.equippable
        and lamp.components.equippable:IsEquipped() and lamp.components.fueled
        and not lamp.components.fueled:IsEmpty()) then return end
    local fx=lamp._light
    if not (fx and fx:IsValid() and not fx:IsAsleep() and fx.Light and fx.Light:IsEnabled()
        and fx.Light:GetRadius()>0) then return end
    local parent=fx.entity:GetParent()
    if parent~=owner then
        -- During a native refresh the same emitter stays at the actor's feet.
        if parent or not fx._wickerRefreshAfter or GetTime()>fx._wickerRefreshAfter then return end
        local x,_,z=fx.Transform:GetWorldPosition()
        local pos=owner:GetPosition()
        if (pos.x-x)^2+(pos.z-z)^2>.01 then return end
    end
    return lamp
end

local function observeDamage(owner)
    -- Native combat emits healthdelta before attacked. NIL is ambiguous
    -- until the attack identifies the stimulus. DoDelta returns the hit
    -- amount even when the last hit exceeds the actor's remaining HP.
    local hit
    local function record(loss)
        if loss>0 then
            if darkDamage==0 then
                local p=owner:GetPosition()
                print("[Training] DARK_HARM "..json.encode({cause="darkness",day=world.state.cycles+1,
                    sim=GetTime(),x=p.x,z=p.z,name=owner.prefab,loss=loss}))
            end
            darkDamage=darkDamage+loss
            print("[Training] DARK_DAMAGE "..tostring(darkDamage))
            pending=nil
        end
    end
    world:ListenForEvent("healthdelta",function(_,data)
        if not (data and data.amount and data.amount<0) then return end
        local cause=string.lower(tostring(data.cause))
        if cause~="nil" and cause~="darkness" then return end
        local actual=-data.amount
        if data.oldpercent and data.newpercent then
            actual=(data.oldpercent-data.newpercent)*owner.components.health.maxhealth
        end
        hit={tick=GetTick(),amount=-data.amount,loss=actual,named=cause=="darkness"}
        if hit.named then record(actual) end
    end,owner)
    world:ListenForEvent("attacked",function(_,data)
        local delta=hit
        hit=nil
        if not data or data.stimuli~="darkness" then return end
        if delta and delta.tick==GetTick() and delta.amount==data.damageresolved then
            if not delta.named then record(delta.loss) end
        else
            record(data.damageresolved or 0)
        end
    end,owner)
end

local function landing(owner,lit)
    local travel=world.components.wicker_shard_travel
    if owner~=observedOwner then
        observedOwner,pending,receipt=owner,nil,nil
        observeDamage(owner)
        if travel and travel.arrival and world.state.isnight then
            pending={epoch=travel.epoch,start=GetTick(),frames=0,before=shardDark}
        end
    end
    if not pending then return end
    local p=pending
    local ticks=GetTick()-p.start
    local lamp=equipped(owner,EQUIPSLOTS.HANDS,"lantern") or equipped(owner,EQUIPSLOTS.HEAD,"minerhat")
    if not (travel and travel.arrival and travel.epoch==p.epoch and world.state.isnight and lamp)
        or ticks*FRAMES>3.000001 or (p.last and GetTick()~=p.last+1)
        or (p.lamp and (p.lamp~=lamp or p.guid~=lamp.GUID or p.fx~=lamp._light)) then
        pending=nil
        return
    end
    p.last,p.lamp,p.guid,p.fx=GetTick(),lamp,lamp.GUID,lamp._light
    local pos=owner:GetPosition()
    local field=TheSim:GetLightAtPoint(pos.x,0,pos.z,.075)
    if lit and field>=.05 then
        if p.frames>0 then
            receipt={epoch=p.epoch,guid=owner.GUID,lamp=lamp.prefab,item=lamp.GUID,
                frames=p.frames,ticks=ticks,start=p.start,before=p.before}
        end
        pending=nil
    elseif not lit then
        p.frames=p.frames+1
    end
end

-- A diagnostic at the first dark frame, independent of the raw exposure
-- counter and arrival receipts. Never wake, move or equip a light here.
local gapOwner
-- Preserve the final run on the departing shard through the first vacant
-- sample. A portal handoff alone does not prove a frame of light.
local darkEdge
local maxDarkFrames=0
local function lampState(owner,slot)
    local inv=owner.components.inventory
    local item=inv and inv:GetEquippedItem(slot)
    if not item or not item:IsValid() then return end
    local fueled=item.components.fueled
    local info={item=item.prefab,guid=item.GUID,fuel=fueled and fueled.currentfuel}
    local fx=item._light
    if fx and fx:IsValid() and fx.Light then
        info.attached=fx.entity:GetParent()==owner
        info.asleep=fx:IsAsleep()
        info.enabled=fx.Light:IsEnabled()
        info.radius=fx.Light:GetRadius()
    end
    return info
end
local function recordGap(owner)
    local pos=owner:GetPosition()
    local row={gapTick=GetTick(),sim=GetTime(),hp=owner.components.health.currenthealth,
        field=TheSim:GetLightAtPoint(pos.x,0,pos.z,.075),
        hands=lampState(owner,EQUIPSLOTS.HANDS),head=lampState(owner,EQUIPSLOTS.HEAD)}
    print("[Training] LIGHT_GAP "..json.encode(row))
end

local sample,lastTick,extraTick,lastActor,lastProof
world:DoPeriodicTask(FRAMES,function()
    local owner=survivor.actor
    if owner and owner:IsValid() and not owner:HasTag("playerghost") then
        local lit=owner:IsInLight()
        local wet=owner.components.moisture and owner.components.moisture:GetMoisture()
        if wet and wet>0 then
            local band=wet<=30 and 1 or wet<=50 and 2 or 3
            wetBands[band]=wetBands[band]+FRAMES
        end
        if owner~=observedOwner then
            local travel=world.components.wicker_shard_travel
            darkEdge={epoch=travel and travel.epoch,head=0,tail=0,lit=false}
        end
        landing(owner,lit)
        if not lit then
            shardDark=shardDark+FRAMES
            if gapOwner~=owner then
                gapOwner=owner
                recordGap(owner)
            end
            darkEdge.tail=darkEdge.tail+1
            if not darkEdge.lit then darkEdge.head=darkEdge.tail end
            maxDarkFrames=math.max(maxDarkFrames,darkEdge.tail)
        else
            darkEdge.lit,darkEdge.tail=true,0
            gapOwner=nil
        end
    else
        gapOwner,pending=nil,nil
    end
    -- A short visit may fit entirely between regular reports. Capture the
    -- handoff and any later completed lamp proof from the frame observer.
    -- Never emit two rows at the same simulation tick.
    if owner~=lastActor or owner and receipt~=lastProof then
        local travel=world.components.wicker_shard_travel
        -- The first local summon keeps the original clock for daily stock.
        local arrival=travel and travel.arrival and owner and owner==observedOwner and owner:IsValid()
        if (arrival or not owner and lastActor) and lastTick~=GetTick() then
            extraTick=GetTick()
            sample()
        end
    end
    local actor=watched
    if not (actor and actor:IsValid()) or actor:HasTag("playerghost") then return end
    local q=survivor._raidQuestions and survivor._raidQuestions.deerclops
    if q and q.actor==actor and q.foe and q.foe:IsValid() and not q.foe.components.health:IsDead() then
        local v=q.foe
        if giant~=v then giant,defense=v,{guid=v.GUID} end
        if v.components.combat.target==actor then
            defense.targeted=defense.targeted or GetTime()
            if not defense.atPost and q.site and q.site:IsValid() and actor:IsNear(q.site,TUNING.DEERCLOPS_ATTACK_RANGE)
                and v:IsNear(q.site,TUNING.DEERCLOPS_ATTACK_RANGE) then
                local raid=require("wicker_raid")
                local plan={home=world.components.wicker_hearth:GetHome()}
                if plan.home and raid.LitSite(q.site) and raid.Outside(plan,q.site:GetPosition())
                    and raid.Outside(plan,v:GetPosition()) then defense.atPost=GetTime() end
            end
        end
    end
    local c=actor.components
    if not actor:IsInLight() then totals.dark=totals.dark+1 end
    if c.temperature:GetCurrent()<0 then totals.cold=totals.cold+1 end
    if c.temperature:IsOverheating() then totals.hot=totals.hot+1 end
    if c.sanity:IsInsane() then
        totals.insane=totals.insane+1
        mind.current=mind.current+1
        mind.longest=math.max(mind.longest,mind.current)
    else
        mind.current=0
    end
    if c.sanity.current<=0 then mind.zero=true end
    if c.hunger:IsStarving() then totals.starving=totals.starving+1 end
    if c.moisture and c.moisture:GetMoisture()>0 then totals.wet=totals.wet+1 end
end)

local function watch(actor)
    if actor and actor ~= watched then
        watched = actor
        account(actor)
        lifeLosses = {}
        world:ListenForEvent("healthdelta", function(inst, data)
            local amount = data and data.amount
            if amount and amount < 0 then
                local cause = tostring(data.cause or "unknown")
                if watched==actor then
                    local source=data.afflicter
                    local fight=source and source~=actor and source.components and source.components.combat
                    local key=fight and "combat" or "other"
                    totals[key]=totals[key]+math.max(0,data.oldpercent-data.newpercent)*actor.components.health.maxhealth
                end
                losses[cause] = (losses[cause] or 0) - amount
                lifeLosses[cause] = (lifeLosses[cause] or 0) - amount
            end
        end, actor)
        world:ListenForEvent("death", function(inst, data)
            deaths = deaths + 1
            local detail = vitals(inst)
            detail.cause = data and data.cause
            detail.afflicter = data and data.afflicter and data.afflicter.prefab
            detail.losses = lifeLosses
            detail.last_order = survivor.lastPlayerOrder
            print("[Training] DEATH day=" .. tostring(world.state.cycles+1) .. " " .. json.encode(detail))
        end, actor)
    end
end

local function reportLosses()
    if next(losses) then
        print("[Training] DAMAGE day=" .. tostring(world.state.cycles+1) .. " " .. json.encode(losses))
        losses = {}
    end
end
world:WatchWorldState("cycles", reportLosses)

-- Daily farm and pantry census: why crops do or do not become food.
-- Plants by native growth stage, dry soil, empty nutrients, out-of-season
-- plants, stress, ripe crops, empty tilled slots, seeds, and the hunger value
-- stored in containers.
local humanFood = {}
for _, t in ipairs({"VEGGIE","MEAT","GOODIES","GENERIC","SEEDS","BERRY"}) do humanFood[FOODTYPE[t]] = true end
local function census()
    local fm = world.components.farming_manager
    local map = world.Map
    local season = world.state.season
    local out = {day=world.state.cycles+1, season=season, stages={}, plants=0, ripe=0, dry=0, starved=0,
        offseason=0, stressed=0, soil=0, seeds=0, seedItems={}, stockHunger=0, stockItems=0, crops={}, pantry={}}
    for _, v in pairs(Ents) do
        if v:IsValid() and v.prefab then
            local def = v.plant_def
            if v.prefab:sub(1,11) == "farm_plant_" and v.components.growable then
                out.plants = out.plants + 1
                local g = v.components.growable
                local stage = g.stages and g.stages[g.stage] and g.stages[g.stage].name or tostring(g.stage)
                out.stages[stage] = (out.stages[stage] or 0) + 1
                out.crops[v.prefab] = (out.crops[v.prefab] or 0) + 1
                local x, _, z = v.Transform:GetWorldPosition()
                if fm and not fm:IsSoilMoistAtPoint(x, 0, z) then out.dry = out.dry + 1 end
                if fm and map then
                    local tx, ty = map:GetTileCoordsAtPoint(x, 0, z)
                    local n1, n2, n3 = fm:GetTileNutrients(tx, ty)
                    if (n1 or 1) == 0 or (n2 or 1) == 0 or (n3 or 1) == 0 then out.starved = out.starved + 1 end
                end
                if def and def.good_seasons and not def.good_seasons[season] then out.offseason = out.offseason + 1 end
                local st = v.components.farmplantstress
                if st and (st.stress_points or 0) > 0 then out.stressed = out.stressed + 1 end
                if v.components.pickable and v.components.pickable:CanBePicked() then out.ripe = out.ripe + 1 end
            elseif v.prefab == "farm_soil" then
                out.soil = out.soil + 1
            elseif v.components.inventoryitem and (v.prefab == "seeds" or v.prefab:sub(-6) == "_seeds") then
                local n = v.components.stackable and v.components.stackable:StackSize() or 1
                out.seeds = out.seeds + n
                out.seedItems[v.prefab] = (out.seedItems[v.prefab] or 0) + n
            end
            local c = v.components.container
            if c and v:HasTag("structure") then
                for i = 1, c:GetNumSlots() do
                    local item = c:GetItemInSlot(i)
                    local e = item and item.components.edible
                    if e and (e.hungervalue or 0) > 0 and humanFood[e.foodtype] then
                        local n = item.components.stackable and item.components.stackable:StackSize() or 1
                        out.stockItems = out.stockItems + n
                        out.stockHunger = out.stockHunger + n * e.hungervalue
                        local key = item.prefab .. "@" .. v.prefab
                        local actor = survivor.actor
                        if actor and actor:IsValid() then
                            key = key .. "/" .. math.floor(math.sqrt(actor:GetDistanceSqToInst(v)))
                            local house = actor._wickerBrain and actor._wickerBrain.house
                            if house then
                                local Meals = require("wicker_meals")
                                key = key .. (require("wicker_storage").AtHome(house, v) and "/home" or "/away")
                                    .. (Meals.SafeFood(actor, item) and "/safe" or Meals.EmergencyFood(actor, item, true) and "/emergency" or "/refused")
                            end
                        end
                        out.pantry[key] = (out.pantry[key] or 0) + n
                    end
                end
            end
        end
    end
    out.stockHunger = math.floor(out.stockHunger)
    print("[Training] FARM " .. json.encode(out))
end
if Shard_IsMaster() then
    world:DoTaskInTime(20, function() pcall(census) end)
    world:WatchWorldState("cycles", function() pcall(census) end)
end

-- Guide orders as the resident sees them: the head, the forced move and the
-- queue, with the native completion message each time the head changes.
local orderKey
local function watchOrders()
    local o, move, q = survivor.playerOrder, survivor.moveOrder, survivor.orderQueue or {}
    local key = (o and (o.kind .. "#" .. o.id) or "-") .. "|" .. (move and "move" or "-") .. "|" .. #q
    if key ~= orderKey then
        orderKey = key
        print("[Training] ORDER " .. json.encode({sim=GetTime(), day=world.state.cycles+1,
            head=o and o.kind, id=o and o.id, move=move~=nil, queued=#q, message=o and o.message,
            last=survivor.lastPlayerOrder}))
    end
end
world:DoPeriodicTask(1, watchOrders)

-- A scripted Guide holder for headless trials: gear up, then chop and mine
-- near home, with a forced move part-way through the first job. The orders
-- go through the same queue, pre-emption and workers as the Guide.
if rawget(_G, "WICKER_TRAINING_ORDERS") and Shard_IsMaster() then
    local Orders = require("wicker_player_orders")
    local function say(step, ok, message)
        print("[Training] ISSUE " .. json.encode({sim=GetTime(), day=world.state.cycles+1, step=step, ok=ok and true or false, message=message}))
    end
    local function nearest(actor, must, oneof, test)
        local x, _, z = actor.Transform:GetWorldPosition()
        for _, v in ipairs(TheSim:FindEntities(x, 0, z, 40, must, {"INLIMBO", "FX", "NOCLICK", "burnt"}, oneof)) do
            if not test or test(v) then return v end
        end
    end
    local plan
    local function start()
        local actor = survivor.actor
        if not actor or not actor:IsValid() or actor:HasTag("playerghost") then
            world:DoTaskInTime(10, start)
            return
        end
        local tree = nearest(actor, {"tree"}, nil, function(v) return v.components.workable and v.components.workable:CanBeWorked() and not v:HasTag("stump") end)
        local rock = nearest(actor, {"boulder"}, nil, function(v) return v.components.workable and v.components.workable:CanBeWorked() end)
        plan = {}
        say("battle", Orders.Scripted("training", "battle", {}))
        if tree then
            local p = tree:GetPosition()
            say("chop " .. tree.prefab, Orders.Scripted("training", "chop", {x=p.x, z=p.z}))
        else say("chop", false, "no tree within 40") end
        if rock then
            local p = rock:GetPosition()
            say("mine " .. rock.prefab, Orders.Scripted("training", "mine", {x=p.x, z=p.z}))
        else say("mine", false, "no boulder within 40") end
        say("status", Orders.Scripted("training", "status", {}))
        -- Force a move while the queue is busy, then check that the queue resumes.
        world:DoTaskInTime(45, function()
            local a = survivor.actor
            if not a or not a:IsValid() then return end
            local here = a:GetPosition()
            local offset = FindWalkableOffset(here, math.random() * 2 * PI, 10, 12, true, false)
            if offset then
                local p = here + offset
                say("move", Orders.Scripted("training", "move", {x=p.x, z=p.z}))
            else say("move", false, "no walkable point") end
        end)
        -- Status reports carry the vitals line; log one each half day.
        world:DoPeriodicTask(TUNING.TOTAL_DAY_TIME * .5, function()
            say("status", Orders.Scripted("training", "status", {}))
        end)
    end
    world:DoTaskInTime(30, start)
end

sample=function()
    local actor = survivor.actor
    lastActor,lastTick,lastProof=actor,GetTick(),receipt
    watch(actor)
    local row = {sim=GetTime(), dayFraction=world.state.time,
        daySeconds=TUNING.TOTAL_DAY_TIME, scale=TheSim:GetTimeScale(), deaths=deaths, day=world.state.cycles+1, season=world.state.season, clients=#GetPlayerClientTable(),
        learning=model.enabled, updates=model.serial, tick=GetTick(), resident=actor~=nil}
    local travel=world.components.wicker_shard_travel
    row.dusk=dusk
    row.shardDark=shardDark
    row.maxDarkFrames=maxDarkFrames
    row.darkEdge=darkEdge
    row.shardDarkDamage=darkDamage
    row.wetBands=wetBands
    if rawget(_G,"WICKER_SV_HOME") then row.home=WICKER_SV_HOME() end
    if actor and actor==observedOwner then row.arrivalLight=receipt end
    if rawget(_G,"WICKER_EXISTING_HOME") or underground then row.spoiledBulbs=spoiled end
    if actor then
        row.travelEpoch=travel and travel.epoch
        row.guid=actor.GUID
        row.lightTrip=travel and travel.trip and travel.trip.lighting or nil
        row.lightWait=actor._wickerBrain and actor._wickerBrain.observation and actor._wickerBrain.observation.bulbWait
        row.prefab = actor.prefab
        row.totals, row.frame = totals, FRAMES
        row.mind=mind
        if giant then
            row.defense=defense
            if giant:IsValid() then
                local p=giant:GetPosition()
                local target=giant.components.combat.target
                row.giant={x=p.x,z=p.z,asleep=giant:IsAsleep(),target=target==actor and "resident" or target and target.prefab,
                    hp=giant.components.health.currenthealth,state=giant.sg.currentstate.name}
            end
        end
        row.developmentPermissions=survivor._developmentTest and not survivor._scriptedHolder and row.clients==0
        if not actor:HasTag("playerghost") then row.stock=stocks(actor) end
        row.maximum={hp=actor.components.health.maxhealth,hunger=actor.components.hunger.max,sanity=actor.components.sanity.max}
        if rawget(_G,"WICKER_EXISTING_HOME") or row.lightTrip then
            row.invincible=actor.components.health.invincible==true
            row.directed=survivor.playerOrder~=nil or survivor.moveOrder~=nil
            row.craft_request=survivor._craftQuestion and survivor._craftQuestion.item
            row.bulbGoal=travel and travel.trip and travel.trip.lighting and travel.trip.goal or nil
            row.carried={}
            local function inventory(c)
                for i=1,c:GetNumSlots() do
                    local item=c:GetItemInSlot(i)
                    if item then
                        local n=item.components.stackable and item.components.stackable:StackSize() or 1
                        if item.prefab=="lightbulb" then watchBulbs(item) end
                        row.carried[item.prefab]=(row.carried[item.prefab] or 0)+n
                    end
                end
            end
            local inv=actor.components.inventory
            inventory(inv)
            local pack=inv:GetOverflowContainer()
            if pack then inventory(pack) end
        end
        if rawget(_G,"WICKER_TRAINING_SOLO") then
            row.cycle = world.state.cycles
            row.sanity_rate = actor.components.sanity.rate
            row.wetness = actor.components.moisture:GetMoisture()
            row.gear = {}
            for slot, item in pairs(actor.components.inventory.equipslots) do
                row.gear[slot]={name=item.prefab, wet=item:GetIsWet(),
                    rate=require("wicker_sanity").WornRate(actor,item)}
            end
            row.solo = survivor.soloPlayer==true
            row.player = actor:HasTag("player") and actor.components.playercontroller~=nil and actor.sg.sg.name=="wilson"
            row.invincible = actor.components.health.invincible==true
            row.directed = survivor.playerOrder~=nil or survivor.moveOrder~=nil or survivor._craftQuestion~=nil
            row.guid = actor.GUID
            row.gold = select(2,actor.components.inventory:Has("goldnugget",1))
            row.rocks = select(2,actor.components.inventory:Has("rocks",1))
            row.flint = select(2,actor.components.inventory:Has("flint",1))
        end
        row.hp = actor.components.health.currenthealth
        row.temperature = actor.components.temperature:GetCurrent()
        row.stategraph = actor.sg.currentstate.name
        local native = actor:GetBufferedAction()
        row.native_action = native and native.action.id
        row.in_light = actor:IsInLight()
        row.phase = world.state.phase
        local inv = actor.components.inventory
        local hand, hat = inv:GetEquippedItem(EQUIPSLOTS.HANDS), inv:GetEquippedItem(EQUIPSLOTS.HEAD)
        row.hand, row.head = hand and hand.prefab, hat and hat.prefab
        row.light_seconds = require("wicker_survival").LightSupply(actor)
        row.grass = select(2,inv:Has("cutgrass",1))
        row.twigs = select(2,inv:Has("twigs",1))
        row.buffered_campfire = actor.components.builder:IsBuildBuffered("campfire")
        local grue=actor.components.grue
        if grue and grue.nextHitTime then row.dark_hit_in = grue.nextHitTime end
        row.buffered_coldfire = actor.components.builder:IsBuildBuffered("coldfire")
        local rock = inv:FindItem(function(v) return v.prefab == "heatrock" end)
        row.stone_temperature = rock and rock.components.temperature:GetCurrent()
        row.stone_guid = rock and rock.GUID
        row.stone_durability = rock and rock.components.fueled and rock.components.fueled:GetPercent()
        row.hunger = actor.components.hunger.current
        row.sanity = actor.components.sanity.current
        row.ghost = actor:HasTag("playerghost")
        local x, _, z = actor.Transform:GetWorldPosition()
        row.x, row.z = x, z
        row.ambient = GetTemperatureAtXZ(x,z)
        row.task = survivor.machine and survivor.machine.current and survivor.machine.current.id
        local pursuer=actor._wickerPursuer
        if pursuer and pursuer:IsValid() then
            row.pursuer=pursuer.prefab
            row.pursuer_distance=math.sqrt(actor:GetDistanceSqToInst(pursuer))
        end
    end
    print("[Training] SAMPLE " .. json.encode(row))
end
-- A save can be handed over halfway through dusk. The phase change
-- happened before WatchWorldState was installed, so sample it once now.
if world.state.isdusk then atDusk() end
sample()
world:DoPeriodicTask(5,function()
    if not extraTick or extraTick~=GetTick() then sample() end
end)
