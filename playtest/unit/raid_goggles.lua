-- Goggles go with her to a giant while a moon storm is about.
-- Run with Lua 5.1 from the project root.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local f=assert(io.open("autonomous_wickerbottom/scripts/wicker_survival.lua")):read("*a")
local from=assert(f:find("function Survival.RaidGoggles",1,true))
local body=f:sub(from,assert(f:find("function Survival.RaidShort",from,true))-1)
Survival={}
EQUIPSLOTS={HEAD="head"}
TUNING={TOTAL_DAY_TIME=480}
TheWorld={state={cycles=10,time=0}}
local storm,craft,room=true,"lunarplanthat",true
local shed,ground,stock,bag,head,did={},{},{},{},nil,nil
local real=require
local fake={
    wicker_season_gear={StormAbout=function() return storm end,StormCraft=function() return craft end},
    wicker_worn_out={Is=function(i) return i.worn or false end},
    wicker_home_range={StorageRadius=28},
    wicker_storage={FreeSlots=function() return 0 end,ShedGear=function(_,_,_,n) if room then return false end shed[#shed+1]=n or 1;return true end},
    wicker_knowledge={Craft=function(_,name) did="craft "..name;return true end}}
require=function(n) return fake[n] or real(n) end
assert(loadstring(body))()
local function hat(worn) return {prefab="moonstorm_goggleshat",worn=worn,HasTag=function(_,t) return t=="goggles" end,
    components={inventoryitem={canbepickedup=true}}} end
TheSim={FindEntities=function() return ground end}
local home={x=0,z=0}
local where=0
local a={GetPosition=function() return {DistSq=function() return where^2 end} end,components={inventory={
    GetEquippedItem=function() return head end,FindItems=function(_,fn) local r={};for _,v in ipairs(bag) do if fn(v) then r[#r+1]=v end end;return r end}}}
local h={actor=a,available=function() return true end,eachStock=function(_,fn) for _,v in ipairs(stock) do fn(v,false) end end,
    pickup=function() did="pickup";return true end,fetch=function(_,name) did="fetch "..name;return true end}
local plan={warning=true,home=home,deadline=11*480}
local function go() did=nil;return Survival.RaidGoggles(h,plan) end

ground={hat()}
assert(go() and did=="pickup","the pair on the ground by the hearth first")
ground={hat(true)};stock={hat()}
assert(go() and did=="fetch moonstorm_goggleshat","a worn-out pair is no pair: the chest has a good one")
stock={}
assert(go() and did=="craft lunarplanthat","none left: she makes one")
room=false
assert(go() and not did and shed[1]==3,"with a full pack she makes room for the materials first")
room=true;craft=nil
assert(not go(),"nothing to be had: she goes without, and says so")
ground={hat()};bag={hat()}
assert(not go(),"she has a pair in the pack")
bag={};storm=false
assert(not go(),"no storm, no goggles")
storm=true;plan.deadline=10*480+20
assert(not go(),"not with the giant about to land")
plan.deadline=11*480;where=40
assert(not go(),"nor from out in the field")
print("PASS goggles before a giant in a moon storm")
