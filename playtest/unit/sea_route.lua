-- E07 sea routes: around an island, shore margin, obstacles, landing
-- beside the goal, smoothing, waypoint following and the budget.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local Sea=require("robot/sea_route")
-- A sea with land where land(x,z) is true; shore distance by brute force.
local function world(land,stacks)
    return function(x,z)
        if land(x,z) then return nil end
        if stacks and stacks(x,z) then return {blocked=true} end
        local shore
        for r=4,Sea.NEAR,2 do
            for a=0,7 do
                local t=a*math.pi/4
                if land(x+r*math.cos(t),z+r*math.sin(t)) then shore=r break end
            end
            if shore then break end
        end
        return {shore=shore}
    end
end
local function run(s) while Sea.Step(s,500)==Sea.CALCULATING do end return s end

-- Open water: one straight leg.
local open=world(function() return false end)
local s=run(Sea.NewSearch(open,{x=0,z=0},{x=200,z=0}))
assert(s.status==Sea.FOUND and #s.steps==2,"straight across open water: "..#(s.steps or {}))

-- An island in the way (x 60..140, z -60..60): around it, never on it,
-- never within the margin.
local island=function(x,z) return x>=60 and x<=140 and z>=-60 and z<=60 end
s=run(Sea.NewSearch(world(island),{x=0,z=0},{x=200,z=0}))
assert(s.status==Sea.FOUND)
for _,c in ipairs(s.cells) do assert(not island(c.x,c.z)) end
for i=2,#s.steps do assert(Sea.Clear(s.cost,s.steps[i-1],s.steps[i]),"smoothed legs stay on water") end
assert(#s.steps>=3 and #s.steps<#s.cells,"smoothing drops cells")
assert(Sea.Length(s.steps)>200 and Sea.Length(s.steps)<330,"a sane detour: "..Sea.Length(s.steps))

-- Goal on land (a landing shore): the route ends in the water beside it.
local coast=function(x) return x>=200 end
s=run(Sea.NewSearch(world(coast),{x=0,z=0},{x=204,z=0},{radius=20}))
assert(s.status==Sea.FOUND)
local last=s.steps[#s.steps]
assert(last.x<200 and last.x>=180,"ends offshore beside the landing: "..last.x)

-- Sea stacks block their cells.
local stacks=function(x,z) return x==100 and math.abs(z)<=40 end
s=run(Sea.NewSearch(world(function() return false end,stacks),{x=0,z=0},{x=200,z=0}))
for _,c in ipairs(s.cells) do assert(not stacks(c.x,c.z)) end

-- A lake with no way out: no route, with a reason, inside the work limit.
local walled=function(x,z) return math.abs(x)>=40 or math.abs(z)>=40 end
s=run(Sea.NewSearch(world(walled),{x=0,z=0},{x=200,z=0},{limit=5000}))
assert(s.status==Sea.NOPATH and s.why)
s=Sea.NewSearch(world(function() return true end),{x=0,z=0},{x=200,z=0})
assert(s.status==Sea.NOPATH and s.why=="start not on open water")

-- Following: next waypoint, off-route detection.
s=run(Sea.NewSearch(world(island),{x=0,z=0},{x=200,z=0}))
local p,i=Sea.Next(s.steps,1,{x=0,z=0},6)
assert(i==2 and p==s.steps[2])
assert(not Sea.Off(s.steps,1,{x=1,z=1},8) and Sea.Off(s.steps,1,{x=100,z=0},8))
assert(Sea.Seconds(s.steps)>Sea.Length(s.steps)/Sea.SPEED)

-- Sliced work: a budget of 10 expansions leaves it calculating.
s=Sea.NewSearch(world(island),{x=0,z=0},{x=200,z=0})
assert(Sea.Step(s,10)==Sea.CALCULATING and s.work==10)
print("sea_route ok")
