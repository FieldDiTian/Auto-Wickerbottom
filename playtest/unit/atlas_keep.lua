-- A full atlas gives up walked ground before the places a later plan
-- depends on (robot/atlas). Before this rule one FIFO held every kind, so
-- 512 steps of a long walk pushed out the Pig King and the altars.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
GetTime=function() return 1 end
local tile=1
TheWorld={state={cycles=1,time=0},meta={session_identifier="one"},components={wicker_survivor={}},
    Map={GetTileAtPoint=function() return tile end,IsOceanAtPoint=function() return false end}}
local Atlas=require("robot/atlas")
local function thing(prefab,x,z,extra)
    local e={prefab=prefab,components=extra or {}}
    function e:IsValid() return true end
    function e:GetPosition() return {x=x,z=z} end
    return e
end
local pos={x=0,z=0}
local brain={actor={GetPosition=function() return pos end},
    house={nearby={thing("pigking",8,8),thing("moonbase",-8,8),thing("cave_entrance",8,-8),thing("icebox",2,2),
        thing("evergreen",4,4,{workable={}})}}}
Atlas.Observe(brain,{home={x=0,z=0},speed=6},pos)
local map=Atlas.Local(TheWorld)
local function count(kind)
    local n=0
    for _,id in ipairs(map.keys) do if map.cells[id].kind==kind then n=n+1 end end
    return n
end
assert(count("trade")==1 and count("mission")==1 and count("portal")==1 and count("store")==1 and count("home")==1)
-- A long walk across fresh ground, far beyond the limit.
brain.house.nearby={}
for i=1,1500 do
    pos={x=i*4,z=4000}
    Atlas.Observe(brain,{home={x=0,z=0},speed=6},pos)
end
assert(#map.keys==512,#map.keys)
assert(count("trade")==1 and count("mission")==1 and count("portal")==1 and count("store")==1 and count("home")==1,
    "named places survive the walk")
assert(count("resource")==0 and count("terrain")==507,"the oldest cheap points made room")
-- The newest ground is the ground kept.
local newest=map.cells[map.keys[#map.keys]]
assert(newest.kind=="terrain" and newest.x==6000)
-- keys and cells stay in step.
local cells=0
for _ in pairs(map.cells) do cells=cells+1 end
assert(cells==#map.keys)
-- Danger marks go next; named places go only when nothing else is left.
for i=1,600 do Atlas.Observe(brain,{danger="fire"},{x=i*4,z=-4000}) end
assert(#map.keys==512 and count("terrain")==0 and count("danger")==507 and count("trade")==1 and count("mission")==1)
print("atlas keep ok")
