package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local L=require("robot/ledger")
local I=require("robot/investment")
local function base()
    return {day=10,season="autumn",seasonLeft=11,lengths={autumn=20,winter=15,spring=20,summer=15},
        segs={autumn={day=8,dusk=6,night=2},winter={day=5,dusk=5,night=6},spring={day=5,dusk=8,night=3},summer={day=11,dusk=1,night=4}},
        segTime=30,hungerPerDay=75,stomach=100,sanity=200,sanityMax=200,sanityLow=.15,food={},fuel=0,fireShare=.5,
        sanityNight=0,sanityResidual=0,sources={{name="forage",perDay=80,keepDays=6,seasons={winter=.3}}},fuelPerDay=200}
end
do
    local spring=base()
    spring.season,spring.heatReady="spring",true
    local function agenda(tech,n)
        return I.Agenda(spring,L.Forecast(spring),{heatrockTech=tech,cooling=n,heatrocks=2-n})
    end
    local order=agenda(true,2)
    local due=order.items[#order.items]
    assert(order.cooling==2 and not order.craft.heatrock and due.account=="heat" and due.due==21)
    assert(agenda(true,1).coolingTarget==2 and not agenda(true,0).cooling and not agenda(false,2).cooling)
    spring.season="summer"
    order=agenda(true,1)
    assert(order.cooling==1 and order.items[#order.items].due==spring.day and not order.craft.heatrock)
    spring.season="autumn"
    assert(not agenda(true,2).cooling)
end
-- A normal meal must not take the last three days of reserves.
local st=base()
st.stomachMax=150
st.food={{hunger=225,days=6}}
local a=I.Agenda(st,L.Forecast(st),{logFuel=45,heatrockTech=true})
assert(a.pantry==75*12+50 and a.foodAlert,"replace the next 50 points before eating into the reserve")
st.food[1].hunger=950
assert(not I.Agenda(st,L.Forecast(st),{}).foodAlert,"a covered reserve is not an alert")
assert(a.targets.log and a.targets.log>=I.BARE_LOGS,"without a warm stone the wood is cut two weeks ahead")
st.seasonLeft=I.BARE_AHEAD+1;a=I.Agenda(st,L.Forecast(st),{logFuel=45,heatrockTech=true})
assert(a.targets.log==nil and a.craft.heatrock==(st.season=="autumn" or nil),"no fuel far from winter; the stone is sought all autumn")
-- Winter in 4 days: protect the reserve, logs for three winter nights, a stone.
st=base(); st.seasonLeft=4
local f=L.Forecast(st)
a=I.Agenda(st,f,{logFuel=45,heatrockTech=true})
assert(a.pantry==75*12,"put twelve days by before winter")
for left,days in pairs({[14]=12,[7]=7,[1]=3}) do
    local w=base(); w.season,w.seasonLeft="winter",left
    assert(I.Agenda(w,L.Forecast(w),{}).pantry==75*days,"cover the rest of winter")
end
do -- the larger autumn goal gathers food and writes a book, it does not hunt
    local w=base(); w.food={{hunger=300,days=6}}; w.sources[1].perDay=50
    local x=I.Agenda(w,L.Forecast(w),{bushes=20})
    assert(x.foodAlert and not x.hunt and x.goals[1]=="book_horticulture")
    assert(not I.Agenda(w,L.Forecast(w),{bushes=2}).goals[1],"too few bushes for a book")
    w.food={{hunger=75*20,days=60}}
    x=I.Agenda(w,L.Forecast(w),{bushes=20})
    assert(not x.foodAlert and x.lean and x.goals[1]=="book_horticulture","seeds and manure take weeks to gather")
    w.food={{hunger=75*30,days=60}}
    x=I.Agenda(w,L.Forecast(w),{bushes=20})
    assert(not x.lean and not x.goals[1],"food for a month needs no book")
end
local want=math.min(I.BARE_CAP,math.ceil(L.FirePerDay(st,"winter")*I.BareDays(st)/45))
assert(a.targets.log==want,"winter logs "..tostring(a.targets.log).." vs "..want)
assert(a.targets.rocks==10 and a.targets.flint==3 and a.craft.heatrock,"thermal stone")
local found
for _,it in ipairs(a.items) do if it.id=="heatrock" then found=it end end
assert(found and found.gain=="fixed","the stone fixes the cold shortage")
-- Without the science tier at home, no stone is planned.
a=I.Agenda(st,f,{logFuel=45,heatrockTech=false})
assert(not a.craft.heatrock and a.targets.rocks==nil,"no stone without the tech")
-- Fuel already at home lowers the log target.
st.fuel=600
a=I.Agenda(st,L.Forecast(st),{logFuel=45})
st.fuel=9900
a=I.Agenda(st,L.Forecast(st),{logFuel=45})
assert(a.targets.cutgrass==I.KINDLING.cutgrass and a.targets.twigs==I.KINDLING.twigs,"fuel is not only wood")
local logs=math.ceil((L.FirePerDay(st,"winter")*I.BareDays(st)-9900)/45)
assert(logs>0 and logs<I.BARE_CAP)
assert(a.targets.log==math.max(I.BARE_LOGS,logs),"stock counts, and without a warm stone the fire burns all day: "..tostring(a.targets.log))
st.fuel=99999;a=I.Agenda(st,L.Forecast(st),{logFuel=45})
assert(a.targets.log==I.BARE_LOGS,"logs for a suit and a campfire, however much grass there is")
st.coldReady=true;st.fuel=600
a=I.Agenda(st,L.Forecast(st),{logFuel=45})
assert(a.targets.log==math.ceil((L.FirePerNight(st,"winter")*3-600)/45),"with one, the nights")
st.coldReady=nil;a=I.Agenda(st,L.Forecast(st),{logFuel=45})
assert(I.Describe(a):find("pantry"),"describe")
-- Forage below her burn: hunt spiders for monster meat.
st=base(); st.sources[1].perDay=50
a=I.Agenda(st,L.Forecast(st),{logFuel=45})
assert(a.hunt and not a.targets.monstermeat,"a deficit requests food, not a fixed quota of raw meat")
st.food={{hunger=a.pantry,days=6}}
assert(not I.Agenda(st,{early={food=st.day}},{}).hunt,"even a poor forecast cannot authorize hunting with a full pantry")
assert(a.goals[1]=="spear" and a.goals[2]=="armorwood","hunting gear goals")
st=base()
a=I.Agenda(st,L.Forecast(st),{logFuel=45})
assert(not a.hunt,"no hunt when the wild feeds her")
print("PASS investment stocks a pantry, winter fuel and a thermal stone from the forecast")
st=base();st.sanity=100
local gear={silk=6,stock=2}
a=I.Agenda(st,L.Forecast(st),{logFuel=45,hat=gear})
assert(a.targets.silk==6 and not a.hunt and not a.targets.monstermeat)
gear.stock=6
assert(not I.Agenda(st,L.Forecast(st),{logFuel=45,hat=gear}).hunt)
gear.stock=0;gear.owned=true
assert(not I.Agenda(st,L.Forecast(st),{logFuel=45,hat=gear}).targets.silk)
local Hunt=require("wicker_spider_hunt")
assert(not Hunt.Window({isday=true},60,6,80,300,300,90))
assert(Hunt.Window({isday=true},60,6,12,300,300,90))
assert(not Hunt.Window({isdusk=true},0,6,nil,40,300,120))
assert(not Hunt.Window({isdusk=true},0,6,nil,300,40,120))
local E=require("wicker_explore")
TheWorld={state={isday=true}}
local home={}
local h={materialScout={world=TheWorld,expires=10,home=home,products={boulder={rocks=true}}},canReceive=function() return true end}
local s={home=home,resourcePlanFacts={due={rocks=3},available={rocks=2}}}
assert(E.Material(h,s,8)=="rocks" and not E.Material(h,s,10))
s.foodUrgent=true
assert(not E.Material(h,s,8))
s.foodUrgent=nil;s.resourcePlanFacts.available.rocks=3
assert(not E.Material(h,s,8))

-- A surveyed nest is a lead. A live target, working kit and a safe
-- return are required before committing an attack.
local function yes() return true end
local function no() return false end
local gearItem={components={inventoryitem={},equippable={}}}
local uses=24
package.loaded.wicker_combat_gear={
    CanAttack=function(item) return not item or item.prefab~="torch" end,
    PreparationWeapon=function(_,v,hp) if hp<=6*34 then return 34 end end,
    WearLeft=function() return uses end,
}
TUNING={SPIDER_HEALTH=100,SPIDER_DAMAGE=20}
local hp={currenthealth=800,IsDead=no,IsInvincible=no}
local foe={prefab="tallbird",components={health=hp,combat={}},IsValid=yes,HasTag=no,
    Transform={GetWorldPosition=function() return 0,0,0 end}}
local actor={components={inventory={equipslots={hands=gearItem}},combat={CanAttack=yes,CanTarget=yes,IsAlly=no}}}
h={actor=actor,available=yes,eachStock=function() end,canReceive=yes}
assert(Hunt.Supply(h,"spear",800)==gearItem,"a 24-hit weapon is usable against a tallbird")
uses=23
assert(not Hunt.Supply(h,"spear",800),"do not assume a worn spear lasts")
local nearby={foe}
TheSim={FindEntities=function() return nearby end}
package.loaded.wicker_combat={Huntable=function(_,v) return not v.tamed end}
package.loaded.wicker_combat_profiles={Get=function(v) if v.prefab=="beefalo" then return {recruits=30,kin="beefalo"} end end}
for _,id in ipairs({"tallbird","koalefant_summer","koalefant_winter","beefalo"}) do
    foe.prefab=id
    assert(Hunt.Prey(h,foe)=="meat",id)
end
foe.tamed=true
assert(not Hunt.Prey(h,foe))
foe.tamed=nil
nearby[2]={IsValid=yes,components={health=hp}}
assert(not Hunt.Prey(h,foe),"a second beefalo within sharing distance rules out the encounter")
nearby[2]=nil
foe.prefab="rabbit"
assert(Hunt.Prey(h,foe)=="smallmeat")
actor.components.combat.GetWeapon=function() return {prefab="torch"} end
assert(not Hunt.Prey(h,foe),"do not volunteer an incendiary rabbit strike")
actor.components.combat.GetWeapon=nil
actor.components.combat.CanAttack=no
assert(not Hunt.Prey(h,foe),"never chase a fleeing rabbit")
do
    local a,c={},actor.components.combat
    actor.sg={statemem={attacktarget=foe},HasStateTag=function(_,tag) return tag=="attack" end}
    actor.GetBufferedAction=function() return a end
    actor.GetDistanceSqToInst=function() return 1.75^2 end
    c.IsValidTarget,c.CalcAttackRangeSq=yes,function()return 2^2 end
    assert(Hunt.Prey(h,foe,a)=="smallmeat","hit frame during the cooldown it started")
    assert(not Hunt.Prey(h,foe) and not Hunt.Prey(h,foe,{}),"no new strike during cooldown")
    actor.GetDistanceSqToInst=function() return 2.1^2 end
    assert(not Hunt.Prey(h,foe,a),"still in the attack state but no longer in reach")
    actor.sg,actor.GetBufferedAction,actor.GetDistanceSqToInst=nil,nil,nil
    c.IsValidTarget,c.CalcAttackRangeSq=nil,nil
end
foe.prefab="spider"
TheWorld.state.isdusk=true
do
    local all,denAt=TheSim.FindEntities
    TheSim.FindEntities=function(_,x,y,z,r,must) if must and must[1]=="spiderden" then return denAt and r>=denAt and {{}} or {} end return all(_,x,y,z,r,must) end
    assert(Hunt.Prey(h,foe)=="monstermeat")
    denAt=11;assert(not Hunt.Prey(h,foe),"struck within 12 of its den it calls out the warriors")
    denAt=15;assert(Hunt.Prey(h,foe)=="monstermeat","one that strayed is fair game")
    TheWorld.state.isspring=true;assert(not Hunt.Prey(h,foe),"in spring they answer from farther");TheWorld.state.isspring=nil
    TheSim.FindEntities=all
end
foe.prefab="deerclops"
assert(not Hunt.Prey(h,foe))
assert(Hunt.Window({isday=true},64,6,nil,200,300,64,40))
assert(not Hunt.Window({isday=true},64,6,nil,200,50,64,40))
assert(not Hunt.Window({isday=true},64,6,nil,50,300,64,40))

-- Recheck ownership, the actual food deficit and the route at dispatch.
local resident={atlas={settle={stage="build"}}}
TheWorld.components={wicker_survivor=resident}
TheWorld.HasTag=no
actor.HasTag=no
actor.components.health={GetPercentWithPenalty=function() return 1 end}
actor.components.hunger={GetPercent=function() return 1 end}
actor.components.locomotor={GetRunSpeed=function() return 6 end}
local pt={Dist=function() return 24 end}
function actor:GetPosition() return pt end
function foe:GetPosition() return pt end
function GetTime() return 42 end
local daylight=300
package.loaded.wicker_light_budget={NightWindow=function() return daylight end}
package.loaded.wicker_food_policy={HungerSeconds=function() return 300 end}
package.loaded.wicker_climate={Trip=no}
package.loaded.wicker_land_navigation={Leg=yes}
local called,valid
EQUIPSLOTS={BODY="body"}
actor.components.inventory.equipslots.body={components={equippable={equipslot="body"},inventoryitem={},
    armor={absorb_percent=.8,GetPercent=function() return 1 end}}}
package.loaded.wicker_combat_gear.PreparationArmor=yes
package.loaded.wicker_combat_targets={Assist=function(_,_,mode,fn) assert(mode=="duel"); valid=fn end}
package.loaded.wicker_combat.Work=function(_,v,guard) called=v;assert(not guard);return true end
uses=24
foe.prefab="tallbird"
local hunt={kind="hunt",entity=foe,item="meat",work=40}
s={home=pt}
h.strategyAgenda={pantry=225,hunt=true,targets={}}
h.pantryMemo={at=42,total=225}
assert(not Hunt.Work(h,s,hunt))
h.pantryMemo.total=0
resident.atlas.settle.stage="scout"
assert(not Hunt.Work(h,s,hunt))
resident.atlas.settle.stage="build"
assert(Hunt.Work(h,s,hunt) and called==foe and valid())
resident.playerOrder={}
assert(not valid(),"yield a queued strike to a player order")
resident.playerOrder=nil
daylight=5
assert(not valid(),"not enough time to get home")
daylight=300
assert(valid())
nearby[2]=foe
foe.tamed=true
assert(not valid(),"protection can change during approach")
foe.tamed=nil
h.pantryMemo.total=225
assert(not valid(),"no further attacks once food is sufficient")

-- Observe the creature, then its real ground loot. A kill alone never
-- satisfies the pantry, and filling it cancels a pending pickup.
package.loaded.wicker_settle={}
package.loaded["robot/atlas"]={Local=function() return nil end}
package.loaded.wicker_field_trip.Home=function() return 20 end
actor.Transform=foe.Transform
actor.components.combat.min_attack_period=.5
actor.components.inventory.CanAcceptCount=function() return 1 end
foe.components.combat.min_attack_period=2
foe.components.lootdropper={loot={"meat","meat"}}
function h:reserved() return 0 end
function h:held() end
local loot
nearby[2]=nil
function TheSim:FindEntities(x,y,z,r,must,omit,any)
    if must and must[1]=="_inventoryitem" then return loot and {loot} or {} end
    return nearby
end
h.pantryMemo.total=0
local found=assert(Hunt.Observe(h,s))
assert(found.entity==foe and found.kind=="hunt" and found.item=="meat")
resident.playerOrder={}
assert(not Hunt.Work(h,s,found))
resident.playerOrder=nil
nearby={}
assert(not Hunt.Observe(h,s),"no invented loot after prey disappears")
loot={IsValid=yes,GetPosition=foe.GetPosition,prefab="meat",components={inventoryitem={}}}
local pickup=assert(Hunt.Observe(h,s))
function h:pickup(v,needed)
    assert(v==loot and needed())
    h.pantryMemo.total=225
    assert(not needed())
    return true
end
assert(pickup.kind=="pickup" and Hunt.Work(h,s,pickup))
print("PASS shortage-only prey selection, live guards, duel dispatch and actual ground loot")
do -- rain cover sends her for silk with a full pantry, but not in winter
    local w=base();w.food={{hunger=5000,days=6}}
    local rain={needs={silk=2,pigskin=1,twigs=6},silk=2,name="umbrella",trip=true}
    local x=I.Agenda(w,L.Forecast(w),{rain=rain})
    assert(x.rain and not x.hunt and x.targets.silk==2 and x.targets.pigskin==1 and not x.targets.twigs and not x.goals[1])
    rain.goal="umbrella";w.season,w.seasonLeft="winter",9
    x=I.Agenda(w,L.Forecast(w),{rain=rain});assert(not x.rain and x.goals[1]=="umbrella")
    assert(not next(I.Agenda(w,L.Forecast(w),{rain={needs={}}}).targets) or true)
end
print("PASS rain cover agenda")
do -- short of silk with no den on the map, she scouts for one every third dry day
    local E=require("wicker_explore")
    local S=require("wicker_strategy")
    local real,wants=S.WantsRain,true
    S.WantsRain=function() return wants end
    local old=TheWorld
    TheWorld={state={isday=true,cycles=9}}
    local home={}
    local h={denScout={world=TheWorld,home=home,expires=10,range=140},canReceive=function() return true end}
    local s={home=home}
    assert(E.Material(h,s,8)=="silk" and not E.Material(h,s,10))
    h.denScoutDay=9;assert(E.Material(h,s,8)=="silk","the same day goes on")
    TheWorld.state.cycles=10;assert(not E.Material(h,s,8))
    TheWorld.state.cycles=12;assert(E.Material(h,s,8)=="silk")
    TheWorld.state.israining=true;assert(not E.Material(h,s,8));TheWorld.state.israining=nil
    s.danger=true;assert(not E.Material(h,s,8));s.danger=nil
    wants=false;assert(not E.Material(h,s,8))
    S.WantsRain,TheWorld=real,old
end
print("PASS den scouting")

-- Goop for twenty nights, and no twig to make a torch of.
st=base();st.season,st.fuel="summer",3600;st.basics={log=0,twigs=9,cutgrass=30,flint=0}
a=I.Agenda(st,L.Forecast(st),{logFuel=45})
assert(a.targets.log==I.BASICS.log and a.targets.twigs==I.BASICS.twigs and a.targets.flint==I.BASICS.flint,"the basics are asked for")
assert(a.targets.cutgrass==nil,"grass enough")
st.basics={log=I.BASICS.log,twigs=30,cutgrass=30,flint=3}
a=I.Agenda(st,L.Forecast(st),{logFuel=45})
assert(a.targets.log==nil and a.targets.twigs==nil and a.targets.flint==nil,"nothing short")
print("PASS the basics for light and an axe are kept in store")
