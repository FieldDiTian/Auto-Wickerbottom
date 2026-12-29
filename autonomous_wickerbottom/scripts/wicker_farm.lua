local Reasons=require("robot/reasons")
local Spend=require("robot/resource_spend")
local Cultivation=require("robot/cultivation")
local Knowledge = require("wicker_knowledge")
local Materials = require("wicker_materials")
local Giants = require("wicker_giant_harvest")
local Water = require("wicker_farm_water")
local Spare = require("wicker_spare_gear")
local Moisture = require("wicker_field_moisture")
local watchHarvest = require("wicker_crop_pick")
local Dark = require("wicker_dark")
local Hazard = require("wicker_route_hazards")
local Nutrients = require("wicker_farm_nutrients")
local Farm = {}
local plants = require("prefabs/farm_plant_defs").PLANT_DEFS
local Hunger=require("robot/homeostasis").Hunger
local capacity = TUNING.FARM_PANT_OVERCROWDING_MAX_PLANTS
local kinds = {}
for _, def in pairs(plants) do kinds[def.seed] = def end

local function day() return TheWorld.state.cycles + TheWorld.state.time end

local function ledger()
    local hearth = TheWorld.components.wicker_hearth
    if not hearth.farmPlans.active then
        -- Older snapshots contain only suggested seeds at coordinates. Native
        -- plants already in those fields still receive care and harvesting.
        hearth.farmPlans = {serial=0, active={}, history={}}
    end
    return hearth.farmPlans
end

local function tileKey(pt)
    local x,z = TheWorld.Map:GetTileCoordsAtPoint(pt:Get())
    return x..","..z
end

function Farm.ManagedPlant(home,plant)
    if not home or not plant.plant_def or not plant:HasTag("farm_plant") then return false end
    local map=TheWorld.Map
    local pos=plant:GetPosition()
    if map:GetTileAtPoint(pos:Get())~=WORLD_TILES.FARMING_SOIL then return false end
    local range=require("wicker_home_range")
    if range.Contains(home,pos,range.StorageRadius) then return true end
    return range.InField(home,Vector3(map:GetTileCenterPoint(map:GetTileCoordsAtPoint(pos:Get()))))
end

local function fields(house, home)
    if not house.nextFarmScan or GetTime()>=house.nextFarmScan or house.farmOrigin:DistSq(home)>1 then
        house.farmTiles=require("wicker_home_range").FieldTiles(home)
        house.farmOrigin,house.nextFarmScan=home,GetTime()+8
    end
    return house.farmTiles
end

-- A visit can cross a diagonal corner or one tile of path between beds.
-- Keep a radius around its original plot so a chain of remote farms cannot
-- pull the resident across the base while a nearby crop still needs care.
local function currentField(tiles,preferred)
    if not preferred then return {} end
    local land,seen,queue={},{},{}
    local map=TheWorld.Map
    for _,pt in ipairs(tiles) do
        local x,z=map:GetTileCoordsAtPoint(pt:Get())
        if map:GetTile(x,z)==WORLD_TILES.FARMING_SOIL then land[x..","..z]={x=x,z=z,pt=pt} end
    end
    local anchor=land[preferred]
    if not anchor then return seen end
    seen[preferred],queue[1]=true,anchor
    local i=1
    while i<=#queue do
        local from=queue[i]
        for dx=-2,2 do for dz=-2,2 do
            local step=dx*dx+dz*dz
            if step>0 and step<=4 then
                local key=(from.x+dx)..","..(from.z+dz)
                local dest=land[key]
                if dest and not seen[key] and (dest.x-anchor.x)^2+(dest.z-anchor.z)^2<=16 and
                    (step<4 or map:IsPassableAtPoint((from.pt.x+dest.pt.x)/2,0,(from.pt.z+dest.pt.z)/2)) then
                    seen[key]=true
                    queue[#queue+1]=dest
                end
            end
        end end
        i=i+1
    end
    return seen
end

local function usableHole(v)
    return v.prefab=="farm_soil" and v:HasTag("soil") and not v:HasTag("NOCLICK")
end

local function inspect(tile)
    local state={plants={}, holes={}, debris={}}
    for _,v in ipairs(TheWorld.Map:GetEntitiesOnTileAtPoint(tile:Get())) do
        if usableHole(v) then table.insert(state.holes,v)
        elseif v:HasTag("farm_debris") or v:HasTag("farm_plant_killjoy") then table.insert(state.debris,v)
        elseif v:HasTag("farm_plant") then table.insert(state.plants,v) end
    end
    return state
end

local function at(entities,pt)
    for _,v in ipairs(entities) do if v:GetPosition():DistSq(pt)<.025 then return v end end
end
local function point(slot) return Vector3(slot.x,0,slot.z) end

-- The key is derived before planting. The same plot and mixture can be
-- compared across restarts without combining samples from a moved base.
Farm.Fingerprint=Cultivation.Fingerprint

local function recordYield(batch)
    local model=TheWorld.components.wicker_experience
    if not model or not batch.profile or batch.planted==0 or batch.planted~=#batch.slots or
        batch.harvested~=batch.planted or batch.missing~=0 or batch.unknownYield then return end
    local scale=batch.planted
    local fert=0
    for _,uses in pairs(batch.fertilizer) do fert=fert+uses end
    model:RecordMetric(batch.profile,"foodPerPlant",batch.foodPotential/scale)
    model:RecordMetric(batch.profile,"giantFraction",batch.giant/scale)
    model:RecordMetric(batch.profile,"waterPerPlant",batch.water/scale)
    model:RecordMetric(batch.profile,"fertilizerPerPlant",fert/scale)
    model:RecordMetric(batch.profile,"tendSecondsPerPlant",(batch.tendingSeconds or 0)/scale)
    model:RecordMetric(batch.profile,"elapsedDays",batch.ended-batch.started)
end

local function finish(batch)
    for _,s in ipairs(batch.slots) do
        if s.status=="planned" or s.status=="sown" then return end
    end
    local log=ledger()
    if log.active[batch.tile]~=batch then return end
    batch.ended=day()
    log.active[batch.tile]=nil
    recordYield(batch)
    if #log.history>=64 then table.remove(log.history,1) end
    table.insert(log.history,batch)
    print(string.format("[Wickerbot] FARM_RESULT id=%d mode=%s planted=%d harvested=%d giant=%d missing=%d",
        batch.id,batch.mode,batch.planted,batch.harvested,batch.giant,batch.missing))
    TheWorld:PushEvent("wicker_farm_batch_settled",batch)
end

local function track(house,batch,slot,plant)
    if house.watchedCrops[plant] then return end
    house.watchedCrops[plant]=true
    plant:ListenForEvent("picked",function(_,data)
        if slot.status~="sown" then return end
        Giants.Picked(house,plant,data)
        slot.status="harvested"
        slot.actor=data.picker==house.actor and "bot" or "other"
        slot.harvestDay=day()
        slot.giant=plant.is_oversized and not plant:HasTag("farm_plant_killjoy") or false
        batch.harvested=batch.harvested+1
        if slot.giant then batch.giant=batch.giant+1 end
        -- Stock farm plants return one spawned entity per actual loot unit.
        -- Inventory merging may already have removed one of these entities.
        if type(data.loot)=="table" and not data.loot.prefab then
            for _,v in ipairs(data.loot) do
                batch.yield[v.prefab]=(batch.yield[v.prefab] or 0)+1
                -- Giant vegetables already carry their rolled stock contents.
                -- Count food portions available if opened, separately from
                -- physically harvested whole items. Never roll loot to predict it.
                local def=plant.plant_def
                if v.prefab==def.product then batch.foodPotential=(batch.foodPotential or 0)+1
                elseif v.prefab==def.product_oversized then
                    local loot=v.components.lootdropper and v.components.lootdropper.loot
                    if not loot then batch.unknownYield=true end
                    for _,name in ipairs(loot or {}) do
                        if name==def.product then batch.foodPotential=(batch.foodPotential or 0)+1 end
                    end
                end
            end
        else batch.unknownYield=true end
        finish(batch)
    end)
end

local function matching(slot,v)
    local def=kinds[slot.seed]
    return v and def and v.plant_def and (v.plant_def==def or def.is_randomseed)
end

local function reconcile(house,batch,scene)
    for _,slot in ipairs(batch.slots) do
        if slot.status=="sown" then
            local pos=point(slot)
            local plant=at(scene.plants,pos) or at(scene.debris,pos)
            if matching(slot,plant) then
                track(house,batch,slot,plant)
            else
                slot.status="missing"
                batch.missing=batch.missing+1
            end
        end
    end
    finish(batch)
end

function Farm.Attach(house)
    if house.watchedCrops then return end
    house.watchedCrops=setmetatable({}, {__mode="k"})
    local clock=TheWorld.net and TheWorld.net.components.clock
    local nightFraction=TUNING.NIGHT_SEGS_DEFAULT/16
    if clock then
        if TheWorld.state.isnight and TheWorld.state.timeinphase<.99 then
            nightFraction=clock:GetTimeUntilPhase("day")/(1-TheWorld.state.timeinphase)/TUNING.TOTAL_DAY_TIME
        elseif not TheWorld.state.isnight then
            nightFraction=(clock:GetTimeUntilPhase("day")-clock:GetTimeUntilPhase("night"))/TUNING.TOTAL_DAY_TIME
            if nightFraction<=0 then
                nightFraction=1-TheWorld.state.time-clock:GetTimeUntilPhase("night")/TUNING.TOTAL_DAY_TIME
            end
        end
    end
    house.cropLitFraction=math.max(.01,math.min(1,1-nightFraction))
    house.actor:ListenForEvent("clocksegschanged",function(_,v) house.cropLitFraction=(v.day+v.dusk)/(v.day+v.dusk+v.night) end, TheWorld)
    for _,batch in pairs(ledger().active) do
        reconcile(house,batch,inspect(Vector3(batch.x,0,batch.z)))
    end
end

function Farm.Tended(house,plant)
    if not plant:IsValid() or plant:HasTag("tendable_farmplant") then return false end
    local pos=plant:GetPosition()
    local batch=ledger().active[tileKey(pos)]
    if batch then
        for _,slot in ipairs(batch.slots) do
            if slot.status=="sown" and pos:DistSq(point(slot))<.025 then
                local stage=plant.components.growable.stage
                slot.tended=slot.tended or {}
                if not slot.tended[stage] then
                    slot.tended[stage]=true
                    batch.tended=batch.tended+1
                    local machine=TheWorld.components.wicker_survivor.machine
                    local step=machine and machine.pending
                    if step and step.name=="INTERACT_WITH" then
                        batch.tendingSeconds=(batch.tendingSeconds or 0)+GetTime()-step.started
                    end
                end
                break
            end
        end
    end
    return true
end

local function growSeconds(def,season)
    local sum=0
    for _,stage in ipairs({"seed","sprout","small","med"}) do sum=sum+def.grow_time[stage][2] end
    return sum*(def.good_seasons[season] and .5 or 1)
end

-- A crop out of season on ground she cannot water gives back no seed. Forty
-- seeds went into frozen beds that way, two came back, and the field stood
-- empty from spring to autumn (SV1). With few left they wait for the thaw.
Farm.SEED_KEEP=60
local function seeds(house,stock)
    local result={}
    local season=TheWorld.state.season
    local keep=false
    if TheWorld.state.iswinter and not Farm.CanWater(house) then
        local total=0
        for seed in pairs(kinds) do total=total+(stock[seed] or 0) end
        keep=total<Farm.SEED_KEEP
    end
    local remaining=math.max(0,TheWorld.state.remainingdaysinseason-TheWorld.state.time)*TUNING.TOTAL_DAY_TIME
    for seed,def in pairs(kinds) do
        local count=(stock[seed] or 0)-Spend.Hold(house,seed)
        if count>0 and not (keep and not def.good_seasons[season]) then
            local time=growSeconds(def,season)/math.max(.01,house.cropLitFraction or 1)
            local need=def.product and house:target(def.product,6)-(stock[def.product] or 0) or 0
            local score=math.min(12,math.max(-12,need))+(def.good_seasons[season] and 30 or 0)
                +(time<=remaining and 12 or 0)-(def.is_randomseed and 40 or 0)-time/TUNING.TOTAL_DAY_TIME
            table.insert(result,{def=def,count=count,score=score,time=time})
        end
    end
    table.sort(result,function(a,b) return a.score>b.score or a.score==b.score and a.def.seed<b.def.seed end)
    return result,remaining
end

-- Seed kinds in stock, best crop for the season first.
Farm.SeedChoices=function(house,stock) return seeds(house,stock) end

local function soil(tile)
    return {TheWorld.components.farming_manager:GetTileNutrients(TheWorld.Map:GetTileCoordsAtPoint(tile:Get()))}
end

function Farm.CanWater(house)
    return not TheWorld.state.iswinter or Water.NearbySpring(house)
end

local function supplies(house)
    local stock=Farm.CanWater(house) and Water.Supplies(house) or {water=0,skipWater=true}
    stock.fert=Nutrients.Stock(house)
    return stock
end

local function teamNeedsFood(house,stock)
    if (stock.preparedfood or 0)<house:target("preparedfood",2) then return true end
    for _,player in ipairs(AllPlayers) do
        if not player:HasTag("playerghost") and player.components.hunger and player.components.hunger:GetPercent()<Hunger.URGENT then return true end
    end
    local hounds=TheWorld.components.hounded
    return hounds and hounds:GetWarning() and not require("wicker_raid_response").IgnoreHound(TheWorld.components.wicker_survivor)
end

-- Match the native tiller's spacing. A pile of loose items is a job, not
-- permanently occupied soil. Never move structures, claimed loot or gear.
local TILL_IGNORE={"NOBLOCK","player","FX","INLIMBO","DECOR","walkableplatform","walkableperipheral","isdead","soil","merm"}
local function obstruction(pt,center,radius)
    local found
    local spacing=GetFarmTillSpacing()
    for _,v in ipairs(TheSim:FindEntities(pt.x,0,pt.z,spacing,nil,TILL_IGNORE)) do
        local p=v:GetPosition()
        if pt:DistSq(p)<spacing*spacing then
            local item=v.components.inventoryitem
            if not item or item.owner or item.canbepickedup==false or item.islockedinslot or v.components.equippable
                or v:HasOneOfTags("heavy","irreplaceable","trap","NOCLICK","fire")
                or (center and center:DistSq(p)>radius^2) or Hazard.At(p.x,p.z)
                or require("wicker_inventory").IsPlayerSupply(v.prefab)
                or require("wicker_pig_claims").IsFieldStock(v)
                or Giants.LeaveMixed(TheWorld.components.wicker_hearth,v) then return end
            found=found or v
        end
    end
    return found
end

-- The map's till check searches for nearby entities at every point. Keep the
-- nine answers per tile until something on the tile appears or disappears
-- (the GUID sum changes) or three seconds pass.
local tillMemo={}
local function tillable(tile,scene,i,p)
    local sig=#scene.holes*4096+#scene.plants*64+#scene.debris
    for _,list in ipairs({scene.holes,scene.plants,scene.debris}) do
        for _,v in ipairs(list) do sig=sig+v.GUID end
    end
    local key=math.floor(tile.x+.5)..","..math.floor(tile.z+.5)
    local m=tillMemo[key]
    local now=GetTime()
    if not m or m.sig~=sig or now-m.at>3 or now<m.at then
        m={sig=sig,at=now}
        tillMemo[key]=m
    end
    local v=m[i]
    if v==nil then
        v=TheWorld.Map:CanTillSoilAtPoint(p:Get()) or obstruction(p)~=nil
        m[i]=v
    end
    return v
end
Farm._tillMemo=tillMemo

local function positions(tile,scene,hoe,ordinary)
    local pts={}
    local function add(pos)
        for _,p in ipairs(pts) do if p:DistSq(pos)<GetFarmTillSpacing()^2 then return end end
        if #pts+#scene.plants<capacity then table.insert(pts,pos) end
    end
    if ordinary or not hoe then
        for _,v in ipairs(scene.holes) do add(v:GetPosition()) end
    end
    if hoe then
        local step=TILE_SCALE/3
        for x=-1,1 do for z=-1,1 do
            local p=tile+Vector3(x*step,0,z*step)
            -- A crop or debris already on the point means the map would say no.
            if at(scene.holes,p) or not at(scene.plants,p) and not at(scene.debris,p)
                and tillable(tile,scene,(x+1)*3+z+2,p) then add(p) end
        end end
    end
    table.sort(pts,function(a,b) return a.x<b.x or a.x==b.x and a.z<b.z end)
    return pts
end

local function findHoe(h)
    local inv=h.actor.components.inventory
    local function rating(v)
        local c=v.components
        if not c.farmtiller or not c.equippable or not c.inventoryitem or c.inventoryitem.islockedinslot
            or c.equippable:IsRestricted(h.actor) or not h:available(v) then return end
        local keep=Spend.Hold(h,v.prefab)
        if keep>0 and (h:counts()[v.prefab] or 0)<=keep then return end
        return not c.finiteuses and 1 or c.finiteuses:GetUses()>0 and 1+c.finiteuses:GetPercent() or nil
    end
    local hand=inv:GetEquippedItem(EQUIPSLOTS.HANDS)
    if hand and rating(hand) then return hand,"held" end
    local held,stored
    h:eachStock(function(item,carried)
        if rating(item) then
            if carried then held=held or item else stored=stored or item end
        end
    end,true)
    if held then return held,"held" end
    local ground=Spare.Find(h,rating)
    if ground then return ground,"ground" end
    if stored then return stored,"store" end
end

-- A hoe has a farmtiller component, not necessarily a tool component.
-- Keep the same restrictions and spare selection as the till worker.
function Farm.TillCapacity(h)
    local item,from=findHoe(h)
    if not item then return 0 end
    local uses=item.components.finiteuses
    return uses and uses:GetUses() or math.huge,from
end

local hoeRecipes={"farm_hoe","golden_farm_hoe","fumarole_farm_hoe"}

local function canHoe(h)
    if findHoe(h) then return true end
    for _,name in ipairs(hoeRecipes) do if Knowledge.Plan(h,name) then return true end end
    return false
end

function Farm.Hoe(h)
    local tool,from=findHoe(h)
    if tool then return tool.prefab,from,h.actor.components.inventory:GetEquippedItem(EQUIPSLOTS.HANDS)==tool end
    for _,name in ipairs(hoeRecipes) do
        local p=Knowledge.Plan(h,name)
        if p then return name,"craft" end
    end
end

function Farm.TillPoint(h,p,needed,label)
    local hoe,source=findHoe(h)
    local function stillNeeded() return needed() and findHoe(h)==hoe end
    if source=="ground" then return Spare.Work(h,hoe,stillNeeded,"PICK_UP_FARM_HOE") end
    if source=="store" then
        local _,held=h.actor.components.inventory:Has(hoe.prefab,1)
        return h:fetch(hoe.prefab,held+1,stillNeeded,function(item) return item==hoe end)
    end
    if source=="held" then
        local a=h.actor
        local function access() return Dark.WorkAccess(a,nil,p,EQUIPSLOTS.HANDS,nil,h) end
        local function usable() return stillNeeded() and access() end
        local ok,lamp=access()
        if not ok then
            if lamp and require("wicker_light_control").Equip(h,lamp,nil,p,function()
                local ready,still=access()
                return not ready and still==lamp and stillNeeded()
            end,"EQUIP_FIELD_LIGHT") then return true end
            return false,"needs_field_light"
        end
        local machine=TheWorld.components.wicker_survivor.machine
        if machine and machine.current then
            h.workTool={item=hoe,point=p,action=ACTIONS.TILL,task=machine.current,valid=usable}
        end
        local inv=a.components.inventory
        if inv:GetEquippedItem(EQUIPSLOTS.HANDS)~=hoe then
            return h:inventoryAction(hoe,ACTIONS.EQUIP,usable,"EQUIP_FARM_HOE")
        end
        return h:point(p,hoe,ACTIONS.TILL,function()
            return inv:GetEquippedItem(EQUIPSLOTS.HANDS)==hoe and usable()
        end,function()
            return at(inspect(p).holes,p)~=nil
        end,label)
    end
    if h.context and h.context.world then
        local name,from=Farm.Hoe(h)
        return from=="craft" and h:craft(name,stillNeeded) or false
    end
    for _,name in ipairs(hoeRecipes) do if h:craft(name,stillNeeded) then return true end end
    return false
end

local function plantingContext(house,tile,nutrients,resources)
    local x,z=TheWorld.Map:GetTileCoordsAtPoint(house.farmOrigin:Get())
    return table.concat({"crop",x..","..z,tileKey(tile),TheWorld.state.season,
        math.floor(nutrients[1]/25),math.floor(nutrients[2]/25),math.floor(nutrients[3]/25),
        resources.refill and "refill" or (resources.water>0 and "carried" or "dry")},"/")
end

local function randomSeed(seed)
    local def=kinds[seed]
    return def~=nil and def.is_randomseed==true
end

-- Filler positions hold whatever seed is left once the crop mix is planted.
-- Like random seeds, they never count toward the one-or-two-crop mix.
local function counts(slot)
    return not randomSeed(slot.seed) and not slot.filler
end

local function fitsCrops(used,count,a,b)
    local total=count+(used[a] and 0 or 1)
    if b and not used[b] then total=total+1 end
    if total>2 then return false end
    if total==1 then return true end
    -- The stock random seed has no predictable partner or family.
    if kinds[a] and kinds[a].is_randomseed or b and kinds[b] and kinds[b].is_randomseed then return false end
    for seed in pairs(used) do if kinds[seed] and kinds[seed].is_randomseed then return false end end
    return true
end

local function nextBatch(house,tile,scene,choices,remaining,stock)
    if #choices==0 or #scene.plants>=capacity then return end
    local hoe=canHoe(house)
    local resources=supplies(house)
    local nutrients=soil(tile)
    local context=plantingContext(house,tile,nutrients,resources)
    local pts=positions(tile,scene,hoe,true)
    local giant
    if #scene.plants==0 and not teamNeedsFood(house,stock) and #scene.debris==0 then
        giant={points=positions(tile,scene,hoe,false),remaining=remaining,soil=nutrients,stock=resources}
    end
    local layout,mode,selected=Cultivation.Layout(house,tile,context,choices,#pts,{},{},0,fitsCrops,giant)
    pts=selected or pts
    if #layout==0 then return end
    local log=ledger()
    log.serial=log.serial+1
    local batch={id=log.serial,tile=tileKey(tile),x=tile.x,z=tile.z,mode=mode,season=TheWorld.state.season,
        profile=Farm.Fingerprint(context,mode,layout),started=day(),initialNutrients=nutrients,slots={},
        water=0,fertilizer={},tended=0,tendingSeconds=0,planted=0,harvested=0,giant=0,missing=0,yield={},foodPotential=0}
    for i,seed in ipairs(layout) do
        batch.slots[i]={x=pts[i].x,z=pts[i].z,seed=seed,status="planned",filler=layout.filler and layout.filler[i] or nil}
    end
    log.active[batch.tile]=batch
    print(string.format("[Wickerbot] FARM_PLAN id=%d tile=%s mode=%s slots=%d",batch.id,batch.tile,mode,#layout))
    return batch
end

local function growing(v)
    return v:IsValid() and v.plant_def and not v:HasTag("pickable") and not v:HasTag("farm_plant_killjoy")
end

local function irrigate(house,tile,batch,crops,orderNeeded)
    local function dry() return Moisture.Needs(tile) end
    local function needed()
        if not Farm.CanWater(house) or orderNeeded and not orderNeeded() then return false end
        if TheWorld.Map:GetTileAtPoint(tile:Get())==WORLD_TILES.FARMING_SOIL and dry() then
            for _,v in ipairs(crops) do if growing(v) and tileKey(v:GetPosition())==tileKey(tile) then return true end end
        end
        return false
    end
    return Water.Work(house,tile,needed,function(spent)
        if batch then batch.water=batch.water+spent end
    end,not orderNeeded)
end

-- Existing plants remain on the plot. Reassign only unsown positions when a
-- planting plan no longer fits this season, the actual occupants or the seed supply.
local function refreshLayout(h,batch,scene,choices,remaining,stock)
    local pending,bySeed={},{}
    for _,choice in ipairs(choices) do bySeed[choice.def.seed]=choice end
    local season=TheWorld.state.season
    local reason=(batch.layoutSeason or batch.season)~=season and "season changed" or nil
    if (batch.missing or 0)>(batch.reviewedMissing or 0) then reason="crop removed or replaced" end
    local occupied={}
    local required,committed,kindsUsed,mixNames={},{},{},{}
    local kindCount=0
    for _,slot in ipairs(batch.slots) do
        if slot.status=="sown" or slot.status=="harvested" then
            committed[#committed+1]=slot.seed
            if not kindsUsed[slot.seed] and counts(slot) then kindsUsed[slot.seed]=true;kindCount=kindCount+1 end
        elseif slot.status=="planned" then
            local plant=at(scene.plants,point(slot))
            if plant or at(scene.debris,point(slot)) then
                occupied[#occupied+1]=slot
                if not matching(slot,plant) then reason="planting site occupied" end
            else
                pending[#pending+1]=slot
                required[slot.seed]=(required[slot.seed] or 0)+1
                if counts(slot) then mixNames[slot.seed]=true end
            end
        end
    end
    local function record()
        batch.reviewedMissing=batch.missing
        for _,slot in ipairs(occupied) do slot.status="occupied" end
    end
    if #pending==0 then record();finish(batch);return end
    if #scene.plants+#pending>capacity then reason="plot occupancy changed" end
    if batch.mode=="giant" and teamNeedsFood(h,stock) then reason="team needs ordinary food" end
    local plannedKinds=kindCount
    for name,n in pairs(required) do
        if mixNames[name] and not kindsUsed[name] then plannedKinds=plannedKinds+1 end
        local choice=bySeed[name]
        if batch.mode=="giant" and choice and (not choice.def.good_seasons[season] or choice.time>remaining) then
            reason="giant planting window closed"
        elseif (not choice or choice.count<n) and #choices>0 and not (h.materialSources and h:materialSources(name)) then
            reason="planned seed unavailable"
        end
    end
    if plannedKinds>2 then reason="batch has more than two crops" end
    if not reason then record();return end
    local room=math.min(#pending,math.max(0,capacity-#scene.plants))
    local layout,mode,selected,status={}
    if room>0 and #choices>0 then
        local tile=Vector3(batch.x,0,batch.z)
        local context=plantingContext(h,tile,soil(tile),supplies(h))
        local giant
        if #committed==0 and #scene.plants==0 and #scene.debris==0 and not teamNeedsFood(h,stock) then
            local points={}
            for i=1,room do points[i]=point(pending[i]) end
            giant={points=points,remaining=remaining,soil=soil(tile),stock=supplies(h)}
        end
        layout,mode,selected,status=Cultivation.Layout(h,tile,context,choices,room,committed,kindsUsed,kindCount,fitsCrops,giant)
        if status and status~="found" then return status end
    end
    record()
    local changed=false
    for i,name in ipairs(layout) do
        if not kindsUsed[name] and not randomSeed(name) and not (layout.filler and layout.filler[i]) then kindsUsed[name]=true;kindCount=kindCount+1 end
    end
    for i,slot in ipairs(pending) do
        if i>room then
            slot.status="no growing space"
            changed=true
        elseif layout[i] then
            local filler=layout.filler and layout.filler[i] or nil
            changed=changed or slot.seed~=layout[i] or slot.filler~=filler
            slot.seed,slot.filler=layout[i],filler
        elseif counts(slot) and not fitsCrops(kindsUsed,kindCount,slot.seed) then
            -- Old saves can contain three living crops. Let them finish, but
            -- retire excess positions instead of planting another mixed batch.
            slot.status="outside crop mix"
            changed=true
        elseif not kindsUsed[slot.seed] and counts(slot) then
            -- Keep a legal unfinished position for the seed-supply task.
            kindsUsed[slot.seed]=true
            kindCount=kindCount+1
        end
    end
    if mode and batch.mode~=mode then
        if batch.mode=="giant" then batch.protectGiant=(batch.planted or 0)>0 end
        batch.mode=mode
        changed=true
    end
    batch.layoutSeason=season
    if changed then
        batch.replanReason=reason
        batch.profile=nil -- this mixed plan cannot train its original profile
    end
    finish(batch)
end

-- A batch keeps the plot it was planned for. Positions that none of its
-- unsown slots cover are open: the plan was limited by seed stock, a crop was
-- removed or picked early, or a site was blocked when it was due.
local function openSites(batch,tile,scene,hoe)
    local spacing=GetFarmTillSpacing()^2
    local open={}
    for _,p in ipairs(positions(tile,scene,hoe,true)) do
        local taken=false
        for _,slot in ipairs(batch.slots) do
            if slot.status=="planned" and point(slot):DistSq(p)<spacing then taken=true break end
        end
        for _,group in ipairs({scene.plants,scene.debris}) do
            for _,v in ipairs(group) do
                if not taken and v:GetPosition():DistSq(p)<spacing then taken=true end
            end
        end
        if not taken then open[#open+1]=p end
    end
    return open
end

-- The living and finished members of a batch set its crop mix; random seeds
-- fill around it. Observation only needs to know a fitting seed exists.
local function batchMix(batch)
    local committed,kindsUsed,kindCount={},{},0
    for _,slot in ipairs(batch.slots) do
        if slot.status=="sown" or slot.status=="harvested" or slot.status=="planned" then
            committed[#committed+1]=slot.seed
            if not kindsUsed[slot.seed] and counts(slot) then kindsUsed[slot.seed]=true;kindCount=kindCount+1 end
        end
    end
    return committed,kindsUsed,kindCount
end

-- Once its harvest has begun a batch winds down; the next batch fills the
-- whole plot. This keeps one batch from rolling on and fixing its mix forever.
local function canTopUp(batch,choices)
    -- Any seed in stock can take an open position, as filler if it is outside the mix.
    return (batch.harvested or 0)==0 and #choices>0
end

local retired={["site unavailable"]=true,missing=true,occupied=true,["no growing space"]=true}
local function topUp(house,batch,tile,scene,choices)
    if house.topUpChecks then house.topUpChecks[batch.tile]=nil end
    if #choices==0 or not canTopUp(batch,choices) then return 0 end
    local open=openSites(batch,tile,scene,canHoe(house))
    if #open==0 then return 0 end
    local committed,kindsUsed,kindCount=batchMix(batch)
    local context=plantingContext(house,tile,soil(tile),supplies(house))
    local layout=Cultivation.Layout(house,tile,context,choices,#open,committed,kindsUsed,kindCount,fitsCrops)
    if #layout==0 then return 0 end
    local fresh=(batch.planted or 0)==0
    -- New positions are laid out for this season; rooted crops keep growing.
    batch.layoutSeason=TheWorld.state.season
    local spacing=GetFarmTillSpacing()^2
    for i,seed in ipairs(layout) do
        -- Reuse a retired entry at the same position so the ledger stays one row per site.
        local row
        for _,slot in ipairs(batch.slots) do
            if retired[slot.status] and point(slot):DistSq(open[i])<spacing then row=slot break end
        end
        if not row then
            row={}
            batch.slots[#batch.slots+1]=row
        end
        row.x,row.z,row.seed,row.status=open[i].x,open[i].z,seed,"planned"
        row.filler=layout.filler and layout.filler[i] or nil
    end
    if fresh and batch.profile then
        -- Nothing is rooted yet: the larger plan is still one learnable layout.
        local plannedSeeds={}
        for _,slot in ipairs(batch.slots) do if slot.status=="planned" then plannedSeeds[#plannedSeeds+1]=slot.seed end end
        batch.profile=Farm.Fingerprint(context,batch.mode,plannedSeeds)
    else
        batch.profile=nil
    end
    batch.toppedUp=(batch.toppedUp or 0)+#layout
    print(string.format("[Wickerbot] FARM_TOPUP id=%d tile=%s added=%d",batch.id,batch.tile,#layout))
    return #layout
end

function Farm.ClearSite(house,pt,needed,center,radius)
    local v=obstruction(pt,center,radius)
    if not v then return nil end
    local function blocked()
        return needed() and not Hazard.At(pt.x,pt.z)
            and TheWorld.Map:GetTileAtPoint(pt:Get())==WORLD_TILES.FARMING_SOIL
            and not TheWorld.Map:CanTillSoilAtPoint(pt:Get()) and obstruction(pt,center,radius)==v
    end
    if not house:available(v) or not blocked() then return false end
    local inv=house.actor.components.inventory
    if inv:CanAcceptCount(v,1)<=0 then
        house:needRoom(v)
        return house:deposit() or false
    end
    return house:pickup(v,blocked,function() house.topUpChecks=nil end,"CLEAR_FARM_SLOT")
end

-- Planned, unsown slots for one seed across every bed of this season.
local function seedDemand(name)
    return require("robot/field").SeedDemand(ledger(),TheWorld.state.season)[name] or 0
end

-- Lay out every other empty bed as soon as one is planned, so the first trip
-- to the ice box carries seeds for the whole farm, not one bed at a time.
local function planEmptyBeds(house,stock)
    local left={}
    for k,v in pairs(stock) do left[k]=v end
    for _,b in pairs(ledger().active) do
        for _,slot in ipairs(b.slots) do
            if slot.status=="planned" and slot.seed then left[slot.seed]=(left[slot.seed] or 0)-1 end
        end
    end
    for _,tile in ipairs(house.farmTiles or {}) do
        if not ledger().active[tileKey(tile)] and TheWorld.Map:GetTileAtPoint(tile:Get())==WORLD_TILES.FARMING_SOIL then
            local scene=inspect(tile)
            if #scene.plants==0 and #scene.debris==0 then
                local choices,remaining=seeds(house,left)
                if #choices==0 then return end
                local b=nextBatch(house,tile,scene,choices,remaining,left)
                for _,slot in ipairs(b and b.slots or {}) do left[slot.seed]=(left[slot.seed] or 0)-1 end
            end
        end
    end
end

-- The edge of a hazard can cut through a bed. Leave the affected slots
-- planned so they are still available when the area clears.
local function reachableSlot(slot)
    return slot.status=="planned" and not Hazard.At(slot.x,slot.z)
end

local function sow(house,batch,scene,stock)
    -- Carry every crop's seed for this bed before the first mound, so a mixed
    -- layout costs one pantry visit instead of one per species.
    local wanted,names,sites={},{},{}
    for _,slot in ipairs(batch.slots) do
        local name=slot.seed
        if reachableSlot(slot) and name and not at(scene.plants,point(slot))
            and not at(scene.debris,point(slot)) then
            if not wanted[name] then names[#names+1]=name end
            wanted[name]=(wanted[name] or 0)+1
            if house.context and house.context.world and (stock[name] or 0)>Spend.Hold(house,name) then
                local pt=point(slot)
                local hole=at(scene.holes,pt)
                sites[#sites+1]={point=pt,slot=slot,hole=hole,name=name,
                    clear=not hole and not TheWorld.Map:CanTillSoilAtPoint(pt:Get())}
            end
        end
    end
    local slots=batch.slots
    if #sites>0 then
        for name in pairs(wanted) do wanted[name]=math.max(wanted[name],seedDemand(name)) end
        local step,status=require("robot/field").Plant(house,house.context,nil,sites,wanted)
        if not step then
            if status=="budget" then return "continue" end
            Reasons.Block("no_plantable_site",nil,{sites=#sites,status=status})
            return false
        end
        slots={step.site.slot}
        names=step.kind=="fetch" and {step.name} or {}
    end
    table.sort(names)
    for _,name in ipairs(names) do
        local quantity=math.min(math.max(wanted[name],seedDemand(name)),(stock[name] or 0)-Spend.Hold(house,name))
        if quantity>0 and house:fetch(name,quantity,function()
            if (batch.layoutSeason or batch.season)~=TheWorld.state.season then return false end
            local open=false
            for _,slot in ipairs(batch.slots) do
                if reachableSlot(slot) and slot.seed==name then open=true break end
            end
            return open and (Spend.Hold(house,name)==0 or (house:counts()[name] or 0)-Spend.Hold(house,name)>=quantity)
        end) then return true end
    end
    for _,slot in ipairs(slots) do
        if reachableSlot(slot) then
            local pt=point(slot)
            if at(scene.plants,pt) or at(scene.debris,pt) then slot.status="occupied"
            elseif (stock[slot.seed] or 0)>Spend.Hold(house,slot.seed) then
                local hole=at(scene.holes,pt)
                if hole then
                    local name=slot.seed
                    local function needed()
                        if slot.status~="planned" or slot.seed~=name or (batch.layoutSeason or batch.season)~=TheWorld.state.season
                            or TheWorld.Map:GetTileAtPoint(pt:Get())~=WORLD_TILES.FARMING_SOIL or not hole:IsValid() or not usableHole(hole) then return false end
                        local actual=inspect(pt)
                        return #actual.plants<capacity and not at(actual.plants,pt) and not at(actual.debris,pt)
                            and (Spend.Hold(house,name)==0 or (house:counts()[name] or 0)>Spend.Hold(house,name))
                    end
                    local item=house:held(name)
                    if not item then
                        local quantity=math.min(math.max(1,seedDemand(name)),(stock[name] or 0)-Spend.Hold(house,name))
                        return house:fetch(name,quantity,function()
                            return needed() and (Spend.Hold(house,name)==0 or
                                (house:counts()[name] or 0)-Spend.Hold(house,name)>=quantity)
                        end)
                    end
                    if house:action(hole,ACTIONS.PLANTSOIL,item,needed,function()
                        local v=at(inspect(pt).plants,pt)
                        if not matching(slot,v) then return false end
                        Giants.Planted(house,v,v.plant_def)
                        slot.status="sown"
                        batch.planted=batch.planted+1
                        track(house,batch,slot,v)
                        print(string.format("[Wickerbot] SOW batch=%d mode=%s seed=%s",batch.id,batch.mode,slot.seed))
                        return true
                    end) then return true end
                elseif TheWorld.Map:CanTillSoilAtPoint(pt:Get()) then
                    local acted,reason=Farm.TillPoint(house,pt,function()
                        return not at(inspect(pt).holes,pt) and TheWorld.Map:CanTillSoilAtPoint(pt:Get())
                    end,"TILL_SLOT")
                    if acted then return true end
                    -- A blocked tool slot is temporary. Preserve the layout
                    -- and the seeds until the light or equipment changes.
                    if reason=="needs_field_light" then return false end
                else
                    local cleared=Farm.ClearSite(house,pt,function()
                        return slot.status=="planned" and not at(inspect(pt).holes,pt)
                    end)
                    if cleared then return true end
                    if cleared==nil then slot.status="site unavailable" end
                end
            end
        end
    end
    local reached,short=0,nil
    for _,slot in ipairs(batch.slots) do
        if reachableSlot(slot) then
            reached=reached+1
            if slot.seed and (stock[slot.seed] or 0)<=Spend.Hold(house,slot.seed) then short=short or slot.seed end
        end
    end
    Reasons.Block("nothing_to_sow",nil,{slots=#batch.slots,reachable=reached,missing_seed=short,
        kept=short and Spend.Hold(house,short) or nil})
    finish(batch)
    return false
end

function Farm.HasField(house,home) return #fields(house,home)>0 end

-- A quill planting order spends its own delivery of typed seeds. Look for
-- existing mounds first, then tillable positions, only inside the chosen area.
local function orderRoom(tile,scene,name)
    if TheWorld.Map:GetTileAtPoint(tile:Get())~=WORLD_TILES.FARMING_SOIL or #scene.plants>=capacity then return false end
    if not name then return true end -- preparing mounds places no crop species
    local used,n={},0
    for _,v in ipairs(scene.plants) do
        local seed=v.plant_def and v.plant_def.seed
        if seed and not used[seed] then used[seed],n=true,n+1 end
    end
    return fitsCrops(used,n,name)
end

-- Native farmtiller collapses nearby soil, including mounds just across a tile
-- boundary. A standalone till order must leave existing planting sites alone.
local preserved={"soil","farm_plant","farm_debris"}
local function vacantForTill(p)
    return #TheSim:FindEntities(p.x,0,p.z,GetFarmTillSpacing(),nil,{"INLIMBO","FX"},preserved)==0
end

-- A player, loose item or debris can block the native till point temporarily.
-- Only existing crops or the tile population limit prove the marked layout is full.
local function markedLayoutFull(tiles,center,radius)
    local sawSlot=false
    local spacing=GetFarmTillSpacing()
    for _,tile in ipairs(tiles) do
        local scene=inspect(tile)
        if #scene.plants<capacity then
            for _,hole in ipairs(scene.holes) do
                if center:DistSq(hole:GetPosition())<=radius^2 then return false end
            end
        end
        for x=-1,1 do for z=-1,1 do
            local p=tile+Vector3(x*TILE_SCALE/3,0,z*TILE_SCALE/3)
            if center:DistSq(p)<=radius^2 then
                sawSlot=true
                if #scene.plants<capacity then
                    local occupied=false
                    for _,crop in ipairs(TheSim:FindEntities(p.x,0,p.z,spacing,{"farm_plant"},{"INLIMBO","FX","weed"})) do
                        if p:DistSq(crop:GetPosition())<spacing^2 then occupied=true;break end
                    end
                    if not occupied then return false end
                end
            end
        end end
    end
    return sawSlot
end

-- Count vacant grid sites before asking the native hoe whether it can act
-- right now. A blocked site stays in the order while other sites are worked.
local movableTillBlockers={"INLIMBO","FX","NOBLOCK","player","DECOR","walkableplatform","walkableperipheral",
    "isdead","soil","merm","_inventoryitem","locomotor"}
local function nextTillSite(h,tiles,center,radius,safe,options)
    local map=TheWorld.Map
    local origin=h.actor:GetPosition()
    local best,distance,pending
    local function add(site,d)
        if not safe(site.point) then return end
        if options then options[#options+1]=site end
        if not best or d<distance then best,distance=site,d end
    end
    for _,tile in ipairs(tiles) do
        if orderRoom(tile,inspect(tile)) then
            for x=-1,1 do for z=-1,1 do
                local p=tile+Vector3(x*TILE_SCALE/3,0,z*TILE_SCALE/3)
                local d=origin:DistSq(p)
                if (options or not best or d<distance) and (not center or center:DistSq(p)<=radius^2) and vacantForTill(p) then
                    if map:CanTillSoilAtPoint(p:Get()) then
                        pending=true
                        add({point=p},d)
                    elseif obstruction(p,center,radius) then
                        pending=true
                        add({point=p,clear=true},d)
                    elseif not pending and map:IsDeployPointClear(p,nil,GetFarmTillSpacing(),nil,nil,nil,movableTillBlockers) then
                        -- A loose item or a passing animal can expose this site
                        -- later. Buildings and other fixed obstacles occupy it.
                        pending=true
                    end
                end
            end end
        end
    end
    return best,pending
end

function Farm.OrderSlot(h,home,center,radius,name,safe,options)
    local map,tiles=TheWorld.Map,{}
    if not center then
        if not home then return end
        tiles=fields(h,home)
    else
        local cx,cz=map:GetTileCoordsAtPoint(center:Get())
        local span=math.ceil(radius/TILE_SCALE)+1
        for x=cx-span,cx+span do for z=cz-span,cz+span do
            if map:GetTile(x,z)==WORLD_TILES.FARMING_SOIL then
                tiles[#tiles+1]=Vector3(map:GetTileCenterPoint(x,z))
            end
        end end
    end
    if not name then return nextTillSite(h,tiles,center,radius,safe,options) end
    local best,rank,hasWork
    for _,tile in ipairs(tiles) do
        local scene=inspect(tile)
        if orderRoom(tile,scene,name) then
            for _,p in ipairs(positions(tile,scene,true,true)) do
                if not center or center:DistSq(p)<=radius^2 then
                    local hole=at(scene.holes,p)
                    local d=h.actor:GetPosition():DistSq(p)
                    hasWork=true
                    local clear=not hole and not map:CanTillSoilAtPoint(p:Get())
                    if (not clear or obstruction(p,center,radius)) and (not hole or h:available(hole)) and safe(p) then
                        local site={point=p,hole=hole,clear=clear,name=name}
                        if options then options[#options+1]=site end
                        if not best or hole and not best.hole or (hole~=nil)==(best.hole~=nil) and d<rank then
                            best,rank=site,d
                        end
                    end
                end
            end
        end
    end
    if not best and not hasWork and name and center then
        return nil,false,markedLayoutFull(tiles,center,radius)
    end
    return best,hasWork
end

function Farm.OrderSlotReady(site,name)
    local p=site.point
    local scene=inspect(p)
    if not orderRoom(p,scene,name) or at(scene.plants,p) or at(scene.debris,p) then return false end
    local hole=at(scene.holes,p)
    if site.hole then return hole==site.hole end
    return not hole and (name~=nil or vacantForTill(p)) and TheWorld.Map:CanTillSoilAtPoint(p:Get())
end

function Farm.OrderSown(h,p,name)
    local actual=at(inspect(p).plants,p)
    if not actual or actual.plant_def~=kinds[name] then return false end
    Giants.Planted(h,actual,actual.plant_def)
    -- Reconcile an autonomous batch when the player fills one of its slots.
    -- New orders outside a scheduled batch have no autonomous yield estimate.
    local batch=ledger().active[tileKey(p)]
    if batch then
        for _,slot in ipairs(batch.slots) do
            if slot.status=="planned" and p:DistSq(point(slot))<.025 then
                if slot.seed~=name then batch.profile=nil end
                slot.seed,slot.status=name,"sown"
                batch.planted=batch.planted+1
                Farm.Attach(h)
                track(h,batch,slot,actual)
                return true
            end
        end
    end
    actual:ListenForEvent("picked",function(_,data) Giants.Picked(h,actual,data) end)
    return true
end

local function availableWater(house,stock,tile,deadline)
    if stock.filled then return true end
    if stock.ice or stock.refill or stock.pondSoon then
        local ready,wait=Water.RefillHint(house,tile,deadline)
        if wait then
            local check=GetTime()+math.min(15,wait.wait)
            house.nextCropDeadline=math.min(house.nextCropDeadline or check,check)
        end
        return ready and (stock.can or Knowledge.Plan(house,"wateringcan")~=nil)
    end
end

local function seedSupply(house,stock,wanted)
    if not house.materialSources then return end
    local projected,steps=shallowcopy(stock),{}
    for name in pairs(wanted or kinds) do
        local all={}
        local step,n=house:materialSources(name,all)
        if step and n>0 then
            projected[name]=(stock[name] or 0)+n
            steps[name]=#all>0 and all or {step}
        end
    end
    if not next(steps) then return end
    local options={}
    for rank,choice in ipairs(seeds(house,projected)) do
        for _,p in ipairs(steps[choice.def.seed] or {}) do
            options[#options+1]={kind=p.kind,entity=p.entity,action=p.action or
                (p.kind=="material_pickup" and "PICKUP" or "PICK"),name=p.prefab,penalty=rank-1,plan=p}
        end
    end
    if #options==0 then return end
    local row=require("robot/methods").Select(house,house.context,"seed_supply",options,nil,false)
    return row and row.plan
end

local Crops=require("wicker_crop_group")

local function guardsFirst(debris)
    for i,v in ipairs(debris) do
        if i>1 and Crops.Guards(v) then table.remove(debris,i); table.insert(debris,1,v); return end
    end
end

local function harvestable(plant)
    local pick=plant.components.pickable
    return pick and plant:HasTag("pickable") and not plant:HasTag("weed") and not plant:HasTag("farm_plant_killjoy")
        and pick.caninteractwith and not pick.stuck and pick:CanBePicked()
end

local function access(h,entity,pt)
    local p=entity and entity:GetPosition() or pt
    if p and Hazard.At(p.x,p.z) then return false end
    return Dark.WorkAccess(h.actor,entity,pt,nil,nil,h)
end

function Farm.Observe(house,home,stock,options)
    house.tillDemand,house.fieldDoses=0,nil
    local carried={}
    Farm.Attach(house)
    local preferred=house.farmSubject
    house.farmStatus=preferred and "invalid" or nil
    house.nextCropDeadline=nil
    house.actor._wickerWaitingForCrops=nil
    local tiles=fields(house,home)
    -- Meals keep crop seed for replanting only while a bed exists.
    house.actor._wickerHasFarmland=#tiles>0
    local current=currentField(tiles,preferred)
    local focus=current[house.farmFocus] and house.farmFocus or preferred
    -- Resume the chosen spring before scoring new chores. A fresh supply
    -- estimate may have no route yet even when she is standing by the water.
    local pending=house.waterGoal and house.waterGoal.spring and Water.SpringTrip(house,home)
    if pending then
        for _,tile in ipairs(tiles) do
            if pending:DistSq(tile)<.01 then
                local ok,lamp=access(house,nil,tile)
                if ok or lamp then
                    local plot=tileKey(tile)
                    house.farmStatus="work"
                    return {tile=tile,plot=plot,round=current[plot] and current[focus] and preferred or plot,
                        action="water",waterTrip=true,urgent=true,urgency=96,eta=5,continuing=current[plot] or false,
                        distance=house.actor:GetPosition():Dist(tile),lamp=lamp,
                        reason=house.waterOutbound and "fill the watering can at the spring" or "bring spring water to the dry plot"}
                end
                break
            end
        end
        Water.CancelSpring(house,"plot unavailable or unsafe")
    end
    if #tiles==0 then return Giants.Observe(house,home,stock,nil,nil,nil,nil,nil,options) end
    -- A round spans the currently connected soil. A status from a later
    -- clear tile must never erase a dry plot or one with rotten plants.
    if current[preferred] and current[focus] then house.farmStatus="clear" end
    local function blocked(plot)
        if current[plot] and house.farmStatus=="clear" then house.farmStatus="blocked" end
    end
    local choices,remaining=seeds(house,stock)
    local gear=supplies(house)
    local canDig=house:held("shovel") or house:held("goldenshovel") or (stock.shovel or 0)>0
        or (stock.goldenshovel or 0)>0 or Knowledge.Plan(house,"shovel")~=nil
    local hasHoe
    local unload,unloadPlot,checkedStorage
    local function inventoryBlocked(plot,item)
        blocked(plot)
        if not house.storagePlan then return end
        if not checkedStorage then
            checkedStorage=true
            if item then house:needRoom(item) end
            local plan=house:storagePlan()
            unload=plan and plan.makesRoom and plan
        end
        if unload and (not unloadPlot or current[plot] and not current[unloadPlot]) then unloadPlot=plot end
    end
    local best=Giants.Observe(house,home,stock,current,inventoryBlocked,function(v,loose)
        if not loose and not Knowledge.FindTool(house,ACTIONS.HAMMER,v) and not Knowledge.Plan(house,"hammer") then return false end
        return access(house,v)
    end,blocked,nil,options)
    if best and best.processing then return best end
    local processing=Giants.Pending(TheWorld.components.wicker_hearth)
    local flyTends=house.flyTends
    local maturity={}
    local fallback,sowPick
    local score=best and best.urgency-best.distance/10
    if best and best.continuing then best.round=preferred;house.farmStatus="work" end
    local function candidate(tile,action,reason,priority,plant,stageLeft,supply,guard)
        local plot=tileKey(tile)
        local distance=house.actor:GetPosition():Dist(plant and plant:GetPosition() or tile)
        if supply then distance=house.actor:GetPosition():Dist(supply.entity:GetPosition())+supply.entity:GetPosition():Dist(tile) end
        local continuing=current[plot] or false
        local canApproach,lamp=access(house,plant,tile)
        if not canApproach and not lamp then
            if action~="fertilize" and action~="fertilizer_supply" then blocked(plot) end
            return
        end
        -- Fertilizer already in the chests is field care like any other. Left
        -- for idle time, 90 rot lay there while every crop gave back a single
        -- seed, the beds never filled, and she starved in winter (E05).
        if action=="fertilizer_supply" then
            if options then
                options[#options+1]={tile=tile,plot=plot,action=action,entity=plant,supply=supply,lamp=lamp,
                    distance=distance,reason=reason,urgency=1,eta=5}
                return
            end
            if not fallback or distance<fallback.distance then
                fallback={tile=tile,plot=plot,action=action,entity=plant,supply=supply,lamp=lamp,
                    distance=distance,reason=reason,urgency=1,eta=5}
            end
            return
        end
        local due
        if stageLeft then
            local slack=stageLeft-distance/math.max(1,house.actor.components.locomotor:GetRunSpeed())-8
            due=slack<=0
            local nextCheck=GetTime()+math.max(1,slack)
            house.nextCropDeadline=math.min(house.nextCropDeadline or nextCheck,nextCheck)
        end
        if current[plot] and house.farmStatus~="invalid" then house.farmStatus="work" end
        if continuing then priority=priority+5 end
        if due then priority=math.max(94,priority) end
        local fetching=action=="water" and house.waterGoal and house.waterGoal.tile:DistSq(tile)<.01
            and (house.waterOutbound or house.waterReturn)
        if fetching then priority=math.max(priority,96) end
        if options then
            options[#options+1]={tile=tile,plot=plot,round=current[plot] and current[focus] and preferred or plot,
                action=action,entity=plant,reason=reason,distance=distance,urgent=priority>=78,urgency=priority,
                eta=5,continuing=continuing,deadlineDue=due,waterTrip=fetching and true or nil,
                stageLeft=stageLeft,supply=supply,lamp=lamp,guard=guard}
            return options[#options]
        end
        local weight=priority-distance/10
        if action=="sow" or action=="seed_supply" then
            if not sowPick or weight>sowPick.weight then
                sowPick={weight=weight,tile=tile,plot=plot,round=current[plot] and current[focus] and preferred or plot,
                    action=action,entity=plant,reason=reason,distance=distance,urgent=priority>=78,urgency=priority,
                    eta=5,continuing=continuing,supply=supply,lamp=lamp}
            end
        end
        if not best or continuing and not best.continuing or continuing==(best.continuing or false) and
            (weight>score or weight==score and plant and best.entity and plant.GUID<best.entity.GUID) then
            best={tile=tile,plot=plot,round=current[plot] and current[focus] and preferred or plot,
                action=action,entity=plant,reason=reason,distance=distance,
                urgent=priority>=78,urgency=priority,eta=5,continuing=continuing,deadlineDue=due,waterTrip=fetching and true or nil,
                stageLeft=stageLeft,supply=supply,lamp=lamp}
            score=weight
        end
    end
    local function inspectField(tile)
        -- A teammate can dig up farming soil between cached tile scans.
        if TheWorld.Map:GetTileAtPoint(tile:Get())~=WORLD_TILES.FARMING_SOIL then return end
        local scene=inspect(tile)
        local plot=tileKey(tile)
        local deadline
        for _,plant in ipairs(scene.plants) do
            local managed=Farm.ManagedPlant(home,plant)
            if managed and harvestable(plant) and Crops.SafeToDisturb(house.actor,plant) then
                if not Crops.Ready(plant,maturity) then
                    house.actor._wickerWaitingForCrops=true
                elseif not processing then
                    if not house:available(plant) then blocked(plot)
                    elseif plant.is_oversized or house:canReceive(plant.plant_def.product) then
                        candidate(tile,"harvest","pick ripe crops in this field",82,plant)
                    else inventoryBlocked(plot) end
                end
            elseif managed and growing(plant) then
                local grow=plant.components.growable
                local left=grow and grow.targettime and math.max(0,grow.targettime-GetTime())
                if left then deadline=math.min(deadline or left,left) end
                if plant:HasTag("tendable_farmplant") and not plant:HasTag("weed") and not flyTends then
                    if house:available(plant) then candidate(tile,"tend","tend growing plant on farm tile",77,plant,left)
                    else blocked(plot) end
                end
            end
        end
        local batch=ledger().active[plot]
        if batch then
            reconcile(house,batch,scene)
            if ledger().active[plot]==batch then refreshLayout(house,batch,scene,choices,remaining,stock) end
            batch=ledger().active[plot]
        end
        if #scene.debris>0 then
            blocked(plot)
            guardsFirst(scene.debris)
            for _,v in ipairs(scene.debris) do
                if canDig and v.components.workable and v.components.workable:CanBeWorked()
                    and v.components.workable:GetWorkAction()==ACTIONS.DIG and house:available(v)
                    and Crops.SafeToDisturb(house.actor,v) then
                    local guard=Crops.Guards(v) or nil
                    candidate(tile,"clean","weeds or debris on farm tile",guard and 93 or 78,nil,nil,nil,guard)
                    break
                end
            end
        end
        local waterNeeded,rainPending=Moisture.Needs(tile)
        if not gear.skipWater and rainPending then blocked(plot) end
        if not gear.skipWater and waterNeeded then
            for _,v in ipairs(scene.plants) do
                if growing(v) then
                    if availableWater(house,gear,tile,deadline) then candidate(tile,"water","dry soil under growing crops",85,nil,deadline)
                    else blocked(plot) end
                    break
                end
            end
        end
        if #scene.plants>0 then
            local fertilizer,deficient,uses=Nutrients.Best(house,tile,scene.plants)
            if fertilizer then
                local option=candidate(tile,"fertilize","soil lacks nutrients for the next growth stage",80,nil,deadline)
                if option and uses then carried[option]={name=fertilizer.item.prefab,uses=uses,each=fertilizer.each} end
            elseif deficient then
                local step=Materials.FarmFertilizer(house,Nutrients.Shortfall(tile,scene.plants),stock)
                if step then candidate(tile,"fertilizer_supply","collect available fertilizer for this soil",76,step.entity,deadline,step)
                end
            end
        end
        local room,stockedSlot=false,false
        local missing
        if batch then
            for _,slot in ipairs(batch.slots) do
                if slot.status=="planned" then
                    room=true
                    if not reachableSlot(slot) then blocked(plot)
                    elseif (stock[slot.seed] or 0)<=Spend.Hold(house,slot.seed) then
                        missing=missing or {}
                        missing[slot.seed]=true
                    else
                        stockedSlot=true
                        if not processing and not at(scene.holes,point(slot)) then
                            house.tillDemand=house.tillDemand+1
                        end
                    end
                end
            end
            -- Fill the positions the batch left empty before leaving the bed.
            if not room and #choices>0 and #scene.plants<capacity and canTopUp(batch,choices) then
                local checks=house.topUpChecks or {}
                house.topUpChecks=checks
                local seen=checks[plot]
                if not seen or seen.batch~=batch.id or GetTime()>=seen.expires then
                    if hasHoe==nil then hasHoe=canHoe(house) end
                    -- Each open-site scan asks the map about every till point.
                    seen={batch=batch.id,expires=GetTime()+3,open=#openSites(batch,tile,scene,hasHoe)>0}
                    checks[plot]=seen
                end
                if seen.open then room,stockedSlot=true,true end
            end
        else
            if #scene.plants<capacity then
                if hasHoe==nil then hasHoe=canHoe(house) end
                room=#positions(tile,scene,hasHoe,true)>0
                -- An unplanned bed needs only its first usable opening.
                -- A ready hole permits planting by hand.
                if not processing and #choices>0 and #scene.holes==0
                    and (room or not hasHoe and #positions(tile,scene,true,true)>0) then
                    house.tillDemand=house.tillDemand+1
                end
            end
        end
        if room and not processing and not require("wicker_crop_group").NearRipe(tile) then
            local step
            if missing or #choices==0 then step=seedSupply(house,stock,missing) end
            if batch and stockedSlot or not batch and #choices>0 then candidate(tile,"sow","plant the next available slot",76)
            elseif step then candidate(tile,"seed_supply","collect planting seed for an open farm slot",74,step.entity,nil,step)
            elseif batch and missing then blocked(plot) end
        end
    end
    for _,tile in ipairs(tiles) do inspectField(tile) end
    if unload then
        for _,tile in ipairs(tiles) do
            if tileKey(tile)==unloadPlot then
                candidate(tile,"unload","make room for this field's crop harvest",55,unload.entity)
                break
            end
        end
    end
    if options then
        if preferred and house.farmStatus=="blocked" then
            for i=#options,1,-1 do
                local candidate=options[i]
                if not candidate.continuing and candidate.action~="harvest" and not candidate.guard then table.remove(options,i) end
            end
        end
        -- Protect only doses already in hand for reachable beds still
        -- offered after the field filter. Recompute on the next census.
        local used={}
        for _,option in ipairs(options) do
            local d=carried[option]
            if d then
                used[d.name]=(used[d.name] or 0)+d.uses
                house.fieldDoses=house.fieldDoses or {}
                house.fieldDoses[d.name]=math.ceil(used[d.name]/d.each)
            end
        end
        return options[1]
    end
    -- Sow the open slots in one pass. Watering, tending and weeding that are
    -- not yet due wait until the seeds are in, instead of breaking off after
    -- every mound; a due deadline still goes first.
    if sowPick and best and not best.waterTrip and not best.deadlineDue and (best.action=="water" or best.action=="tend" or best.action=="clean" and best.urgency<93) then
        sowPick.weight=nil
        best=sowPick
    end
    -- A blocked round keeps its field, except that ripe crops elsewhere at
    -- home never wait on it.
    if preferred and house.farmStatus=="blocked" and best and not best.continuing
        and best.action~="harvest" then return nil end
    return best or fallback
end

function Farm.Work(house,home,plan)
    Farm.Attach(house)
    local stock=house:counts()
    if type(plan)~="table" then plan=Farm.Observe(house,home,stock) end
    if not plan then return false end
    local canApproach,lamp=access(house,plan.entity,plan.tile)
    if not canApproach then
        if lamp then
            return require("wicker_light_control").Equip(house,lamp,plan.entity,plan.tile,function()
                if plan.entity and not plan.entity:IsValid() then return false end
                local lit,still=access(house,plan.entity,plan.tile)
                return not lit and still==lamp
            end,"EQUIP_FIELD_LIGHT")
        end
        return false,"field approach is no longer safe or lit"
    end
    if plan.action=="open_giant" or plan.action=="collect_giant" then return Giants.Work(house,home,plan,function(v) return access(house,v) end) end
    if plan.supply then
        local tile=plan.tile
        local nextCheck,needed=0,false
        return Materials.Take(house,plan.supply,function()
            if TheWorld.Map:GetTileAtPoint(tile:Get())~=WORLD_TILES.FARMING_SOIL then return false end
            local anchor=house.materialHome
            if house.currentHome then anchor=house.currentHome() end
            if not anchor or anchor:DistSq(home)>1 then return false end
            if GetTime()<nextCheck then return needed end
            nextCheck=GetTime()+.4
            local scene,counts=inspect(tile),house:counts()
            local source
            if plan.action=="fertilizer_supply" then
                local held,low=Nutrients.Best(house,tile,scene.plants)
                if low and not held then source=Materials.FarmFertilizer(house,Nutrients.Shortfall(tile,scene.plants),counts) end
            else
                local batch=ledger().active[plan.plot]
                if batch then
                    local name=plan.supply.prefab
                    for _,slot in ipairs(batch.slots) do
                        if reachableSlot(slot) and slot.seed==name and (counts[name] or 0)<=Spend.Hold(house,name)
                            and not at(scene.plants,point(slot)) and not at(scene.debris,point(slot)) then
                            source=seedSupply(house,counts,{[name]=true})
                            break
                        end
                    end
                elseif #seeds(house,counts)==0 and #scene.plants<capacity and #positions(tile,scene,canHoe(house),true)>0 then
                    source=seedSupply(house,counts)
                end
            end
            needed=source and source.entity==plan.supply.entity or false
            return needed
        end)
    end
    local tile=plan.tile
    if TheWorld.Map:GetTileAtPoint(tile:Get())~=WORLD_TILES.FARMING_SOIL then return Reasons.Say("field_gone",{x=tile.x,z=tile.z}) end
    local scene=inspect(tile)
    local batch=ledger().active[tileKey(tile)]
    if plan.action=="unload" then return house:deposit() end
    if plan.action=="harvest" then
        local plant=plan.entity
        local function ready()
            return plant:IsValid() and tileKey(plant:GetPosition())==plan.plot
                and harvestable(plant) and access(house,plant) and
                (plant.is_oversized or house:canReceive(plant.plant_def.product))
        end
        if not ready() then return Reasons.Say("crop_not_pickable",{crop=plant}) end
        local def=plant.plant_def
        watchHarvest(house)
        return house:action(plant,ACTIONS.PICK,nil,ready,function(a)
            if not a.wickerPicked then return false end
            for _,item in ipairs(a.wickerDropped or {}) do Giants.FieldPicked(house,def,item,plan.plot) end
            return true
        end,"HARVEST_FIELD_CROP")
    elseif plan.action=="tend" then
        local plant=plan.entity
        local function needed()
            if not (plant:IsValid() and plant:HasTag("tendable_farmplant") and not plant:HasTag("weed")
                and tileKey(plant:GetPosition())==tileKey(tile) and TheWorld.Map:GetTileAtPoint(tile:Get())==WORLD_TILES.FARMING_SOIL) then
                return Reasons.Say("crop_needs_no_tending",{crop=plant})
            end
            return access(house,plant) or Reasons.Say("dark_route",{crop=plant})
        end
        return needed() and house:action(plant,ACTIONS.INTERACT_WITH,nil,needed,function() return Farm.Tended(house,plant) end)
    elseif plan.action=="clean" then
        guardsFirst(scene.debris)
        for _,v in ipairs(scene.debris) do
            local function safe() return v:IsValid() and Crops.SafeToDisturb(house.actor,v) end
            if safe() and house:work(v,ACTIONS.DIG,"shovel",safe) then return true end
        end
        Reasons.Block("cannot_clear_debris",nil,{debris=#scene.debris})
        return false
    elseif plan.action=="water" then
        return irrigate(house,tile,batch,scene.plants,plan.orderNeeded)
    elseif plan.action=="fertilize" then
        return Nutrients.Apply(house,tile,function(name)
            if batch then batch.fertilizer[name]=(batch.fertilizer[name] or 0)+1 end
        end)
    end
    local choices,remaining=seeds(house,stock)
    if batch then
        local status=refreshLayout(house,batch,scene,choices,remaining,stock)
        if status=="budget" then return "continue" end
        if status then return false,"waiting for a valid crop layout",1,"farm" end
        batch=ledger().active[tileKey(tile)]
    end
    if batch then
        local open=false
        for _,slot in ipairs(batch.slots) do
            if slot.status=="planned" then open=true break end
        end
        if not open then topUp(house,batch,tile,scene,choices) end
    end
    if not batch then
        batch=nextBatch(house,tile,scene,choices,remaining,stock)
        if batch then planEmptyBeds(house,stock) end
    end
    if not batch then
        Reasons.Block("no_crop_layout",nil,{seeds=#choices,plants=#scene.plants,debris=#scene.debris})
    end
    return batch and sow(house,batch,scene,stock) or false
end
return Farm
