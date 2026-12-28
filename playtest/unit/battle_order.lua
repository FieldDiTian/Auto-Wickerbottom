-- Guide "prepare battle gear": settle for the kit she can actually assemble,
-- and stop re-taking her hands from a tool another need keeps equipping.
-- Run with Lua 5.1 from the project root.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local now=0
function GetTime() return now end
TUNING=TUNING or {TOTAL_DAY_TIME=480}
EQUIPSLOTS={HANDS="hands",BODY="body",HEAD="head"}
ACTIONS={EQUIP={id="EQUIP"}}
package.loaded.wicker_combat_gear={
    Seasonal=require("wicker_combat_gear").Seasonal,
    HuntWeapon=function(_,v) return v and v.weapon and 1 or nil end,
    HuntArmor=function(_,v) return v and v.armor and 1 or nil end}
package.loaded.wicker_knowledge={Plan=function() return nil end}
package.loaded.wicker_dark={NeedsEquippedLight=function() return false end}
package.loaded.wicker_spare_gear={Find=function() return nil end}
local Gear=require("wicker_village_gear")

local serial=0
local function item(prefab,slot,traits)
    serial=serial+1
    local v={prefab=prefab,GUID=serial,components={inventoryitem={},equippable={equipslot=slot,
        ShouldPreventUnequipping=function() return false end}}}
    for k,x in pairs(traits or {}) do v[k]=x end
    return v
end
local function house(carried)
    local inv={equipslots={}}
    function inv:GetEquippedItem(slot) return self.equipslots[slot] end
    function inv:CanAcceptCount() return 1 end
    function inv:FindItems(fn) local r={} for _,v in ipairs(carried) do if fn(v) then r[#r+1]=v end end return r end
    local h={actor={components={inventory=inv}},equips=0}
    function h:eachStock(fn) for _,v in ipairs(carried) do fn(v,true) end end
    function h:available() return true end
    function h:canReceive() return true end
    function h:reserved() return 0 end
    function h:inventoryAction(v,_,needed)
        if needed and not needed() then return false end
        inv.equipslots[v.components.equippable.equipslot]=v
        self.equips=self.equips+1
        return true
    end
    return h,inv
end

-- A spear but no armor and nothing to make it from: equip the spear, wait a
-- minute for stock, then finish with the weapon.
do
    local spear=item("spear",EQUIPSLOTS.HANDS,{weapon=true})
    local h,inv=house({spear})
    local o={}
    assert(Gear.ReadyForCommand(h,o)==true and inv.equipslots.hands==spear,"equip the spear first")
    local acted,why=Gear.ReadyForCommand(h,o)
    assert(acted==false and why:find("Waiting"),"give materials a minute to turn up")
    now=now+30
    assert(Gear.ReadyForCommand(h,o)==false)
    now=now+31
    acted,why=Gear.ReadyForCommand(h,o)
    assert(acted=="done" and why:find("no armor available"),"settle for the weapon after the wait: "..tostring(why))
end

-- Nothing at all: fail after the wait so the queue moves on.
do
    local h=house({})
    local o={}
    assert(Gear.ReadyForCommand(h,o)==false)
    now=now+61
    local acted,why=Gear.ReadyForCommand(h,o)
    assert(acted=="failed" and why:find("No weapon or armor"),tostring(why))
end

-- A parasol keeps taking the hands back from the spear. After three
-- re-equips the carried spear counts as ready and the order ends.
do
    local spear=item("spear",EQUIPSLOTS.HANDS,{weapon=true})
    local parasol=item("grass_umbrella",EQUIPSLOTS.HANDS)
    local h,inv=house({spear,parasol})
    inv.equipslots.hands=parasol
    local o={}
    local finished,why
    for i=1,10 do
        local acted,reason=Gear.ReadyForCommand(h,o)       -- equips the spear
        if acted=="done" then finished,why=i,reason break end
        assert(inv.equipslots.hands==spear)
        assert(Gear.ReadyForCommand(h,o)==false)           -- sees it worn, waits for armor
        inv.equipslots.hands=parasol                       -- the heat task shades her again
    end
    assert(finished and why:find("Gear carried"),"stop fighting over the hands: "..tostring(finished).." "..tostring(why))
    assert(h.equips==4,"the first equip and three re-equips ("..h.equips..")")
    local vest=item("armorwood",EQUIPSLOTS.BODY,{armor=true})
    inv.equipslots.hands,inv.equipslots.body=spear,vest
    assert(Gear.ReadyForCommand(h,{})=="done","a full kit is still done at once")
end
print("PASS battle order settles for the available kit, fails when there is none and yields contested hands")

-- In winter a battle helmet never replaces the hat keeping her warm.
do
    TheWorld={state={iswinter=true}}
    local spear=item("spear",EQUIPSLOTS.HANDS,{weapon=true})
    local helmet=item("wathgrithrhat",EQUIPSLOTS.HEAD,{armor=true})
    local beefalo=item("beefalohat",EQUIPSLOTS.HEAD)
    beefalo.components.insulator={GetInsulation=function() return 240,"winter" end}
    local h,inv=house({spear,helmet,beefalo})
    inv.equipslots.head=beefalo
    local o={}
    for i=1,4 do Gear.ReadyForCommand(h,o) end
    assert(inv.equipslots.head==beefalo,"keep the winter hat on")
    assert(h.equips==0,"the carried kit needs no swapping")
    TheWorld.state.iswinter=false
    Gear.ReadyForCommand(h,{})
    assert(inv.equipslots.head==beefalo and h.equips==0,"do not displace clothing before combat")
    TheWorld=nil
    print("PASS battle gear keeps seasonal insulation on")
end
