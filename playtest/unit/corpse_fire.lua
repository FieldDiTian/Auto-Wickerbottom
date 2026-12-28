-- A fallen giant's corpse is lit before a gestalt takes it, or left behind.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local now,near,structures,plan=10,{},{},nil
function GetTime() return now end
local P={}; P.__index=P
function P:DistSq(o) return (self.x-o.x)^2+(self.z-o.z)^2 end
function P:Dist(o) return self:DistSq(o)^.5 end
P.__add=function(a,b) return Vector3(a.x+b.x,0,a.z+b.z) end
P.__sub=function(a,b) return Vector3(a.x-b.x,0,a.z-b.z) end
P.__mul=function(a,k) return Vector3(a.x*k,0,a.z*k) end
function Vector3(x,y,z) return setmetatable({x=x,y=y,z=z},P) end
ACTIONS={LIGHT={id="LIGHT"},WALKTO={id="WALKTO"}}
EQUIPSLOTS={HANDS="hands"}
function BufferedAction(doer,target,action,item,pos) return {doer=doer,target=target,action=action,pos=pos} end
TheSim={FindEntities=function(_,x,y,z,r,must) return must and structures or near end}
TheWorld={components={riftspawner={IsLunarPortalActive=function() return true end}},state={iswinter=true}}
function CanLunarRiftMutateFromCorpse() return true end
package.loaded["wicker_knowledge"]={Plan=function(h) assert(h.kindling>now,"the lantern rule must stand aside"); return plan,"missing:twigs" end,
    Craft=function() return "crafted" end}
package.loaded["wicker_combat_gear"]={Allowed=function() return true end}
local Corpse=require("wicker_corpse_fire")
local torch
local actor={components={inventory={GetEquippedItem=function() end,FindItem=function(_,f) return torch and f(torch) and torch end}},GetPosition=function() return Vector3(0,0,0) end}
local sent
local house={actor=actor,action=function(_,v,a,item,ok) sent={v=v,action=a,item=item}; return ok() end,submit=function(a) sent=a end}
local function corpse(o)
    o=o or {}
    return {prefab="deerclopscorpse",IsValid=function() return true end,HasTag=function(_,t) return t=="canlight" and o.light~=false end,
        GetPosition=function() return Vector3(5,0,0) end,components={burnable={IsBurning=function() return o.burning end}},
        IsMutating=function() return o.mutating or false end,HasGestaltArriving=function() return true end}
end
local home=Vector3(100,0,0)
near={corpse()}
assert(Corpse.Observe(house,{home=home}).kind=="leave","without a torch she leaves")
plan={}
local row=Corpse.Observe(house,{home=home})
assert(row.kind=="burn" and Corpse.Fallen(actor)==near[1])
assert(Corpse.Work(house,{home=home},row)=="crafted")
torch={prefab="torch",components={lighter={}}}
assert(Corpse.Work(house,{home=home},row) and sent.action==ACTIONS.LIGHT and sent.item==torch)
local shed={components={burnable={}}}
structures={shed,shed}
assert(Corpse.Observe(house,{home=home}).kind=="burn","two things near it are worth less than what rises")
structures={shed,shed,shed}
assert(Corpse.Observe(house,{home=home}).kind=="leave","never beside the camp")
assert(Corpse.Observe(house,{home=Vector3(20,0,0)})==nil,"at home there is nowhere to go")
house.materialHome=Vector3(20,0,0)
assert(Corpse.Observe(house,{home=Vector3(20,0,0)})==nil,"a lesser corpse is left among the chests")
near[1].HasTag=function(_,t) return t=="canlight" or t=="epiccorpse" end
assert(Corpse.Observe(house,{home=Vector3(20,0,0)}).kind=="burn","a giant at home burns whatever stands beside it")
house.materialHome=home
assert(Corpse.Observe(house,{home=home}).kind=="leave","far from home she still walks away")
house.materialHome=nil
structures={}
near={corpse({mutating=true})}
assert(Corpse.Observe(house,{home=home}).kind=="leave" and Corpse.Fallen(actor)==nil)
near={corpse({burning=true})}
assert(Corpse.Observe(house,{home=home})==nil)
-- SV1 love-lxx day 425: lit and left, it slept and rose all the same.
near[1].HasTag=function(_,t) return t=="epiccorpse" end
row=Corpse.Observe(house,{home=home});assert(row.kind=="watch","she stays until a burning giant is gone")
package.loaded["wicker_land_navigation"]={Leg=function() return true end}
assert(Corpse.Work(house,{home=home},row)==true and sent.pos:Dist(Vector3(5,0,0))>11.9 and sent.validfn(),"clear of the flames")
near[1].GetPosition=function() return Vector3(15,0,0) end
assert(Corpse.Work(house,{home=home},row)=="continue")
now=now+61;assert(Corpse.Observe(house,{home=home})==nil,"but not for ever")
-- Beat it when she can, burn it when she cannot.
do
    local yes,no=function() return true end,function() return false end
    TUNING={MUTATED_BEARGER_HEALTH=8000,SPEAR_DAMAGE=34};EQUIPSLOTS.BODY,EQUIPSLOTS.HEAD="body","head"
    local fallen=corpse();fallen.prefab="beargercorpse"
    fallen.HasTag=function(_,t) return t=="epiccorpse" or t=="canlight" end
    near={fallen}
    local pct,left={health=1,sanity=.8,hunger=.8},400
    for k in pairs(pct) do actor.components[k]={GetPercent=function() return pct[k] end} end
    TheWorld.net={components={clock={GetTimeUntilPhase=function() return left end}}}
    package.loaded["wicker_dark"]={WornLightSeconds=function() return 0 end}
    local function thing(slot,c) c.equippable={equipslot=slot,IsRestricted=no};return {components=c} end
    local swords={thing("hands",{weapon={damage=68}}),thing("hands",{weapon={damage=68}})}
    local pack={swords[1],swords[2],thing("body",{armor={condition=300}}),thing("head",{armor={condition=300}})}
    house.eachStock=function(_,f) for _,i in ipairs(pack) do f(i,true) end end
    local gear=package.loaded["wicker_combat_gear"]
    gear.BossWeapon=function(_,i) return i.components.weapon~=nil end
    gear.CanSpend,gear.PreparationArmor,gear.WearLeft=yes,yes,function() return 110 end
    assert(Corpse.Winnable(house,fallen))
    row=Corpse.Observe(house,{home=home});assert(row.kind=="meet","armed, she waits for it")
    assert(Corpse.Work(house,{home=home},row)==true and sent.pos:Dist(Vector3(5,0,0))>11.9 and sent.validfn())
    house.corpseJudged=nil;pct.sanity=.2
    assert(Corpse.Observe(house,{home=home}).kind=="burn")
    pct.sanity=.8
    assert(Corpse.Observe(house,{home=home}).kind=="burn","one judgement for one corpse")
    house.corpseJudged=nil;pack[2]=nil;pack={swords[1],pack[3],pack[4]}
    local ok,why=Corpse.Winnable(house,fallen);assert(not ok and why=="weapons","one sword is half the fight")
    pack={swords[1],swords[2]};ok,why=Corpse.Winnable(house,fallen);assert(not ok and why=="armor")
    left=100;ok,why=Corpse.Winnable(house,fallen);assert(not ok and why=="light")
    fallen.prefab,left="deerclopscorpse",400
    TUNING.MUTATED_DEERCLOPS_HEALTH=6000
    gear.Igniter=function(i) return i.prefab=="firestaff" end
    pack={swords[1],swords[2],pack[3] or thing("body",{armor={condition=500}})}
    ok,why=Corpse.Winnable(house,fallen);assert(not ok and why=="no fire for its ice",why)
    local staff=thing("hands",{finiteuses={GetUses=function() return 20 end}});staff.prefab="firestaff"
    pack[4]=staff
    assert(Corpse.Winnable(house,fallen),"with a fire staff she fights the crystal Deerclops")
    local torch=thing("hands",{fueled={currentfuel=60}});torch.prefab="torch"
    pack[4]=torch
    assert(Corpse.Winnable(house,fallen),"a torch sets its ice alight as well")
    torch.components.fueled.currentfuel=10
    assert(not Corpse.Winnable(house,fallen),"not one about to go out")
    pack[4]=staff
    actor.components.temperature={GetCurrent=function() return 15 end}
    ok,why=Corpse.Winnable(house,fallen);assert(not ok and why=="temperature","never cold into its ring")
    actor.components.temperature=nil
    fallen.prefab="wargcorpse";ok=Corpse.Winnable(house,fallen);assert(not ok)
    house.corpseJudged=nil
end
-- Still toppling: it takes no flame, so the torch waits beside it.
near={{prefab="deerclops",IsValid=function() return true end,HasTag=function() return false end,GetPosition=function() return Vector3(2,0,0) end,
    components={health={IsDead=function() return true end}}}}
row=Corpse.Observe(house,{home=home}); assert(row.kind=="burn")
sent=nil
assert(Corpse.Work(house,{home=home},row)=="continue" and not sent,"nothing else gets a turn while it falls")
near[1].GetPosition=function() return Vector3(12,0,0) end
assert(Corpse.Work(house,{home=home},row)==true and sent.action==ACTIONS.WALKTO and sent.pos.x==12 and sent.validfn(),"from afar she comes to it")
near[1].components.health.IsDead=function() return false end
assert(Corpse.Observe(house,{home=home})==nil)
TheWorld.state={}; assert(not Corpse.Kit())
print("corpse fire ok")
