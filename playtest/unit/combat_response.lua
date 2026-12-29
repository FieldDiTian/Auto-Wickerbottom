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
package.loaded.wicker_combat_profiles={SurfaceHound=function() return false end,Own=function(boss,e) return boss.components.leader:IsFollower(e) end}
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

do
    local oldGear,oldClaims,clock=package.loaded.wicker_combat_gear,package.loaded.wicker_gear_claims,GetTime
    local now,attack,open,near=7,false,true,true
    GetTime=function() return now end
    local function yes() return true end
    local spear={IsValid=yes,components={weapon={},inventoryitem={owner=h.actor}}}
    local foe={prefab="terrorbeak",IsValid=yes,sg={HasStateTag=function() return attack end},
        components={combat={GetCooldown=function() return 1 end}}}
    package.loaded.wicker_gear_claims={Unclaimed=function(_,i) return not i.components.inventoryitem.owner end}
    package.loaded.wicker_combat_gear={Weapon=function(_,v,items) return v==foe and items[1]==spear end}
    package.loaded.wicker_dark.WorkAccess=function() return open end
    local close=h.actor.IsNear
    h.actor.IsNear=function(_,v) return v~=spear or near end
    h.available=yes
    local valid,confirmed
    h.pickup=function(_,v,check,gained,label)
        assert(v==spear and check() and label=="RECOVER_SLIPPED_WEAPON")
        valid,confirmed=check,gained
        calls[#calls+1]="pickup"
        return true
    end
    local function respond()
        calls={}
        assert(Response.Pursuit(h,foe,nil,light))
        return table.concat(calls,",")
    end
    fight={false,"no weapon"}
    assert(respond()=="fight,escape","an ordinary loss still leads to retreat")
    Response.Slipped(h,spear)
    spear.components.inventoryitem.owner=nil
    attack=true
    assert(respond()=="fight,escape","dodge before picking up")
    attack=false
    assert(respond()=="fight,pickup")
    open=false
    assert(not valid(),"lost light")
    open,near=true,false
    assert(not valid(),"no chase")
    near=true
    nearby={{components={combat={target=h.actor}},sg={HasStateTag=yes}}}
    assert(not valid(),"second attacker")
    nearby={}
    spear.components.inventoryitem.owner={}
    assert(not valid(),"another owner took it")
    spear.components.inventoryitem.owner=nil
    assert(valid())
    confirmed(1)
    assert(not h.slip and respond()=="fight,escape")
    Response.Slipped(h,spear)
    now=11
    assert(respond()=="fight,escape","expired exchange")
    local oldSpare=package.loaded.wicker_spare_gear
    local spare={components={weapon={}}}
    local ok,check=true,nil
    package.loaded.wicker_spare_gear={
        Find=function(_,score,radius,opponent) assert(radius==6 and opponent==foe);if score(spare) then return spare end end,
        Work=function(_,item,valid,label,radius,opponent)
            assert(opponent==foe and radius==6)
            assert(label=="RECOVER_SPARE_WEAPON" and item==spare and valid())
            check=valid;calls[#calls+1]="spare";return true
        end}
    h.actor.components={inventory={},locomotor={GetRunSpeed=function() return 6 end}}
    h.actor.GetDistanceSqToInst=function() return 4 end
    foe.components.health={currenthealth=300,IsDead=function() return false end}
    local gear=package.loaded.wicker_combat_gear
    gear.HuntWeapon=function(_,item,hp) return item==spare and hp==300 end
    gear.Weapon=function() return ok end
    assert(respond()=="fight,spare","recover a nearby replacement without a slip event")
    attack=true
    assert(not check(),"abort the detour on a windup")
    attack,ok=false,false
    now=12
    assert(respond()=="fight,escape","an inadequate weapon cannot end the retreat")
    package.loaded.wicker_spare_gear=oldSpare
    h.actor.components,h.actor.GetDistanceSqToInst=nil,nil
    h.actor.IsNear,h.pickup,h.available=close,nil,nil
    package.loaded.wicker_combat_gear,package.loaded.wicker_gear_claims,GetTime=oldGear,oldClaims,clock
    package.loaded.wicker_dark.WorkAccess=nil
end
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
do
    local clock=GetTime
    GetTime=function() return 18 end
    local deer={prefab="deerclops",profiled=true,IsValid=boss.IsValid,
        components={leader=boss.components.leader,combat={target=h.actor}}}
    local stray={prefab="hound",components={combat={}}}
    h.duel={v=deer}
    h.actor._wickerHitTime,h.actor._wickerLastAttacker=16.5,stray
    assert(Response.Boss(h,stray,deer),"keep fighting the giant during the brief post-bite gap")
    stray.components.combat.target=deer
    assert(not Response.Boss(h,stray,deer),"no exception when the dog switches targets")
    stray.components.combat.target=nil
    h.actor._wickerHitTime=16
    assert(not Response.Boss(h,stray,deer),"same expiry as the pursuit scanner")
    h.duel,h.actor._wickerHitTime,h.actor._wickerLastAttacker=nil,nil,nil
    GetTime=clock
end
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
-- The ordinary Warg is absent from the epic query. Follow only its
-- actual hound and only while the hunt still selects that Warg.
local selected
package.loaded.wicker_combat.Work=function(_,v) selected=v;return true end
warg.prefab="warg"
warg.IsValid=function() return true end
hound.prefab="hound"
hound.components={follower={leader=warg}}
assert(Response.Pursuit(h,hound,nil,light) and selected==warg)
warg.profiled=false
assert(Response.Pursuit(h,hound,nil,light) and selected==hound)
warg.profiled=true
h.actor.IsNear=function() return false end
assert(Response.Pursuit(h,hound,nil,light) and selected==hound)
local offered
package.loaded.wicker_boss_commitment={Offer=function(actor,v) offered=v return true end}
local eye={profiled=true,prefab="eyeofterror",IsValid=function()return true end,
    sg={currentstate={name="arrive"}},components={combat={target=h.actor},leader=boss.components.leader}}
local dog={prefab="hound",components={}}
Response.Boss(h,dog,eye)
assert(not offered,"do not take a distant raid")
h.actor.IsNear=function() return true end
local acted,_,retry,signal=Response.Boss(h,dog,eye)
assert(not acted and offered==eye and retry==.1 and signal=="combat_cooldown")
offered=nil
eye.components.combat.target={}
Response.Boss(h,dog,eye)
assert(not offered,"never bind someone else's Eye")
print("PASS fight before escape: taken, waiting, declined, dark, raid boss and boss summons")

-- Bare and two blows from death she leaves the giant. A worn or carried suit,
-- or a giant nearly down, keeps her in the fight.
do
    local tuning,slots=TUNING,EQUIPSLOTS
    TUNING={DEERCLOPS_DAMAGE=150,DEERCLOPS_DAMAGE_PLAYER_PERCENT=.5}
    EQUIPSLOTS={BODY="body",HEAD="head",HANDS="hands"}
    local function suit(absorb,slot,left)
        return {components={equippable={equipslot=slot or "body",IsRestricted=function() return false end},
            armor={absorb_percent=absorb,condition=left or 100}}}
    end
    local worn,pack
    local actor={components={health={currenthealth=69},inventory={
        GetEquippedItem=function() return worn end,
        FindItems=function(_,fn) local out={} for _,v in ipairs(pack) do if fn(v) then out[#out+1]=v end end return out end}}}
    local boss={prefab="deerclops",components={health={currenthealth=900}}}
    local bare=require("wicker_combat_response").BareBreak
    pack={suit(.9,"head")}
    assert(bare(actor,boss),"a helmet is no suit")
    pack={suit(.8)}
    assert(not bare(actor,boss),"a carried suit goes on instead")
    pack={}; worn=suit(.8)
    assert(not bare(actor,boss)); worn=nil
    boss.components.health.currenthealth=150
    assert(not bare(actor,boss),"nearly down")
    boss.components.health.currenthealth=900; actor.components.health.currenthealth=160
    assert(not bare(actor,boss),"three blows left")
    boss.prefab="bearger"; actor.components.health.currenthealth=69
    assert(not bare(actor,boss))
    TUNING,EQUIPSLOTS=tuning,slots
end

-- Neither side has lost health for twenty seconds: she goes home and leaves
-- what cannot follow. A blow given or taken starts the count again.
do
    local gt,ba,ac=GetTime,BufferedAction,ACTIONS
    local now,nav,prof=100,package.loaded.wicker_land_navigation,package.loaded.wicker_combat_profiles
    GetTime=function() return now end
    ACTIONS={WALKTO="walk"}
    BufferedAction=function(_,_,action,_,at) return {action=action,at=at} end
    package.loaded.wicker_land_navigation={Leg=function() return true end}
    package.loaded.wicker_combat_profiles={Get=function() end}
    local P={}
    P.__index=P
    P.__add=function(a,b) return setmetatable({x=a.x+b.x},P) end
    P.__sub=function(a,b) return setmetatable({x=a.x-b.x},P) end
    P.__mul=function(a,k) return setmetatable({x=a.x*k},P) end
    function P:Dist(o) return math.abs(self.x-o.x) end
    local at,home=setmetatable({x=42},P),setmetatable({x=0},P)
    local health={currenthealth=125}
    local foe={currenthealth=100,IsDead=function() return false end}
    local actor={components={health=health},GetPosition=function() return at end}
    local hound={components={health=foe},HasTag=function() return false end}
    local sent
    local h={actor=actor,submit=function(a) sent=a end}
    local R=require("wicker_combat_response")
    local function pass(seconds) local went for _=1,seconds do now=now+1 went=R.Stalemate(h,hound,home) end return went end
    assert(not pass(20),"twenty seconds are not over yet")
    foe.currenthealth=66
    assert(not pass(20),"a blow landed starts it again")
    assert(pass(2) and sent.wickerStep=="STALEMATE_HOME" and sent.at.x<12,"home she goes")
    at.x=8; h.stale=nil
    assert(not pass(40),"at home she stands her ground")
    GetTime,BufferedAction,ACTIONS=gt,ba,ac
    package.loaded.wicker_land_navigation,package.loaded.wicker_combat_profiles=nav,prof
end

-- What the fight has shown in the same light measures how long the rest takes.
do
    local gt,world=GetTime,TheWorld
    local now=100
    GetTime=function() return now end
    TheWorld={state={isnight=false}}
    local R=require("wicker_combat_response")
    local actor={components={}}
    local boss={components={health={currenthealth=2980}}}
    local function fight(seconds,each) for _=1,seconds do now=now+1 boss.components.health.currenthealth=boss.components.health.currenthealth-each R.Pace(actor,boss) end return R.Pace(actor,boss) end
    R.Pace(actor,boss)
    assert(not fight(20,20),"too short to tell")
    assert(math.abs(fight(20,20)-20)<1)
    TheWorld.state.isnight=true
    assert(not fight(5,10),"another light, another pace")
    now=now+60
    assert(not R.Pace(actor,boss),"another fight as well")
    GetTime,TheWorld=gt,world
end
