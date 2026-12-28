local layout = dofile("autonomous_wickerbottom/scripts/wicker_home_layout.lua")
local machines = {}
local function distance2(a,b)
    return (a.x-b.x)^2 + (a.z-b.z)^2
end
local radius = 15 -- TUNING.FIRE_DETECTOR_RANGE
for _,v in ipairs(layout.fixtures) do
    if v.prefab=="firesuppressor" then
        assert(distance2(v,{x=0,z=0})<radius^2)
        for _,other in ipairs(layout.fixtures) do
            assert(v==other or distance2(v,other)>=4,other.prefab)
        end
        machines[#machines+1]=v
    end
end
assert(#machines==4)
local maximum = 0
local function check(p)
    local nearest = math.huge
    for _,m in ipairs(machines) do nearest=math.min(nearest,distance2(p,m)) end
    assert(nearest<radius^2,p.prefab or "uncovered field")
    maximum=math.max(maximum,nearest)
end
for _,v in ipairs(layout.fixtures) do check(v) end
for _,v in ipairs(layout.fields) do
    for dx=-2,2 do
        for dz=-2,2 do check({x=v.x+dx,z=v.z+dz}) end
    end
end
print("fixtures",#layout.fixtures,"fields",#layout.fields,"max distance",math.sqrt(maximum))

-- Reproduce the first sample during solo arrival, before the brain exists.
local survivor={soloPlayer=true}
local captured,sampler
local noop=function() end
local world={components={wicker_survivor=survivor,wicker_experience={enabled=true}},
    state={cycles=0},WatchWorldState=noop,ListenForEvent=noop,
    DoPeriodicTask=function(_,period,fn) if period==5 then sampler=fn end end}
local env=setmetatable({TheWorld=world,TheNet={IsDedicatedOfflineCluster=function() return true end},
    FOODTYPE=setmetatable({},{__index=function(_,key) return key end}),Shard_IsMaster=function() return false end,
    GetTick=noop,GetTime=function() return 0 end,GetPlayerClientTable=function() return {} end,
    TUNING={},TheSim={GetTimeScale=noop},print=noop,json={encode=function(row) captured=row;return "" end},
    WICKER_TRAINING_SOLO=true,EQUIPSLOTS={},GetTemperatureAtXZ=noop},{__index=_G})
env._G=env
local inv={equipslots={},GetEquippedItem=noop,Has=noop,FindItem=noop,food=12.5}
local actor={components={inventory=inv,hunger={},health={},sanity={},moisture={GetMoisture=noop},
    temperature={GetCurrent=noop},builder={IsBuildBuffered=noop}},
    sg={currentstate={name="wicker_shadow_arrival"}},HasTag=noop,GetBufferedAction=noop,
    IsInLight=noop,GetPosition=function() return {x=3,z=6} end,Transform={GetWorldPosition=noop}}
survivor.actor=actor
local modules={
    wicker_stock={eachStock=function(h,visit) visit(h.actor.components.inventory.food) end},
    wicker_strategy={Read=function(h,pos)
        assert(pos.x==3 and pos.z==6)
        local food
        h:eachStock(function(n) food=n end)
        return {hungerPerDay=75},food
    end},
    ["robot/ledger"]={FirePerNight=noop},wicker_survival={LightSupply=noop}}
env.require=function(name) return assert(modules[name],name) end
local function observed()
    setfenv(assert(loadfile("playtest/training/observe.lua")),env)()
    return captured.stock
end
assert(observed().food==12.5)
inv.food=0
assert(observed().food==0)
survivor.atlas={settle={stage="build"}}
assert(not observed())
survivor.atlas=nil
survivor.soloPlayer=false
assert(not observed())

-- At an existing home a shadow arrival can precede the brain by a frame.
-- Do not turn inherited food into apparent new production.
env.WICKER_TRAINING_SOLO=false
env.WICKER_EXISTING_HOME=true
world.state.cycles=377
inv.GetNumSlots=function() return 0 end
inv.GetOverflowContainer=noop
world.components.wicker_hearth={GetHome=function() return {x=3,z=6} end}
local bulb={prefab="lightbulb",components={stackable={StackSize=function() return 40 end},
    inventoryitem={owner={prefab="icebox"}}},
    ListenForEvent=function(self,event,fn) assert(event=="perished");self.perish=fn end}
local function fixture(name,food)
    return {prefab=name,IsValid=function() return true end,components={container={food=food,
        GetNumSlots=function() return 1 end,GetItemInSlot=function() return bulb end}},
        HasTag=function(_,tag) return tag=="structure" or name=="dragonflychest" and tag=="chest" end}
end
modules.wicker_home_range={StorageRadius=28,Entities=function(home,r)
    assert(home.x==3 and r==28)
    return {fixture("icebox",11),fixture("dragonflychest",8),fixture("cookpot",7)}
end}
modules.wicker_stock.eachStock=function(h,visit)
    visit(h.actor.components.inventory.food)
    for _,v in ipairs(h.stores or {}) do visit(v.components.container.food) end
end
modules.wicker_strategy.Read=function(h,pos)
    assert(pos==h.materialHome)
    local food=0
    h:eachStock(function(n) food=food+n end)
    return {hungerPerDay=75},food
end
inv.food=6
local first=observed()
assert(first.food==25 and first.coldBulbs==40 and captured.spoiledBulbs==0)
assert(bulb.perish)
bulb.perish(bulb)
sampler()
assert(captured.spoiledBulbs==40)
-- Driver can attach the brain a tick before House:scan fills its stores.
actor._wickerBrain={Home=world.components.wicker_hearth.GetHome,
    house={actor=actor,materialHome={x=3,z=6},eachStock=modules.wicker_stock.eachStock}}
assert(observed().food==25)
actor._wickerBrain=nil
world.components.wicker_hearth.GetHome=noop
assert(not observed())

-- Installed, enabled, and awake are different facts.
modules["components/burnable"]={Ignite=noop,StartWildfire=noop}
local function fixed(name,enabled,sleeping,guid)
    return {prefab=name,GUID=guid,components={},HasTag=noop,ListenForEvent=noop,
        GetPosition=function() return {x=6,z=3} end,
        Light={IsEnabled=function() return enabled end,GetCalculatedRadius=function() return 5 end},
        IsAsleep=function() return sleeping end}
end
env.WICKER_SV_TEMPLATE=false
env.TheNet.IsDedicatedOfflineCluster=function() return true end
world.components.wicker_hearth.GetHome=function() return {x=3,z=6} end
modules.wicker_home_range.Entities=function()
    return {fixed("mushroom_light2",true,false,1),fixed("mushroom_light",false,false,2),
            fixed("dragonflyfurnace",true,true,3)}
end
modules.wicker_home_range.FieldTiles=function() return {} end
setfenv(assert(loadfile("playtest/training/sv_home.lua")),env)()
local row=env.WICKER_SV_HOME()
assert(row.counts.dragonflyfurnace==1 and #row.lights==3)
assert(row.lights[1].on and row.lights[1].radius==5 and not row.lights[2].on and not row.lights[3].on)
-- A giant's blow and a fire count against the home. Her own hammer does not.
local on={}
local chest=fixed("treasurechest",false,false,9)
chest.HasTag=function(_,tag) return tag=="structure" end
chest.ListenForEvent=function(_,event,fn) on[event]=on[event] or {};table.insert(on[event],fn) end
modules.wicker_home_range.Entities=function() return {chest} end
assert(#env.WICKER_SV_HOME().harm==0)
local function push(event,data) for _,fn in ipairs(on[event]) do fn(chest,data) end end
local function by(name) return {prefab=name,HasTag=function(_,tag) return tag=="player" and name=="wickerbottom" end} end
push("worked",{worker=by("wickerbottom"),workleft=0})
assert(#env.WICKER_SV_HOME().harm==0,"she may take down her own chest")
push("worked",{worker=by("deerclops"),workleft=0})
push("onignite",{doer=by("firehound")})
local harm=env.WICKER_SV_HOME().harm
assert(#harm==2 and harm[1].cause=="smashed" and harm[1].by=="deerclops" and harm[1].x==6)
assert(harm[2].cause=="fire" and harm[2].by=="firehound")
env.WICKER_SV_TEMPLATE=true
assert(not pcall(setfenv(assert(loadfile("playtest/training/sv_home.lua")),env)))
