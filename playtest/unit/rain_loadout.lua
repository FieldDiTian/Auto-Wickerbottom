GetTime=GetTime or function() return 0 end
-- lua playtest/unit/rain_loadout.lua, from the project root.
package.path = "autonomous_wickerbottom/scripts/?.lua;" .. package.path

local Rain = require("wicker_rain")
local Dark = require("wicker_dark")
local Lights = require("wicker_equipped_light")
local function no() return false end
local function yes() return true end

EQUIPSLOTS = {HEAD="head", HANDS="hands", BODY="body"}
ACTIONS = {EQUIP={id="EQUIP"}}
TUNING = {WATERPROOFNESS_HUGE=.9, WATERPROOFNESS_MED=.5, TORCH_RADIUS={2,3,4,5},
    SEG_TIME=30, DAY_SEGS_DEFAULT=10, DUSK_SEGS_DEFAULT=4, NIGHT_SEGS_DEFAULT=2, TOTAL_DAY_TIME=480}
package.loaded.cooking = {}
package.loaded["prefabs/farm_plant_defs"] = {PLANT_DEFS={}}
local House = require("wicker_housework")
function GetValidRecipe() return nil end
TheWorld = {state={israining=true}, HasTag=no, components={wicker_survivor={}},
    Map={IsAboveGroundAtPoint=yes, IsPassableAtPoint=yes, IsPointNearHole=no}, Pathfinder={IsClear=yes}}
local function night(on)
    TheWorld.state.isday = not on
    TheWorld.state.isdusk = false
    TheWorld.state.isnight = on
end

local slots = {minerhat="head", eyebrellahat="head", umbrella="hands", torch="hands", lantern="hands",axe="hands",pickaxe="hands"}
local waterproof = {minerhat=.2, umbrella=.9, eyebrellahat=1}
local items, inv, actor, house, pending, id, store, reserves
local Vec = {}
Vec.__index = Vec
function Vector3(x,y,z) return setmetatable({x=x,y=y,z=z},Vec) end
function Vec:Get() return self.x,self.y,self.z end
function Vec.__add(a,b) return Vector3(a.x+b.x,0,a.z+b.z) end
function Vec.__sub(a,b) return Vector3(a.x-b.x,0,a.z-b.z) end
function Vec.__mul(a,n) return Vector3(a.x*n,0,a.z*n) end
function Vec:LengthSq() return self.x^2+self.z^2 end
function Vec:GetNormalized() return self*(1/math.sqrt(self:LengthSq())) end
function Vec:DistSq(b) return (self-b):LengthSq() end
function Vec:Dist(b) return math.sqrt(self:DistSq(b)) end
local fire, here = nil, Vector3(0,0,0)
local function firepit(x)
    local pos = Vector3(x,0,0)
    return {prefab="firepit", GUID=500, IsValid=yes, HasTag=no, GetPosition=function() return pos end,
        GetPhysicsRadius=function() return 1 end,
        components={burnable={burning=true, IsBurning=function(b) return b.burning end, fxchildren={{
                components={}, IsValid=yes, IsAsleep=no, Light={IsEnabled=yes, GetCalculatedRadius=function() return 9 end}}}},
            fueled={currentfuel=90, consuming=true, rate=1, rate_modifiers={Get=function() return 1 end}}}}
end
local function lightAt(pt)
    if TheWorld.state.isday or fire and fire.components.burnable:IsBurning() and pt:Dist(fire:GetPosition())<=4.5 then return .8 end
    for _,v in pairs(inv.equipslots) do
        if v.on and not v.fxAsleep and not v.components.fueled:IsEmpty() and here:Dist(pt)<=4 then return .8 end
    end
    return 0
end
TheSim = {GetLightAtPoint=function(_,x,y,z) return lightAt(Vector3(x,y,z)) end,
    FindEntities=function(_, x, y, z, radius, tags, omit, any)
        if fire and any and any[1] == "structure" then return {fire} end
        return {}
    end}
local function portable(a)
    local best, seconds, total = nil, 0, 0
    for _, v in ipairs(a.components.inventory:FindItems(function(i) return Dark.Portable[i.prefab] end)) do
        local n = v.components.fueled.currentfuel
        total = total+n
        if n > seconds then best, seconds = v, n end
    end
    return best, seconds, total
end
local function equip(v)
    local slot = slots[v.prefab]
    local old = inv.equipslots[slot]
    if old then old.on = false end
    inv.equipslots[slot] = v
    v.on = Dark.Portable[v.prefab] == true and not v.components.fueled:IsEmpty()
end
local function item(name, worn, fuel)
    id = id+1
    local eq = {equipslot=assert(slots[name]), IsRestricted=no}
    local v = {prefab=name, GUID=id, components={equippable=eq, inventoryitem={owner=actor}}, IsValid=yes}
    function eq:IsEquipped() return inv:GetEquippedItem(self.equipslot) == v end
    function v:HasTag(tag) return tag == "waterproofer" and waterproof[name] ~= nil end
    function v.components.inventoryitem:GetGrandOwner() return self.owner end
    if waterproof[name] then v.components.waterproofer = {GetEffectiveness=function() return waterproof[name] end} end
    if Dark.Portable[name] then
        v.components.fueled = {currentfuel=fuel or 100, maxfuel=100, rate=1, rate_modifiers={Get=function() return 1 end},
            IsEmpty=function(f) return f.currentfuel <= 0 end, GetPercent=function(f) return f.currentfuel / f.maxfuel end}
        local fx = {IsValid=yes, IsAsleep=function() return v.fxAsleep == true end,
            entity={GetParent=function() return v.on and actor end},
            Light={IsEnabled=function() return v.on end, GetRadius=function() return 4 end, GetCalculatedRadius=function() return 4 end}}
        if name == "torch" then v.fires = {{IsValid=yes, _light=fx}} else v._light = fx end
    end
    if name == "torch" then v.components.burnable = {IsBurning=function() return v.on end} end
    if name == "lantern" then v.components.machine = {IsOn=function() return v.on end} end
    items[#items+1] = v
    if worn then equip(v) end
    return v
end

local function reset(atNight)
    night(atNight)
    fire = nil
    items, id, pending, store, reserves = {}, 0, nil, {prefab="treasurechest"}, {}
    function store:GetPosition() return Vector3(3,0,0) end
    inv = {equipslots={}, GetEquippedItem=function(i, slot) return i.equipslots[slot] end,
        CanAcceptCount=function() return 1 end}
    function inv:FindItems(fn)
        local out = {}
        for _, v in ipairs(items) do
            if v.components.inventoryitem.owner == actor and fn(v) then out[#out+1] = v end
        end
        return out
    end
    function inv:FindItem(fn)
        for _, v in ipairs(items) do
            if v.components.inventoryitem.owner == actor and not v.components.equippable:IsEquipped() and fn(v) then return v end
        end
    end
    function inv:Has(name,wanted)
        local n=#self:FindItems(function(v) return v.prefab==name and not v.components.equippable:IsEquipped() end)
        return n>=wanted,n
    end
    function inv:GetWaterproofness()
        local result = 0
        for _, v in pairs(self.equipslots) do result = result+(waterproof[v.prefab] or 0) end
        return result
    end
    actor = {GetPosition=function() return here end, components={inventory=inv,temperature={GetCurrent=function() return 18 end},
        locomotor={GetRunSpeed=function() return 6 end},
        hunger={GetPercent=function() return .85 end}, builder={HasIngredients=no},
        moisture={GetMoisturePercent=function() return .6 end, GetWaterproofness=function() return math.min(1, inv:GetWaterproofness()) end}}}
    function actor:IsInLight()
        return lightAt(here)>0
    end
    house = {actor=actor, available=yes, inventoryAction=House.inventoryAction}
    -- Normal inventory action picker and BufferedAction validity boundary.
    -- The fixture applies the one native equipment-slot change only on settle.
    actor.components.playeractionpicker = {GetInventoryActions=function(_,v)
        return {{action=ACTIONS.EQUIP, item=v, validfn=function() return v.components.inventoryitem.owner == actor end}}
    end}
    house.findAction = function(actions, wanted)
        for _, action in ipairs(actions) do if action.action == wanted then return action end end
    end
    house.submit = function(action)
        assert(not pending, "one buffered EQUIP per step")
        pending = {item=action.item, valid=function() return action.validfn(action) end}
    end
    function house:reserved(name) return reserves[name] or 0 end
    function house:eachStock(visit)
        for _, v in ipairs(items) do
            local owner = v.components.inventoryitem.owner
            if not v.components.equippable:IsEquipped() and (owner == actor or owner == store) then visit(v, owner == actor) end
        end
    end
    function house:counts()
        local result = {}
        self:eachStock(function(v) result[v.prefab] = (result[v.prefab] or 0)+1 end)
        return result
    end
    function house:held(name)
        return inv:FindItems(function(v) return v.prefab == name end)[1]
    end
    function house:fetch(name, n, valid, eligible)
        assert(n == 1 and not pending)
        for _, v in ipairs(items) do
            if v.components.inventoryitem.owner == store and v.prefab == name and (not eligible or eligible(v)) then
                local function available()
                    return v.components.inventoryitem.owner == store and (not valid or valid()) and (not eligible or eligible(v))
                end
                if not available() then return false end
                pending = {item=v, valid=available, fetch=true}
                return true
            end
        end
        return false
    end
end

local function plan() return Rain.Plan(house, nil, Dark.Portable, portable) end
local function queue(want)
    local kind, v = plan()
    assert(kind == "equip" and v == want, "expected EQUIP "..want.prefab..", got "..tostring(kind).." "..tostring(v and v.prefab))
    assert(Rain.Work(house, kind, v, Dark.Portable) and pending and pending.item == want, "choice must queue its real slot change")
end
local function settle()
    local p = assert(pending)
    pending = nil
    if p.valid and not p.valid() then return false end
    if p.fetch then p.item.components.inventoryitem.owner = actor else equip(p.item) end
    return true
end
local function step(want)
    queue(want)
    assert(settle(), "loadout step became invalid before any observed change")
end

local function nearHome() return Rain.Plan(house, {x=0,y=0,z=0}, Dark.Portable, portable) end

-- The only active light is a torch. An umbrella can replace it only once
-- the miner's hat emits light. Both partial waterproofness values add up.
reset(true)
local torch, umbrella, miner = item("torch", true), item("umbrella"), item("minerhat")
step(miner)
assert(inv.equipslots.hands == torch and Lights.Active(actor, miner))
miner.fxAsleep = true
local waiting, blocked = plan()
assert(not Lights.Active(actor, miner) and (waiting ~= "equip" or blocked ~= umbrella),
    "a fueled hat with a sleeping light must not displace the only working torch")
miner.fxAsleep = false
queue(umbrella)
miner.fxAsleep = true
assert(not settle() and Lights.Active(actor, torch), "the other lamp stopped before the umbrella action settled")
miner.fxAsleep = false
step(umbrella)
assert(inv.equipslots.head == miner and Lights.Active(actor, miner) and actor.components.moisture:GetWaterproofness() == 1)
assert(plan() ~= "equip", "stable pair should not oscillate")

-- With a free head slot, establish full cover while the torch is still lit.
-- Then replace only the torch hand with the longer-lived lantern.
reset(true)
torch = item("torch", true, 12)
local lantern, eye = item("lantern", false, 100), item("eyebrellahat")
step(eye)
assert(inv.equipslots.hands == torch and Lights.Active(actor, torch))
step(lantern)
assert(inv.equipslots.head == eye and Lights.Active(actor, lantern))
assert(plan() ~= "equip", "full cover and the lantern already settled")

-- When the miner's hat is the only light the same two pieces need the
-- reverse order, otherwise changing hats would leave a dark interval.
reset(true)
miner, eye, lantern = item("minerhat", true), item("eyebrellahat"), item("lantern")
step(lantern)
assert(inv.equipslots.head == miner and Lights.Active(actor, lantern))
step(eye)
assert(inv.equipslots.hands == lantern and Lights.Active(actor, lantern))

-- A weather change between issuing EQUIP and committing it must not strip
-- away the sole flame. An already-worn umbrella remains available for rain
-- when the head slot can supply light.
reset(false)
torch, umbrella = item("torch", true), item("umbrella")
queue(umbrella)
night(true)
assert(not settle() and Lights.Active(actor, torch), "stale daytime action extinguished the only night light")
reset(false)
umbrella, torch, miner = item("umbrella", true), item("torch"), item("minerhat")
night(true)
step(miner)
assert(inv.equipslots.hands == umbrella and Lights.Active(actor, miner))

for _, atNight in ipairs({false, true}) do
    reset(atNight)
    torch = item("torch", false)
    local kind, target = plan()
    assert(kind ~= "equip" and kind ~= "fetch" and target ~= torch, "a torch provides no rain cover")
end

-- If both pairs are available, the higher waterproofness of an eyebrella
-- alone is not a reason to spend its durability in place of a regular umbrella.
do
    reset(false)
    local old,other=item("umbrella"),item("eyebrellahat")
    old.components.fueled={maxfuel=100,fueltype="USAGE",GetPercent=function() return .02 end}
    local kind,chosen=plan()
    assert(kind=="equip" and chosen==other,"never request an umbrella the equip action refuses")
    old.components.fueled.GetPercent=function() return .5 end
    assert(select(2,plan())==old,"a mended umbrella is usable immediately")
end
reset(false)
eye, umbrella = item("eyebrellahat"), item("umbrella")
step(umbrella)
assert(inv.equipslots.hands == umbrella)
local k, v = plan()
assert(v ~= eye, "ordinary umbrella should remain the preferred daylight cover")

do
    slots.strawhat,slots.winterhat,waterproof.strawhat="head","head",.2
    SEASONS={WINTER="winter",SUMMER="summer"}
    reset(false)
    local warm=item("winterhat",true)
    warm.components.insulator={IsType=yes,GetInsulation=function() return 120 end}
    local hand=item("umbrella",true)
    local straw=item("strawhat")
    straw.components.inventoryitem.owner=store
    assert(not nearHome(),"keep insulation while cold")
    actor.components.temperature.GetCurrent=function() return 35 end
    local action,piece=nearHome()
    assert(action=="fetch" and piece==straw and Rain.Work(house,action,piece,Dark.Portable))
    assert(settle())
    queue(straw)
    night(true)
    assert(not settle(),"do not take a daylight loadout into darkness")
    night(false)
    step(straw)
    assert(inv.equipslots.hands==hand and inv:GetWaterproofness()>=1 and not nearHome())
    equip(warm)
    house.rewarming=true
    assert(not nearHome(),"finish rewarming before changing insulation")
    house.rewarming=nil
    reserves.strawhat=1
    assert(not nearHome(),"keep reserved equipment for its owner")
end

reset(true)
fire=firepit(15)
torch, lantern, miner, eye, umbrella = item("torch", true), item("lantern"), item("minerhat"), item("eyebrellahat"), item("umbrella")
step(miner)
step(umbrella)
assert(inv.equipslots.hands == umbrella and inv.equipslots.head == miner and Lights.Active(actor, miner))
assert(plan() ~= "equip", "adequate regular umbrella pair should remain in use")

reset(false)
eye = item("eyebrellahat")
local theirs = item("eyebrellahat")
theirs.components.inventoryitem.owner = {prefab="wilson"}
eye.components.inventoryitem.owner = store
reserves.eyebrellahat = 1
k, v = nearHome()
assert(k ~= "fetch" and v ~= eye and v ~= theirs, "do not spend a team's last reserved eyebrella")
reserves.eyebrellahat = 0
k, v = nearHome()
assert(k == "fetch" and v == eye, "the spare from home is available if no umbrella can be used")
do
    local accepts=inv.CanAcceptCount
    inv.CanAcceptCount=function() return 0 end
    house.needRoom=yes
    assert(nearHome()=="fetch","a full resident can request room for a usable spare")
    reserves.eyebrellahat=1
    assert(nearHome()~="fetch","full packs do not bypass reservations")
    reserves.eyebrellahat=0
    inv.CanAcceptCount,house.needRoom=accepts,nil
end
assert(Rain.Work(house, k, v, Dark.Portable))
reserves.eyebrellahat = 1
assert(not settle(), "a new reservation before opening the chest protects the last spare")
reserves.eyebrellahat = 0
k, v = nearHome()
assert(k == "fetch" and v == eye and Rain.Work(house, k, v, Dark.Portable))
eye.components.inventoryitem.owner = theirs.components.inventoryitem.owner
assert(not settle(), "a teammate took the selected spare on the way to the chest")
k, v = nearHome()
assert(k ~= "fetch" and v ~= eye and v ~= theirs, "a teammate's private equipment is not home stock")
eye.components.inventoryitem.owner = store
k, v = nearHome()
assert(k == "fetch" and v == eye and Rain.Work(house, k, v, Dark.Portable) and settle())
step(eye)
assert(inv.equipslots.head == eye)

-- The native light field includes the torch itself. The equipment guard
-- must separately see a burning, adequately fueled fixed source before it
-- may retire that last torch, and must recheck it at the action frame.
reset(true)
torch, umbrella = item("torch", true), item("umbrella")
fire = firepit(0)
assert(Dark.AtRainRefuge(actor))
do
    local control=require("wicker_light_control")
    queue(umbrella)
    control.Request(actor,nil,Vector3(12,0,0))
    assert(not settle() and Lights.Active(actor,torch),"a newly accepted route needs its hand light")
    assert(not plan() and house.rainObservation.cover==umbrella,"carry the umbrella until the lit destination")
    assert(not house:inventoryAction(umbrella,ACTIONS.EQUIP,yes,"EQUIP_RAIN_GEAR"),
        "the furnace at departure cannot replace the torch on the road")
    control.Request(actor,nil,here)
    assert(not control.Walking(actor) and Rain.CanRetireLight(actor))
end
assert(not house:inventoryAction(umbrella, ACTIONS.EQUIP, yes, "UNRELATED_TOOL_ACTION"),
    "generic tool changes still preserve the only portable light")
queue(umbrella)
fire.components.burnable.burning = false
assert(actor:IsInLight() and not Dark.AtRainRefuge(actor), "torch is lit, independent fixed light is gone")
assert(not settle() and Lights.Active(actor, torch), "retain the torch after the fire goes out")
fire.components.burnable.burning = true
step(umbrella)
assert(inv.equipslots.hands == umbrella and not Lights.Active(actor) and actor:IsInLight())
k, v = plan()
assert(k == "hold_light", "remain inside fixed light until another safe alternative exists")
local acted, why, seconds, signal = Rain.Work(house, k, v, Dark.Portable)
assert(not acted and seconds > 0 and signal == "dark_light" and why)

-- A reachable firepit is fifteen units away. A usable head cover leaves the
-- already-lit lantern hand free and lets normal work continue at this site.
for _,fromChest in ipairs({false,true}) do
    reset(true)
    fire=firepit(15)
    lantern,umbrella,eye=item("lantern",true),item("umbrella"),item("eyebrellahat")
    if fromChest then eye.components.inventoryitem.owner=store end
    local refuge=assert(Dark.RainRefuge(house))
    assert(not refuge.here and refuge.distance>8)
    k,v=nearHome()
    if fromChest then
        assert(k=="fetch" and v==eye,"take the reachable spare instead of walking to the distant firepit")
        assert(Rain.Work(house,k,v,Dark.Portable) and settle())
    end
    step(eye)
    assert(inv.equipslots.hands==lantern and Lights.Active(actor,lantern) and not nearHome(),
        "the settled mobile pair must not dispatch another refuge or swap action")
end
reset(true)
fire=firepit(15)
lantern,umbrella,eye=item("lantern",true),item("umbrella"),item("eyebrellahat")
eye.components.inventoryitem.owner=store
reserves.eyebrellahat=1
k,v=nearHome()
assert(k=="refuge" and v.source==fire and not v.here,"keep the fixed-light fallback when the last Eyebrella is reserved")
print("PASS rain loadouts, real House equipment checks, native slots, continuous light and fixed-source loss")

-- Let the actual task machine park and resume the work record around a
-- multi-action rain preparation. The axe/pickaxe intention comes from House:work.
local Machine=require("wicker_task_state")
ACTIONS.CHOP,ACTIONS.MINE={id="CHOP"},{id="MINE"}
local function job(name,worn)
    reset(false)
    local id=name=="axe" and ACTIONS.CHOP or ACTIONS.MINE
    local machine=Machine.new(function() return 0 end,function() end)
    TheWorld.components.wicker_survivor.machine=machine
    local work={id="resources",reason=id.id,tier=1}
    local prepare={id="prepare_survival",reason="rain exposure",tier=3}
    local left=8
    local target={IsValid=yes,HasTag=no,components={workable={CanBeWorked=function()return left>0 end,
        GetWorkAction=function()return id end,GetWorkLeft=function()return left end}}}
    local tool=item(name,worn)
    tool.components.tool={CanDoAction=function(_,action) return action==id end, GetEffectiveness=function() return 1 end}
    actor.components.playeractionpicker.GetEquippedItemActions=function(_,v,hand)
        assert(v==target and hand==tool)
        return {{action=id,AddSuccessAction=function(a,f)a.workDone=f end,AddFailAction=function()end}}
    end
    local submit=house.submit
    house.submit=function(a)
        if a.action~=id then return submit(a) end
        local n=machine:BeginStep(id.id,target,0)
        assert(a.validfn())
        left=left-1
        target.components.workable.lastworker=actor
        a.workDone()
        assert(a.wickerEffect)
        machine:Result(n,true)
        machine:Confirm(true,"native work reduced workleft",{})
    end
    machine:Consider(work,{})
    local function act() return House.work(house,target,id,name) end
    local function changeRain(row,kind)
        local k,v=nearHome()
        assert(k==kind and v==row,("expected rain %s %s, got %s %s"):format(kind,row.prefab,tostring(k),tostring(v and v.prefab)))
        assert(Rain.Work(house,k,v,Dark.Portable))
        local token=machine:BeginStep(kind,row,0) -- drops Machine.choice after the preparation actually begins
        assert(settle())
        machine:Result(token,true)
        machine:Confirm(true,"slot or inventory changed",{})
    end
    return machine,work,prepare,tool,act,changeRain,target
end
for _,case in ipairs({{"axe",false},{"pickaxe",true}}) do
    local m,work,prep,tool,doWork,changeRain,target=job(case[1],true)
    umbrella,eye=item("umbrella"),item("eyebrellahat")
    if case[2] then eye.components.inventoryitem.owner=store end
    assert(doWork() and m.current.confirmed==1 and inv.equipslots.hands==tool)
    local kind,want=nearHome()
    assert(want==eye and kind==(case[2] and "fetch" or "equip"),"preserve an active daytime tool even in severe rain")
    m:Consider(prep,{})
    assert(m.choice and m.choice.old==house.workTool.task and m.current~=house.workTool.task)
    if case[2] then
        changeRain(eye,"fetch")
        assert(not m.choice and m.paused.resources==house.workTool.task,"work intent survives the actual chest action")
    end
    changeRain(eye,"equip")
    assert(not nearHome() and inv.equipslots.hands==tool and inv.equipslots.head==eye)
    m:Finish("completed","rain cover settled",{})
    assert(not nearHome(),"the between-tasks tick must not put an umbrella back into the working hand")
    m:Consider(work,{})
    assert(doWork() and m.current.confirmed==2 and inv.equipslots.hands==tool,"continue to work the same real target")
    target.IsValid=no
    kind,want=nearHome()
    assert(kind=="equip" and want==umbrella,"an obsolete target must not reserve the hand")
end

-- The fallback umbrella may already be worn when an actual work task requests
-- its tool. Cover stays on until a full non-hand replacement has settled.
local m,work,prep,axe,doWork,changeRain=job("axe",false)
umbrella,eye=item("umbrella",true),item("eyebrellahat")
assert(not doWork() and inv.equipslots.hands==umbrella,"keep cover while the head slot is unprotected")
m:Park("tool hand in use",4,nil,"held umbrella",{})
assert(select(2,nearHome())==eye)
m:Consider(prep,{})
changeRain(eye,"equip")
m:Finish("completed","ready",{})
m:Consider(work,{})
assert(doWork() and settle() and inv.equipslots.hands==axe,"now it is safe to use the axe")
assert(doWork() and not nearHome(),"the equipped axe does not provoke another umbrella swap")

m,work,prep,axe,doWork,changeRain=job("axe",true)
umbrella,eye=item("umbrella"),item("eyebrellahat")
eye.components.inventoryitem.owner=store
reserves.eyebrellahat=1
assert(doWork())
m:Consider(prep,{})
changeRain(umbrella,"equip")
m:Finish("completed","fallback cover",{})
m:Consider(work,{})
assert(not doWork() and inv.equipslots.hands==umbrella and not nearHome(),"no eyes available: keep ordinary rain cover")
reserves.eyebrellahat=0
house.available=function(_,target)return target~=store end
assert(not nearHome(),"an unavailable chest cannot displace the working fallback")
print("PASS work-tool rain cover: chopping, mining, chest withdrawal, scheduler preemption, fallback and resumed work")

do
    local machine,_,_,hoe,work=job("axe",true)
    local rainHat=item("eyebrellahat")
    local handCover=item("umbrella")
    assert(work())
    ACTIONS.TILL={id="TILL"}
    hoe.components.tool=nil
    hoe.components.farmtiller={}
    house.workTool={item=hoe,point=actor:GetPosition(),action=ACTIONS.TILL,task=machine.current,valid=yes}
    assert(select(2,nearHome())==rainHat,
        "a live tilling task keeps the hoe hand available and seeks head protection")
    assert(Rain.KeepCover(actor,handCover,hoe),
        "when the head slot is unprotected the tiller must respect severe rain")
end

-- A teammate can hand over cover while the actor is on her way to an item.
-- Use native-shaped loose inventory items and the regular route/ownership guard.
local function rainyGround(name)
    local v=item(name)
    v.components.inventoryitem.owner=nil;v.components.inventoryitem.canbepickedup=true
    v.IsInLimbo=no;v.HasOneOfTags=no;v.GetPosition=function()return here+Vector3(2,0,0) end
    actor.Transform={};actor.GetDistanceSqToInst=function(_,target)return here:DistSq(target:GetPosition()) end
    local before=TheSim.FindEntities
    TheSim.FindEntities=function(sim,x,y,z,r,tags,...)
        if tags and tags[1]=="_inventoryitem" then return {v} end
        return before(sim,x,y,z,r,tags,...)
    end
    house.pickup=function(_,target,valid)
        assert(valid());pending={item=target,valid=valid,fetch=true};return true
    end
    return v
end
reset(false)
local homeUmbrella=item("umbrella");homeUmbrella.components.inventoryitem.owner=store
local freeEye=rainyGround("eyebrellahat")
k,v=nearHome();assert(k=="pickup" and v==freeEye and Rain.Work(house,k,v,Dark.Portable))
local given=item("umbrella")
assert(not settle() and freeEye.components.inventoryitem.owner==nil)
k,v=nearHome();assert(k=="equip" and v==given)
reset(false)
homeUmbrella=item("umbrella");homeUmbrella.components.inventoryitem.owner=store
k,v=nearHome();assert(k=="fetch" and Rain.Work(house,k,v,Dark.Portable))
given=item("eyebrellahat")
assert(not settle() and nearHome()=="equip","a suitable gift even of a different prefab cancels the chest trip")
do
    reset(false)
    local spare=item("eyebrellahat")
    spare.components.inventoryitem.owner=store
    k,v=nearHome();assert(k=="fetch" and v==spare and Rain.Work(house,k,v,Dark.Portable))
    local other=rainyGround("eyebrellahat")
    assert(nearHome()=="pickup","a new search would prefer the loose hat")
    assert(settle() and spare.components.inventoryitem.owner==actor and not other.components.inventoryitem.owner,
        "a second equivalent source cannot interrupt a valid withdrawal")
    reset(false)
    spare=item("eyebrellahat");spare.components.inventoryitem.owner=store
    k,v=nearHome();assert(k=="fetch" and Rain.Work(house,k,v,Dark.Portable))
    TheWorld.state.israining=false
    assert(not settle(),"dry weather cancels the rain errand")
    TheWorld.state.israining=true
end
reset(false)
local previousRecipe=GetValidRecipe
GetValidRecipe=function(name)return name=="umbrella" and {name=name,ingredients={}} or nil end
actor.components.builder.HasIngredients=yes
local K=require("wicker_knowledge")
local previousPlan,previousCraft=K.Plan,K.Craft
K.Plan=yes;local validBuild
K.Craft=function(_,_,_,check)validBuild=check;return check() end
k,v=Rain.Plan(house,nil,Dark.Portable,yes)
assert(k=="craft" and Rain.Work(house,k,v,Dark.Portable) and validBuild())
do
    local old,has,round,mod=GetValidRecipe,inv.Has,RoundBiasedUp,actor.components.builder.ingredientmod
    local recipe={name="grass_umbrella",ingredients={{type="twigs",amount=4},{type="cutgrass",amount=3},{type="petals",amount=6}}}
    GetValidRecipe=function(name)
        if name=="grass_umbrella" then return recipe end
        if name=="torch" then return {ingredients={{type="cutgrass",amount=2},{type="twigs",amount=2}}} end
    end
    RoundBiasedUp=math.ceil
    actor.components.builder.ingredientmod=1
    local grass=4
    inv.Has=function(_,name,n) return n<=(name=="cutgrass" and grass or 6) end
    assert(Rain.Plan(house,nil,Dark.Portable,yes)~="craft","keep emergency light ingredients")
    grass=5
    local job,cover=Rain.Plan(house,nil,Dark.Portable,yes)
    assert(job=="craft" and cover=="grass_umbrella" and not validBuild(),"petals replace missing pig skin and silk")
    GetValidRecipe,inv.Has,RoundBiasedUp,actor.components.builder.ingredientmod=old,has,round,mod
end
given=item("eyebrellahat")
assert(not validBuild(),"a queued umbrella build must yield to the actual received head cover")
K.Plan,K.Craft,GetValidRecipe=previousPlan,previousCraft,previousRecipe
print("PASS rain cover sources, safe loose pickup and receipt of a substitute during fetch or build")
-- Rain in a lunar storm: goggles and rain hat took turns on her head for good.
do
    reset(false)
    STORM_TYPES={NONE=0,MOONSTORM=2}
    slots.goggles_hat="head"
    local Season=require("wicker_season_gear")
    local glasses,hat=item("goggles_hat"),item("eyebrellahat")
    glasses.HasTag=function(_,t) return t=="goggles" end
    actor.components.stormwatcher={stormlevel=1,currentstorm=STORM_TYPES.MOONSTORM}
    assert(Season.InStorm(actor))
    equip(glasses)
    local wet,cold=0,30
    local moisture,temperature=actor.components.moisture,actor.components.temperature
    actor.components.moisture=setmetatable({GetMoisturePercent=function() return wet end},{__index=moisture})
    local k,v=Rain.Plan(house,nil,Dark.Portable,yes)
    assert(not (k=="equip" and v==hat),"a little rain leaves the goggles on")
    assert(not Rain.OwnsHead(actor,hat),"and gives the head back to them")
    wet=.6
    k,v=Rain.Plan(house,nil,Dark.Portable,yes)
    assert(k=="equip" and v==hat,"soaked, she covers up")
    assert(Rain.OwnsHead(actor,hat) and not Rain.OwnsHead(actor,glasses),"and the hat stays until she is dry")
    wet=0
    assert(Rain.StormHead(actor,"head",hat),"a warm hat does not displace the goggles either")
    actor.components.temperature=setmetatable({GetCurrent=function() return cold end},{__index=temperature})
    cold=8;assert(Rain.StormHead(actor,"head",hat),"nor at 8 degrees: slow is worse than cold")
    cold=3;assert(not Rain.StormHead(actor,"head",hat),"about to freeze, it does")
    actor.components.temperature=temperature
    actor.components.stormwatcher.stormlevel=0;wet=0
    k,v=Rain.Plan(house,nil,Dark.Portable,yes)
    assert(k=="equip" and v==hat,"outside the storm nothing changes")
    actor.components.moisture,actor.components.stormwatcher=moisture,nil
    print("PASS goggles and rain hat do not take turns in a wet storm")
end
