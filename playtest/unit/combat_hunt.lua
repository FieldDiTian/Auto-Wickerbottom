-- Lua 5.1. Square turf membership, target lifetimes and a defensive post.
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

local worked
package.loaded.wicker_combat={
    Huntable=function(_,v) if v.huntable then return true end return false,"protected" end,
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

TILE_SCALE=4
TheWorld.Map={GetTileCenterPoint=function(_,x,_,z)
    return 4*math.floor((x+2)/4),0,4*math.floor((z+2)/4)
end}
function actor:GetPosition() return self.pos end
local Targets=require("wicker_combat_targets")
local hp=actor.components.health
hp.currenthealth,hp.maxhealth=125,125
local outside=creature("spider",2.01,0)
local near=creature("hound",1,1)
local corner=creature("spider",-1.9,1.9)
local pet=creature("hound",.2,0,false)
local passing=creature("lunarthrall_plant_vine_end",.1,0)
local o={kind="hunt",id=3,x=0,z=0}
survivor.playerOrder=o
assert(Hunt.Scan(actor,o)==near)
assert(Hunt.Work(h,{},o)==false and worked==near)
near.duel=true
hp.currenthealth=25
assert(not Hunt.Work(h,{},o))
hp.currenthealth=26
assert(Hunt.Work(h,{},o))
near.cooldown=true
local w,why,notice=Hunt.Work(h,{},o)
assert(w==false and notice.signal=="combat_cooldown" and notice.delay==.3)
near.cooldown=nil
near.pos=Vector3(5,0,1)
corner.pos=Vector3(-7,0,4)
assert(Hunt.Work(h,{},o) and o.x==0 and o.z==0)
local function die(v)
    v.components.health.dead=true
    v.listeners.death()
end
die(near)
assert(not Hunt.Work(h,{},o) and worked==corner and o.kills==1)
die(corner)
assert(Hunt.Work(h,{},o)=="done" and o.kills==2)
assert(not outside.listeners.death and not pet.listeners.death and not passing.listeners.death)
local post={defend=true,x=0,z=0}
survivor.playerOrder,survivor.standby=nil,post
worked=nil
assert(Hunt.Defend(h,post)==false and not worked)
actor.pos=Vector3(4,0,0)
outside.components.combat.target=actor
assert(Hunt.Defend(h,post)==nil and not Targets.Hunted(outside))
actor.pos=Vector3(1,0,0)
assert(not Hunt.Defend(h,post) and Targets.Hunted(outside))
actor.pos=Vector3(4,0,0)
outside.components.combat.target=nil
assert(not Hunt.Defend(h,post) and Targets.Hunted(outside))
die(outside)
assert(Hunt.Defend(h,post)==nil,"return to the post after the kill")
actor.pos=Vector3(0,0,0)
assert(Hunt.Defend(h,post)==false)
print("PASS square turf sweep, defense, return and shared floor")
