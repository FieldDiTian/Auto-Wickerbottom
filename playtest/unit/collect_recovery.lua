-- Marked collection can span multiple trips and temporary pickup failures.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
TILE_SCALE=4
EQUIPSLOTS={HANDS="hands",HEAD="head",BODY="body"}
local function yes() return true end
local function no() return false end
TheWorld={state={},components={},Map={IsAboveGroundAtPoint=yes}}
Ents={}
local function pos(x,z)
    return {x=x,z=z,Get=function(self)return self.x,0,self.z end,
        DistSq=function(self,v) return (self.x-v.x)^2+(self.z-v.z)^2 end}
end
function Vector3(x,_,z) return pos(x,z) end
local collect=require("wicker_command_collect")
local recovery=require("wicker_recovery")
local inv={Has=function()return false,0 end}
local a={components={inventory=inv,health={IsDead=yes}},Transform={},GetPosition=function() return pos(45,0) end}
function a:GetDistanceSqToInst(v) return self:GetPosition():DistSq(v:GetPosition()) end
function a:ListenForEvent(k,fn) self[k]=fn end
recovery.Track(a)
local function item(name,id,x)
    local v={prefab=name,GUID=id,IsValid=yes,IsInLimbo=no,HasTag=no,HasOneOfTags=no,
        components={inventoryitem={canbepickedup=true},equippable={IsEquipped=no,IsRestricted=no}},
        point=pos(x,0),ListenForEvent=a.ListenForEvent}
    function v:GetPosition() return self.point end
    function v:RemoveEventCallback(k,fn) assert(self[k]==fn);self[k]=nil end
    function v.components.inventoryitem:GetGrandOwner() return self.owner end
    Ents[id]=v
    return v
end
TheSim={}
function TheSim:FindEntities(x,_,z,r)
    local found={}
    for _,v in pairs(Ents) do
        if not v.components.inventoryitem.owner and v.point:DistSq(pos(x,z))<=r*r then found[#found+1]=v end
    end
    return found
end
local eye=item("eyebrellahat",30,50)
local adjacent=item("axe",31,50)
a:dropitem({item=eye})
local h={materialHome=pos(0,0),actor=a}
local o={x=45,z=0}
local unavailable=true
local room=1
function inv:CanAcceptCount() return room end
function h:available(v) return v~=eye or not unavailable end
function h:pickup(v,valid,got)
    assert(valid() and room>0 and v~=adjacent)
    v.components.inventoryitem.owner=a
    if v.onputininventory then v:onputininventory() end
    room=room-1
    got(1)
    return true
end
local ground=require("wicker_ground_storage")
local dropped={}
function ground.Drop(_,order,v)
    assert(order==o and v.prefab~="lantern" and not dropped[v])
    dropped[v]=true
    v.components.inventoryitem.owner=nil
    v.point=pos(6,0)
    room=room+1
    return true
end
function h:deposit(mode)
    assert(mode=="collect" and h.collectGear.prefab=="lantern")
    return false
end
assert(recovery.Existing(h,"eyebrellahat")==eye)
local ok,msg=collect.Work(h,{},o)
assert(ok==false and msg:find("eyebrellahat") and not o.started)
unavailable=false
local hammer=item("hammer",32,44)
assert(collect.Work(h,{},o)==true and room==0)
assert(collect.Work(h,{},o)==true and dropped[hammer] and room==1)
assert(collect.Work(h,{},o)==true and not a._wickerDeathGear[eye])
assert(collect.Work(h,{},o)==true and dropped[eye])
local lamp=item("lantern",33,44)
assert(collect.Work(h,{},o)==true)
assert(collect.Work(h,{},o)=="done" and lamp.components.inventoryitem.owner==a)
assert(not dropped[lamp] and not adjacent.components.inventoryitem.owner)
assert(collect.Work(h,{},{x=45,z=0})=="failed","an empty new order must not claim success")
print("PASS marked death drops, temporary failures, capacity trips, final rescan and no chest for lantern")
