-- Exercise the actual crop planner and bounded experience component with
-- deterministic field observations, including poor yields from a giant plan.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
function Class(init)
    local c={}; c.__index=c
    return setmetatable(c,{__call=function(_,...) local obj=setmetatable({},c); init(obj,...); return obj end})
end
function Vector3(x,y,z)
    local met={__add=function(a,b) return Vector3(a.x+b.x,0,a.z+b.z) end}
    return setmetatable({x=x,y=y,z=z,Get=function(p) return p.x,p.y,p.z end,
        DistSq=function(p,q) return (p.x-q.x)^2+(p.z-q.z)^2 end},met)
end
TILE_SCALE=4
WORLD_TILES={FARMING_SOIL=1}
EQUIPSLOTS={HANDS=1}
ACTIONS={TILL={}}
TUNING={FARM_PANT_OVERCROWDING_MAX_PLANTS=10,TOTAL_DAY_TIME=480,
    FARM_PLANT_DROUGHT_TOLERANCE=.1,SOIL_MAX_TEMP_DRY_RATE=-.05,NIGHT_SEGS_DEFAULT=2}
function GetFarmTillSpacing() return 1.25 end
function GetTime() return 0 end
AllPlayers={}
local function def(name,nutrients,restores,drink)
    return {seed=name.."_seeds",product=name,product_oversized=name.."_oversized",family_min_count=4,
        family_check_dist=4,good_seasons={autumn=true},moisture={drink_rate=drink},nutrient_consumption=nutrients,
        nutrient_restoration=restores,grow_time={seed={360,480},sprout={650,950},small={400,600},med={200,350}}}
end
local defs={potato=def("potato",{0,0,4},{true,true},-.0075),tomato=def("tomato",{2,2,0},{[3]=true},-.035)}
defs.carrot=def("carrot",{1,0,0},{[2]=true},-.01)
package.preload["prefabs/farm_plant_defs"]=function() return {PLANT_DEFS=defs} end
local Experience=require("components/wicker_experience")
package.loaded.wicker_dark={WorkAccess=function() return true end}
local Farm=require("wicker_farm")
local log={serial=0,active={},history={}}
local entities={}
TheWorld={state={season="autumn",remainingdaysinseason=18,cycles=0,time=0},
    Map={GetTileCoordsAtPoint=function(_,x,y,z) return x,z end,GetTileAtPoint=function() return 1 end,
        CanTillSoilAtPoint=function() return true end,GetEntitiesOnTileAtPoint=function() return entities end},
    components={wicker_hearth={farmPlans=log},wicker_experience=Experience(),wicker_survivor={machine={current={id="farm"}}},
        farming_manager={GetTileNutrients=function() return 9,9,17 end}},PushEvent=function() end}
local pos=Vector3(0,0,0)
local hoe={prefab="farm_hoe",IsValid=function()return true end,HasTag=function()return false end,
    components={farmtiller={},inventoryitem={},equippable={IsRestricted=function()return false end}}}
local house={farmOrigin=pos,nearby={},actor={components={inventory={GetEquippedItem=function() return hoe end},
    locomotor={GetRunSpeed=function() return 6 end}},ListenForEvent=function() end},
    counts=function() return {potato_seeds=4,tomato_seeds=4,preparedfood=4} end,
    reserved=function() return 0 end,target=function(_,name,n) return n end,
    held=function(_,name) return name=="farm_hoe" and {} end,
    available=function() return true end,
    eachStock=function(_,f) f({prefab="wateringcan",GUID=500,IsValid=function() return true end,HasTag=function(_,tag) return tag=="wateringcan" end,
        components={fillable={},finiteuses={GetUses=function() return 40 end},wateryprotection={addwetness=25}}},true) end,
    point=function() return true end}
local fetched={}
house.fetch=function(_,name,n) fetched[#fetched+1]=name.."x"..n; return true end
local plan={tile=pos,action="sow"}
local function plant() assert(Farm.Work(house,pos,plan)); return log.active["0,0"] end
local first=plant()
assert(first.mode=="giant" and #first.slots==8)
-- Before the first mound she takes every species the bed needs, one
-- pantry stop per species, starting with the first by name.
local species={}
for _,s in ipairs(first.slots) do species[s.seed]=(species[s.seed] or 0)+1 end
local firstName
for name in pairs(species) do if not firstName or name<firstName then firstName=name end end
assert(fetched[1]==firstName.."x"..math.min(4,species[firstName]),tostring(fetched[1]))
local key=first.profile
first.planted,first.water,first.tendingSeconds=8,32,96
first.fertilizer={poop=3}
for i,s in ipairs(first.slots) do
    s.status="sown"
    local p=Vector3(s.x,0,s.z)
    local d=s.seed=="potato_seeds" and defs.potato or defs.tomato
    entities[i]={plant_def=d,GetPosition=function() return p end,HasTag=function(_,tag) return tag=="farm_plant" end,
        ListenForEvent=function(v,_,cb) v.picked=cb end}
end
house.watchedCrops=nil
Farm.Attach(house)
TheWorld.state.cycles=4
for _,v in ipairs(entities) do
    v:picked({picker=house.actor,loot={{prefab=v.plant_def.product,components={}}}})
end
local model=TheWorld.components.wicker_experience
assert(not next(log.active) and #log.history==1 and first.foodPotential==8 and first.giant==0)
assert(model.models[key].foodPerPlant.n==1)
assert(model:Predict(key,"foodPerPlant",2.75)==2.75)
local saved=model:OnSave()
model=Experience()
model:OnLoad(saved)
model:SetLearning(true)
TheWorld.components.wicker_experience=model
assert(model:Predict(key,"foodPerPlant",2.75)==1)
entities={}
assert(plant().mode=="ordinary")
log.active={}
house.farmOrigin=Vector3(20,0,0)
assert(plant().mode=="giant")
print("PASS observed crop yield changes the feasible batch after reload; a relocated home uses its own defaults")

-- Two high-priority seeds are scarce. A lower-ranked abundant third seed
-- can fill a real plot when paired with the best of the scarce alternatives.
log.active={}
local stock={potato_seeds=1,tomato_seeds=1,carrot_seeds=8,preparedfood=0}
house.counts=function() return stock end
house.target=function(_,name,n) return ({potato=12,tomato=11,carrot=5})[name] or n end
local batch=plant()
local function mix(batch)
    local active={}
    for _,slot in ipairs(batch.slots) do
        if slot.status=="planned" or slot.status=="sown" then active[slot.seed]=(active[slot.seed] or 0)+1 end
    end
    return active
end
local selected=mix(batch)
assert(batch.mode=="ordinary" and selected.potato_seeds==1 and selected.carrot_seeds==8 and not selected.tomato_seeds,
    "compare pairs beyond the two highest ranked individual crops")

-- Simulate loading a fully supplied legacy ordinary layout containing three
-- types: fix just the pending mix even if season and inventory are unchanged.
local fixed=batch.slots[1]
fixed.status="sown"
batch.planted=1
local existing=Vector3(fixed.x,0,fixed.z)
entities={{plant_def=defs.potato,GetPosition=function() return existing end,
    HasTag=function(_,tag) return tag=="farm_plant" end,ListenForEvent=function() end}}
stock.potato_seeds,stock.tomato_seeds,stock.carrot_seeds=3,3,6
batch.slots[2].seed="potato_seeds"
batch.slots[3].seed="tomato_seeds"
house.watchedCrops=nil
assert(plant()==batch and batch.slots[1]==fixed and fixed.status=="sown" and fixed.seed=="potato_seeds")
selected=mix(batch)
assert(selected.potato_seeds==4 and selected.carrot_seeds==5 and not selected.tomato_seeds and batch.profile==nil,
    "keep planted potato and reconsider all legal partners after reload")

-- Already-sown members keep the crop mix in a later seasonal replan even when
-- the abundant third crop now scores better and both original seeds run out;
-- that crop only fills the open positions.
local second
for _,slot in ipairs(batch.slots) do if slot.seed=="carrot_seeds" then second=slot;break end end
second.status="sown"
batch.planted=2
local p2=Vector3(second.x,0,second.z)
entities[2]={plant_def=defs.carrot,GetPosition=function() return p2 end,
    HasTag=function(_,tag) return tag=="farm_plant" end,ListenForEvent=function() end}
stock.potato_seeds,stock.carrot_seeds,stock.tomato_seeds=0,0,40
TheWorld.state.season="winter"
Farm.Work(house,pos,plan)
assert(batch.layoutSeason=="winter" and fixed.status=="sown" and second.status=="sown")
-- The third crop only fills open positions: it is filler outside the mix.
for _,slot in ipairs(batch.slots) do
    if slot.seed=="tomato_seeds" then assert(slot.filler and slot.status=="planned") end
end

-- A save with three existing living crops keeps their identities, coordinates
-- and receipts. No crop joins its mix; open sites only take filler.
local third=batch.slots[2]
third.seed,third.status,third.filler="tomato_seeds","sown",nil
local p3=Vector3(third.x,0,third.z)
entities[3]={plant_def=defs.tomato,GetPosition=function() return p3 end,
    HasTag=function(_,tag) return tag=="farm_plant" end,ListenForEvent=function() end}
batch.planted=3
house.watchedCrops=nil
Farm.Work(house,pos,plan)
assert(log.active["0,0"]==batch and fixed.status=="sown" and second.status=="sown" and third.status=="sown")
for _,slot in ipairs(batch.slots) do
    assert(slot.status~="planned" or slot.filler,"legacy third crop must not grow the mix; open sites take filler only")
end
print("PASS ordinary three-seed selection, supply-aware pair, rooted crops on replan, and legacy mixed batch")

log.active={}
stock={potato_seeds=5}
house.reserved=function(_,name) return name=="potato_seeds" and 1 or 0 end
entities={}
for dx=-1,1 do for dz=-1,1 do
    local p=Vector3(dx*4/3,0,dz*4/3)
    entities[#entities+1]={prefab="farm_soil",GetPosition=function()return p end,IsValid=function()return true end,
        HasTag=function(_,tag)return tag=="soil" end}
end end
local quantity,canWithdraw
house.fetch=function(_,name,n,valid)
    assert(name=="potato_seeds" and valid())
    quantity,canWithdraw=n,valid
    return true
end
assert(Farm.Work(house,pos,plan) and quantity==4,"pack all seeds for the chosen crop in a single fridge visit")
stock.potato_seeds=4
assert(not canWithdraw(),"teammate taking seeds during the trip protects the last reserved seed")
assert(Farm.Work(house,pos,plan) and quantity==3)
print("PASS one seed withdrawal per crop batch, fresh stock check and teammate reserve")
