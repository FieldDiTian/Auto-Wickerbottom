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
TUNING={LUNARTHRALL_PLANT_RANGE=12,LUNARTHRALL_PLANT_VINE_HEALTH=200,
    LUNARTHRALL_PLANT_END_DAMAGE=65,LUNARTHRALL_PLANT_WAKE_TIME=4}
EQUIPSLOTS={HEAD=1,BODY=2}
FRAMES=1/30
ACTIONS={ATTACK="attack"}
local owner={}
TheWorld={components={wicker_survivor=owner}}
local function point(x) return Vector3(x,0,0) end
local function plant(x)
    return {prefab="lunarthrall_plant",IsValid=yes,GetPosition=function()return point(x) end,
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
package.loaded.wicker_dark={Unsafe=no}
package.loaded.wicker_keepout={Contains=no}
package.loaded.wicker_amulet={Is=no}
local sword={uses=200,dmg=64}
local spear={uses=150,dmg=25}
local weapons={spear}
local helmet={components={equippable={IsEquipped=yes}}}
package.loaded.wicker_combat_gear={
    Items=function() return weapons end,Melee=yes,
    Weapon=function(_,_,items) local w=items[1] return {weapon=w,damage=w.dmg,reach=3} end,
    WearLeft=function(_,w)return w.uses end,
    ArmorBySlot=function() return {{item=helmet,n=52}} end,
}
package.loaded.wicker_combat_movement={Speed=function()return 6 end,Wait=function()end,Equip=yes}
local Targets=require("wicker_combat_targets")
local Fight=require("wicker_combat_brightshade")
local hp={currenthealth=125,maxhealth=125,IsDead=no}
local actor={components={health=hp,hunger={GetPercent=function()return 1 end},temperature={IsFreezing=no,IsOverheating=no},
    combat={InCooldown=no,GetWeapon=function()return sword end,CanTarget=yes}},
    GetPosition=function()return point(0) end,IsNear=yes}
local action
local h={actor=actor,currentHome=actor.GetPosition,submit=function(a)action=a end}
function BufferedAction(_,target,kind) return {target=target,action=kind} end
local home=point(0)
assert(Fight.AtHome(h,home)==one)
plants={one,two,three}
assert(not Fight.AtHome(h,home),"one spear would be spent on regrowing vines")
weapons={sword}
assert(Fight.AtHome(h,home)==one)
sword.uses=22
assert(not Fight.AtHome(h,home),"even a Brightshade Sword can run out of uses")
sword.uses=200
local ok,_,_,signal=Fight.Work(h,one)
assert(not ok and signal=="combat_cooldown" and not action,"an awake plant retaliates")
two.tired,two.resttask=true,{left=3}
assert(Fight.Work(h,one) and action.target==two and action.validfn(action))
two.resttask,two.waketask=nil,{left=1}
assert(not action.validfn(action),"cancel the strike before the plant wakes")
two.waketask.left=3
three.tired,three.resttask=true,{left=3}
three.components.health.GetPercent=function() return .25 end
local vine={prefab="lunarthrall_plant_vine_end",parentplant=one,IsValid=yes,GetPosition=function()return point(.5) end,
    HasTag=no,sg={HasStateTag=yes},_wickerShadeWatcher=true,components={combat={target=actor},health=one.components.health}}
plants[4]=vine
assert(Fight.Work(h,one) and action.target==three,"finish the wounded body before cutting another vine")
three.tired,plants[4]=nil,nil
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
