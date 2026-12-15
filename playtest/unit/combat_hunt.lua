-- Lua 5.1. Hunt order: the creature nearest the mark is taken, found again
-- by kind after a reload, opened on with the stock attack, handed to the
-- fight directors once it answers, and the order ends when it dies.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local native=assert(os.getenv("DST_SCRIPTS"),"set DST_SCRIPTS")
dofile(native.."/class.lua")
package.loaded.class=true
dofile(native.."/vector3.lua")
STRINGS={NAMES={SPIDER="Spider",HOUND="Hound"}}
local function yes() return true end
local function no() return false end

local world={}
TheSim={FindEntities=function(_,x,_,z,r)
    local out={}
    for _,v in ipairs(world) do
        if (v.pos.x-x)^2+(v.pos.z-z)^2<=r*r then out[#out+1]=v end
    end
    return out
end}

local actor={pos=Vector3(0,0,0),components={health={GetPercent=function() return 1 end}}}
local survivor={actor=actor}
TheWorld={components={wicker_survivor=survivor}}

local function creature(name,x,z,huntable)
    local v={prefab=name,pos=Vector3(x,0,z),listeners={},huntable=huntable~=false}
    v.components={health={dead=false,IsDead=function(h) return h.dead end,GetPercent=function() return .5 end},
        combat={}}
    function v:IsValid() return not self.removed end
    function v:GetPosition() return Vector3(self.pos.x,0,self.pos.z) end
    function v:GetDistanceSqToPoint(x,_,z) return (self.pos.x-x)^2+(self.pos.z-z)^2 end
    function v:ListenForEvent(e,fn) self.listeners[e]=fn end
    world[#world+1]=v
    return v
end

local opened,worked
package.loaded.wicker_combat={
    Huntable=function(_,v) if v.huntable then return true end return false,"protected" end,
    HuntOpen=function(_,v,valid) opened={v=v,valid=valid} return true end,
    -- The fight directors take a creature they have a playbook for; the
    -- test marks that with v.duel. A cooldown comes back as a wait signal.
    Work=function(_,v)
        worked=v
        if v.cooldown then return false,"cooldown",.3,"combat_cooldown" end
        return v.duel==true
    end,
}
local Hunt=require("wicker_command_hunt")
local h={actor=actor}

-- The nearest huntable creature within the ring; protected ones are skipped
-- and named as the reason when nothing else is there.
local far=creature("spider",4,0)
local near=creature("hound",1,1)
local pet=creature("hound",.2,0,false)
assert(Hunt.Find(actor,0,0)==near)
local none,why=Hunt.Find(actor,30,30)
assert(none==nil)
world={pet}
none,why=Hunt.Find(actor,0,0)
assert(none==nil and why=="protected")
world={far,near,pet}

-- Bind keeps plain data on the order; the work opens on a creature that is
-- not fighting her yet.
local o={kind="hunt",id=3}
survivor.playerOrder=o
Hunt.Bind(o,near)
assert(o.prefab=="hound" and o.name=="Hound" and o.x==1 and o.z==1)
assert(Hunt.Target(o)==near)
assert(Hunt.Work(h,{},o)==true and opened.v==near and opened.valid())
-- With a playbook the fight directors carry it from the first step, and
-- their waits reach the order loop as a signal.
near.duel=true
opened=nil
assert(Hunt.Work(h,{},o)==true and worked==near and not opened)
near.cooldown=true
local w,why,notice=Hunt.Work(h,{},o)
assert(w==false and notice.signal=="combat_cooldown" and notice.delay==.3 and not opened)
near.cooldown=nil
-- It moved; the order follows its last position.
near.pos=Vector3(6,0,2)
Hunt.Work(h,{},o)
assert(o.x==6 and o.z==2)
-- Low health: wait before opening on it.
near.components.combat.target=nil
actor.components.health.GetPercent=function() return .4 end
local acted,reason=Hunt.Work(h,{},o)
assert(acted==false and reason:find("health",1,true))
actor.components.health.GetPercent=function() return 1 end

-- After a reload the live creature is gone from memory: the nearest of its
-- kind near the last position is taken again.
local o2={kind="hunt",id=4,prefab="spider",name="Spider",x=4.5,z=0}
assert(Hunt.Target(o2)==far)

-- Death ends the order as done.
near.listeners.death()
assert(o.killed)
acted,reason=Hunt.Work(h,{},o)
assert(acted=="done" and reason:find("Hound",1,true))
-- A target that vanished without dying fails the order.
local o3={kind="hunt",id=5}
Hunt.Bind(o3,far)
survivor.playerOrder=o3
far.removed=true
acted=Hunt.Work(h,{},o3)
assert(acted=="failed")
print("PASS hunt: nearest huntable at the mark, protected refused, opening, hand-off to the fight, follow, health wait, reload, kill and loss")
