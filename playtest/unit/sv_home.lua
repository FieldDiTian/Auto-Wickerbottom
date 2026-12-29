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
modules["components/burnable"]={Ignite=function(c) c.burning=true end,StartWildfire=noop}
modules["components/health"]={DoDelta=function(c,amount)
    c.inst:PushEvent("healthdelta",{oldpercent=.9,newpercent=.9+amount,afflicter={prefab="hound"}})
end}
modules["components/workable"]={WorkedBy_Internal=function(c,worker,n)
    c.workleft=c.workleft-n
    c.inst:PushEvent("worked",{worker=worker,workleft=c.workleft})
end}
modules.wicker_home_range.Contains=function(home,p,r) return distance2(home,p)<=r*r end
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
-- Register a wall or a loose object after starting a fresh trial.
local function trial(tag)
    local on={}
    local v=fixed("test",false,false,9)
    v.Transform=true
    v.IsValid=function() return true end
    v.HasTag=function(_,name) return tag==name end
    v.components.health={}
    v.ListenForEvent=function(_,event,fn) on[event]=on[event] or {};on[event][fn]=true end
    v.RemoveEventCallback=function(_,event,fn) on[event][fn]=nil end
    v.PushEvent=function(_,event,data) for fn in pairs(on[event] or {}) do fn(v,data) end end
    modules.wicker_home_range.Entities=function() return {v} end
    local harm=env.WICKER_SV_HOME().harm
    assert(#harm==0)
    return v,harm
end
local function by(name) return {prefab=name,HasTag=function(_,tag) return tag=="player" and name=="wickerbottom" end} end
local chest,harm=trial("structure")
local nativeWork=modules["components/workable"].WorkedBy_Internal
local w={inst=chest,workleft=4}
local worked=modules["components/workable"].WorkedBy_Internal
env.ACTIONS={DIG={}}
local tag=chest.HasTag
chest.HasTag=function(_,t) return t=="farm_plant" or t=="farm_plant_killjoy" end
worked({inst=chest,workleft=1,GetWorkAction=function() return env.ACTIONS.DIG end},by("wickerbottom"),1)
chest.HasTag=tag
worked(w,by("deerclops"),0)
assert(#harm==0)
worked(w,by("wickerbottom"),1)
worked(w,by("deerclops"),3)
assert(#harm==1 and harm[1].cause=="hit" and harm[1].by=="wickerbottom" and harm[1].x==6)
local function reset()
    modules["components/workable"].WorkedBy_Internal=nativeWork
    modules["components/burnable"].Ignite=function(c) c.burning=true end
    setfenv(assert(loadfile("playtest/training/sv_home.lua")),env)()
end
reset()
local tree,impacts=trial("resource")
local chop=modules["components/workable"].WorkedBy_Internal
local trunk={inst=tree,workleft=2}
chop(trunk,by("shadowmeteor"),1)
chop(trunk,by("shadowmeteor"),1)
assert(#impacts==2 and impacts[1].cause=="hit" and impacts[2].cause=="smashed")
chop({inst=tree,workleft=4},by("deerclops"),1)
chop({inst=tree,workleft=4},by("bearger"),1)
assert(#impacts==3 and impacts[3].by=="deerclops")
reset()
local wall,loss=trial("wall")
wall:PushEvent("healthdelta",{oldpercent=.8,newpercent=.9})
assert(#loss==0)
local delta=modules["components/health"].DoDelta
wall:PushEvent("healthdelta",{oldpercent=.9,newpercent=.85,afflicter=by("shadowmeteor")})
delta({inst=wall},-.01)
assert(#loss==2 and loss[2].by=="hound")
reset()
env.TheSim.FindEntities=function() return {} end
local loose,fire=trial("resource")
local ignite=modules["components/burnable"].Ignite
loose.GetPosition=function() return {x=42,z=80,DistSq=distance2} end
ignite({inst=loose},false,nil,by("firehound"))
assert(#fire==0)
loose.GetPosition=function() return {x=6,z=3,DistSq=distance2} end
ignite({inst=loose},false,nil,by("firehound"))
assert(#fire==1 and fire[1].cause=="fire" and fire[1].by=="firehound")
reset()
local flame,flight=trial("fire")
modules["components/workable"].WorkedBy_Internal({inst=flame,workleft=3},by("shadowmeteor"),1)
local step,stopped
flame.prefab="houndfire"
flame.GetPosition=function() return {x=42,z=6,DistSq=distance2} end
flame.DoTaskInTime=noop
flame.DoPeriodicTask=function(_,_,fn)
    step=fn
    return {Cancel=function() stopped=true end}
end
modules["components/burnable"].Ignite({inst=flame})
flame:PushEvent("on_loot_dropped",{dropper=by("firehound")})
step()
assert(#flight==1 and flight[1].by=="shadowmeteor","outside on release")
flame.GetPosition=function() return {x=30,z=6,DistSq=distance2} end
step()
step()
assert(#flight==2 and flight[2].by=="firehound" and stopped,"crossed into the home while burning")
env.WICKER_SV_TEMPLATE=true
assert(not pcall(setfenv(assert(loadfile("playtest/training/sv_home.lua")),env)))
