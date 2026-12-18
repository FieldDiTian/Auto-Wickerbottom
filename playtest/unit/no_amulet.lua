-- She never puts on or uses an amulet herself.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local Amulet=require("wicker_amulet")
for _,name in ipairs({"amulet","blueamulet","purpleamulet","orangeamulet","greenamulet","yellowamulet"}) do
    assert(Amulet.Is({prefab=name}) and Amulet.Is(name),name)
end
assert(not Amulet.Is({prefab="minerhat"}) and not Amulet.Is(nil))
-- No light, climate or sanity list offers the magiluminescence.
for _,file in ipairs({"wicker_dark","wicker_climate","wicker_combat","wicker_equipped_light","wicker_emergency_observation",
    "wicker_sanity","wicker_storage","wicker_wetcold","wicker_bulb_expedition","wicker_light_fuel","wicker_retreat","wicker_housework","wicker_inventory","wicker_native_actions","wicker_combat_duel","wicker_combat_response"}) do
    local f=assert(io.open("autonomous_wickerbottom/scripts/"..file..".lua"))
    local src=f:read("*a");f:close()
    assert(not src:find("yellowamulet",1,true),file.." still lists an amulet")
    assert(not src:find("purpleamulet",1,true),file.." still lists the nightmare amulet")
end
-- The shared inventory step refuses an amulet before anything else.
local Actions=require("wicker_native_actions")
for _,name in ipairs({"amulet","blueamulet","purpleamulet","orangeamulet","greenamulet","yellowamulet"}) do
    assert(Actions.inventoryAction({}, {prefab=name})==false,"inventory actions refuse amulets")
end
print("PASS she never wears or uses an amulet")
