-- A single plant, a mixed patch and an explicit Hunt use the same worker.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local native=assert(os.getenv("DST_SCRIPTS"))
dofile(native.."/class.lua")
package.loaded.class=true
dofile(native.."/vector3.lua")
local function yes() return true end
local function no() return false end
local now=1
function GetTime() return now end
function GetTaskRemaining(t) return t.left end
TUNING={LUNARTHRALL_PLANT_DAMAGE=100,LUNARTHRALL_PLANT_PLANAR_DAMAGE=30,LUNARTHRALL_PLANT_RANGE=12,LUNARTHRALL_PLANT_VINE_HEALTH=200,
    LUNARTHRALL_PLANT_VINE_INITIATE_ATTACK=3,LUNARTHRALL_PLANT_VINE_ATTACK_RANGE=4,
    LUNARTHRALL_PLANT_END_DAMAGE=65,LUNARTHRALL_PLANT_WAKE_TIME=4}
EQUIPSLOTS={HEAD=1,BODY=2}
FRAMES=1/30
ACTIONS={ATTACK="attack"}
local owner={}
TheWorld={components={wicker_survivor=owner},state={}}
local function point(x) return Vector3(x,0,0) end
local function plant(x)
    return {prefab="lunarthrall_plant",IsValid=yes,GetPosition=function()return point(x) end,GetPhysicsRadius=function()return .4 end,
        components={health={currenthealth=1000,GetPercent=function()return 1 end,IsDead=no}}}
end
local one,two,three=plant(1),plant(2),plant(3)
local plants={one}
local function frozen(v) return v.frozen end
package.loaded.wicker_brightshade={Frozen=frozen,VisitNearby=function(pos,r,fn)
    for _,v in ipairs(plants) do
        if pos:DistSq(v:GetPosition())<=r*r and not frozen(v) then fn(v) end
    end
end}
local fightLight=true
package.loaded.wicker_dark={Unsafe=no,FightLight=function() return fightLight end}
local marked,blocked,ward,occupied
local tower={ice={}}
package.loaded.wicker_keepout={Contains=no,IceAt=function(p)return p.x==ward and tower or nil end,ProtectsPlant=function(p)return p.x==marked end}
package.loaded.wicker_land_navigation={Clearance=function(_,_,root)return root~=occupied end,Leg=function(_,_,p,checkWalls,_,fight)
    assert(checkWalls and fight)
    return p.x~=blocked
end}
TheSim={FindEntities=function()return {} end}
package.loaded.wicker_survival={ShadeTorch=no}
package.loaded.wicker_amulet={Is=no}
local sword={uses=200,dmg=64}
local spear={uses=150,dmg=25}
local weapons={spear}
local helmet={components={equippable={IsEquipped=yes}}}
package.loaded.wicker_combat_gear={
    Items=function() return weapons end,Melee=yes,
    Weapon=function(_,_,items) local w=items[1] return {weapon=w,damage=w.dmg,reach=3} end,
    WearLeft=function(_,w)return w.uses end,
    WornPlanar=function()return 0 end,
    ArmorBySlot=function() return {{item=helmet,n=90}} end,
}
package.loaded.wicker_combat_movement={SameSwing=require("wicker_combat_movement").SameSwing,Speed=function()return 6 end,Wait=function()end,Equip=yes}
local Targets=require("wicker_combat_targets")
local Fight=require("wicker_combat_brightshade")
local hp={currenthealth=125,maxhealth=125,IsDead=no}
local actor={components={health=hp,hunger={GetPercent=function()return 1 end},temperature={IsFreezing=no,IsOverheating=no},
    combat={attackrange=2,InCooldown=no,GetWeapon=function()return sword end,CanTarget=yes}},
    GetPosition=function()return point(0) end,IsNear=yes}
local action
local h={actor=actor,currentHome=actor.GetPosition,submit=function(a)action=a end}
function BufferedAction(_,target,kind) return {target=target,action=kind} end
local home=point(0)
hp.currenthealth=40
assert(not Fight.AtHome(h,home) and not Fight.Work(h,one),"ten physical plus thirty planar would be lethal")
hp.currenthealth=41
assert(Fight.AtHome(h,home)==one,"can take one hit")
hp.currenthealth=125
assert(Fight.AtHome(h,home)==one)
do
    local detector=plant(49)
    detector.prefab="firesuppressor"
    detector.components.fueled={GetPercent=function()return 0 end}
    local range=require("wicker_home_range")
    local old=range.InExtension
    range.InExtension=function(p,markedOnly,margin)
        return markedOnly and margin and math.abs(p.x-62)<=margin
    end
    TUNING.FIRE_DETECTOR_RANGE=15
    TheWorld.state.issummer=true
    local block=plant(45)
    plants={block}
    assert(not Fight.AtHome(h,home),"a distant plant alone is no reason to leave home")
    h.blockedFlinger=detector
    weapons={sword}
    assert(Fight.AtHome(h,home)==block,"a plant blocks the machine covering a marked site")
    local fire=require("wicker_flingomatic")
    local alarm,plan=fire.Urgent,fire.Plan
    TheWorld.state.isday=true
    fire.Urgent=yes
    fire.Plan=function(_,_,_,_,critical) assert(critical);return {urgent=true} end
    assert(not Fight.AtHome(h,home),"serve a reachable urgent machine before volunteering")
    fire.Plan=no
    assert(Fight.AtHome(h,home)==block,"a blocked delivery still needs defense")
    fire.Urgent,fire.Plan=alarm,plan
    TheWorld.state.isday=nil
    marked=45
    assert(not Fight.AtHome(h,home),"never cut a protected root")
    marked=nil
    plants={plant(35)}
    assert(not Fight.AtHome(h,home),"do not hunt neighbors outside the actual attack range")
    plants={one}
    range.InExtension=old
    TheWorld.state.issummer=nil
    h.blockedFlinger=nil
    weapons={spear}
end
do
    local gear=package.loaded.wicker_combat_gear
    local original,net=gear.ArmorBySlot,TheWorld.net
    TheWorld.net={components={moonstorms={IsPointInMoonstorm=yes}}}
    helmet.HasTag=no
    assert(not Fight.AtHome(h,home) and not Fight.Work(h,one),"avoid luring vines at storm speed")
    actor.components.playervision={HasGoggleVision=yes}
    assert(not Fight.AtHome(h,home),"a helmet cannot replace storm vision")
    gear.ArmorBySlot=function() return {{item=helmet,n=52},{item=helmet,n=52}} end
    assert(Fight.AtHome(h,home)==one,"keep the goggles and defend with a suit")
    gear.ArmorBySlot=original
    actor.components.playervision=nil
    TheWorld.net=net
end
plants={one,two,three}
assert(not Fight.AtHome(h,home),"one spear would be spent on regrowing vines")
assert(Fight.Unarmed(h,home),"she must arm herself for the plant in her yard")
weapons={sword}
do
    local prev=package.loaded.wicker_pursuit
    package.loaded.wicker_pursuit={Active=yes}
    actor._wickerPursuer={prefab="lordfruitfly"}
    assert(not Fight.AtHome(h,home) and not Fight.Work(h,one),"do not lure while fleeing a different enemy")
    actor._wickerPursuer={prefab="lunarthrall_plant_vine_end"}
    assert(Fight.AtHome(h,home)==one,"a targeting vine is part of this fight")
    actor._wickerPursuer=nil
    package.loaded.wicker_pursuit=prev
end
assert(not Fight.AtHome(h,home,true),"finish the safe transfer before volunteering")
assert(Fight.AtHome(h,home)==one)
assert(not Fight.Unarmed(h,home))
-- SV1 plant-demon: 53 potatoes stood inside its reach, and she waited to be
-- fed before she would fight it.
do
    local shade,find,fed=package.loaded.wicker_brightshade,TheSim.FindEntities,actor.components.hunger.GetPercent
    local shut=true
    shade.Present=yes;shade.Near=function() return shut and one or nil end
    actor.components.hunger.GetPercent=function() return .3 end
    TheSim.FindEntities=function(_,_,_,_,_,must) return must and {} or {{prefab="saltbox",components={container={IsEmpty=no}},GetPosition=function() return point(2) end}} end
    assert(Fight.ShutPantry(home) and Fight.AtHome(h,home)==one,"it keeps her from the food: fight hungry")
    shut=false
    assert(not Fight.AtHome(h,home),"the food is within reach: eat first")
    shade.Present,shade.Near,TheSim.FindEntities,actor.components.hunger.GetPercent=nil,nil,find,fed
end
fightLight=false
assert(not Fight.AtHome(h,home) and not Fight.Work(h,one),"no plant fight into the night without light")
fightLight=true
do
    local movement=package.loaded.wicker_combat_movement
    local lit=movement.LitApproach
    TheWorld.state.isnight=true
    movement.LitApproach=function(a,plan)
        assert(a==actor and plan.target==one and plan.stage=="approach")
        return false
    end
    assert(not Fight.AtHome(h,home),"standing in light does not light the outbound leg")
    movement.LitApproach=yes
    assert(Fight.AtHome(h,home)==one,"a covered approach remains available")
    movement.LitApproach,TheWorld.state.isnight=lit,nil
end
sword.uses=22
assert(not Fight.AtHome(h,home),"even a Brightshade Sword can run out of uses")
-- Begun with uses to spare, a fight is not left half done when the count runs
-- short: six times in a day she walked off and the plant healed (E05).
h.shadeFight=nil
local _,why=Fight.Work(h,one)
assert(why=="no kit","too few to begin with")
h.shadeFight={progress=GetTime(),bodyHit=GetTime(),last=GetTime()}
_,why=Fight.Work(h,one)
assert(why~="no kit","but enough to go on with")
h.shadeFight,action=nil,nil
sword.uses=200
local ok,_,_,signal=Fight.Work(h,one)
assert(not ok and signal=="combat_cooldown" and not action,"an awake plant retaliates")
two.tired,two.resttask=true,{left=3}
assert(Fight.Work(h,one) and action.target==two and action.validfn(action))
do
    local before=action
    actor.sg={statemem={attacktarget=two},HasStateTag=function(_,tag) return tag=="attack" end}
    local sent,_,_,pause=Fight.Work(h,one)
    assert(not sent and pause=="combat_cooldown" and action==before)
    actor.sg.statemem.attacktarget=one
    assert(Fight.Work(h,one) and action.target==two,"another target is legal")
    actor.sg.statemem.attacktarget=two
    actor.components.playercontroller={remote_authority=true,remote_predicting=true}
    assert(Fight.Work(h,one),"predicted actions use abouttoattack")
    actor.sg,actor.components.playercontroller=nil,nil
    before=action
    h.context={raid={warning=true,kind="deerclops"}}
    local hit,_,_,waiting=Fight.Work(h,one)
    assert(not hit and not waiting and action==before,"hand off to escape during the warning")
    h.context.raid={boss={prefab="mutatedbearger"}}
    assert(not Fight.Work(h,one),"stop drawing vines while a wrecker is approaching")
    h.context.raid={kind="deerclops"}
    assert(Fight.Work(h,one),"resume once the threat has passed")
    h.context=nil
end
do
    local c=actor.components
    local t=c.temperature
    c.moisture={GetMoisturePercent=function() return .72 end}
    t.rate,t.delta,t.GetCurrent=-.2,-10,function() return 4 end
    assert(not action.validfn(action) and not Fight.Work(h,one),"wet and cooling, leave time to get clear")
    t.rate,t.delta=-1,-1
    assert(not action.validfn(action) and not Fight.Work(h,one),"a moving fight leaves the local warmth")
    t.rate=.2
    assert(action.validfn(action) and Fight.Work(h,one),"warming at the same temperature")
    h.rewarming=true
    assert(not Fight.AtHome(h,home),"stay by the heater before volunteering for another fight")
    h.rewarming=nil
    c.moisture,t.rate,t.delta,t.GetCurrent=nil,nil,nil,nil
end
marked=2
assert(not action.validfn(action) and not Fight.Work(h,one),"a fresh avoid mark cancels a queued body hit")
marked,blocked=nil,2
assert(not action.validfn(action) and not Fight.Work(h,one),"lose the route before the hit")
blocked=nil
local cold={IsFrozen=no,coldness=5,ResolveResistance=function()return 6 end}
two.components.freezable=cold
assert(action.validfn(action),"a cold wild plant is still a melee target")
TheWorld.components.wicker_hearth={GetHome=function()return home end}
local Access=require("wicker_brightshade_access")
local staff={icestaff_coldness=1}
assert(action.validfn(action) and not Access.OneShot(two,staff),"no ward, no staff")
ward=2
cold.coldness=4.2
assert(not Access.Kept(two) and not Access.OneShot(two,staff),"an unproven ring alone does not establish ownership")
cold.coldness=5
assert(not action.validfn(action) and Access.OneShot(two,staff),"active home ice, one shot")
cold.coldness=4.2
assert(not action.validfn(action) and not Access.OneShot(two,staff),"wait for priming without hitting the plant")
tower.ice={}
assert(not Access.Kept(two),"a replacement circle needs its own evidence")
TheWorld.components.wicker_hearth.GetHome=function()return point(100) end
assert(action.validfn(action) and not Access.OneShot(two,staff),"a distant tower is not a home garden")
TheWorld.components.wicker_hearth.GetHome=function()return home end
ward=nil
local posts={}
local function post(x,z)
    local v=plant(x)
    v.HasTag=function(_,tag) return tag=="wall" end
    v.GetPosition=function()return Vector3(x,0,z)end
    posts[#posts+1]=v
    return v
end
TheSim.FindEntities=function()return posts end
post(2,1)
assert(action.validfn(action),"a wall on one side is not an enclosure")
post(1,0);post(3,0)
local solid=post(2,-1)
solid.HasTag=function(_,tag)return tag=="structure" end
solid.Physics={}
assert(not action.validfn(action) and not Access.OneShot(two,staff),"enclosed by walls and a building, no ice")
solid.components.health.IsDead=yes
assert(action.validfn(action),"a broken wall leaves a gap")
posts={}
two.components.freezable=nil
two.resttask,two.waketask=nil,{left=1}
assert(not action.validfn(action),"cancel the strike before the plant wakes")
two.waketask.left=3
three.tired,three.resttask=true,{left=3}
three.components.health.GetPercent=function() return .25 end
local vine={prefab="lunarthrall_plant_vine_end",parentplant=one,IsValid=yes,GetPosition=function()return point(.5) end,
    HasTag=no,sg={HasStateTag=yes},_wickerShadeWatcher=true,components={combat={target=actor},health=one.components.health}}
plants[4]=vine
local access=require("wicker_brightshade_access")
occupied=three
assert(access.Blocked(actor,three),"the native path is clear but another object occupies the melee stop")
occupied=nil
marked=1
assert(access.Blocked(actor,vine),"a protected parent shields its vine")
assert(access.Blocked(actor,{prefab="lunarthrall_plant_vine",headplant=vine,IsValid=yes}),"also its segments")
marked=nil
assert(Fight.Work(h,one) and action.target==three,"finish the wounded body before cutting another vine")
vine.mode="attack"
vine.sg.currentstate={name="idle"}
vine.sg.GetTimeInState=function()return .7 end
vine.AnimState={GetCurrentAnimationLength=function()return 1 end}
vine.components.timer={GetTimeLeft=function()return 0 end}
marked=1
assert(not action.validfn(action),"dodge an imminent idle swing even if its parent is protected")
vine.components.timer.GetTimeLeft=function()return 1 end
assert(action.validfn(action),"a protected vine on cooldown cannot swing yet")
marked=nil
three.tired,plants[4]=nil,nil
-- No step left to take: hit the vine instead of standing under it.
do
    vine.HasTag=no
    plants[4]=vine
    h.shadeFight,action=nil,nil
    hp.currenthealth=20
    blocked=.5
    h.context={raid={warning=true,kind="deerclops"}}
    assert(Fight.Cornered(h) and action.action==ACTIONS.ATTACK and action.target==vine,"nowhere to go: strike")
    actor.sg={statemem={attacktarget=vine},HasStateTag=yes}
    local sent,_,_,pause=Fight.Cornered(h)
    assert(not sent and pause=="combat_cooldown","even a cornered strike must finish")
    actor.sg,h.context=nil,nil
    assert(action.validfn(action),"neither the swing overhead, her wounds nor a blocked path calls it off")
    vine.components.combat.target=nil
    assert(not Fight.Cornered(h),"a vine after someone else is left alone")
    vine.components.combat.target=actor
    ward=1
    one.components.freezable={coldness=5,IsFrozen=no,ResolveResistance=function()return 6 end}
    assert(not action.validfn(action) and not Fight.Cornered(h),"a newly protected root cancels the queued vine hit")
    ward=nil
    marked=1
    assert(not Fight.Cornered(h),"never at a protected plant's vine")
    marked,blocked,plants[4]=nil,nil,nil
    hp.currenthealth=125
end
do
    local find,make,near,at,group=TheSim.FindEntities,BufferedAction,actor.IsNear,vine.GetPosition,plants
    local dog=plant(-8)
    dog.prefab="firehound"
    TheSim.FindEntities=function(_,_,_,_,_,tags) return tags and tags[1]=="hound" and {dog} or {} end
    function BufferedAction(_,v,kind,_,pos) return {target=v,action=kind,pos=pos} end
    local gear=package.loaded.wicker_combat_gear
    gear.Cane=no
    actor.GetPhysicsRadius=function() return .5 end
    vine.sg.currentstate.name="attack"
    vine.sg.GetTimeInState=function()return 0 end
    vine.GetPosition=function()return point(2.9) end
    plants={one,vine}
    local function step()
        h.shadeFight=nil
        assert(Fight.Work(h,one) and action.wickerStep=="SHADE_DODGE")
        assert(action.pos:Dist(vine:GetPosition())>4.4)
        return action.pos
    end
    local nav=package.loaded.wicker_land_navigation
    local clearance=nav.Clearance
    nav.Clearance=yes
    nav.Clear=yes
    TheWorld.Map={IsPassableAtPoint=yes}
    assert(step():Dist(dog:GetPosition())>=7,"leave room for both the next vine and its splash")
    dog.components.health.IsDead=yes
    assert(step().x< -1.5,"a dead hound cannot burst again")
    dog.components.health.IsDead=no
    local leg=nav.Leg
    nav.Leg=function(_,_,p) return math.abs(p.z)<.1 end
    assert(step().x< -1.5,"take the only timely exit even beside a fire hound")
    nav.Leg=leg
    local distant=plant(14)
    plants={distant}
    actor.IsNear=no
    dog.GetPosition=function() return Vector3(10,0,4) end
    assert(Fight.Work(h,distant) and action.wickerStep=="SHADE_LURE")
    assert(action.pos.z<0 and action.pos:Dist(distant:GetPosition())<=8.01,"draw from the other side")
    TheSim.FindEntities,BufferedAction,actor.IsNear,vine.GetPosition,plants=find,make,near,at,group
    actor.GetPhysicsRadius,gear.Cane,nav.Clear,TheWorld.Map=nil,nil,nil,nil
    nav.Clearance=clearance
    h.shadeFight,action=nil,nil
end
owner.playerOrder={kind="hunt"}
Targets.Bind(owner.playerOrder,one)
assert(not Fight.Work(h,two),"the vulnerable neighbor is outside this order")
one.tired,one.resttask=true,{left=3}
assert(Fight.Work(h,two) and action.target==one)
owner.playerOrder.cancel=true
assert(not action.validfn(action),"a recalled Hunt cancels its buffered hit")
owner.playerOrder.cancel=nil
hp.currenthealth=25
assert(not action.validfn(action) and not Fight.Work(h,one))
hp.currenthealth=125
one.frozen=true
assert(not Fight.Work(h,one),"leave a frozen plant undisturbed")
owner.playerOrder=nil
owner.moveOrder=home
assert(not Fight.AtHome(h,home) and not Fight.Work(h,two))
owner.moveOrder=nil
assert(Fight.Work(h,two))
now=62
h.shadeFight.last,h.shadeFight.progress=now,now
assert(not Fight.Work(h,two) and not Fight.AtHome(h,home),"vine hits alone cannot keep her fighting forever")
local Decision=require("wicker_decision")
local jobs=Decision.Rank({home=home,speed=6,homeDistance=0,foodSeconds=900,loot={husk=true,distance=4},ripe={distance=1}})
assert(jobs[1].id=="gather","collect the husks before ordinary grass")
print("PASS Brightshade kit, openings, Hunt boundary, freeze and retreat")
