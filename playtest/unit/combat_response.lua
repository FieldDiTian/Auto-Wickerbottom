-- Fight or leave is decided in one place: the combat layer speaks first and
-- the escape route runs only when it declines.
-- Run with Lua 5.1 from the project root.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local calls={}
local fight={false}
local unsafe=false
package.loaded.wicker_combat={
    Work=function() calls[#calls+1]="fight"; return unpack(fight) end,
    Group=function() return false end,
}
package.loaded.wicker_retreat={
    Escape=function() calls[#calls+1]="escape"; return true end,
    PondEscape=function() calls[#calls+1]="pond"; return true end,
}
package.loaded.wicker_dark={Unsafe=function() return unsafe end}
package.loaded.wicker_combat_duel={Profile=function(v) return v.profiled end}
package.loaded.wicker_combat_profiles={Own=function(boss,e) return boss.components.leader:IsFollower(e) end}
local Response=require("wicker_combat_response")
local nearby={}
TheSim={FindEntities=function() return nearby end}
local h={actor={Transform={GetWorldPosition=function() return 0,0,0 end},IsNear=function() return true end}}
local function light() calls[#calls+1]="light"; return true end
local function run(...) calls={}; return Response.Pursuit(h,{},nil,light) end

fight={true}
assert(run() and table.concat(calls,",")=="fight","a fight the combat layer takes never starts an escape")
fight={false,"waiting",.5,"combat_cooldown"}
assert(not run() and table.concat(calls,",")=="fight","a fight waiting for its cooldown holds; no escape")
fight={false}
assert(run() and table.concat(calls,",")=="fight,escape","a declined fight hands over to the escape route")
unsafe=true
fight={false,"waiting",.5,"combat_cooldown"}
assert(run() and table.concat(calls,",")=="fight,light","a waiting fight in unsafe dark lights up first")
unsafe=false

local hound={prefab="mutatedhound"}
local boss={profiled=true,IsValid=function() return true end,
    components={leader={IsFollower=function(_,f) return f==hound end}}}
calls={}
fight={true}
assert(Response.Boss(h,boss,boss) and calls[1]=="fight","a profiled raid boss on her is dueled")
calls={}
assert(not Response.Boss(h,{},boss) and #calls==0,"another pursuer during a raid is not the boss duel")
calls={}
assert(Response.Boss(h,hound,boss) and calls[1]=="fight","chased by its own hound, the boss fight goes on")
assert(not Response.Boss(h,{profiled=false},nil),"no boss, no duel")
-- Chased by a boss's summons beside it: the boss comes before the escape.
local guarded=false
local warg={profiled=true,components={leader=boss.components.leader,health={IsDead=function() return false end}}}
package.loaded.wicker_combat_duel.Guard=function() guarded=true; return true end
nearby={warg}
fight={false}
calls={}
assert(Response.Pursuit(h,hound,nil,light) and table.concat(calls,",")=="fight" and guarded,
    "the summons belong to the boss fight, with no second duel")
guarded=false
calls={}
assert(Response.Pursuit(h,{prefab="mutatedhound"},nil,light) and table.concat(calls,",")=="fight,escape" and not guarded,
    "an unrelated boss cannot override a declined fight")
nearby={}
print("PASS fight before escape: taken, waiting, declined, dark, raid boss and boss summons")
