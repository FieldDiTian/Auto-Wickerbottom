-- Drive the real shard registry through delayed RPCs and independent saves.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
function Class(init)
    local cls={};cls.__index=cls
    return setmetatable(cls,{__call=function(_,...) local o=setmetatable({},cls);init(o,...);return o end})
end
local Registry=require("components/wicker_guide_registry")
local side,clock="1",1
local worlds,registries,wire,online={},{},{},{["1"]=true,["2"]=true}
local holdWrites=false
local function noop() end
GetTick=function() return clock*30 end
GetTime=function() return clock end
SHARDID={MASTER="1"}
TheShard={GetShardId=function() return side end}
Shard_IsMaster=function() return side=="1" end
Shard_IsWorldAvailable=function(id) return online[id] end
local function start(id,data)
    side=id
    local world={components={wicker_shard_travel={}},meta={session_identifier="session"..id},ListenForEvent=noop,DoPeriodicTask=noop}
    local r=Registry(world);worlds[id]=world;registries[id]=r
    function world:PushEvent(event)
        assert(event=="ms_save")
        local write={}
        self.components.wicker_shard_travel.serializing=write
        r:OnSave()
        self.components.wicker_shard_travel.serializing=nil
        self.finishSave=function()
            r.durableKey,r.durableShard=write.guideKey,write.guideShard
            r.saveRequested=nil
            wire[#wire+1]={to="2",op="poll"}
        end
        if not holdWrites then self.finishSave() end
    end
    r.send=function(to,op,key,other) wire[#wire+1]={from=side,to=to,op=op,key=key,other=other} end
    r:OnLoad(data)
    return r
end
local function sync()
    local n=0
    while #wire>0 do
        n=n+1;assert(n<100)
        local m=table.remove(wire,1);side=m.to
        if m.op=="poll" then registries[side]:Poll()
        else registries[side]:Receive(m.from,m.op,m.key,m.other) end
    end
end
local function item(r,key)
    local v={_wickerGuideKey=key,IsValid=function(o)return not o.gone end}
    function v:Remove() self.gone=true;r:Removed(self) end
    return v
end
local function builder()
    return {inst={components={},IsValid=function()return true end}}
end
local m,c=start("1"),start("2")
local alice,bob=builder(),builder()
local callbacks=0
c:RequestCraft(bob,function() callbacks=callbacks+1 end)
assert(not c:CanCraft(bob))
side="1"
assert(m:CanCraft(alice))
local original=item(m);m:Built(original,alice)
local key=original._wickerGuideKey
assert(original._wickerGuideActive and not m:CanCraft(alice))
sync();assert(callbacks==0 and not c.pending and m.record.key==key)
-- Legacy items in a chest or a returning user's inventory are reconciled too.
side="2";local old=item(c);c:Track(old)
assert(not old._wickerGuideActive)
sync();assert(old.gone and original:IsValid())
-- A duplicated save record with exactly the same key cannot hold two leases.
side="2";local clone=item(c,key);c:Track(clone);sync()
assert(clone.gone and original._wickerGuideActive)
-- Logout leaves the slot occupied, including through a master restart.
side="1";original._wickerSavedInPack=GetTick();original:Remove()
assert(m.record.key==key and not m:CanCraft(alice))
m=start("1",m:OnSave());assert(not m:CanCraft(alice))
-- The same book arrives with its holder in the caves.
side="2";local moved=item(c,key);c:Track(moved);sync()
assert(moved._wickerGuideActive and m.record.shard=="2")
-- Delayed destruction during a disconnection is acknowledged after reconnect.
side="2";online["1"]=false;clock=clock+1;moved:Remove()
assert(c.releases[key] and m.record.key==key)
c=start("2",c:OnSave());online["1"]=true;c:Poll();sync()
assert(not m.record and not next(c.releases))
-- When the cave wins the race, the surface cannot spend ingredients.
holdWrites=true
side="2";c:RequestCraft(bob,function() callbacks=callbacks+1 end);sync()
side="2";assert(callbacks==0 and not c:CanCraft(bob),"an unfinished primary save cannot grant a build")
holdWrites=false;worlds["1"].finishSave();sync()
side="1";assert(not m:CanCraft(alice))
side="2";assert(callbacks==1 and c:CanCraft(bob) and not c:CanCraft(alice))
local caveBook=item(c);c:Built(caveBook,bob);sync()
assert(caveBook._wickerGuideActive and m.record.key==caveBook._wickerGuideKey and not m.record.reserved)
side="2";local extra=item(c,caveBook._wickerGuideKey);c:Track(extra);assert(extra.gone)
caveBook:Remove();sync();assert(not m.record)
-- Disappearing inputs or an interrupted craft cannot strand a reservation.
side="2";c:RequestCraft(bob,noop);sync()
side="2";clock=clock+16;c:Poll();sync();assert(not m.record)
side="2";c:RequestCraft(bob,noop);sync();local pending=m.record.key
m=start("1",m:OnSave());c=start("2",c:OnSave())
side="1";m:Poll();sync()
assert(not m.record and not c.releases[pending])
print("PASS exclusive crafting, legacy copies, transfer, cave migration, offline storage, disconnected destruction, interrupted reservations")
