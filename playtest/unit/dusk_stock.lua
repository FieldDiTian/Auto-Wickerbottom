-- Exercise the real offline observer while the resident owns the cave shard.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local t,epoch,home,row=300,1,{}
local function yes() return true end
local function no() return false end
WICKER_EXISTING_HOME=true
TheNet={IsDedicatedOfflineCluster=yes}
TheSim={GetTimeScale=function() return 1 end}
Shard_IsMaster=yes
GetPlayerClientTable=function() return {} end
GetTime=function() return t end
GetTick=function() return t*30 end
FRAMES=1/30
TUNING={TOTAL_DAY_TIME=480,SEG_TIME=30}
FUELTYPE={BURNABLE="BURNABLE"}
FOODTYPE=setmetatable({},{__index=function(_,k) return k end})
local travel={epoch=epoch,OwnsPlayer=no}
local dusk,sample
TheWorld={state={time=.6,cycles=1,season="winter"},HasTag=no,
    components={wicker_survivor={},wicker_experience={enabled=true},wicker_shard_travel=travel,
        wicker_hearth={GetHome=function() return home end}},
    WatchWorldState=function(_,phase,cb) if phase=="isdusk" then dusk=cb end end,
    DoTaskInTime=no,DoPeriodicTask=function(_,delay,cb) if delay==5 then sample=cb end end}
json={encode=function(v) row=v;return "" end}
local function item(name,count,kind,locked)
    return {prefab=name,IsValid=yes,components={inventoryitem={islockedinslot=locked},
        fuel={fueltype=kind or "BURNABLE",fuelvalue=60},stackable={StackSize=function() return count end}}}
end
local slots={item("log",5),item("twigs",20,nil,true),item("lightbulb",50,"CAVE"),item("wicker_summoning_papyrus",30)}
local function store(busy,readonly)
    return {prefab="treasurechest",IsValid=yes,components={container={
        IsOpenedByOthers=function() return busy end,readonlycontainer=readonly,
        GetNumSlots=function() return #slots end,GetItemInSlot=function(_,i) return slots[i] end}}}
end
local bin=store()
local stores={bin,store(true),store(false,true)}
package.loaded.wicker_home_range={StorageRadius=28,Entities=function() return stores end}
package.loaded.wicker_inventory={IsPlayerSupply=function(name) return name=="wicker_summoning_papyrus" end,AtHome=yes}
package.loaded.wicker_strategy={SEGS={winter={night=4,dusk=2}}}
TheWorld.state.isdusk=true
dofile("playtest/training/observe.lua")
sample()
assert(row.dusk and row.dusk.day==2 and row.dusk.sim==300 and row.dusk.fuel==300,
    "a dusk handover needs its own fuel measurement")
TheWorld.state.cycles=2
dusk(nil,true)
slots[1]=item("log",1)
t=t+5
sample()
assert(not row.resident and row.dusk and row.dusk.sim==300,"missing surface measurement during a cave trip")
assert(row.dusk.fuel==300 and row.dusk.night==150 and row.dusk.storesOnly and row.dusk.epoch==1)
dusk(nil,true)
sample()
assert(row.dusk.fuel==60 and row.dusk.fuel/row.dusk.night<2,"do not carry forward an old success")
for _,reason in ipairs({"unknown","local","homeless"}) do
    travel.epoch=reason~="unknown" and 3 or nil
    travel.OwnsPlayer=reason=="local" and yes or no
    if reason=="homeless" then home=nil end
    dusk(nil,true)
    sample()
    assert(not row.dusk,"no proof for "..reason)
end
print("PASS unattended dusk uses only eligible surface fuel at the native dusk transition")
