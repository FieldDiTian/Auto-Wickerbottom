package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local Assist=require("wicker_combat_assist")
local Targets=require("wicker_combat_targets")
local now=0
function GetTime() return now end
local anchor={Get=function() return 0,0,0 end}
local health={IsDead=function() return false end,currenthealth=100,maxhealth=125}
local function yes() return true end
local function no() return false end
local player={userid="holder",components={health=health,combat={}},IsValid=yes,IsInLimbo=no,HasTag=no,
    GetPosition=function() return anchor end}
local h={actor={components={health=health}}}
local s={actor=h.actor,follow={user=player.userid}}
TheWorld={components={wicker_survivor=s}}
AllPlayers={player}
local d=4
local v={IsValid=yes,HasTag=yes,components={health=health,combat={target=player}},
    GetDistanceSqToPoint=function() return d*d end}
TheSim={FindEntities=function() return {v} end}
local guards,duels=0,0
local function guard(_,target)
    assert(target==v)
    guards=guards+1
    return false
end
package.loaded.wicker_combat_duel={Work=function(_,target)
    assert(target==v)
    duels=duels+1
    return true
end}
local Combat=require("wicker_combat")
for _,key in ipairs({"leif","leif_sparse","lordfruitfly","spiderqueen","antlion","bearger","mutatedbearger",
    "deerclops","mutateddeerclops","moose","warg","mutatedwarg"}) do
    v.prefab=key
    assert(Assist.Mode(v)=="duel",key)
end
for _,key in ipairs({"beequeen","dragonfly","eyeofterror","twinofterror1","twinofterror2","klaus",
    "daywalker","daywalker2","stalker","stalker_forest","toadstool","toadstool_dark","minotaur",
    "stalker_atrium","shadow_knight","shadow_bishop","shadow_rook","crabking","malbatross","sharkboi",
    "vault_pillar_guard","bat_boss","bat_boss_shadow","rocky_boss","rocky_boss_shadow","worm_boss",
    "worm_boss_shadow","wagboss_robot","alterguardian_phase1_lunarrift","alterguardian_phase2",
    "alterguardian_phase3","alterguardian_phase1","alterguardian_phase4_lunarrift","charlie_boss","shrouden"}) do
    v.prefab=key
    assert(Assist.Mode(v)=="generic",key)
end
-- The ordinary Warg has no profile until selected. Its assistance
-- eligibility must never extend to an unmarked solo Warg or an ally.
local warg={prefab="warg",IsValid=yes,HasOneOfTags=no,HasTag=function(_,tag) return tag=="epic" end,
    components={combat={defaultdamage=50},health={IsDead=no,IsInvincible=no}}}
h.actor.components.combat={CanTarget=yes,IsAlly=no}
assert(not Combat.Huntable(h.actor,warg))
assert(Combat.Huntable(h.actor,warg,Assist.Mode(warg)))
h.actor.components.combat.IsAlly=yes
assert(not Combat.Huntable(h.actor,warg,Assist.Mode(warg)))
h.actor.components.combat.IsAlly=no
warg.components.health.IsInvincible=yes
assert(not Combat.Huntable(h.actor,warg,Assist.Mode(warg)))
warg.components.health.IsInvincible=no
warg.components.combat.defaultdamage=0
assert(not Combat.Huntable(h.actor,warg,"duel"))
warg.prefab="antlion"
TUNING={SANDSPIKE={DAMAGE={TALL=50}}}
assert(not Combat.Huntable(h.actor,warg))
assert(Combat.Huntable(h.actor,warg,"duel"))
local calls=0
Combat.Huntable=function(_,target,mode)
    assert(mode==Assist.Mode(target))
    calls=calls+1
    return true
end
local function step() return Assist.Work(h,player,anchor,nil,guard) end
v.prefab="warg"
assert(step() and duels==1 and guards==1)
s.follow={user=player.userid}
assert(not Targets.Assisted(v))
assert(step())
d=26
assert(not Targets.Assisted(v) and not step())
d=4
assert(step())
s.moveOrder={}
assert(not Targets.Assisted(v) and not step())
s.moveOrder=nil
assert(step())
player.HasTag=yes
assert(not Targets.Assisted(v) and not step())
player.HasTag=no
s.standby,s.follow=s.follow,nil
s.standby.defend=true
assert(not step())
s.standby.defend=nil
assert(step())
now=3
assert(not Targets.Assisted(v))
v.prefab="twinofterror1"
local before=calls
h.actor.components.rider={IsRiding=yes}
local acted,why=step()
assert(not acted and why=="riding" and calls==before+2 and guards==5 and duels==5)
health.currenthealth=25
assert(select(2,step())=="health floor")
print("companion_assist ok")
