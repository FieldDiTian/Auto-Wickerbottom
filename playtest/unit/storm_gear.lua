-- Goggles under a moon storm: the next pair before the worn one is half gone,
-- and room in the pack for what it is made of (SV1, plant-demon day 170).
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
EQUIPSLOTS={HEAD="head",BODY="body",HANDS="hands"}
STORM_TYPES={NONE=0,MOONSTORM=2}
TUNING={}
ACTIONS={EQUIP={id="EQUIP"},DROP={id="DROP"}}
GetTime=function() return 100 end
TheWorld={state={iswinter=true},components={},HasTag=function() return false end}
TheSim={FindEntities=function() return {} end}
local function no() return false end
local function yes() return true end
local shed,crafted,slots=nil,nil,1
package.preload.wicker_inventory=function() return {RADIUS=30} end
package.preload.wicker_storage=function() return {
    ShedGear=function(_,_,what,n) if slots<n then shed=what;return true end return false end} end
package.preload.wicker_dark=function() return {NeedsEquippedLight=no,Unsafe=no,WorkAccess=yes} end
package.preload.wicker_rain=function() return {OwnsHead=no} end
package.preload.wicker_worn_out=function() return {Is=no} end
package.preload.wicker_knowledge=function() return {
    Plan=function(_,name) return name=="lunarplanthat" and {kind="fetch"} or nil end,
    Craft=function(_,name) crafted=name;return true end} end
local stubs=setmetatable({},{__index=function() return no end})
local real=require
require=function(name)
    local ok,m=pcall(real,name)
    return ok and m or stubs
end
local Season=require("wicker_season_gear")
local left=1
local function hat(n)
    local v={prefab="moonstorm_goggleshat",GUID=1,IsValid=yes,HasTag=function(_,t) return t=="goggles" end,components={
        equippable={equipslot="head",IsRestricted=no,ShouldPreventUnequipping=no},inventoryitem={},
        fueled={GetPercent=function() return n or left end}}}
    return v
end
local head,bag=hat(),{}
local pack={}
GetValidRecipe=function() return {ingredients={{type="lunarplant_husk",amount=2},{type="purebrilliance",amount=4}}} end
local inv={Has=function(_,k) return pack[k]==true end,GetActiveItem=no,GetEquippedItem=function(_,s) return s=="head" and head or nil end,
    FindItem=function(_,f) for _,v in ipairs(bag) do if f(v) then return v end end end,IsHeavyLifting=no}
local actor={HasTag=no,components={inventory=inv,stormwatcher={stormlevel=1,currentstorm=2}}}
local h={actor=actor,canReceive=yes,eachStock=function() end,available=yes,reserved=function() return 0 end,counts=function() return {} end,stores={}}
local s={home={x=0,z=0},homeDistance=1}
assert(not Season.Storm(h,s),"a fresh pair is enough")
left=.4
local p=Season.Storm(h,s)
assert(p and p.kind=="craft" and p.name=="lunarplanthat","half gone, the next one is made")
assert(Season.Work(h,s) and shed=="goggles" and not crafted,"first room for two materials")
slots=2
assert(Season.Work(h,s) and crafted=="lunarplanthat")
slots,shed,crafted,h.canReceive=0,nil,nil,no
pack={lunarplant_husk=true,purebrilliance=true}
assert(Season.Work(h,s) and crafted=="lunarplanthat" and not shed,"both materials fill the pack: making it frees them")
h.canReceive=yes
bag={hat(.9)}
assert(not Season.Storm(h,s),"with a spare in the pack she keeps the worn pair on")
left=.05
p=Season.Storm(h,s)
assert(p and p.kind=="equip" and p.item==bag[1],"the spare goes on when the old pair is spent")
actor.components.stormwatcher.stormlevel=0
assert(not Season.Storm(h,s),"no storm, no goggles")
print("PASS storm goggles")
