-- Regression for the dedicated-server probe with zero authenticated clients:
-- awake actor, burning torch, correct parents and coordinates, asleep light.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local Light=require("wicker_equipped_light")
local function node(prefab,parent,sleeps)
    local v={prefab=prefab,valid=true,asleep=sleeps,toggles={}}
    function v:IsValid() return self.valid end
    function v:IsAsleep() return self.asleep end
    v.entity={GetParent=function() return parent end,SetCanSleep=function(_,can)
        v.toggles[#v.toggles+1]=can
        if not can then v.asleep=false end
    end}
    return v
end
local actor={components={inventory={equipslots={}}},listeners={}}
function actor:ListenForEvent(event,fn) assert(not self.listeners[event]); self.listeners[event]=fn end
local slots=actor.components.inventory.equipslots
local torch=node("torch",actor,true)
local fx=node("torchfire",actor,true)
local emission=node(nil,actor,true)
torch.fires={fx}; fx._light=emission
local external=node(nil,nil,true)
local spare=node("torch",actor,true)
Light.Attach(actor); Light.Attach(actor)
slots.hands=torch
actor.listeners.equip()
assert(torch:IsAsleep() and not fx:IsAsleep() and not emission:IsAsleep() and spare:IsAsleep())
Light.Sync(actor); assert(#emission.toggles==1 and emission.toggles[1]==false)
-- Release the default policy when a teammate takes the torch, even if its
-- flame has already been removed by the native unequip handler.
slots.hands=nil; fx.valid=false
actor.listeners.unequip()
assert(#torch.toggles==0 and emission.toggles[2] and #fx.toggles==1 and not actor._wickerLightAwake)
for _,type in ipairs({"lantern","minerhat"}) do
    local item=node(type,actor,false); slots.head=item
    item._light=node(type.."light",actor,false)
    -- The engine may decide to sleep a newly spawned entity after equip.
    actor.listeners.equip(); assert(#item._light.toggles==0)
    item._light.asleep=true; Light.Sync(actor); assert(not item._light:IsAsleep())
    local original=item._light
    item._light=external; Light.Sync(actor)
    assert(original.toggles[2] and external:IsAsleep() and #external.toggles==0)
    item._light=node(type.."light",actor,true); Light.Sync(actor)
    actor.listeners.onremove()
    assert(item._light.toggles[2] and #item.toggles==0)
end
print("PASS native equipped torch, lantern and miner hat light wake, replacement, release and actor removal")

local Dark=require("wicker_dark")
local yes=function() return true end
local no=function() return false end
local glow={IsEnabled=yes,GetRadius=function() return 6 end,GetCalculatedRadius=function() return 6 end}
-- pikrhhrw: ambient light in camp masked an inactive berry emitter.
function GetTime() return 0 end
local spell=node("wormlight_light",nil,false)
spell.components={spell={active=true,lifetime=10,duration=240}}
spell.fx=node("wormlight_light_fx",actor,true)
spell.fx.Light=glow
actor.wormlight=spell
actor.IsInLight=yes
slots.head=nil
assert(not Light.Glow(actor))
Light.Sync(actor)
assert(Light.Glow(actor)==230)
spell.fx.Light={IsEnabled=yes,GetRadius=function() return 0 end}
assert(not Light.Glow(actor))
spell.fx.Light=glow
spell.components.spell.lifetime=240
assert(not Light.Glow(actor))
actor.wormlight=nil
Light.Sync(actor)
assert(spell.fx.toggles[2])
local pit=node("firepit",nil,true)
local flame=node("campfirefire",pit,true)
local emission=node("firefx_light",pit,true)
emission.Light=glow
flame.components={firefx={light=emission}}
local burning=true
pit.components={burnable={IsBurning=function() return burning end,fxchildren={flame}},
    fueled={currentfuel=30,consuming=true}}
local mushroom=node("mushroom_light",nil,true)
mushroom.Light=glow
local unknown=node("someone_elses_sleeper",nil,true)
unknown.Light=glow
local unlit=node("coldfirepit",nil,true)
unlit.components={burnable={IsBurning=no},fueled={consuming=false,currentfuel=0}}
local world={pit,unlit,mushroom,unknown}
for _,v in ipairs(world) do v.HasTag=no end
local x=0
TheSim={FindEntities=function(_,origin,_,_,radius) return math.abs(origin)<=radius and world or {} end}
actor.Transform={GetWorldPosition=function() return x,0,0 end}
local ghost=false
actor.HasTag=function(_,tag) return tag=="playerghost" and ghost end
actor.IsInLight=function() return burning and not emission:IsAsleep() end
slots.head=nil
local clients={{performance=1}}
TheNet={IsDedicated=yes,GetClientTable=function() return clients end}
actor.Network={}
actor.IsAsleep=no
actor.entity={WorldToLocalSpace=function(_,wx,wy,wz) return wx-x,wy,wz end}
pit.entity.WorldToLocalSpace=function(_,wx,wy,wz) return wx-2,wy,wz end
pit.GetCurrentPlatform=function() end
local currentParent=pit
local localX=0
local parentChanges=0
local admitsWake=true
function emission.entity:GetParent() return currentParent end
function emission.entity:SetCanSleep(allow) table.insert(emission.toggles,allow) end
function emission.entity:SetParent(parent)
    parentChanges=parentChanges+1
    currentParent=parent==pit.entity and pit or actor
    if parent==actor.entity and admitsWake then emission.asleep=false end
end
emission.Transform={
    GetWorldPosition=function() return localX+(currentParent==pit and 2 or x),0,0 end,
    SetPosition=function(_,pos) localX=pos end,
}
assert(Dark.HearthRadius(pit)==0)
clients[2]={userid="Wilson"}
Light.Sync(actor)
assert(parentChanges==0 and #emission.toggles==0,"player connects before the next simulation update")
clients[2]=nil;pit.GetCurrentPlatform=yes
Light.Sync(actor)
assert(parentChanges==0,"a fire on a moving platform stays under its stock physics parent")
pit.GetCurrentPlatform=no
Light.Sync(actor)
assert(Dark.HearthRadius(pit)==6 and parentChanges==2 and currentParent==pit and localX==0)
assert(pit:IsAsleep() and flame:IsAsleep() and mushroom:IsAsleep() and #unlit.toggles==0 and #unknown.toggles==0)
Light.Sync(actor)
assert(#emission.toggles==1 and parentChanges==2)
-- Dedicated worlds can put the existing emitter back to sleep after a
-- successful wake while the same resident is still standing beside the pit.
local mockTime=10
function GetTime() return mockTime end
emission.asleep=true
Light.Sync(actor)
assert(not emission:IsAsleep() and Dark.HearthRadius(pit)==6)
assert(parentChanges==4)
x=20;Light.Sync(actor)
assert(emission.toggles[2] and #pit.toggles==0 and #flame.toggles==0)
x=0;emission.asleep=true;Light.Sync(actor)
burning=false;Light.Sync(actor)
assert(emission.toggles[4] and not actor._wickerLightAwake)
burning=true;emission.asleep=true
Light.Sync(actor);ghost=true;Light.Sync(actor)
assert(emission.toggles[6] and not actor._wickerLightAwake)

ghost=false;emission.asleep=true;admitsWake=false
actor._wickerDarkFuel={[pit]=true}
Light.Sync(actor);Light.Sync(actor)
assert(actor._wickerDarkFuel[pit] and Dark.HearthRadius(pit)==0 and parentChanges==10,
    "a failed native wake is not illumination and does not cause repeated reparenting")
world={}
Light.Sync(actor)
assert(emission.toggles[#emission.toggles] and not actor._wickerLightAwake)
emission.asleep=false;Light.Sync(actor)
assert(not actor._wickerDarkFuel,"new darkness incident only after native illumination returns")
world={pit};emission.asleep=true;Light.Sync(actor);actor.listeners.onremove()
assert(emission.toggles[#emission.toggles] and not actor._wickerLightAwake)
admitsWake=true;Light.Sync(actor)
local changes=parentChanges
clients[2]={userid="Wilson"}
Light.Sync(actor)
assert(not actor._wickerLightAwake and emission.toggles[#emission.toggles] and parentChanges==changes and currentParent==pit,
    "a joining human immediately returns the emitter to ordinary dedicated policy")
print("PASS original fire emitter, unchanged native parent/coordinates, release, connected clients, platforms and declined wake")

-- Rehydrated minerhatlight is enabled and already actor-parented but dark.
-- The headless Caves engine does not wake this existing child on SetCanSleep.
world={};clients[2]=nil;slots.hands=nil
local now=10
function GetTime() return now end
local hat=node("minerhat",actor,true)
local lamp=node("minerhatlight",actor,true)
hat.components={equippable={IsEquipped=yes},fueled={IsEmpty=no,currentfuel=361,consuming=true}}
slots.head=hat;hat._light=lamp;lamp.Light=glow
local parent,xoffset=actor,1.25
function lamp.entity:GetParent() return parent end
function lamp.entity:SetCanSleep(value) table.insert(lamp.toggles,value) end
local calls=0
function lamp.entity:SetParent(what)
    calls=calls+1; parent=what==actor.entity and actor or nil
    if parent==actor then lamp.asleep=false end
end
lamp.Transform={GetWorldPosition=function()return xoffset+(parent==actor and x or 0),0,0 end,
    SetPosition=function(_,v)xoffset=v end}
local lit=false
actor.IsInLight=function()return lit end
actor.components.grue={level=0,nextHitTime=6}
Light.Sync(actor)
assert(calls==2 and not lamp:IsAsleep() and parent==actor and xoffset==1.25 and hat.components.fueled.currentfuel==361)
assert(Light.Settling(actor) and not Light.Active(actor,hat),"native LightWatcher still needs a simulation update")
actor.components.grue.nextHitTime=.1;assert(not Light.Settling(actor),"imminent darkness damage still admits a fallback")
actor.components.grue.nextHitTime=6;lit=true;assert(Light.Active(actor,hat))
now=11;Light.Sync(actor)
assert(calls==2 and not Light.Settling(actor),"a successful wake must not extend a darkness grace timer")
slots.head=nil;Light.Sync(actor);assert(lamp.toggles[#lamp.toggles]==true)
print("PASS migrated miner hat: awake native emitter, unchanged attachment and fuel, bounded watcher settlement")

-- In the day-378 save the lamp was awake, fueled and attached but the
-- engine reported zero light at the emitter's own coordinates.
local callback,owner=nil,actor
actor.LightWatcher={}
actor.IsValid=yes
hat.components.inventoryitem={GetGrandOwner=function()return owner end}
TheSim.GetLightAtPoint=function()return lit and .739 or 0 end
FRAMES=1/30
function lamp:DoTaskInTime(delay,fn) assert(delay>=FRAMES);callback=fn end
slots.head=hat;lit=false
now=20;Light.Sync(actor)
assert(parent==nil and callback and xoffset==1.25)
callback()
assert(parent==actor and xoffset==1.25 and hat.components.fueled.currentfuel==361)
local count=calls
Light.Sync(actor);assert(calls==count,"do not retry the same light every frame")
lit=true;now=23;Light.Sync(actor);assert(calls==count and Light.Active(actor,hat))
Light.Sync(actor,true)
assert(calls==count,"a lit arrival keeps the existing lamp attached")
local realField=TheSim.GetLightAtPoint
TheSim.GetLightAtPoint=function() return 0 end
Light.Sync(actor,true)
assert(parent==nil and calls==count+1,"on arrival check the actual field before the watcher has updated")
callback()
assert(parent==actor and xoffset==1.25 and hat.components.fueled.currentfuel==361)
TheSim.GetLightAtPoint=realField
lit=false;now=26;Light.Sync(actor);owner=nil;slots.head=nil
callback();assert(parent==nil,"an unequipped lamp must not be attached to its old owner")
print("PASS awake but dark native lamp, registration delay, retry interval and ownership change")

-- Real EQUIP events include the item even for a non-light hat.
local eye=node("eyebrellahat",actor,false)
local crown=node("alterguardianhat",actor,false)
slots.head=eye
actor.listeners.equip(actor,{item=eye,eslot="head"})
assert(not actor._wickerEquippingLamp)
slots.head=crown
actor.listeners.equip(actor,{item=crown,eslot="head"})
assert(actor._wickerEquippingLamp==crown and actor._wickerEquipGrace>now)
print("PASS native equip event distinguishes the Eyebrella from a light-bearing Crown")
