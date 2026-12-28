-- Exercise the real trial observer without granting the actor any light.
local function noop() end
local function yes() return true end
local function run(delay,change,hat)
    local tick,row,frame,sample=-1
    local events,gaps,samples={},{},{}
    local survivor={}
    local travel={epoch=4,arrival={}}
    local world={components={wicker_survivor=survivor,wicker_experience={enabled=true},wicker_shard_travel=travel},
        state={cycles=1,isnight=true,phase="night"},WatchWorldState=noop,HasTag=noop}
    function world:ListenForEvent(name,fn)
        local previous=events[name]
        events[name]=previous and function(...) previous(...);fn(...) end or fn
    end
    function world:DoPeriodicTask(t,fn) if t==5 then sample=fn elseif t==1/30 then frame=fn end end
    local env=setmetatable({TheWorld=world,TheNet={IsDedicatedOfflineCluster=yes},FRAMES=1/30,
        FOODTYPE=setmetatable({},{__index=function(_,key) return key end}),Shard_IsMaster=noop,GetTick=function() return tick end,GetTime=function() return tick/30 end,
        GetPlayerClientTable=function() return {} end,TUNING={},print=noop,json={encode=function(r)
            if r.gapTick then gaps[#gaps+1]=r else
                row=r
                samples[#samples+1]=r
            end
            return ""
        end},
        TheSim={GetTimeScale=noop,GetLightAtPoint=function() return tick>=delay and .7 or 0 end},
        WICKER_TRAINING_SOLO=false,EQUIPSLOTS={HEAD="head",HANDS="hands"},GetTemperatureAtXZ=noop,
        require=function() return {LightSupply=noop} end},{__index=_G})
    env._G=env
    setfenv(assert(loadfile("playtest/training/observe.lua")),env)()
    local actor={GUID=20,IsValid=yes,HasTag=noop,GetBufferedAction=noop,sg={currentstate={name="idle"}},
        IsInLight=function() return tick>=delay end,GetPosition=function() return {x=1,z=1} end,
        Transform={GetWorldPosition=function() return 1,0,1 end},components={hunger={IsStarving=noop},health={},sanity={current=100,IsInsane=noop},
        temperature={GetCurrent=function() return 20 end,IsOverheating=noop},builder={IsBuildBuffered=noop}}}
    local fx={entity={GetParent=function() return actor end},IsValid=yes,IsAsleep=noop,
        Light={IsEnabled=yes,GetRadius=function() return 3 end}}
    local lamp={GUID=55,prefab=hat and "minerhat" or "lantern",IsValid=yes,_light=fx,
        components={fueled={IsEmpty=noop},equippable={IsEquipped=yes}}}
    actor.components.inventory={Has=noop,FindItem=noop,GetEquippedItem=function(_,slot)
        if slot==(hat and "head" or "hands") then return lamp end end}
    survivor.actor=actor
    for i=0,delay+1 do
        tick=i
        if not (change and change(i,actor,lamp,fx,travel,events,world)) then frame() end
    end
    sample()
    return row,gaps,samples
end
-- A quick retreat from acid rain can finish between regular five-second reports.
local _,_,handoff=run(3,function(i,a,l,f,t,e,w)
    if i==4 then w.components.wicker_survivor.actor=nil;a.IsValid=noop end
end)
assert(#handoff==4,"capture arrival, measured registration and departure once each")
assert(handoff[2].resident and handoff[2].travelEpoch==4 and handoff[2].tick==0)
assert(handoff[3].arrivalLight.frames==3 and handoff[3].tick==3)
assert(not handoff[4].resident and handoff[4].tick==4 and handoff[4].darkEdge.epoch==4)

local _,_,takeover=run(3,function(i,a,l,f,t) t.arrival=nil end)
assert(#takeover==2,"a local spawn keeps the original five-second sampling cadence")
local observed,gaps=run(4,function(i,a,l,f,t)
    t.arrival=nil
    a.components.health.currenthealth=0
    l.components.fueled.currentfuel=123
    if i==1 then a.IsInLight=yes elseif i==2 then a.IsInLight=function() return false end end
end)
assert(not observed.arrivalLight and math.abs(observed.shardDark-5/30)<1e-6)
assert(observed.maxDarkFrames==4 and run(150).maxDarkFrames==150 and run(151).maxDarkFrames==151)
local broken=run(240,function(i,a) a.IsInLight=function() return i==120 or i>=240 end end)
assert(broken.shardDark>5 and broken.maxDarkFrames==120)
assert(broken.darkEdge.epoch==4 and broken.darkEdge.head==120 and broken.darkEdge.tail==0 and broken.darkEdge.lit)
local stillDark=run(120,function(i,a) a.IsInLight=noop end)
assert(stillDark.darkEdge.head==122 and stillDark.darkEdge.tail==122 and not stillDark.darkEdge.lit)
assert(#gaps==2 and gaps[1].gapTick==0 and gaps[2].gapTick==2 and gaps[2].hp==0)
assert(gaps[1].hands.item=="lantern" and gaps[1].hands.fuel==123 and gaps[1].hands.attached
    and gaps[1].hands.enabled and gaps[1].field==0 and gaps[1].hands.radius==3)
local beforeDusk=run(151,function(i,a,l,f,t,e,w) w.state.isnight=false end)
assert(beforeDusk.maxDarkFrames==151 and not beforeDusk.arrivalLight)
local atLimit=run(90)
assert(atLimit.arrivalLight and atLimit.arrivalLight.frames==90 and math.abs(atLimit.shardDark-3)<1e-6)
assert(not run(91).arrivalLight)
assert(run(2,nil,true).arrivalLight.lamp=="minerhat")
local stale=run(3,function(i,actor)
    if i==0 then actor.IsInLight=function() return true end elseif i==1 then actor.IsInLight=function() return false end
    elseif i==3 then actor.IsInLight=yes end
end)
assert(stale.arrivalLight.frames==2 and stale.arrivalLight.ticks==3)
for _,change in ipairs({
    function(_,a,l) l.components.fueled.IsEmpty=yes end,
    function(_,a,l) l.components.equippable.IsEquipped=noop end,
    function(_,a,l) l.prefab="torch" end,
    function(_,a,l) l.GUID=56 end,
    function(_,a,l,f) f.Light.IsEnabled=noop end,
    function(_,a,l,f) f.IsAsleep=yes end,
    function(_,a,l,f) f.Light.GetRadius=function() return 0 end end,
    function(_,a,l,f,t) t.arrival=nil end,
    function(_,a,l,f,t,e,w) w.state.isnight=false end,
    function() return true end,
}) do
    assert(not run(3,function(i,...) if i==1 then return change(i,...) end end).arrivalLight)
end
local hit=run(3,function(i,a,l,f,t,e)
    if i==1 then e.attacked(a,{stimuli="darkness",damageresolved=25}) end
end)
assert(hit.shardDarkDamage==25 and not hit.arrivalLight)
local named=run(3,function(i,a,l,f,t,e)
    if i==1 then
        a.components.health.maxhealth=125
        e.healthdelta(a,{cause="DARKNESS",amount=-10,oldpercent=1,newpercent=115/125})
        e.attacked(a,{stimuli="darkness",damageresolved=10})
    end
end)
assert(math.abs(named.shardDarkDamage-10)<1e-6)
local lethal=run(3,function(i,a,l,f,t,e)
    if i==1 then
        a.components.health.maxhealth=125
        e.healthdelta(a,{cause="eyeplant",amount=-20,oldpercent=84.95/125,newpercent=64.95/125})
        e.healthdelta(a,{cause="NIL",amount=-100.05,oldpercent=64.95/125,newpercent=0})
        e.attacked(a,{stimuli="darkness",damageresolved=100.05})
    end
end)
assert(math.abs(lethal.shardDarkDamage-64.95)<1e-6)
local late=run(0,function(i,a) if i==1 then a.IsInLight=noop end end)
assert(not late.arrivalLight and late.shardDark>0)
