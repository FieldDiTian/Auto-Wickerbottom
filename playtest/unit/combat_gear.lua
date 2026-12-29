package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
EQUIPSLOTS={HANDS="hands",HEAD="head",BODY="body"};ACTIONS={EQUIP={},ATTACK={}}
TUNING={HOUND_HEALTH=150,HOUND_DAMAGE=20,FROG_HEALTH=100,FROG_DAMAGE=10,WEREPIG_HEALTH=525,WEREPIG_DAMAGE=40,TOTAL_DAY_TIME=480}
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
local h={actor=actor,materialHome=home,canReceive=yes,available=yes,counts=function() return {} end,reserved=function() return 0 end}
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
-- Her battle helm broke with the log suit in the pack: the warm vest does not
-- keep the suit off, unless a sound helm is on or she is freezing (E05).
do
    local choose=require("wicker_combat_gear").ArmorBySlot
    local vest=entity("sweatervest",0,"body")
    vest.components.insulator={GetInsulation=function() return 60,"winter" end}
    local suit=entity("armorwood",0,"body",nil,nil,.8,300)
    local helm=entity("wathgrithrhat",0,"head",nil,nil,.8,150)
    local warmth=28
    actor.components.temperature={GetCurrent=function() return warmth end}
    TheWorld.state.iswinter=true
    inv.equipslots.body,inv.equipslots.head=vest,helm
    assert(not choose(actor,nil,{suit},50).body,"a sound helm is enough: keep the vest")
    helm.components.armor.condition=0
    assert(choose(actor,nil,{suit},50).body.item==suit,"broken helm: the suit goes on")
    inv.equipslots.head=nil
    assert(choose(actor,nil,{suit},50).body.item==suit,"bare head: the suit goes on")
    warmth=5
    assert(not choose(actor,nil,{suit},50).body,"freezing, the vest stays")
    TheWorld.state.iswinter=nil;actor.components.temperature=nil;inv.equipslots.body=nil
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
    do
        local G=require("wicker_combat_gear")
        local staff=entity("firestaff",0,EQUIPSLOTS.HANDS,0,20)
        local crystal={prefab="mutateddeerclops",HasTag=yes}
        local torch=entity("torch",0,EQUIPSLOTS.HANDS,17,1)
        torch.components.lighter={}
        assert(not G.CanAttack(torch,crystal) and G.CanAttack(torch,crystal,"TORCH_BLOW"))
        assert(not G.CanAttack(torch,{prefab="rabbit"},"TORCH_BLOW"))
        assert(not G.CanAttack({prefab="other",components={lighter={}}},{prefab="rabbit"}))
        assert(G.Allowed("firestaff",crystal) and G.CanAttack(staff,crystal) and G.Igniter(staff,crystal))
        for _,other in ipairs({"deerclops","mutatedbearger","mutatedwarg","hound"}) do
            local v={prefab=other,HasTag=yes}
            assert(not G.Allowed("firestaff",v) and not G.CanAttack(staff,v) and not G.Igniter(staff,v),other)
        end
        assert(not G.Allowed("firestaff") and not canOpen(actor,staff,crystal),"a lighter, not a weapon")
    end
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
-- A nearby spare hat cannot preempt the only real weapon in a chest.
do
    local stored=entity("tentaclespike",3,"hands",51,100)
    stored.components.inventoryitem.owner={GetPosition=function() return pos(3) end}
    stock={{stored,false}}
    loose={entity("footballhat",1,"head",nil,nil,.8,300)}
    local fetch=h.fetch
    local visited=false
    h.fetch=function(_,name,n,valid,chosen)
        assert(name=="tentaclespike" and n==1 and valid() and chosen(stored))
        visited=true
        return true
    end
    assert(Gear.RaidStock(h,yes,require("wicker_combat_gear").HuntWeapon,true) and visited)
    h.fetch=fetch
    loose,stock={},{}
end
-- Prepare the actual number of hits while the native winter timer runs.
do
    local response=require("wicker_raid_response")
    TUNING.DEERCLOPS_HEALTH,TUNING.DEERCLOPS_DAMAGE,TUNING.DEERCLOPS_DAMAGE_PLAYER_PERCENT=4000,150,.5
    TUNING.TOTAL_DAY_TIME,TUNING.UNARMED_DAMAGE,FRAMES=480,10,1/30
    TheWorld.state.iswinter=true
    local owner={actor=actor}
    TheWorld.components.wicker_survivor=owner
    local timer={GetTimeLeft=function() return seconds end,IsPaused=no}
    TheWorld.components.worldsettingstimer=timer
    local blade=entity("nightsword",1,"hands",68,59)
    local short=entity("spear",1,"hands",34,117)
    local worn=entity("armorwood",0,"body",nil,nil,.8,30)
    stock={{short,true},{worn,true}}
    loose={blade}
    h.arsenalRest=math.huge
    local step,run=response.Provision(h,home)
    assert(step.item==blade and run())
    TheWorld.state.isday,TheWorld.state.isdusk=false,true
    assert(response.Provision(h,home),"a winter dusk still leaves time to arm")
    TheWorld.state.isnight=true
    assert(not response.Provision(h,home),"night does not")
    TheWorld.state.isnight=nil
    TheWorld.state.isday,TheWorld.state.isdusk=true,nil
    owner.playerOrder={}
    assert(not captured() and not response.Provision(h,home))
    owner.playerOrder=nil
    timer.IsPaused=yes
    assert(not response.Provision(h,home))
    timer.IsPaused=no
    owner._raidQuestions={deerclops={choice="chores"}}
    assert(not response.Provision(h,home))
    owner._raidQuestions=nil
    loose={}
    stock={{blade,true},{worn,true}}
    recipes.armorwood=true
    step,run=response.Provision(h,home)
    assert(step.name=="armorwood" and run())
    worn.components.armor.condition=300
    assert(not captured(),"the main suit is ready")
    step,run=response.Provision(h,home)
    assert(step and step.name=="armorwood" and run(),"a second suit behind the first")
    local second=entity("armorwood",4,"body",nil,nil,.8,300)
    stock[3]={second,true}
    assert(not captured() and not response.Provision(h,home),"two suits are enough")
    second.components.armor.condition=100
    assert(response.Provision(h,home),"a nearly spent suit is no spare")
    do
        local heard=true
        local function warned() return heard end
        local wave,pack=response.WaveSuit(h,home,warned)
        assert(wave and wave.name=="armorwood" and pack(),"a second suit for the hounds too")
        second.components.armor.condition=300
        local again,more=response.WaveSuit(h,home,warned)
        assert(again.name=="armorwood" or again.name=="armorgrass","a pack with a warglet wears out two")
        assert(more())
        stock[4]={entity("armorwood",5,"body",nil,nil,.8,300),true}
        assert(response.WaveSuit(h,home,warned).name=="dose","three are enough, then something to heal with")
        stock[4]=nil
        second.components.armor.condition=100
        heard=false
        assert(not response.WaveSuit(h,home,warned),"no warning, no suit")
    end
    stock[3]=nil
    recipes.armorwood=nil
    assert(not response.Provision(h,home))
    do
        local heavy=entity("dense",1,"body",nil,nil,.95,900)
        local mobile=entity("light",2,"body",nil,nil,.90,900)
        heavy.components.equippable.GetWalkSpeedMult=function() return .7 end
        stock,loose={{blade,true}},{heavy,mobile}
        assert(response.Provision(h,home).item==mobile,"raid armor must also allow closing and dodging")
        loose={heavy}
        assert(response.Provision(h,home).item==heavy,"retain protection without a mobile alternative")
        heavy.components.equippable.GetWalkSpeedMult=function() return 1 end
        loose={heavy,mobile}
        assert(response.Provision(h,home).item==heavy,"no penalty for equal speed")
        loose={}
    end
    do
        local staff=entity("yellowstaff",21,"hands")
        local spent=entity("yellowstaff",1,"hands")
        local wild=entity("yellowstaff",31,"hands")
        staff.components.finiteuses={GetUses=one}
        wild.components.finiteuses={GetUses=function() return 4 end}
        spent.components.finiteuses={GetUses=function() return 0 end}
        stock,loose={{blade,true},{worn,true}},{wild,spent,staff}
        local ready,act=response.Provision(h,home)
        assert(ready and ready.item==staff and act(),"collect the available yard staff with the kit")
        restrictions.yellowstaff=1
        assert(not captured() and not response.Provision(h,home))
        restrictions.yellowstaff=nil
        owner.playerOrder={}
        assert(not captured())
        owner.playerOrder=nil
        stock[3]={staff,true}
        assert(not response.Provision(h,home))
        local use=require("wicker_item_use")
        local boxes=h.stores
        h.stores={{}}
        assert(use.Keep(h,staff) and not use.Keep(h,spent),"retain only usable planned gear")
        timer.IsPaused=yes
        assert(not use.Keep(h,staff),"release the staff when there is no raid")
        owner._raidQuestions={deerclops={actor=actor,choice="solo"}}
        assert(use.Keep(h,staff))
        owner._raidQuestions.deerclops.choice="chores"
        assert(not use.Keep(h,staff))
        owner._raidQuestions=nil
        timer.IsPaused=no
        h.stores=boxes
        loose={}
    end
    -- The active lamp and insulating clothes stay on while packing.
    -- A cane-strength movement item cannot stand in for a fighting weapon.
    local coat=entity("coat",0,"body")
    coat.components.insulator={GetInsulation=function() return 120,"winter" end}
    local lamp=entity("lantern",0,"hands")
    lamp.light=true
    inv.equipslots.hands,inv.equipslots.body,dark=lamp,coat,true
    stock={{blade,true}}
    recipes.armorwood=true
    step,run=response.Provision(h,home)
    assert(step and step.name=="armorwood" and run() and inv.equipslots.body==coat,
        "packing armor does not require taking off winter clothing")
    recipes.armorwood=nil
    stock={{blade,true},{worn,true}}
    assert(not response.Provision(h,home) and not captured(),"the packed spare satisfies the need")
    stock={{worn,true}}
    recipes.spear=true
    step,run=response.Provision(h,home)
    assert(step and step.name=="spear" and run() and inv.equipslots.hands==lamp,
        "packing a weapon must preserve the only light")
    TUNING.CANE_DAMAGE=17
    local stick=entity("travel_aid",0,"hands",TUNING.CANE_DAMAGE,1)
    stick.components.finiteuses=nil
    stick.components.fueled={}
    stock={{worn,true},{stick,true}}
    assert(response.Provision(h,home).name=="spear","no combat wear does not prove an adequate raid weapon")
    local move,measure=actor.GetPosition,actor.GetDistanceSqToInst
    actor.GetPosition=function() return pos(-9) end
    actor.GetDistanceSqToInst=function(_,v) return actor:GetPosition():DistSq(v:GetPosition()) end
    local spare=entity("nightsword",27,"hands",68,80)
    local wild=entity("nightsword",32,"hands",90,80)
    loose={wild,spare}
    step,run=response.Provision(h,home)
    assert(step and step.item==spare and run(),"search the full storage area, never extend the yard toward a better weapon")
    spare.unsafe=true
    assert(not captured() and response.Provision(h,home).name=="spear","unsafe ground cannot supply the weapon")
    spare.unsafe=nil
    spare.components.inventoryitem.owner={}
    assert(response.Provision(h,home).name=="spear","respect ownership even near the hearth")
    -- SV1 day257 day 309: a worn lance and a watering can against 4000 health.
    recipes.spear=nil
    loose={wild}
    assert(response.Provision(h,home).item==wild,"nothing at home will do: walk for it by day")
    TheWorld.state.isday=false
    assert(not response.Provision(h,home),"not after dusk")
    TheWorld.state.isday=true
    local half,other=entity("nightsword",0,"hands",68,40),entity("nightsword",0,"hands",68,20)
    stock={{worn,true},{half,true},{other,true}}
    assert(not response.Provision(h,home),"60 blows of 68 in two blades are enough for 4000")
    other.components.finiteuses.GetUses=function() return 10 end
    assert(response.Provision(h,home).item==wild,"50 are not")
    loose={}
    actor.GetPosition,actor.GetDistanceSqToInst=move,measure
    lamp.components.equippable.ShouldPreventUnequipping=yes
    assert(not response.Provision(h,home),"a locked slot cannot be used even later")
    inv.equipslots.hands,inv.equipslots.body,dark=nil,nil,false
    recipes.spear,recipes.armorwood=nil,nil
    stock={}
    TheWorld.state.iswinter=nil
    TheWorld.components.wicker_survivor,TheWorld.components.worldsettingstimer=nil,nil
end
-- SV1 love-lxx day 425: a pickaxe for a sword, then a watering can.
do
    local response=require("wicker_raid_response")
    h.arsenalRest=nil
    h.counts=function() return {} end
    package.loaded.wicker_rain_kit={Spares=no}
    TheWorld.state.isautumn=true
    local worn=entity("nightsword",0,"hands",68,20)
    local pick=entity("goldenpickaxe",0,"hands",27,400);pick.components.tool={}
    stock,loose={{worn,true},{pick,true}},{}
    recipes.nightsword,recipes.spear,recipes.armorwood=true,true,true
    assert(response.Arsenal(h,home).name=="nightsword","a pickaxe and a worn sword are no arms")
    local sword=entity("nightsword",0,"hands",68,100)
    stock[1]={sword,true}
    assert(response.Arsenal(h,home).name=="spear","a second weapon behind the first")
    stock[3]={entity("spear",0,"hands",34,150),true}
    assert(response.Arsenal(h,home).name=="armorwood")
    stock[4]={entity("armorwood",0,"body",nil,nil,.8,300),true}
    assert(response.Arsenal(h,home).name=="armorwood","and a suit behind the suit")
    stock[5]={entity("armorwood",0,"body",nil,nil,.8,300),true}
    assert(not response.Arsenal(h,home),"complete")
    h.arsenalRest=nil;stock={}
    TheWorld.components.wicker_survivor={playerOrder={}}
    assert(not response.Arsenal(h,home),"her player's order comes first")
    TheWorld.components.wicker_survivor=nil
    TheWorld.state.isautumn=nil
    assert(response.Arsenal(h,home).name=="nightsword","armed in every season")
    assert(not Gear.Sidearm(h,pick),"a pickaxe is a tool")
    recipes.nightsword,recipes.spear,recipes.armorwood=nil,nil,nil
    package.loaded.wicker_rain_kit=nil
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
-- qk3aj1na: she put the draining weapon back on 48 seconds after
-- clearing the giant, while the hound warning was still running.
ax.components.equippable.GetDapperness=function() return -1 end
assert(not Gear.Anticipate(h,intent),"keep the draining weapon in the pack until contact")
local forecastRows={}
Gear.Anticipate(h,intent,forecastRows)
assert(#forecastRows==0,"planner offered the same draining equip")
ax.components.equippable.GetDapperness=nil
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
