-- Exercise the real ritual settlement and escrow without booting a game or client.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
function Class(init)
    local c={}
    return setmetatable(c,{__call=function(_,...) local s=setmetatable({},{__index=c}); init(s,...); return s end})
end
function GetTime() return 7 end
local ritual=require("wicker_summoning")
local Papyrus=require("components/wicker_papyrus")
local fx, guid = {}, 100
function SpawnPrefab(prefab)
    local effect={prefab=prefab,AnimState={SetScale=function() end},
        StartBurn=function(self,remaining) self.burnRemaining=remaining end}
    effect.Transform={SetPosition=function(_,x,y,z) effect.x,effect.y,effect.z=x,y,z end}
    fx[#fx+1]=effect
    return effect
end
local function source()
    return {Transform={GetWorldPosition=function() return 5,0,9 end,
        SetPosition=function() end}}
end
local function newPaper(owner)
    local p=source()
    guid=guid+1
    p.GUID,p.prefab=guid,"wicker_summoning_papyrus"
    p.components={inventoryitem={owner=owner}}
    function p.components.inventoryitem:IsHeld() return self.owner~=nil end
    function p.components.inventoryitem:RemoveFromOwner() self.owner=nil; return p end
    function p:IsValid() return not self.gone end
    function p:Remove() self.gone=true end
    p.components.wicker_papyrus=Papyrus(p)
    return p
end
local travel={}
TheWorld={components={wicker_shard_travel=travel},DoTaskInTime=function(self,_,fn) self.release=fn end}
function ritual.Position() return {x=5,z=8} end
function travel:TrySummon(point)
    assert(point.origin.x==5 and point.origin.z==9 and point.z==8)
    self.point=point
    if self.result and point.ritual and point.ritual.kind=="drop" then
        assert(ritual.GroundBurn(point.ritual)==ritual.BURN_SECONDS)
    end
    return self.result,self.why
end

-- Each admitted drop or structure inscription removes exactly one sheet.
for _,method in ipairs({"drop","adorn"}) do
    local p=newPaper()
    travel.result,travel.why=true,nil
    local n=#fx
    assert(ritual.Invoke(source(),p,method) and not p:IsValid())
    assert(#fx==n+1 and fx[#fx].prefab=="wicker_papyrus_burning_fx")
    p=newPaper()
    travel.result=false
    n=#fx
    assert(not ritual.Invoke(source(),p,method) and p:IsValid() and #fx==n)
end
-- A lit fire pit and the furnace use the native consuming component. The
-- module contributes a burn effect even when another resident already exists.
local p=newPaper()
local n=#fx
assert(not ritual.Invoke(source(),p,"burn") and #fx==n+1 and p:IsValid())
travel.result=true
assert(ritual.Invoke(source(),p,"burn") and #fx==n+2 and p:IsValid())

-- While the master decides competing requests, keep the real sheet visible
-- and reserved on the cave floor. Recreate the component as on world reload.
travel.result,travel.why=false,"pending"
for _,accepted in ipairs({false,true}) do
    local held=newPaper({})
    n=#fx
    assert(ritual.Invoke(source(),held,"adorn") and #fx==n)
    local c=held.components.wicker_papyrus
    local saved=c:OnSave()
    assert(saved.key and not held.components.inventoryitem:IsHeld() and not held.components.inventoryitem.canbepickedup)
    local restored=newPaper()
    restored.components.wicker_papyrus:OnLoad(saved)
    assert(ritual.ResolveRequest(TheWorld,travel.point,accepted))
    assert(not TheWorld._wickerRitualPaper and not restored.components.wicker_papyrus:OnSave())
    assert(restored:IsValid()==not accepted and #fx==(accepted and n+1 or n))
    assert(not ritual.ResolveRequest(TheWorld,travel.point,accepted)) -- no second payment
end
local current=newPaper()
assert(ritual.Invoke(current,current,"drop"))
current:Remove()
assert(not ritual.ResolveRequest(TheWorld,travel.point,true)) -- grant is returned
assert(ritual.ResolveRequest(TheWorld,{x=1,z=1},true)) -- native fuel or legacy

local spare=newPaper()
function spare:DoTaskInTime(_,fn) self.work=fn end
travel.dismissing=true
ritual.Dropped(spare)
assert(not spare.work)
travel.dismissing=nil
travel.result,travel.why=true,nil
ritual.Dropped(spare)
assert(spare.work)
spare.work()
assert(not spare:IsValid())
local waiting=newPaper()
function waiting:DoTaskInTime(_,fn) self.retry=fn;return {Cancel=function()end} end
travel.result,travel.why=false,"checking"
assert(ritual.Invoke(waiting,waiting,"drop") and waiting:IsValid() and waiting.retry)
travel.result,travel.why=true,nil
waiting.retry()
assert(not waiting:IsValid(),"the same physical sheet pays after census confirmation")
local pickedUp=newPaper()
pickedUp.DoTaskInTime=waiting.DoTaskInTime
travel.result,travel.why=false,"checking"
assert(ritual.Invoke(pickedUp,pickedUp,"drop"))
pickedUp.components.inventoryitem.owner={}
travel.result,travel.why=true,nil
pickedUp.retry()
assert(pickedUp:IsValid(),"picking up the waiting sheet cancels that attempt")
local actor=source()
local listeners={}
actor.ListenForEvent=function(_,name,fn) listeners[name]=fn end
actor.GetCurrentPlatform=function() return nil end
actor.Show=function() end
actor.sg={GoToState=function(_,name) actor.state=name end}
TheSim={FindEntities=function() return {} end}
TheWorld.Map={IsOceanAtPoint=function() return false end}
local shadow=require("wicker_shadow_ritual")
shadow.WatchDeath(actor)
n=#fx
ritual.Appear(actor)
assert(actor.state=="wicker_shadow_arrival")
ritual.Dismiss(actor)
assert(fx[n+1].prefab=="shadow_despawn" and fx[n+2].prefab=="shadow_glob_fx")
listeners.death()
assert(#fx==n+2)
listeners.makeplayerghost()
listeners.ms_becameghost()
assert(#fx==n+4 and fx[n+3].prefab=="shadow_despawn" and fx[n+4].prefab=="shadow_glob_fx")
print("PASS visible ritual payments, native fuel ownership, cave escrow grant/denial/reload, shadow arrival, death and dismissal")
