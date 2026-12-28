-- Packing should fetch a usable piece exactly once and replan if a teammate
-- takes it. A full backpack remains equipped when preparing the armor slot.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
function GetTime() return 0 end
TUNING=TUNING or {TOTAL_DAY_TIME=480}
EQUIPSLOTS={BODY="body",HEAD="head",HANDS="hands"}
local function value(key)
    return function(h,v) if not h.reserves[v.prefab] then return v[key] end end
end
package.loaded.wicker_combat_gear={HuntWeapon=value("damage"),HuntArmor=value("absorb")}
local recipes={}
package.loaded.wicker_knowledge={
    Plan=function(_,name,_,storedOnly) assert(storedOnly);return recipes[name] end,
    Craft=function(_,name,_,needed,storedOnly) assert(needed() and storedOnly);return name end,
}
local Gear=require("wicker_village_gear")
local inv={equipslots={},CanAcceptCount=function()return 1 end,Has=function()return true,1 end,
    GetEquippedItem=function(self,slot)return self.equipslots[slot] end}
local h={actor={components={inventory=inv}},reserves={},stock={},canReceive=function()return true end}
function h:reserved(name)return self.reserves[name] and 1 or 0 end
function h:eachStock(f) for _,r in ipairs(self.stock) do f(r.item,r.held) end end
local function item(id,name,dmg,armor)
    local eq={equipslot=name=="footballhat" and "head" or name=="backpack" and "body" or "hands",
        ShouldPreventUnequipping=function()return false end}
    return {GUID=id,prefab=name,damage=dmg,absorb=armor,components={inventoryitem={},equippable=eq}}
end
local broken=item(1,"spear")
local spear=item(2,"spear",34)
local hat=item(3,"footballhat",nil,.8)
local bag=item(4,"backpack")
bag.components.container={}
h.stock={{item=broken,held=true},{item=spear},{item=hat}}
function h:fetch(name,total,valid,eligible)
    return name=="spear" and total==2 and valid() and eligible(spear) and not eligible(broken)
end
local step=assert(Gear.Plan(h))
assert(step.item==spear and Gear.Work(h,step,function()return true end))
h.stock[2].held=true
assert(not Gear.Work(h,step,function()return true end),"already picked up a qualifying weapon")
assert(Gear.Plan(h).item==hat)
h.reserves.footballhat=true
inv.equipslots.body=bag
recipes.armorwood=true
assert(not Gear.Plan(h),"keep loaded backpack when choosing armor")
recipes.footballhat=true
assert(Gear.Plan(h).name=="footballhat","craft head protection while keeping the backpack")
inv.equipslots.body=nil
step=Gear.Plan(h)
assert(step.kind=="craft" and step.name=="armorwood")
assert(Gear.Work(h,step,function()return true end)=="armorwood")
recipes.armorwood=nil
assert(not Gear.Work(h,step,function()return true end),"no craft after the ingredients are removed")
print("PASS village weapon and armor packing, team reserves, same-prefab replacements and backpack retention")
