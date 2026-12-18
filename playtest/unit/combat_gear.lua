package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
EQUIPSLOTS={HANDS="hands",HEAD="head",BODY="body"};ACTIONS={EQUIP={},ATTACK={}}
TUNING={HOUND_HEALTH=150,HOUND_DAMAGE=20,FROG_HEALTH=100,FROG_DAMAGE=10,WEREPIG_HEALTH=525,WEREPIG_DAMAGE=40}
local seconds,light,warn,attacking,dark,now=90,250,true,false,false,0
local actor={Transform={},components={},userid="our-player"}
local stock,loose,foes,near={},{},{},{}
local function pos(x)
    return {x=x,z=0,Dist=function(a,b)return math.abs(a.x-b.x) end,DistSq=function(a,b)return (a.x-b.x)^2 end}
end
local home=pos(0)
function actor:GetPosition()return home end
function actor:GetDistanceSqToInst(v)return home:DistSq(v:GetPosition()) end
local function no()return false end
local function yes()return true end
local function one()return 1 end
local wave={GetTimeToAttack=function()return seconds end,GetWarning=function()return warn end,GetAttacking=function()return attacking end}
TheWorld={HasTag=no,state={isday=true},components={hounded=wave},net={components={clock={GetTimeUntilPhase=function()return light end}}}}
TheSim={FindEntities=function(_,x,y,z,r,tags)return not tags and near or tags[1]=="_combat" and foes or loose end}
function GetTime()return now end
local restrictions={}
local inv={equipslots={},CanAcceptCount=one,Has=function()return false,0 end}
function inv:GetEquippedItem(slot)return inv.equipslots[slot] end
actor.components={inventory=inv,health={IsDead=no,GetPercentWithPenalty=one},hunger={GetPercent=one},combat={damagemultiplier=1},
    locomotor={GetRunSpeed=function()return 6 end},age={GetAgeInDays=function()return 5 end}}
local h={actor=actor,materialHome=home,canReceive=yes,available=yes}
function h:eachStock(fn)for _,row in ipairs(stock) do fn(row[1],row[2]) end end
function h:reserved(name)return restrictions[name] or 0 end
local recipes={}
local captured
package.loaded.wicker_knowledge={
    Plan=function(_,name,onHand,stored)assert(not onHand and stored);return recipes[name] and {kind="craft",recipe={product=name}} end,
    Craft=function(_,name,onHand,valid,stored)assert(stored and valid());captured=valid;return true end,
}
package.loaded.wicker_dark={NeedsEquippedLight=function(_,v)return v and v.light and dark end,Unsafe=function()return dark end,
    WorkAccess=function(_,v)return not v.unsafe end}
package.loaded.wicker_survey_routes={LocalRoute=function(_,p)return p.x>=0 end}
local Gear=require("wicker_village_gear")
local count=0
local function entity(name,x,slot,damage,uses,absorb,condition)
    count=count+1
    local v={GUID=count,prefab=name,IsValid=yes,HasTag=no,HasOneOfTags=no,IsInLimbo=function(self)return self.inlimbo end,
        GetPosition=function()return pos(x)end,components={inventoryitem={canbepickedup=true}}}
    v.components.equippable={equipslot=slot,IsEquipped=function()return inv.equipslots[slot]==v end,
        IsRestricted=no,ShouldPreventUnequipping=no}
    if damage then
        v.components.weapon={damage=damage,attackwearmultipliers={Get=one}}
        v.components.finiteuses={GetUses=function()return uses end,IgnoresCombatDurabilityLoss=no}
    end
    if absorb then v.components.armor={condition=condition,conditionlossmultipliers={Get=one},GetAbsorption=function()return absorb end} end
    return v
end
do
    local choose=require("wicker_combat_gear").ArmorBySlot
    for _,slot in ipairs({"body","head"}) do
        local spare=entity("spare",0,slot,nil,nil,.9,800)
        local worn=entity("worn",0,slot,nil,nil,.9,90)
        inv.equipslots[slot]=worn
        assert(choose(actor,nil,{spare,worn},50)[slot].item==worn)
        assert(choose(actor,nil,{worn,spare},50)[slot].item==worn)
        worn.components.armor.condition=10
        assert(choose(actor,nil,{spare,worn},50)[slot].item==spare)
        inv.equipslots[slot]=nil
    end
end
do
    local lamp=require("wicker_combat_gear").ChaseLamp
    local hat=entity("minerhat",0,EQUIPSLOTS.HEAD)
    hat.components.fueled={IsEmpty=no}
    assert(lamp(actor,hat))
    assert(not lamp(actor,entity("torch",0,EQUIPSLOTS.HANDS)))
    assert(not lamp(actor,entity("footballhat",0,EQUIPSLOTS.HEAD)))
    hat.components.fueled.IsEmpty=yes
    assert(not lamp(actor,hat))
    inv.equipslots[EQUIPSLOTS.HEAD]=hat
    TheWorld.state.isnight=true
    assert(lamp(actor,entity("minerhat",0,EQUIPSLOTS.HEAD)),"replace a spent lamp")
    inv.equipslots[EQUIPSLOTS.HEAD]=nil
    TheWorld.state.isnight=nil
    local darkHelm=require("wicker_combat_gear").DarkHelm
    local helm=entity("lunarplanthat",0,EQUIPSLOTS.HEAD,nil,nil,.8,100)
    actor.components.grue={}
    assert(darkHelm(actor,helm))
    assert(not darkHelm(actor,entity("ruinshat",0,EQUIPSLOTS.HEAD,nil,nil,.9,100)))
    helm.components.armor.condition=0
    assert(not darkHelm(actor,helm),"broken helmet")
    helm.components.armor.condition=100
    helm.components.equippable=nil
    assert(not darkHelm(actor,helm),"unequippable helmet")
    actor.components.grue=nil
    local canOpen=require("wicker_combat_gear").BossWeapon
    local boss={HasTag=yes}
    assert(not canOpen(actor,entity("cane",0,EQUIPSLOTS.HANDS,17,99),boss))
    assert(not canOpen(actor,entity("nightsword",0,EQUIPSLOTS.HANDS,68,0),boss))
    assert(canOpen(actor,entity("nightsword",0,EQUIPSLOTS.HANDS,68,100),boss))
    local ham=entity("hambat",0,EQUIPSLOTS.HANDS,59,1)
    ham.components.weapon.onattack=yes
    ham.components.perishable={IsSpoiled=no}
    assert(canOpen(actor,ham,boss))
    assert(canOpen(actor,ham,{prefab="warg",HasTag=no}),"ordinary Wargs lack the epic tag")
    assert(canOpen(actor,ham,{prefab="mossling",HasTag=no}),"keep the bat when the brood splits into single duels")
    assert(not canOpen(actor,ham,{prefab="pigman",HasTag=no}),"keep the existing limits on other targets")
    ham.components.perishable.IsSpoiled=yes
    assert(not canOpen(actor,ham,boss))
end
function h:pickup(v,valid)
    assert(valid() and not v.components.inventoryitem.owner);captured=valid;return true
end
function h:fetch(_,_,valid,chosen)assert(valid());captured=valid;return true end
function h:inventoryAction(v,action,valid,label)
    assert(valid() and action==ACTIONS.EQUIP and label=="EQUIP_COMBAT_GEAR")
    inv.equipslots[v.components.equippable.equipslot]=v;return true
end
local intent={kind="hound",shelter=pos(18)}
local hat=entity("footballhat",0,"head",nil,nil,.8,300);inv.equipslots.head=hat
local ax=entity("axe",0,"hands",27,40)
local broken=entity("spear",0,"hands",34,1)
local ground=entity("spear",4,"hands",34,80)
local box=entity("hambat",0,"hands",59,100)
local chest={GetPosition=function()return pos(3)end}
box.components.inventoryitem.owner=chest
loose={ground};stock={{ax,true},{broken,true},{box,false}}
assert(Gear.Anticipate(h,intent).item==ax)
assert(Gear.Prepare(h,intent,yes) and inv.equipslots.hands==ax)
assert(not Gear.Anticipate(h,intent),"already suitable in both genuine slots")
inv.equipslots.hands=nil;stock={{broken,true},{box,false}}
assert(Gear.Anticipate(h,intent).item==ground and Gear.Prepare(h,intent,yes))
local bag={components={}}
ax.components.inventoryitem.owner=bag
stock[#stock+1]={ax,true}
assert(not captured() and Gear.Anticipate(h,intent).kind=="equip","gift arriving in overflow cancels PICKUP")
assert(not Gear.Plan(h),"the paid village trip may use the gifted axe instead of fetching a stronger spare")
stock={{box,false},{broken,true}};ground.components.inventoryitem.owner=chest
assert(Gear.Prepare(h,intent,yes) and Gear.Anticipate(h,intent).kind=="fetch")
stock[#stock+1]={ax,true}
assert(not captured(),"incoming usable gift cancels the pending withdrawal")
stock={};ground.components.inventoryitem.owner=nil
ground.components.linkeditem={GetOwnerUserID=function()return "teammate" end}
recipes.spear=true
assert(Gear.Anticipate(h,intent).kind=="craft" and Gear.Prepare(h,intent,yes))
stock={{ax,true}}
assert(not captured(),"incoming usable gift cancels a pending BUILD")
stock={};ground.components.linkeditem=nil
ground.components.inventoryitem.islockedinslot=true
assert(Gear.Anticipate(h,intent).kind=="craft")
ground.components.inventoryitem.islockedinslot=nil;ground.unsafe=true
assert(Gear.Anticipate(h,intent).kind=="craft")
ground.unsafe=nil
AllPlayers={{IsValid=yes,entity={IsVisible=yes},GetBufferedAction=function()return {target=ground} end}}
assert(Gear.Anticipate(h,intent).kind=="craft","respect another player's pending pickup")
AllPlayers={};ground.inlimbo=true
assert(Gear.Anticipate(h,intent).kind=="craft")
ground.inlimbo=nil;restrictions.spear=1;loose={ground};recipes.spear=nil
assert(not Gear.Anticipate(h,intent),"a lone reserved specimen stays on the ground")
restrictions.spear=nil;seconds=8
assert(not Gear.Anticipate(h,intent),"allow time to reach shelter")
seconds=90;light=1;assert(not Gear.Anticipate(h,intent),"insufficient daylight for an errand")
light=250;attacking=true;assert(not Gear.Anticipate(h,intent));attacking=false
foes={{components={combat={target=actor}}}};assert(not Gear.Anticipate(h,intent));foes={}
assert(not Gear.Anticipate(h,{kind="hound",groupSize=4}))
warn=false
local pond={IsValid=yes,components={childspawner={childname="frog"}}}
local planned={kind="pond",source=pond,tripSeconds=24,releaseIn=250}
assert(not Gear.Anticipate(h,planned),"a quiet pond needs no combat errand")
planned.releaseIn=12
assert(Gear.Anticipate(h,planned).kind=="pickup")
planned.threat={prefab="frog",IsValid=yes,components={health={IsDead=no}}}
planned.releaseIn=nil
local needed=true
assert(Gear.Prepare(h,planned,function()return needed end));needed=false
assert(not captured(),"field no longer needs this operation")
loose={};recipes.spear=true;planned.seconds=4
assert(Gear.Prepare(h,planned,yes));now=3;assert(not captured(),"freshness of the original deadline is checked during BUILD")
dark=true;assert(not Gear.Anticipate(h,planned))
print("PASS combat gear for hound warning and pond work: receipts, active combat, timely shelter and late gifts")
