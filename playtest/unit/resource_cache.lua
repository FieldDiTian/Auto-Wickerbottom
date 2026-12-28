-- Exercise the normal observation -> resource plan -> mining path twice
-- within the cache lifetime, then after it expires.
local h,homesite,baitNeeded,setTime=assert(loadfile("playtest/unit/stone_fruit.lua"))("bait_fixture")
local inv=h.actor.components.inventory
local function noop() end
for name in ("survival retreat rations trade books book_harvest bulb_expedition dragonpie gear_repair walking_cane season_gear flingomatic timber"):gmatch("%S+") do
    package.loaded["wicker_"..name]=setmetatable({},{__index=function() return noop end})
end
package.loaded.wicker_survival.NightWindow=function() return 400,0 end
package.loaded.wicker_survival.LightSupply=function() return 100,1 end
package.loaded.wicker_history={Pack=function()return {},{} end}
local probes=0
for name in ("pasture werepig_hunt light_fuel shore_fishing bird_harvest watertree drying"):gmatch("%S+") do
    package.loaded["wicker_"..name]={Observe=noop,Remember=noop,Food={}}
end
package.loaded.wicker_farm_nutrients={ManureSupplyGap=function() return 1 end,VillageSupplyGap=function()return 1 end}
package.loaded.wicker_pig_village={Trip=noop,Observe=noop,StoneBait=baitNeeded}
package.loaded.wicker_home_range={Entities=function() probes=probes+1;return {} end}
local resources=require("wicker_resources")
inv.itemslots=inv.slots
SpringCombatMod=function()return 16 end
TheWorld.state={phase="day",time=.5,cycles=1}
TheWorld.components={wicker_survivor={}}
h.actor.Transform={GetWorldPosition=function()return 0,0,0 end}
h.actor.components.moisture={GetMoisture=function() return 0 end,GetMoisturePercent=function() return 0 end}
h.actor.components.temperature={GetCurrent=function()return 30 end}
function h:observe() return {home=homesite,homeDistance=0,counts=h:counts(),speed=6} end
local b={actor=h.actor,house=h,machine=require("wicker_task_state").new(GetTime,noop)}
local obs=require("robot/observation")
for _,tick in ipairs({0,1,11}) do
    setTime(tick)
    local s=obs.Build(b,homesite,nil,nil,nil,{})
    local p=assert(s.resources)
    local success=resources.Work(h,s,p)
    assert(success and s.pigStoneBait==1 and s.refreshStoneBait==resources.StoneBait,
        "a cached demand must still be executable at "..tick)
    assert(probes==(tick==11 and 2 or 1),"the middle pass must reuse the first scan")
end
print("PASS cached stone fruit plan rechecks the live bait demand")
