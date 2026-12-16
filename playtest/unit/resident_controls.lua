-- Offline exercise of the same scene action and server RPCs the client uses.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local native=assert(os.getenv("DST_SCRIPTS") or arg[1],"supply the installed DST scripts directory")
package.path=package.path..";"..native.."/?.lua"
dofile(native.."/class.lua")
local function yes() return true end
local function no() return false end
local function noop() end
local function player(bot)
    local p={components={},replica={},IsValid=yes,IsNear=yes,userid=bot and "" or "issuer",
        HasTag=function(_,tag) return bot and tag=="wicker_autonomous_survivor" end,
        GetPosition=function() return {x=0,z=0} end,
        DoPeriodicTask=function(_,_,fn) return {Cancel=noop,run=fn} end}
    function p:ListenForEvent(event,fn) self[event]=fn end
    function p:RemoveEventCallback(event,fn) if self[event]==fn then self[event]=nil end end
    local inv={itemslots={},equipslots={},GetNumSlots=function()return 3 end,
        GetOverflowContainer=noop,CanAcceptCount=function(_,_,n)return n end,CanTakeItemInSlot=yes,CloseAllChestContainers=noop}
    function inv:GetItemInSlot(i) return self.itemslots[i] end
    function inv:GetActiveItem() return self.active end
    function inv:RemoveItem(v)
        if v==self.active then self.active=nil;v.owner=nil;v.components.inventoryitem.owner=nil;return v end
        for i,x in pairs(self.itemslots) do if x==v then self.itemslots[i]=nil;v.owner=nil;v.components.inventoryitem.owner=nil;return v end end
    end
    function inv:GiveItem(v,slot) self.itemslots[slot or 1]=v;v.owner=p;v.components.inventoryitem.owner=p end
    function inv:GiveActiveItem(v) self.active=v;v.owner=p;v.components.inventoryitem.owner=p end
    p.components.inventory,p.replica.inventory=inv,inv
    p.components.playercontroller={IsControlPressed=no}
    return p,inv
end
local user,bag=player(false)
local bot,pack=player(true)
EQUIPSLOTS={HANDS="hands",BODY="body",HEAD="head"}
local owner={actor=bot}
TheWorld={ismastersim=true,HasTag=no,components={wicker_survivor=owner}}
CanEntitySeeTarget=yes
IsEntityDeadOrGhost=no
package.loaded["languages/loc"]={GetLocaleCode=function()return "en" end}
local handlers,actions={},{}
local ticket,wire,collect
function ActionHandler()return {} end
require("wicker_pack").Register({
    AddAction=function(id,_,fn)local a={fn=fn};actions[id]=a;return a end,
    AddComponentAction=function(_,_,fn)collect=fn end,AddStategraphActionHandler=noop,
    AddModRPCHandler=function(_,id,fn)handlers[id]=fn end,AddClientModRPCHandler=noop,
    GetClientModRPC=function(_,id)return id end,SendModRPCToClient=function(_,_,t,w)ticket,wire=t,w end,
})
local candidates={}
collect(bot,user,candidates,true)
assert(candidates[1]==actions.WICKER_PACK and candidates[1].rmb)
local function item(id,name)
    local v={GUID=id,prefab=name,IsValid=yes,components={inventoryitem={cangoincontainer=true}}}
    v.components.inventoryitem.GetGrandOwner=function()return v.owner end
    return v
end
local pauses,wakes=0,0
bot._wickerBrain={PauseForInspection=function() pauses=pauses+1 end,WakeForDecision=function() wakes=wakes+1 end}
local other=player(false)
other.userid="other"
assert(actions.WICKER_PACK.fn({doer=user,target=bot}))
local first=ticket
assert(actions.WICKER_PACK.fn({doer=other,target=bot}))
handlers.close(user,first+10)
assert(bot._wickerPackViewers[user] and pauses==1)
handlers.close(user,first)
assert(wakes==0 and bot._wickerPackViewers[other])
other.onremove()
assert(wakes==1 and not bot._wickerPackViewers,"disconnecting the last viewer releases the pause")
local twig=item(501,"twigs");pack:GiveItem(twig)
assert(actions.WICKER_PACK.fn({doer=user,target=bot}) and wire:find("twigs"))
-- Chest-style clicks: a stale snapshot changes nothing; a click takes the
-- stack onto the cursor; a click with a cursor item places it; Shift+click
-- moves the stack straight into the player's own inventory.
handlers.slot(user,ticket,1,1,400,false);assert(twig.owner==bot)
handlers.slot(user,ticket,1,1,501,false);assert(twig.owner==user and bag.active==twig and not pack:GetItemInSlot(1))
handlers.slot(user,ticket,1,2,0,false);assert(twig.owner==bot and pack:GetItemInSlot(2)==twig and not bag.active)
-- A partial merge cannot take more than the free stack capacity.
local more=item(509,"twigs")
bag.active,more.owner=more,user
local held,stored=5,38
more.components.stackable={StackSize=function()return held end,Get=function(_,n) held=held-n;return n end}
twig.components.stackable={StackSize=function()return stored end,CanStackWith=yes,RoomLeft=function()return 40-stored end,
    Put=function(_,n) stored=stored+n end}
handlers.slot(user,ticket,1,2,501,false)
assert(stored==40 and held==3 and bag.active==more and pack:GetItemInSlot(2)==twig)
handlers.slot(user,ticket,1,2,501,false)
assert(stored==40 and held==3)
twig.components.stackable=nil
local leaf=item(503,"cutgrass");bag.active=leaf;leaf.owner=user
handlers.slot(user,ticket,1,2,503,false);assert(twig.owner==bot,"a click must match the slot the player saw")
handlers.slot(user,ticket,1,2,501,false);assert(pack:GetItemInSlot(2)==leaf and bag.active==twig,"swap with the cursor")
bag.active=nil;pack.itemslots[2]=nil;pack:GiveItem(twig,1)
handlers.slot(user,ticket,1,1,501,true);assert(twig.owner==user and bag:GetItemInSlot(1)==twig and not bag.active)
bag.itemslots[1]=nil;pack:GiveItem(twig,1)
user.IsNear=no
handlers.slot(user,ticket,1,1,501,false);assert(twig.owner==bot and wire=="")
user.IsNear=yes
-- Her worn gear: a click takes it onto the cursor, Shift+click into the
-- player's inventory, and an item for that slot on the cursor swaps in.
function pack:GetEquippedItem(slot) return self.equipslots[slot] end
function pack:Unequip(slot) local v=self.equipslots[slot];self.equipslots[slot]=nil;if v then v.owner=nil end;return v end
function pack:Equip(v) self.equipslots[v.components.equippable.equipslot]=v;v.owner=bot end
local hat=item(504,"strawhat");hat.components.equippable={equipslot="head",IsRestricted=no};pack:Equip(hat)
assert(actions.WICKER_PACK.fn({doer=user,target=bot}),"reopen the panel closed by walking away")
handlers.slot(user,ticket,3,3,999,false);assert(pack.equipslots.head==hat,"a stale worn-slot click changes nothing")
handlers.slot(user,ticket,3,3,504,false);assert(bag.active==hat and not pack.equipslots.head)
handlers.slot(user,ticket,3,3,0,false);assert(pack.equipslots.head==hat and not bag.active,"the hat goes back on")
handlers.slot(user,ticket,3,3,504,true);assert(bag:GetItemInSlot(1)==hat and not pack.equipslots.head)
bag.itemslots[1]=nil
local spear=item(505,"spear");spear.components.equippable={equipslot="hands",IsRestricted=no};bag.active=spear;spear.owner=user
handlers.slot(user,ticket,3,1,0,false);assert(pack.equipslots.hands==spear and not bag.active,"hand an item for an empty slot")
pack.equipslots.hands=nil
-- A backpack never goes on the cursor: taking hers puts it on the player's back.
local bp=item(506,"backpack");bp.components.inventoryitem.cangoincontainer=false
bp.components.equippable={equipslot="body",IsRestricted=no};pack:Equip(bp)
function bag:Equip(v) self.equipslots[v.components.equippable.equipslot]=v;v.owner=user;return true end
handlers.slot(user,ticket,3,2,506,false);assert(bag.equipslots.body==bp and not bag.active and not pack.equipslots.body,"her backpack goes on the player's back")
pack:Equip(bp);bag.equipslots.body=nil
handlers.slot(user,ticket,3,2,506,true);assert(bag.equipslots.body==bp and not bag:GetItemInSlot(1),"Shift does the same for a backpack")
bag.equipslots.body=nil
local tool=item(502,"axe");tool.owner=bot;tool.components.inventoryitem.owner=bot;pack.equipslots.hands=tool
local drops={}
function pack:DropItem(v)
    if self.equipslots.hands==v then self.equipslots.hands=nil else self:RemoveItem(v) end
    v.owner=nil;drops[#drops+1]=v
end
bot.ClearBufferedAction=noop;bot.OnWakeUp=noop;bot.Remove=function(self)self.removed=true end
bot.components.locomotor={StopMoving=noop,Clear=noop}
bot.components.rider={ActualDismount=noop};bot.components.bundler={StopBundling=noop}
bot.components.constructionbuilder={StopConstruction=noop}
bot.GetSaveRecord=function()
    assert(not next(pack.itemslots) and not next(pack.equipslots))
    return {data={hp=41,inventory={}},x=8,z=15},{}
end
TheShard={GetShardId=function()return "1" end};Shard_IsMaster=yes
local tr=require("components/wicker_shard_travel")(TheWorld)
tr.initialReady,tr.summoned=true,true
tr.spawn=function()assert(owner.offline and owner.record.data.hp==41);owner.actor=player(true);owner.record=nil end
tool.components.inventoryitem.islockedinslot=true
assert(not tr:SetOnline(false,user) and not owner.offline and #drops==0)
tool.components.inventoryitem.islockedinslot=false
assert(tr:SetOnline(false,user) and owner.offline and not owner.actor and bot.removed)
assert(#drops==2 and tr:HasSummoned() and owner.record.data.hp==41)
assert(tr:SetOnline(false,user) and #drops==2)
assert(tr:SetOnline(true,user) and owner.actor and not owner.offline and #drops==2)
assert(not next(owner.actor.components.inventory.itemslots))
print("PASS right-click, server inventory, stale/distant transfers, single logout drop, same resident on login")
