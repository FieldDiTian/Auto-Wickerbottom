-- The real crop planner fills every free position of a home bed: the layout
-- planting the most sites wins, random seeds take what a one- or two-crop mix
-- leaves, a running batch is topped up when positions open later, and a loose
-- item lying on a planned site is picked up instead of retiring the site.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local function noop() end
local function yes() return true end
local function no() return false end
function Vector3(x,y,z)
    local met={__add=function(a,b) return Vector3(a.x+b.x,0,a.z+b.z) end}
    return setmetatable({x=x,y=y,z=z,Get=function(p) return p.x,p.y,p.z end,
        DistSq=function(p,q) return (p.x-q.x)^2+(p.z-q.z)^2 end,
        Dist=function(p,q) return math.sqrt((p.x-q.x)^2+(p.z-q.z)^2) end},met)
end
TILE_SCALE=4
WORLD_TILES={FARMING_SOIL=1}
EQUIPSLOTS={HANDS=1}
ACTIONS={TILL={id="TILL"},PLANTSOIL={id="PLANTSOIL"}}
TUNING={FARM_PANT_OVERCROWDING_MAX_PLANTS=10,TOTAL_DAY_TIME=480,
    FARM_PLANT_DROUGHT_TOLERANCE=.1,SOIL_MAX_TEMP_DRY_RATE=-.05,NIGHT_SEGS_DEFAULT=2}
function GetFarmTillSpacing() return 1.25 end
local now=0
function GetTime() return now end
AllPlayers={}
local function def(name,season)
    return {seed=name.."_seeds",product=name,product_oversized=name.."_oversized",family_min_count=4,
        family_check_dist=4,good_seasons={[season]=true},moisture={drink_rate=-.01},nutrient_consumption={2,0,0},
        nutrient_restoration={false,true,true},grow_time={seed={360,480},sprout={650,950},small={400,600},med={200,350}}}
end
local defs={carrot=def("carrot","autumn"),corn=def("corn","spring"),potato=def("potato","autumn"),tomato=def("tomato","autumn")}
defs.randomseed={seed="seeds",is_randomseed=true,family_min_count=0,family_check_dist=0,good_seasons={},
    moisture={drink_rate=-.02},nutrient_consumption={0,0,0},nutrient_restoration={},
    grow_time={seed={360,480},sprout={0,0},small={0,0},med={0,0}}}
package.preload["prefabs/farm_plant_defs"]=function() return {PLANT_DEFS=defs} end
package.loaded.wicker_dark={WorkAccess=yes}
package.loaded.wicker_knowledge={Plan=noop,FindTool=noop}
package.loaded.wicker_materials={FarmFertilizer=noop,Take=no}
package.loaded.wicker_giant_harvest={Observe=noop,Pending=no,Planted=noop,Picked=noop,FieldPicked=noop,LeaveMixed=no}
package.loaded.wicker_farm_water={Supplies=function() return {water=0} end,RefillHint=noop,Work=no}
package.loaded.wicker_farm_nutrients={Stock=function() return {0,0,0} end,Best=noop,Shortfall=noop,Apply=no}
package.loaded.wicker_field_moisture={Needs=no}
package.loaded.wicker_spare_gear={Find=noop,Work=no}
package.loaded.wicker_crop_pick=noop
local Crops=require("wicker_crop_group")
Crops.NearRipe=no
local log={serial=0,active={},history={}}
local entities={}
local blockers={}
local function near(list,x,z)
    for _,v in ipairs(list) do
        local p=v:GetPosition()
        if (p.x-x)^2+(p.z-z)^2<1.25^2 then return v end
    end
end
TheSim={FindEntities=function(_,x,_,z,r,must,exclude,any)
    local v=near(any and entities or blockers,x,z)
    return v and {v} or {}
end}
TheWorld={state={season="autumn",remainingdaysinseason=18,cycles=0,time=0},
    Map={GetTileCoordsAtPoint=function(_,x,y,z) return math.floor((x+2)/4),math.floor((z+2)/4) end,
        GetTileAtPoint=function() return 1 end,
        CanTillSoilAtPoint=function(_,x,_,z) return not near(entities,x,z) and not near(blockers,x,z) end,
        GetEntitiesOnTileAtPoint=function() return entities end},
    components={wicker_hearth={farmPlans=log},wicker_experience={Predict=function(_,_,_,d) return d end},
        wicker_survivor={machine={current={id="farm"}}},farming_manager={GetTileNutrients=function() return 50,50,50 end}},
    PushEvent=noop}
local pos=Vector3(0,0,0)
local hoe={prefab="farm_hoe",IsValid=yes,HasTag=no,
    components={farmtiller={},inventoryitem={},equippable={IsRestricted=no}}}
local stock={}
local fetched,picked,tilled
local house={farmOrigin=pos,farmTiles={pos},nextFarmScan=math.huge,nearby={},
    actor={components={inventory={GetEquippedItem=function() return hoe end,CanAcceptCount=function() return 1 end},
    locomotor={GetRunSpeed=function() return 6 end}},GetPosition=function() return pos end,ListenForEvent=noop},
    counts=function() return stock end,reserved=function() return 0 end,target=function(_,_,n) return n end,
    held=function(_,name) return name=="farm_hoe" and hoe or nil end,available=yes,eachStock=noop,
    canReceive=yes,materialSources=noop}
-- Like the real fetch, nothing to do while she already carries the stack.
house.fetch=function(self,name,n) if self:held(name) then return false end fetched[#fetched+1]=name.."x"..n return true end
house.point=function(_,p) tilled=p return true end
house.pickup=function(_,v,needed,_,label) assert(label=="CLEAR_FARM_SLOT" and needed()) picked=v return true end
local Farm=require("wicker_farm")
local plan={tile=pos,action="sow"}
local function work() fetched,picked,tilled={},nil,nil return Farm.Work(house,pos,plan) end
local function mix(batch)
    local n,by=0,{}
    for _,slot in ipairs(batch.slots) do
        if slot.status=="planned" or slot.status=="sown" then n=n+1 by[slot.seed]=(by[slot.seed] or 0)+1 end
    end
    return n,by
end

-- Five strong carrot seeds and two off-season corn: the pair plants seven of
-- nine positions; two random seeds take the last two instead of leaving them bare.
stock={carrot_seeds=5,corn_seeds=2,seeds=6,preparedfood=0}
assert(work())
local batch=log.active["0,0"]
local n,by=mix(batch)
assert(batch.mode=="ordinary" and n==9 and by.carrot_seeds==5 and by.corn_seeds==2 and by.seeds==2,
    "fill all nine sites: two crops plus random filler")
print("PASS fill-first layout: the larger planting wins and random seed fills what a two-crop mix leaves")

-- Live case: four and three seeds of two crops, two of a third and no random
-- seed. The third crop fills the last two positions as filler outside the mix.
log.active={}
stock={carrot_seeds=4,corn_seeds=3,tomato_seeds=2,preparedfood=0}
assert(work())
batch=log.active["0,0"]
n,by=mix(batch)
assert(n==9 and by.carrot_seeds==4 and by.corn_seeds==3 and by.tomato_seeds==2,"a third crop fills the bed")
for _,slot in ipairs(batch.slots) do
    assert((slot.seed=="tomato_seeds")==(slot.filler==true),"only the third crop is filler")
end
assert(work())
n,by=mix(batch)
assert(n==9 and by.tomato_seeds==2,"filler does not count as a third crop when the plan is reviewed")
print("PASS a third seed type fills positions the two-crop mix leaves, without breaking the mix rule")

-- A giant plan that would leave a site empty loses to a full ordinary bed.
log.active={}
stock={potato_seeds=4,tomato_seeds=4,seeds=1,preparedfood=9}
house.eachStock=function(_,f) f({prefab="wateringcan",GUID=1,IsValid=yes,HasTag=function(_,t) return t=="wateringcan" end,
    components={fillable={},finiteuses={GetUses=function() return 40 end},wateryprotection={addwetness=25}}},true) end
assert(work())
batch=log.active["0,0"]
n=mix(batch)
assert(batch.mode=="ordinary" and n==9,"giants never cost the bed its full planting")
stock.seeds=0
log.active={}
assert(work())
assert(#log.active["0,0"].slots==8,"without filler the full eight-plant plan may still be a giant one")
print("PASS a giant layout is chosen only when it plants as many positions as the ordinary plan")

-- A running batch with three rooted carrots, two corn and four bare positions.
-- Seeds arrive later: the batch is topped up within its crop mix plus random filler.
log.active={}
house.eachStock=noop
local grid={}
for dx=-1,1 do for dz=-1,1 do grid[#grid+1]=Vector3(dx*4/3,0,dz*4/3) end end
table.sort(grid,function(a,b) return a.x<b.x or a.x==b.x and a.z<b.z end)
local function rooted(p,seed)
    local d=defs[seed:gsub("_seeds","")]
    return {plant_def=d,prefab="farm_plant_"..d.product,GUID=#entities+100,GetPosition=function() return p end,IsValid=yes,
        HasTag=function(_,tag) return tag=="farm_plant" end,ListenForEvent=noop,components={}}
end
entities={}
batch={id=7,tile="0,0",x=0,z=0,mode="ordinary",season="autumn",profile="p",started=0,slots={},
    water=0,fertilizer={},tended=0,planted=5,harvested=0,giant=0,missing=0,yield={},foodPotential=0}
for i=1,5 do
    local seed=i<=3 and "carrot_seeds" or "corn_seeds"
    batch.slots[i]={x=grid[i].x,z=grid[i].z,seed=seed,status="sown"}
    entities[i]=rooted(grid[i],seed)
end
log.active["0,0"]=batch
house.watchedCrops=nil
stock={carrot_seeds=0,potato_seeds=0,preparedfood=0}
assert(not Farm.Observe(house,pos,stock),"no seed for the open positions: nothing to sow")
stock={carrot_seeds=2,tomato_seeds=4,potato_seeds=0,seeds=2,preparedfood=0}
now=now+5
local observed=Farm.Observe(house,pos,stock)
assert(observed and observed.action=="sow","open positions and fitting seed make the bed unfinished")
assert(work())
n,by=mix(batch)
assert(n==9 and #batch.slots==9 and batch.profile==nil,"the four bare positions are planned")
assert(by.carrot_seeds==5 and by.corn_seeds==2 and by.seeds==2 and not by.tomato_seeds,
    "top-up keeps the two-crop mix; random seed fills the rest")
assert(#fetched>0,"seed for the new positions is fetched before the first mound")
print("PASS a running batch with bare positions is topped up with fitting seed before the bed counts as done")

-- The danger ring touches the first planned slot but leaves the bed centre
-- and other slots open. Keep the skipped seed assigned to that exact slot.
local open
for _,slot in ipairs(batch.slots) do if slot.status=="planned" then open=slot break end end
house.held=function(_,name) return name=="farm_hoe" and hoe or {prefab=name} end
do
    TheWorld.ismastersim=true
    TUNING.LUNARTHRALL_PLANT_RANGE=12
    local hooks={}
    require("wicker_brightshade").Register(function(prefab,fn) hooks[prefab]=fn end)
    local scale=14.8/math.sqrt(open.x^2+open.z^2)
    local plant={components={},IsValid=yes,IsInLimbo=no,HasTag=yes,
        GetPosition=function() return Vector3(open.x*scale,0,open.z*scale) end,
        ListenForEvent=function(self,_,fn) self.remove=fn end}
    hooks.lunarthrall_plant(plant)
    now=now+1
    assert(require("wicker_route_hazards").At(open.x,open.z))
    assert(work() and tilled and (tilled.x~=open.x or tilled.z~=open.z))
    assert(open.status=="planned")
    plant.remove()
    now=now+1
    assert(work() and tilled and tilled.x==open.x and tilled.z==open.z)
end

-- A seed dropped on a planned position blocks the hoe: pick it up, keep the slot.
local dropped={prefab="seeds",GetPosition=function() return Vector3(open.x,0,open.z) end,IsValid=yes,HasTag=no,
    HasOneOfTags=no,components={inventoryitem={}}}
blockers={dropped}
for _,slot in ipairs(batch.slots) do
    if slot.status=="planned" and slot~=open then slot.status="site unavailable" end
end
assert(work() and picked==dropped and open.status=="planned","the loose seed is collected with the native pickup")
local rock={prefab="rock1",GetPosition=dropped.GetPosition,IsValid=yes,HasTag=no,HasOneOfTags=no,components={}}
blockers={rock}
assert(not work() and open.status=="site unavailable","a boulder retires the site")
blockers={}
now=now+5
observed=Farm.Observe(house,pos,stock)
assert(observed and observed.action=="sow","once clear, the retired positions are offered again")
assert(work() and tilled,"and tilled for the batch")
assert(#batch.slots==9,"re-planned positions reuse their retired ledger rows")
print("PASS a loose item on a planned site is picked up; other blockers retire it until a later top-up")

-- Once harvesting has begun the batch winds down instead of rolling on.
for _,slot in ipairs(batch.slots) do if slot.status=="planned" then slot.status="site unavailable" end end
batch.harvested=1
now=now+5
assert(not Farm.Observe(house,pos,stock),"a batch in harvest is not topped up; the next batch fills the plot")
print("PASS top-up stops once a batch's harvest has begun")

-- No plan exists yet. Only the centre is unplanted, and a player dropped
-- grass there before the first scan. It must be counted as usable space.
now=now+6
log.active,entities={},{}
for i,p in ipairs(grid) do
    if i~=5 then entities[#entities+1]=rooted(p,"carrot_seeds") end
end
stock={carrot_seeds=1,preparedfood=1}
local grass={prefab="cutgrass",GetPosition=function() return pos end,IsValid=yes,HasTag=no,
    HasOneOfTags=no,components={inventoryitem={canbepickedup=true}}}
blockers={grass}
local function checkOrder(name)
    local site=Farm.OrderSlot(house,pos,nil,4,name,yes)
    assert(site and site.clear and site.point:DistSq(pos)<.01,"orders see the obstructed site")
end
TheWorld.Map.IsDeployPointClear=no
checkOrder("carrot_seeds")
checkOrder(nil)
observed=Farm.Observe(house,pos,stock)
assert(observed and observed.action=="sow" and work() and picked==grass and not tilled)
local slot=assert(log.active["0,0"].slots[1])
assert(slot.status=="planned" and slot.x==0 and slot.z==0)
local room,unloaded
house.actor.components.inventory.CanAcceptCount=function() return 0 end
house.needRoom=function(_,v) room=v end
house.deposit=function() unloaded=true;return true end
assert(work() and room==grass and unloaded and slot.status=="planned","free space without retiring the blocked slot")
house.actor.components.inventory.CanAcceptCount=function() return 1 end
blockers={}
assert(work() and tilled and tilled:DistSq(pos)<.01,"use the same site as soon as the grass is gone")
print("PASS grass before the first survey, sow/till orders, making pack space and resuming the same plot")

-- A lit bed can lie inside the reach of ivy outside that bed.
do
    log.active,entities,stock={},{},{shovel=1}
    TUNING.FARM_PLANT_DEFENDER_SEARCH_DIST=10
    house.materialSources=nil
    ACTIONS.DIG,ACTIONS.PICK={id="DIG"},{id="PICK"}
    house.actor.HasTag=no
    local function ripe(x)
        local v=rooted(Vector3(x,0,0),"potato_seeds")
        v.HasTag=function(_,k) return k=="farm_plant" or k=="pickable" end
        v.components.pickable={CanBePicked=yes,caninteractwith=true}
        return v
    end
    local function weed(x)
        return {GUID=75+x,IsValid=yes,GetPosition=function() return Vector3(x,0,0) end,
            HasTag=function(_,k) return k=="weed" or k=="farm_plant_killjoy" or k=="farm_plant" or k=="farm_plant_defender" end,
            components={burnable={},workable={CanBeWorked=yes,GetWorkAction=function() return ACTIONS.DIG end}}}
    end
    local outside,inside=weed(10.5),weed(1)
    local defenders={outside}
    local find=TheSim.FindEntities
    function TheSim:FindEntities(x,y,z,r,must,...)
        if not must or must[1]~="farm_plant_defender" then return find(self,x,y,z,r,must,...) end
        assert(r==10)
        local found={}
        for _,v in ipairs(defenders) do
            if v:GetPosition():DistSq(Vector3(x,y,z))<r*r then found[#found+1]=v end
        end
        return found
    end
    local function scan()
        now=now+5
        return Farm.Observe(house,pos,stock)
    end
    local check
    house.action=function(_,v,a,_,valid)
        assert(a==ACTIONS.PICK and valid())
        check=function() return Crops.Ready(v,nil,house.actor) and valid() end
        return true
    end
    house.work=function(_,v,a,_,valid) assert(a==ACTIONS.DIG and v==inside and valid());check=valid;return true end
    local danger,safe=ripe(1),ripe(-1.5)
    entities={danger}
    assert(not scan(),"do not harvest a crop that would trigger a snare")
    entities={danger,safe}
    assert(scan().entity==safe,"reachable food stays available")
    outside.components.burnable.burning=true
    local pick=scan()
    assert(pick.entity==danger and Farm.Work(house,pos,pick))
    outside.components.burnable.burning=false
    assert(not check(),"a live defender appeared during approach")
    house.actor.HasTag=function(_,k) return k=="plantkin" end
    assert(check(),"native immunity")
    house.actor.HasTag=no
    entities,defenders={inside,danger},{inside}
    local dig=scan()
    assert(dig.action=="clean" and Farm.Work(house,pos,dig))
    defenders[2]=outside
    assert(not check() and not scan(),"do not dig under another defender")
    entities,defenders={danger},{}
    assert(scan().action=="harvest")
    print("PASS crop-centred defender range, safe dig, live validation and resumed harvesting")
end
