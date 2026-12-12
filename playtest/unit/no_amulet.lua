-- She never puts on or uses an amulet herself.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local Amulet=require("wicker_amulet")
for _,name in ipairs({"amulet","blueamulet","purpleamulet","orangeamulet","greenamulet","yellowamulet"}) do
    assert(Amulet.Is({prefab=name}) and Amulet.Is(name),name)
end
assert(not Amulet.Is({prefab="minerhat"}) and not Amulet.Is(nil))
-- No light, climate or sanity list offers the magiluminescence.
for _,file in ipairs({"wicker_dark","wicker_climate","wicker_combat","wicker_equipped_light","wicker_emergency_observation",
    "wicker_sanity","wicker_storage","wicker_wetcold","wicker_bulb_expedition","wicker_light_fuel","wicker_retreat","wicker_housework"}) do
    local f=assert(io.open("autonomous_wickerbottom/scripts/"..file..".lua"))
    local src=f:read("*a");f:close()
    assert(not src:find("yellowamulet",1,true),file.." still lists an amulet")
end
-- The shared inventory step refuses an amulet before anything else.
local f=assert(io.open("autonomous_wickerbottom/scripts/wicker_housework.lua"))
local src=f:read("*a");f:close()
assert(src:find('function House:inventoryAction%(item, wanted, valid, label%)%s*%-%-[^\n]*\n%s*if require%("wicker_amulet"%)%.Is%(item%) then return false end'),
    "inventory actions refuse amulets")
print("PASS she never wears or uses an amulet")
