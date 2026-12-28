-- Run from the repository root with Lua 5.1. One light judgement for every
-- piece of light gear: no list of names, no flip-flop between taking a
-- light off beside outside light and putting it back on for the dark.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local now=0
GetTime=function() return now end
FRAMES=1/30
ACTIONS={EQUIP={id="EQUIP"}}

-- The outside world, as the controller reads it through wicker_dark.
local world={daylight=false,fixed=false,emitter=false,ambient=false}
package.loaded.wicker_dark={
    Daylight=function() return world.daylight end,
    FixedLightAt=function(_,_,seconds) return world.fixed and (world.fixedSeconds or math.huge)>=seconds and {} or nil end,
    ExternalEmitterAt=function() return world.emitter end,
    AmbientLit=function() return world.ambient end,
}
package.loaded.wicker_light_budget={NightWindow=function() return 0,100 end}
package.loaded.wicker_equipped_light={Active=function(_,v) return v.on==true end}
local Gear=require("wicker_light_gear")
local Control=require("wicker_light_control")

local function pos(x,z) return {x=x,z=z,DistSq=function(a,b) return (a.x-b.x)^2+(a.z-b.z)^2 end} end
local actor={pos=pos(0,0),components={inventory={equipslots={}}}}
function actor:GetPosition() return self.pos end

local function shiningFx(owner)
    return {IsValid=function() return true end,IsAsleep=function() return false end,
        entity={GetParent=function() return owner end},
        Light={IsEnabled=function() return true end,GetRadius=function() return 4 end}}
end
local function item(prefab,c)
    local v={prefab=prefab,components=c or {},HasTag=function() return false end}
    v.components.equippable=v.components.equippable or {IsEquipped=function() return v.worn==true end}
    return v
end
local function fueled(seconds,accepting)
    return {currentfuel=seconds,rate=1,accepting=accepting,IsEmpty=function(f) return f.currentfuel<=0 end}
end

-- Gear is recognised by behaviour. The Celestial Crown needs no fuel and
-- shines through its attached light.
local crown=item("alterguardianhat")
assert(Gear.Is(crown) and Gear.Working(crown) and Gear.Seconds(crown)==math.huge and Gear.PackRank(crown)==3)
crown.worn=true;crown._light=shiningFx(actor)
assert(Gear.Shining(actor,crown))
local torch=item("torch",{fueled=fueled(60,false)})
local lantern=item("lantern",{fueled=fueled(400,true)})
assert(Gear.PackRank(torch)==1 and Gear.PackRank(lantern)==2 and Gear.Refillable(lantern) and not Gear.Refillable(torch))
-- A modded lamp joins the first time it shines on her; a glowing weapon never does.
local modded=item("glowcap_mod");modded.worn=true;modded._light=shiningFx(actor)
assert(not Gear.Is(modded) and Gear.Learn(actor,modded) and Gear.Is(modded))
local sword=item("glowsword",{weapon={}});sword.worn=true;sword._light=shiningFx(actor)
assert(not Gear.Learn(actor,sword) and not Gear.Is(sword))
-- Light worn by someone else is not hers.
local hat=item("minerhat",{fueled=fueled(300,true)});hat.worn=true;hat._light=shiningFx({})
assert(not Gear.Shining(actor,hat))

local function settle(item)
    local r
    for _=1,Control.IDLE+2 do r=Control.Idle(actor,item); now=now+1 end
    return r
end

-- Night, no outside light: every kind of light gear stays on.
for _,v in ipairs({crown,torch,lantern,modded}) do
    assert(Control.NeedOwn(actor) and not settle(v),v.prefab.." stays on in the dark")
end
-- A teammate's miner hat or torch, or a lamp left on the ground, lights her
-- spot (wicker_dark.ExternalEmitterAt): she may save her own.
world.emitter=true
assert(not Control.NeedOwn(actor) and settle(crown),"a teammate's light lets her save her own")
world.emitter=false

-- Scaled Furnace: lasting fixed light where she stands. A dark walk to the
-- fridge keeps her light on until she gets there.
world.fixed=true
local fridge={IsValid=function() return true end,GetPosition=function() return pos(20,0) end}
Control.Request(actor,fridge)
assert(Control.NeedOwn(actor) and not settle(lantern),"the dark walk keeps the lamp")
actor.pos=pos(18,0)
assert(settle(lantern),"arrived: back in lasting light, the lamp comes off")
actor.pos=pos(0,0)
-- A fire about to go out is not lasting light.
world.fixedSeconds=10
assert(Control.NeedOwn(actor) and not settle(lantern))
world.fixedSeconds=nil

-- A light that comes and goes cannot flip her lamp: it must stay "not
-- needed" for IDLE seconds of regular checks.
local flips=0
for i=1,20 do
    world.fixed=i%3~=0
    if Control.Idle(actor,lantern) then flips=flips+1 end
    now=now+1
end
assert(flips==0,"flickering light never takes the lamp off")
-- A gap in observation starts the count again.
world.fixed=true
Control.Idle(actor,lantern);now=now+1
Control.Idle(actor,lantern);now=now+15
assert(not Control.Idle(actor,lantern))

-- A light just put on against darkness stays on at night for LASTING s,
-- but not in daylight.
Control.Hold(actor)
assert(not settle(lantern),"just equipped against darkness")
now=now+Control.LASTING
assert(settle(lantern))
Control.Hold(actor)
world.fixed=false;world.daylight=true
TheWorld={state={isday=true},HasTag=function() return false end}
TheWorld.components={wicker_survivor={actor=actor,machine={pending={native="LIGHT"}}}}
assert(not Control.Idle(actor,torch),"finish the pending ignition in daylight")
TheWorld.components.wicker_survivor.machine.pending=nil
assert(Control.Idle(actor,torch),"real daylight releases a lit torch on the first check")
TheWorld.state.isday=false
assert(settle(lantern),"daylight needs no guard")
world.daylight=false;world.fixed=true
now=now+Control.LASTING
assert(settle(lantern))
Control.Request(actor,nil,actor:GetPosition())
assert(not Control.Idle(actor,lantern),"an immediately completed request cannot inherit old idle time")
assert(settle(lantern),"a stable outside light can release the lamp again")
world.daylight=false

-- Swapping worn light for other gear: playtest/unit/rain_refuge.lua.

-- Every light-gear equip for a walk registers that walk.
local queued
local house={actor=actor,inventoryAction=function(_,v,act,valid,label) queued={v,act,label}; return true end}
actor._wickerLampWalk=nil
assert(Control.Equip(house,crown,nil,pos(30,0),nil,"EQUIP_QUILL_LIGHT"))
assert(queued[1]==crown and queued[2]==ACTIONS.EQUIP and Control.Walking(actor))
print("light control ok")
