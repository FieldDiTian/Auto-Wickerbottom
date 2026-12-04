-- Resume old inventory saves without creating a second Guide. Exercise the
-- normal-load fast path too, including other hand equipment and archived data.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
EQUIPSLOTS={HANDS="hands"}
function shallowcopy(t)
    local c={}
    for k,v in pairs(t) do c[k]=v end
    return c
end
local originalBook={prefab="wicker_command_quill",GUID=27}
local refs, owner = {}, {GetPosition=function() return "feet" end}
local wornBag = {prefab="backpack"}
local calls,load,restored = 0,nil,nil
function SpawnSaveRecord(record, links)
    assert(record==originalBook and links==refs)
    calls=calls+1
    return {source=record}
end
local inv={inst=owner}
function inv:OnLoad(data, links)
    assert(links==refs)
    load=data
    self.packReady=data.equip and data.equip.body==wornBag
end
function inv:GiveItem(item,slot,pos)
    assert(self.packReady and slot==nil and pos=="feet")
    restored=item
end
require("wicker_guide_inventory").RestoreLegacySlot(inv)
local old={items={{prefab="rocks"}},equip={hands=originalBook,body=wornBag},activeitem={prefab="torch"}}
inv:OnLoad(old,refs)
assert(calls==1 and restored.source==originalBook and old.equip.hands==originalBook)
assert(load~=old and load.equip.hands==nil and load.equip.body==wornBag and load.activeitem==old.activeitem)
for _,normal in ipairs({{items={originalBook},equip={hands={prefab="axe"}}},{items={}},{}}) do
    inv:OnLoad(normal,refs)
    assert(calls==1 and load==normal)
end
print("PASS legacy held Guide restored after backpack, native references preserved, current saves unchanged")
