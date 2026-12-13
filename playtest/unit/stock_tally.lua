-- Home stock tallies: each container is re-read only after it reports a
-- change (itemget, itemlose, stacksizechange, onopen/onclose), whoever made
-- it; a failed visit or the ten-second safety window also re-read it.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
package.loaded.wicker_meals={NeedsFood=function() end,Observe=function() end,IsReady=function() return false end}
package.loaded.wicker_resources={Stock={}}
package.loaded.wicker_farm={}
package.loaded["prefabs/farm_plant_defs"]={PLANT_DEFS={}}
TheSim={GetLightAtPoint=function() return 1 end}
TUNING={STACK_SIZE_SMALLITEM=20}
local now=0
function GetTime() return now end
TheWorld={state={},HasTag=function() return false end,components={wicker_hearth={reserves={},targets={}},wicker_survivor={}}}
local House=require("wicker_housework")
local function point(x,z) return {x=x,z=z,DistSq=function(a,b) return (a.x-b.x)^2+(a.z-b.z)^2 end} end
local function entity(evented)
    local e={handlers={},components={},tags={},pos=point(1,1),entity=evented and newproxy() or {}}
    function e:ListenForEvent(name,fn) self.handlers[name]=self.handlers[name] or {}; table.insert(self.handlers[name],fn) end
    function e:PushEvent(name) for _,fn in ipairs(self.handlers[name] or {}) do fn(self) end end
    function e:IsValid() return true end
    function e:HasTag(t) return self.tags[t] end
    function e:GetPosition() return self.pos end
    return e
end
local function slots(n)
    local c={slots={},n=n}
    function c:GetNumSlots() return self.n end
    function c:GetItemInSlot(i) return self.slots[i] end
    function c:IsOpenedByOthers() return false end
    return c
end
local function item(id,count)
    local v={prefab=id,count=count,components={inventoryitem={}}}
    v.components.stackable={StackSize=function() return v.count end}
    function v:IsValid() return true end
    function v:HasTag() return false end
    return v
end
local actor=entity(true)
local inv=slots(4); inv.equipslots={}
function inv:GetOverflowContainer() return nil end
actor.components.inventory=inv
local chest=entity(true); chest.prefab="treasurechest"; chest.components.container=slots(9)
local h=House.new(actor,function() end,function() end)
h.materialHome=point(0,0); h.stores={chest}
local silk=item("silk",3); chest.components.container.slots[1]=silk
assert(h:counts().silk==3)
-- Another player tops up the stack: the chest hears stacksizechange.
silk.count=8
assert(h:counts().silk==3,"no event yet, so the tally is kept")
chest:PushEvent("stacksizechange")
assert(h:counts().silk==8,"a partial stack change re-reads that chest")
-- Another player adds a new stack in an empty slot.
chest.components.container.slots[2]=item("cutgrass",10); chest:PushEvent("itemget")
assert(h:counts().cutgrass==10)
-- A change that slipped past the events: the failed visit re-reads the chest.
chest.components.container.slots[2]=nil
assert(h:counts().cutgrass==10)
House.StockChanged(chest)
assert(h:counts().cutgrass==nil,"a failed visit re-reads the chest")
-- And the safety window re-reads everything after ten seconds.
silk.count=2
assert(h:counts().silk==8)
now=now+11
assert(h:counts().silk==2,"every tally is re-read at least every ten seconds")
-- Her own pockets changing does not throw away the chest's tally.
local reads=0
local raw=chest.components.container.GetItemInSlot
chest.components.container.GetItemInSlot=function(c,i) reads=reads+1 return raw(c,i) end
h:counts()
reads=0
inv.slots[1]=item("twigs",5); actor:PushEvent("itemget")
assert(h:counts().twigs==5 and reads==0,"a pocket change re-reads only her pockets")
-- A container that cannot push events (no engine entity) is read every time.
local plain=entity(false); plain.prefab="treasurechest"; plain.components.container=slots(2)
h.stores={chest,plain}
plain.components.container.slots[1]=item("log",4)
assert(h:counts().log==4)
plain.components.container.slots[1].count=6
assert(h:counts().log==6,"an event-less container is read on every use")
print("PASS home stock tallies follow chest events from anyone, with safety nets")
