package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
PLAYER_CAMERA_SEE_DISTANCE=40
FRAMES=1/30
local Response=require("wicker_raid_response")
local Permission=require("wicker_craft_permission")
local function no() return false end
local function yes() return true end
local function player(id,d)
    return {userid=id,IsValid=yes,IsInLimbo=no,HasTag=no,components={health={IsDead=no}},d=d,
        GetCurrentPlatform=no,GetPosition=function() return {} end}
end
local a,p,b=player("bot",0),player("p",10),player("b",5)
function a:GetDistanceSqToInst(v) return v.d*v.d end
AllPlayers={a,p,b}
local owner={actor=a,_craftChat=yes}
local wave=false
TheWorld={components={wicker_survivor=owner,hounded={GetAttacking=no,GetWarning=function() return wave end}},state={cycles=1,time=0}}
TUNING={TOTAL_DAY_TIME=480,DEERCLOPS_ATTACK_RANGE=8,DEERCLOPS_AOE_RANGE=12}
TheNet={IsDedicatedOfflineCluster=yes}
function GetPlayerClientTable() return {} end
local client,server,shown,closed={},{},0,0
local popup
package.loaded["languages/loc"]={GetLocaleCode=function() return "zh" end}
package.loaded["screens/redux/popupdialog"]=function(title,text,buttons)
    return {buttons=buttons,Close=function() closed=closed+1 end}
end
TheFrontEnd={PushScreen=function(_,screen) shown=shown+1; popup=screen end}
STRINGS={NAMES={DEERCLOPS="独眼巨鹿"}}
Response.Register({
    AddClientModRPCHandler=function(_,key,fn) client[key]=fn end,
    AddModRPCHandler=function(_,key,fn) server[key]=fn end,
    GetModRPC=function(_,key) return key end,GetClientModRPC=function(_,key) return key end,
    SendModRPCToClient=function(key,id,...) if id==p.userid then client[key](...) end end,
    SendModRPCToServer=function(key,...) server[key](p,...) end
})
owner._raidDialog=Response.Send
local plan={kind="deerclops",warning=true}
owner.retreat={raid={kind=plan.kind,warnUntil=500}}
local h={actor=a}
local function observe() return Response.Observe(owner,plan) end
observe();observe()
assert(shown==1 and #popup.buttons==3 and not plan.choice)
local stale=popup.buttons[3].cb
popup.buttons[2].cb()
observe()
assert(closed==1 and plan.choice=="follow" and Response.Leader(owner,plan)==p)
stale()
assert(observe().choice=="follow")
p.components.health.IsDead=yes
assert(Response.Leader(owner,plan)==b)
p.components.health.IsDead=no
assert(not owner.follow and not owner.playerOrder)
Response.Observe(owner,nil)
plan={kind="bearger",warning=true}
observe();assert(shown==2)
stale();assert(not observe() and not plan.choice)
popup.buttons[3].cb()
assert(not observe())
wave=true
observe()
assert(shown==3)
popup.buttons[3].cb()
assert(not Response.Wave())
wave=false;Response.Observe(owner,nil)
owner._developmentTest=true
wave=true
plan={kind="deerclops",warning=true}
assert(observe().choice=="solo" and Response.Wave() and shown==3)
local recipe={name="campfire",product="campfire"}
owner._craftQuestion={item="axe",actor=a,deadline=os.time()+60}
owner._craftTimeout={campfire={day=1}}
assert(not Permission.Waiting(h,"campfire") and Permission.Check(h,recipe) and not Permission.Waiting(h,"torch"))
owner.craftPermissions={campfire=3}
assert(Permission.Check(h,recipe))
owner._developmentTest=nil
assert(not Permission.Check(h,recipe),"live warning respects player denial")
owner._craftTimeout=nil
owner.craftPermissions=nil
assert(Permission.Waiting(h,"campfire") and not Permission.Check(h,recipe))
owner._developmentTest=true
owner.craftPermissions=nil
plan.warning=false
TheWorld.state.time=.5
observe()
assert(Permission.Check(h,recipe) and not Permission.Waiting(h,"campfire"))
owner._developmentTest=nil
assert(not Permission.Check(h,recipe) and Permission.Waiting(h,"campfire"))
assert(owner._craftQuestion.item=="axe")
wave=false;Response.Observe(owner,nil)
owner._developmentTest=nil
wave=true
Response.Observe(owner,nil)
assert(shown==4)
popup.buttons[1].cb()
assert(Response.Wave() and Response.Hounds(owner).choice=="solo")


-- Exercise the real follow path and combat selector. Matching incoming
-- enemies only, no persistent follow, no attack left after a Guide order.
function GetTime() return 15 end
local pos={x=0,z=0,Get=function() return 0,0,0 end,DistSq=function() return 144 end}
a.GetPosition=function() return pos end
p.GetPosition=a.GetPosition
p.components.combat={}
local foes={}
TheSim={FindEntities=function() return foes end}
ACTIONS={WALKTO={}}
function BufferedAction(actor,target,action) return {doer=actor,target=target,action=action} end
local step
function h.submit(v) step=v end
local target
package.loaded.wicker_combat_response={BossGuard=no,NightBreak=no,BareBreak=no}
package.loaded.wicker_combat={Huntable=yes,Work=function(_,v) target=v; return true end}
wave=false; Response.Observe(owner,nil)
plan={kind="bearger",warning=true}
observe(); popup.buttons[2].cb(); observe()
assert(Response.Join(h,plan) and step.target==p and step.validfn() and step.wickerBeside)
local function enemy(kind)
    return {prefab=kind,IsAsleep=no,HasTag=no,IsValid=yes,components={combat={target=p},health={IsDead=no}},
        GetDistanceSqToPoint=function() return 4 end,GetPosition=function() return pos end}
end
do
    local bear=enemy("bearger")
    local d=70
    bear.GetPosition=function() return {Dist=function() return d end} end
    local s={actor=a,_raidDialog=function() end}
    local raid={kind="bearger",boss=bear,home=pos}
    Response.Observe(s,raid)
    assert(not (s._raidQuestions and s._raidQuestions.bearger))
    raid.approachingHome=true
    Response.Observe(s,raid)
    assert(s._raidQuestions.bearger)
    Response.Observe(s,nil)
    raid.approachingHome=nil
    d=47
    Response.Observe(s,raid)
    assert(s._raidQuestions.bearger,"first sight inside the home scan")
end
foes={enemy("spider"),enemy("bearger")}
assert(Response.Join(h,plan) and target==foes[2])
local targets=require("wicker_combat_targets")
assert(targets.Assisted(target))
owner.moveOrder={}
assert(not targets.Assisted(target) and not step.validfn() and not owner.follow)
owner.moveOrder=nil
Response.Observe(owner,nil)
plan={kind="deerclops",warning=true,home=pos}
observe(); popup.buttons[1].cb(); observe()
a.IsNear=yes
plan.boss=enemy("deerclops")
assert(not Response.Engage(h,plan),"do not initiate combat inside the base")
pos.DistSq=function() return 4900 end
assert(Response.Engage(h,plan) and target==plan.boss)
assert(targets.Assisted(target))
Response.Observe(owner,nil)
assert(not targets.Assisted(target))
wave=true; Response.Observe(owner,nil)
popup.buttons[1].cb()
local dogs=Response.Hounds(owner)
local dog=enemy("hound")
dog.HasTag=function(_,tag) return tag=="hound" end
foes={dog}
a.IsNear=yes
local shelter={kind="hound",choice=dogs.choice,event=dogs.id}
assert(not Response.Intercept(h,shelter))
-- Staging in the last segment of dusk needs real night light. A live
-- target still gets the first action, even if no lamp is ready.
local survival=require("wicker_survival")
local dark=require("wicker_dark")
local wasFixed,window=dark.FixedLightAt,survival.NightWindow
local fixed,checked=false,0
TheWorld.state.isdusk=true
TUNING.SEG_TIME=30;TUNING.DEERCLOPS_ATTACK_PERIOD=4
TUNING.NIGHT_SEGS_DEFAULT,TUNING.DUSK_SEGS_DEFAULT,TUNING.DAY_SEGS_DEFAULT=2,4,10
survival.NightWindow=function() return 12,180 end
dark.FixedLightAt=function() checked=checked+1; return fixed end
a.components.inventory={equipslots={},FindItems=function() return {} end}
a.components.builder={KnowsRecipe=no}
function GetValidRecipe(k) assert(k=="campfire"); return recipe end
do
    local k=require("wicker_knowledge")
    local oldPlan,oldRefuge,oldBuilder=k.PlanPlacement,dark.RefugeAt,a.components.builder
    local built,light=0,true
    dark.RefugeAt=function(_,point,seconds)
        assert(point==pos and seconds==42)
        return light
    end
    k.PlanPlacement=function() return {kind="craft",recipe=recipe} end
    a.components.builder={KnowsRecipe=yes,IsBuildBuffered=function() return built>0 end,
        HasIngredients=yes,BufferBuild=function(_,id) assert(id=="campfire");built=built+1 end}
    assert(Response.PostLight(h,shelter,pos,true) and built==0,"use a lit post first")
    light=false
    assert(Response.PostLight(h,shelter,pos,false)==false and built==0,"observation cannot spend")
    owner._developmentTest=true
    owner.moveOrder={}
    assert(Response.PostLight(h,shelter,pos,true)==nil and built==0,"orders invalidate the post")
    owner.moveOrder=nil
    local planned=k.PlanPlacement
    local hounds=TheWorld.components.hounded
    local left,near,withdrawals=25,true,0
    local oldDist=pos.DistSq
    pos.DistSq=function() return near and 0 or 1600 end
    pos.Dist=function() return near==false and 60 or 0 end
    a.components.locomotor={GetRunSpeed=function() return 6 end}
    shelter.home=pos
    hounds.GetTimeToAttack=function() return left end
    k.PlanPlacement=function() return {kind="fetch",recipe=recipe,prefab="cutgrass",total=3} end
    a.components.builder.HasIngredients=no
    local needed
    h.fetch=function(_,name,n,valid)
        assert(name=="cutgrass" and n==3 and valid())
        withdrawals=withdrawals+1
        needed=valid
        return true
    end
    do
        local saved,available,reserved,each,find=h.fetch,h.available,h.reserved,h.eachStock,a.components.inventory.FindItems
        local lamp={prefab="lantern",IsValid=yes,components={fueled={GetPercent=function() return .1 end,
            CanAcceptFuelItem=yes,accepting=true}}}
        local fuel={prefab="lightbulb",IsValid=yes,GetIsWet=no,components={fuel={fuelvalue=90}}}
        h.available=yes
        h.reserved=function() return 0 end
        h.eachStock=function(_,visit) visit(fuel,false) end
        a.components.inventory.FindItems=function(_,filter) return filter(lamp) and {lamp} or {} end
        local pending
        h.fetch=function(_,name,n,valid)
            assert(name=="lightbulb" and n==1 and valid())
            pending=valid
            return true
        end
        TheWorld.state.isday,TheWorld.state.isdusk=true,false
        local original,act=survival.IdleLamp,h.inventoryAction
        survival.IdleLamp=function() return lamp end
        h.inventoryAction=function(_,v,action,valid,label)
            assert(v==lamp and label=="STOW_RAID_LAMP" and valid())
            owner.moveOrder={}
            assert(not valid(),"a new order cancels lamp stowing")
            owner.moveOrder=nil
            dogs.choice="chores"
            assert(not valid(),"the player withdrew permission to stage")
            dogs.choice="solo"
            return true
        end
        local _,packed=Response.PostLight(h,shelter,pos,true)
        assert(packed and not pending,"daytime hound duty must not burn a stowable lamp")
        survival.IdleLamp,h.inventoryAction=original,act
        local status,spent=Response.PostLight(h,shelter,pos,true)
        assert(not status and spent and pending,"use time at camp to refill the light before a warning takes her out")
        left=1
        assert(not pending(),"time no longer allows a withdrawal")
        left=25
        owner.moveOrder={}
        assert(not pending(),"a player order cancels the withdrawal")
        owner.moveOrder=nil
        h.fetch,h.available,h.reserved,h.eachStock,a.components.inventory.FindItems=saved,available,reserved,each,find
        TheWorld.state.isday,TheWorld.state.isdusk=false,true
    end
    local ready,acted=Response.PostLight(h,shelter,pos,true)
    assert(not ready and acted and withdrawals==1 and built==0,"fetch missing grass without counting it as a paid kit")
    owner.playerOrder={}
    assert(not needed(),"cancel the outstanding fetch on a player order")
    owner.playerOrder=nil
    left=1
    assert(not needed() and not Response.PostLight(h,shelter,pos,true),"no time to open storage")
    left,near=25,false
    assert(not Response.PostLight(h,shelter,pos,true) and withdrawals==1,"never recall her to storage from the field")
    k.PlanPlacement,a.components.builder.HasIngredients=planned,yes
    pos.DistSq,pos.Dist,h.fetch,shelter.home,a.components.locomotor,hounds.GetTimeToAttack=oldDist,nil,nil,nil,nil,nil
    local covered,paid=Response.PostLight(h,shelter,pos,true)
    assert(covered and paid and built==1)
    assert(Response.PostLight(h,shelter,pos,true) and built==1,"hold exactly one paid kit")
    owner._developmentTest=nil
    k.PlanPlacement,dark.RefugeAt,a.components.builder=oldPlan,oldRefuge,oldBuilder
end
assert(not Response.Intercept(h,shelter) and checked==1,"verify the hound post before dark")
fixed={components={},IsValid=yes}
assert(not Response.Intercept(h,shelter) and checked==2,"keep an already lit post")
local lamp={prefab="minerhat",components={equippable={IsEquipped=no}}}
local equipped
local oldAction=h.inventoryAction
h.inventoryAction=function(_,item,verb) equipped=item; return true end
a.components.inventory.FindItems=function() return {lamp} end
fixed=false
assert(Response.Intercept(h,shelter) and equipped==lamp,"a carried lamp beats a new fire")
h.inventoryAction=oldAction
a.components.inventory.FindItems=function() return {} end
owner.moveOrder={}
assert(not Response.Intercept(h,shelter) and checked==3,"a superseded post cannot start a build")
owner.moveOrder=nil
dog.components.combat.target=a
assert(Response.Intercept(h,shelter) and target==dog and checked==3)
do
    local control=require("wicker_light_control")
    local own=control.NeedOwn
    control.NeedOwn=yes
    TheWorld.state.isdusk,TheWorld.state.isnight=nil,true
    survival.NightWindow=function() return 0,120 end
    local active=0
    h.inventoryAction=function(_,item,verb,valid)
        assert(item==lamp and valid())
        active=active+1
        return true
    end
    a.components.inventory.FindItems=function() return {lamp} end
    assert(survival.GuardLight(h,true,true) and active==0,"inspect a carried lamp before it goes dark")
    assert(survival.GuardLight(h,true) and active==1,"activate the carried light during a quiet wait")
    local worn={prefab="minerhat",components={equippable={IsEquipped=yes,IsRestricted=no}}}
    lamp.prefab="lantern"
    lamp.components.fueled={IsEmpty=no,rate=1,currentfuel=220,accepting=true}
    lamp.components.equippable.IsRestricted=no
    for _,items in ipairs({{worn,lamp},{lamp,worn}}) do
        a.components.inventory.FindItems=function() return items end
        assert(survival.GuardLight(h,true),"inactive worn gear must not hide a working spare")
    end
    lamp.prefab,lamp.components.fueled="minerhat",nil
    a.components.inventory.FindItems=function() return {lamp} end
    fixed={components={},IsValid=yes}
    assert(not survival.GuardLight(h,true) and active==3,"stay in existing light")
    local access=dark.StrikeAccess
    dark.StrikeAccess=no
    target=nil
    assert(not Response.Intercept(h,shelter,true) and not target,"no repeated attacks down an unlit approach")
    dark.StrikeAccess=yes
    assert(Response.Intercept(h,shelter,true) and target==dog,"intercept when in reach")
    dark.StrikeAccess=access
    h.inventoryAction,control.NeedOwn=oldAction,own
    fixed,TheWorld.state.isnight=false,nil
end
TheWorld.state.isdusk=nil
dark.FixedLightAt,survival.NightWindow=wasFixed,window
a.components.inventory=nil
wave=false; Response.Observe(owner,nil)
assert(Response.Wave(),"last spawned hound still targets the resident")
do
    local clock,dist=GetTime,pos.DistSq
    local t,d=15,31
    GetTime=function() return t end
    pos.DistSq=function() return d*d end
    local function observing(at)
        t=at
        Response.Observe(owner,nil)
        return Response.Wave()
    end
    assert(observing(16))
    d=25
    assert(observing(39) and observing(51),"continued approach keeps the same warning alive")
    a._wickerWindupBy,a._wickerWindupTime=dog,64
    assert(observing(64) and observing(77),"an actual attack renews the watch")
    assert(not observing(96),"no nightly shelter for an idle lock outside interception")
    assert(not Response.Hounds(owner))
    a._wickerWindupBy,a._wickerWindupTime=nil,nil
    wave=true
    owner._developmentTest=true
    assert(observing(98) and observing(149),"the native warning owns its full duration")
    wave=false
    assert(observing(152),"a fresh wave must not inherit an old stale target")
    d=18
    assert(observing(170),"a hound that gets close remains active")
    dog.components.combat.lastdoattacktime=195
    assert(observing(196) and observing(217),"native swings keep an active fight alive")
    assert(not observing(228),"an unreachable target must not hold the shelter even inside interception")
    dog.components.combat.lastdoattacktime=nil
    owner._developmentTest=nil
    GetTime,pos.DistSq=clock,dist
end
foes={}
Response.Observe(owner,nil)
assert(not targets.Assisted(dog))
-- The warning started with two grass in the bag. Recheck the original
-- recipe at withdrawal, pay once, and do not turn late arrival into approval.
local Survival=require("wicker_survival")
local knowledge=require("wicker_knowledge")
local old=knowledge.PlanPlacement
local pulled,paid=0,0
owner._developmentTest=true
owner._craftQuestion=nil
TheWorld.state.time=0
plan={kind="deerclops",warning=true,deadline=500}
observe()
a.components.builder={IsBuildBuffered=function() return paid>0 end,KnowsRecipe=yes,
    HasIngredients=function() return pulled>0 end,BufferBuild=function() paid=paid+1 end}
function GetValidRecipe(k) assert(k=="campfire"); return recipe end
function knowledge.PlanPlacement()
    return pulled==0 and {kind="fetch",prefab="cutgrass",total=3,recipe=recipe} or {kind="craft",recipe=recipe}
end
function h:fetch(prefab,total,valid)
    assert(prefab=="cutgrass" and total==3 and valid())
    pulled=pulled+1
    assert(not valid())
    return true
end
assert(not Survival.RaidKit(h,plan,no))
do -- A spare torch occupied the last slot. Don't discard it if the exit is due.
    local storage=require("wicker_storage")
    local shed,room,fetch,placement=storage.ShedGear,h.canReceive,h.fetch,knowledge.PlanPlacement
    local open,deadline,guard=false,true
    h.canReceive=function(_,name) assert(name=="log");return open end
    knowledge.PlanPlacement=function() return {kind="fetch",prefab="log",total=2,recipe=recipe} end
    storage.ShedGear=function(_,needed,why,slots,arming)
        assert(arming and needed())
        guard=needed
        return true
    end
    h.fetch=function() error("do not attempt an impossible transfer") end
    local function window() return deadline end
    assert(Survival.RaidKit(h,plan,window) and guard() and paid==0)
    deadline=false
    assert(not guard() and not Survival.RaidKit(h,plan,window))
    deadline,open=true,true
    assert(not guard(),"cancel a pending drop when a slot opens")
    storage.ShedGear,h.canReceive,h.fetch=shed,room,fetch
    knowledge.PlanPlacement=placement
end
h.canReceive=yes
assert(Survival.RaidKit(h,plan,yes) and pulled==1 and paid==0)
assert(Survival.RaidKit(h,plan,yes) and paid==1)
assert(not Survival.RaidKit(h,plan,yes) and paid==1)
knowledge.PlanPlacement,h.canReceive=old,nil
do
    local inv,pull,price,get=a.components.inventory,h.fetch,RoundBiasedUp,GetValidRecipe
    local watch,supply,window=Survival.WatchLit,Survival.LightSupply,Survival.NightWindow
    local stored,carried={cutgrass=13,log=4,twigs=5},{cutgrass=2}
    local lit,left,reserved=false,0,0
    local check
    recipe.ingredients={{type="cutgrass",amount=3},{type="log",amount=2}}
    local torch={name="torch",ingredients={{type="cutgrass",amount=2},{type="twigs",amount=2}}}
    function GetValidRecipe(k) return k=="torch" and torch or get(k) end
    RoundBiasedUp=math.ceil
    a.components.builder.ingredientmod=1
    a.components.inventory={Has=function(_,k,n) local c=carried[k] or 0;return c>=n,c end}
    function h:counts() return stored end
    function h:reserved(k) return k=="log" and reserved or 0 end
    function h:fetch(k,n,valid,eligible,also,allowed)
        assert(valid() and k=="cutgrass" and n==5)
        local amounts={}
        for _,item in ipairs(also) do amounts[item.prefab]=item.total end
        assert(amounts.log==2 and amounts.twigs==2 and allowed("log",2))
        check=function() return valid() and allowed("log",2) end
        return true
    end
    Survival.WatchLit=function() return lit end
    Survival.LightSupply=function() return left end
    Survival.NightWindow=function() return 60,135 end
    assert(not Survival.RaidReserve(h,plan,no))
    assert(Survival.RaidReserve(h,plan,yes) and check() and paid==1)
    reserved=4
    assert(not check(),"do not take newly reserved stock")
    reserved=0
    lit=true
    assert(not check() and not Survival.RaidReserve(h,plan,yes))
    lit,left=false,135
    assert(not Survival.RaidReserve(h,plan,yes))
    left=0
    carried={cutgrass=5,log=2,twigs=2}
    assert(not Survival.RaidReserve(h,plan,yes),"no repeated withdrawal or automatic torch")
    a.components.inventory,h.fetch,RoundBiasedUp,GetValidRecipe=inv,pull,price,get
    Survival.WatchLit,Survival.LightSupply,Survival.NightWindow=watch,supply,window
    recipe.ingredients,h.counts,h.reserved=nil,nil,nil
end

-- A visible incoming boss that is too far for the local duel needs a
-- verified approach. Never route a pursuing giant through the home.
local Raid=require("wicker_raid")
local home
local function point(x,z)
    return {x=x,z=z,DistSq=function(self,p) return (self.x-p.x)^2+(self.z-p.z)^2 end,
        Dist=function(self,p) return math.sqrt(self:DistSq(p)) end}
end
function Vector3(x,y,z) return point(x,z) end
home=point(0,0)
do
    local state=TheWorld.state
    local here,loc,scan,gear=a.GetPosition,a.components.locomotor,h.scan,package.loaded.wicker_village_gear
    local wear,window,glow=dark.WornLightSeconds,Survival.NightWindow,Response.Glow
    local damage,scale=TUNING.DEERCLOPS_DAMAGE,TUNING.DEERCLOPS_DAMAGE_PLAYER_PERCENT
    local night,remaining,check=state.isnight,27
    plan.home=home
    state.isnight=true
    a.GetPosition=function() return home end
    a.components.locomotor={GetRunSpeed=function() return 6 end}
    h.scan=yes
    TUNING.DEERCLOPS_DAMAGE,TUNING.DEERCLOPS_DAMAGE_PLAYER_PERCENT=75,1
    dark.WornLightSeconds=function() return remaining end
    Survival.NightWindow=function() return 0,40 end
    Response.Glow=function() return nil end
    package.loaded.wicker_village_gear={RaidStock=function(_,valid) check=valid; return valid() end}
    assert(Response.Prepare(h,plan) and check())
    plan.leaveBy=(state.cycles+state.time)*TUNING.TOTAL_DAY_TIME
    assert(not check() and not Response.Prepare(h,plan),"do not drop or withdraw after the last departure")
    plan.leaveBy=nil
    remaining=11
    assert(not check() and not Response.Prepare(h,plan),"leave before shopping consumes the walk and build window")
    Survival.NightWindow=function() return 0,10 end
    assert(Response.Prepare(h,plan),"fuel through dawn needs no early cutoff")
    plan.home,state.isnight=nil,night
    a.GetPosition,a.components.locomotor,h.scan,package.loaded.wicker_village_gear=here,loc,scan,gear
    dark.WornLightSeconds,Survival.NightWindow,Response.Glow=wear,window,glow
    TUNING.DEERCLOPS_DAMAGE,TUNING.DEERCLOPS_DAMAGE_PLAYER_PERCENT=damage,scale
end
local from,to=point(80,0),point(32,0)
local boss=enemy("deerclops")
boss.GetPosition=function() return point(60,50) end
boss.components.combat.target=nil
local retreat={boss=boss,center=home,home=home,choice="solo"}
assert(not Raid.AllowsApproach(retreat,from,to))
a.components.builder.IsBuildBuffered=no
a.components.temperature={GetCurrent=function() return 10 end,rate=-.2}
assert(Response.Recover(a,retreat,true))
retreat.recoverHeat=Response.Recover(a,retreat,true)
assert(Raid.AllowsApproach(retreat,from,to))
boss.components.combat.target={HasTag=function(_,tag) return tag=="structure" end}
assert(Response.Recover(a,retreat,true) and Raid.AllowsApproach(retreat,from,to))
boss.components.combat.target=a
assert(not Raid.AllowsApproach(retreat,from,to) and not Response.Recover(a,retreat,true))
-- Walk inside the local combat radius, then yield to the duel. Never
-- start a dark approach or continue after a new player order.
local vec={}
local function at(x) return setmetatable(point(x,0),vec) end
vec.__sub=function(u,v) return at(u.x-v.x) end
vec.__add=function(u,v) return at(u.x+v.x) end
vec.__mul=function(u,n) return at(u.x*n) end
vec.__index={GetNormalized=function(u) return at(u.x/math.abs(u.x)) end,
    GetNormalizedAndLength=function(u) return u:GetNormalized(),math.abs(u.x) end}
a.GetPosition=function() return at(40) end
a.GetPhysicsRadius=function() return .5 end
a.IsNear=no
boss.GetPosition=function() return at(90) end
boss.GetPhysicsRadius=function() return 2 end
boss.components.combat.target=nil
plan.warning,plan.home,plan.boss=false,home,boss
observe()
h.eachStock=h.eachStock or no
package.loaded.wicker_field_safety={SafeLeg=yes,InterceptLeg=yes}
TUNING.UNARMED_DAMAGE=10
local sword={components={weapon={damage=68}}}
local kit={Items=function() return {sword} end,BossWeapon=yes,HuntWeapon=yes,
    CanSpend=yes,WearLeft=function() return 100 end,
    Weapon=function(_,_,items) return items[1] and {weapon=items[1]} end}
package.loaded.wicker_combat_gear=kit
package.loaded.wicker_combat_targets={AtFloor=no}
package.loaded.wicker_dark={CanReachWithLight=no}
-- Fit for the fight: whole, armored, and no winter to freeze in.
EQUIPSLOTS=EQUIPSLOTS or {HANDS="hands",BODY="body",HEAD="head"}
a.components.health=a.components.health or {}
a.components.health.GetPercent=a.components.health.GetPercent or function() return 1 end
a.components.inventory=a.components.inventory or {}
do
    local get=a.components.inventory.GetEquippedItem
    a.components.inventory.GetEquippedItem=function(self,slot)
        return slot==EQUIPSLOTS.BODY and {components={armor={}}} or get and get(self,slot) or nil
    end
end
function BufferedAction(_,_,_,_,pt) return {point=pt} end
assert(not Response.Engage(h,plan))
package.loaded.wicker_dark.CanReachWithLight=yes
sword.components.tool={}
assert(not Response.Engage(h,plan),"a farm tool alone cannot justify advancing")
sword.components.tool=nil
sword.components.weapon.damage=10
assert(not Response.Engage(h,plan),"watering can with infinite wear is not a raid weapon")
sword.components.weapon.damage=68
-- A worn blade does not last the whole fight. By day half of it is enough to
-- begin; by night, or with less in it, she waits.
do
    local slots,hunt,left,night,hp=a.components.inventory.equipslots,kit.HuntWeapon,kit.WearLeft,TheWorld.state.isnight,boss.components.health.currenthealth
    local blows=30
    sword.components.equippable={}
    a.components.combat=a.components.combat or {}
    a.components.inventory.equipslots={hands=sword}
    kit.HuntWeapon=function(_,_,required) return not required end
    kit.WearLeft=function() return blows end
    boss.components.health.currenthealth=4000
    TheWorld.state.isnight=false
    assert(Response.Engage(h,plan),"2040 of 4000 by day")
    TheWorld.state.isnight=true
    assert(not Response.Engage(h,plan),"not by night")
    TheWorld.state.isnight=false
    blows=20
    assert(not Response.Engage(h,plan),"a third is too little")
    sword.components.equippable=nil
    a.components.inventory.equipslots,kit.HuntWeapon,kit.WearLeft,TheWorld.state.isnight=slots,hunt,left,night
    boss.components.health.currenthealth=hp
end
-- After a late takeover go to an available weapon, not an empty
-- waypoint at the edge. Recheck when the giant starts chasing her.
do
    local old=package.loaded.wicker_village_gear
    local stored={components={weapon={damage=51},inventoryitem={owner={GetPosition=function() return at(4) end}}}}
    local held=kit.Items
    kit.Items=function() return {} end
    local scan=h.scan
    h.scan=function(_,p) assert(p==home) end
    plan.center=home
    local guard
    package.loaded.wicker_village_gear={RaidStock=function(_,valid,score,onlyWeapon)
        -- Armed already, with blows to spare, there is nothing to fetch.
        if not valid() then return false end
        assert(onlyWeapon and score(h,stored))
        guard=valid
        return true
    end}
    h.eachStock=h.eachStock or no
    assert(Response.Prepare(h,plan) and guard and guard())
    boss.components.combat.target=a
    assert(not guard())
    boss.components.combat.target=nil
    kit.Items=held
    local here,pack,watch=a.GetPosition,Survival.PackFireKit,Survival.WatchLit
    local pending,eligible,covered
    a.GetPosition=function() return at(24) end
    Survival.WatchLit=function() return covered end
    Survival.PackFireKit=function(_,p,valid,allowed)
        assert(p==home and valid() and allowed(stored))
        pending,eligible=valid,allowed
        return true
    end
    assert(Response.Prepare(h,plan) and pending(),"an armed resident still needs light before leaving")
    boss.components.combat.target={HasTag=function(_,tag) return tag=="structure" end}
    assert(not pending() and not eligible(stored) and not Response.Prepare(h,plan),"drop supply on a siege")
    boss.components.combat.target=a
    assert(not pending() and not Response.Prepare(h,plan),"no storage while chased")
    boss.components.combat.target=nil
    local before=ACTIONS.HAMMER
    ACTIONS.HAMMER={id="HAMMER"}
    boss.bufferedaction={action=ACTIONS.HAMMER,target=stored}
    assert(not pending() and not eligible(stored),"a native hammer action also cancels gathering")
    boss.bufferedaction,ACTIONS.HAMMER=nil,before
    owner.moveOrder={}
    assert(not pending(),"a player order cancels the withdrawal")
    owner.moveOrder=nil
    covered=true
    assert(not Response.Prepare(h,plan),"do not restock a covered watch")
    covered=false
    a.GetPosition=here
    assert(not Response.Prepare(h,plan),"no storage recall after departure")
    Survival.PackFireKit,Survival.WatchLit=pack,watch
    h.scan=scan
    package.loaded.wicker_village_gear=old
end
do -- SV1 spring day 234: she walked up to a Deerclops busy with a beefalo.
    local world,slots=TheWorld,EQUIPSLOTS
    TheWorld={state={iswinter=true}}
    EQUIPSLOTS={BODY="body"}
    local health,heat,foe,armor=1,47,4000,true
    local suit={components={armor={},equippable={equipslot="body",IsRestricted=function() return false end}}}
    local her={components={health={GetPercent=function() return health end},temperature={GetCurrent=function() return heat end},
        inventory={GetEquippedItem=function() return armor and suit or nil end,FindItem=function() end}}}
    local giant={components={health={currenthealth=0}}}
    local function wins(damage,lit)
        giant.components.health.currenthealth=foe
        return (Response.Winnable(her,giant,{components={weapon={damage=damage}}},lit))
    end
    assert(not wins(34),"a spear takes six minutes and she has three")
    assert(wins(68),"a dark sword does it in three")
    heat=25
    assert(not wins(68),"but not from 25 degrees")
    assert(wins(68,true),"beside a lit fire the cold sets no limit")
    heat,foe=47,1200
    assert(wins(34),"nearly dead already, a spear will do")
    armor=false
    assert(not wins(68),"never without armor")
    armor,health=true,.4
    assert(not wins(68),"nor hurt")
    TheWorld,EQUIPSLOTS=world,slots
end
assert(Response.Engage(h,plan) and step.wickerStep=="APPROACH_RAIDER")
assert(step.validfn() and step.point:Dist(boss:GetPosition())<require("wicker_pursuit").range)
owner.playerOrder={}
assert(not step.validfn())
-- zg5kytrr: two seconds elapsed on the approach, just before impact.
owner.playerOrder=nil
local time=0
function GetTime() return time end
package.loaded.wicker_combat_targets=targets
a.components.locomotor={GetRunSpeed=function() return 6 end}
a.GetDistanceSqToInst=function() return 14*14 end
a.IsNear=yes
assert(Response.Engage(h,plan))
time=2.3
assert(targets.Assisted(boss),"approach consumed the entire strike authorization")
owner.moveOrder={}
assert(not targets.Assisted(boss))
owner.moveOrder=nil

-- A paid fire remains the rally point during warning, even if the next
-- escape leg would take her further from the base. The star may expire.
local function heater(name,x)
    local v=enemy(name)
    v.GetPosition=function() return at(x) end
    v.components.burnable={IsBurning=yes}
    v.components.fueled={currentfuel=75,maxfuel=100,IsEmpty=no}
    return v
end
local fire=heater("campfire",41)
local star=heater("stafflight",43)
star.components.timer={GetTimeLeft=function() return 40 end}
star.Light={IsEnabled=yes}
local q=owner._raidQuestions.deerclops
PLAYER_CAMERA_SEE_DISTANCE=0 -- keep this block at its own scale
plan.center=home
plan.warning=true
plan.boss=nil
local fringe=heater("campfire",29)
foes={fringe}
assert(Raid.LitSite(fringe) and not Response.Site(h,plan),"emergency heat alone does not secure the combat circle")
foes={heater("campfire",10),fire,star}
assert(Response.Site(h,plan)==star)
star.components.timer.GetTimeLeft=function() return 0 end
assert(Response.Site(h,plan)==fire)
plan.home=at(6)
assert(not Response.Site(h,plan),"a moved home invalidates an overlapping post")
plan.home=home
TheWorld.components.wicker_hearth={areas={{x=50,z=0,r=3}}}
assert(not Response.Site(h,plan),"the arena also clears extended storage")
TheWorld.components.wicker_hearth=nil
assert(Response.Site(h,plan)==fire)
-- A structure is the current target. Close even without a melee kit.
-- Only the native target change releases the leg back to the lit site.
do
    local oldPos,oldNear,oldItems=a.GetPosition,a.IsNear,kit.Items
    local map,nav,objects=TheWorld.Map,package.loaded.wicker_land_navigation,foes
    package.loaded.wicker_land_navigation={NearHole=function(_,p) return p.x<42 end}
    TheWorld.Map={CanDeployRecipeAtPoint=function(_,p) return p.x>=40 end}
    foes={{components={burnable={}}}}
    assert(not Survival.FireApproach(a,plan,at(20),at(46)),"reject an entire flammable corridor")
    foes={}
    local stop=Survival.FireApproach(a,plan,at(20),at(46))
    assert(stop.x>40 and stop.x<46,"skip obstructed ground, test the near side first")
    TheWorld.Map,package.loaded.wicker_land_navigation,foes=map,nav,objects
    local oldBoss,oldTarget=boss.GetPosition,boss.components.combat.target
    local previous=q.foe
    local before=package.loaded.wicker_combat_duel
    local where=at(40)
    a.GetPosition=function() return where end
    a.IsNear=function(_,v,r) return where:Dist(v:GetPosition())<=r end
    kit.Items=function() return {} end
    local guards,watched=0,0
    package.loaded.wicker_combat_duel={ClearLeg=yes,BreakOut=no,Cornered=no,Space=no,Watch=function() watched=watched+1 end,Guard=function()
        guards=guards+1
        return false
    end}
    a.components.health={currenthealth=30,maxhealth=125}
    TUNING.DEERCLOPS_AOE_RANGE=12
    TheWorld.state.isday=true
    plan.warning=false
    plan.boss=boss
    q.foe=boss
    boss.GetPosition=function() return at(22) end
    boss.components.combat.target={HasTag=function(_,k) return k=="structure" end}
    assert(Response.Draw(h,plan) and step.wickerStep=="DRAW_DEERCLOPS" and step.validfn())
    assert(guards==1,"watch for the first swing before contact")
    package.loaded.wicker_combat_response.NightBreak=yes
    assert(not Response.Draw(h,plan),"a healthy giant is left alone until morning")
    package.loaded.wicker_combat_response.NightBreak=no
    package.loaded.wicker_combat_response.BareBreak=yes
    assert(not Response.Draw(h,plan),"bare and two blows from death she does not go up to it")
    package.loaded.wicker_combat_response.BareBreak=no
    boss.components.combat.target={HasTag=function(_,tag) return tag=="wall" end}
    local oldLight=package.loaded.wicker_dark.CanReachWithLight
    package.loaded.wicker_dark.CanReachWithLight=no
    assert(Response.Draw(h,plan) and step.wickerStep=="DRAW_DEERCLOPS" and step.validfn(),"divert the attacker of a fence")
    package.loaded.wicker_dark.CanReachWithLight=oldLight
    -- By night, the torch lights the walk and the weapon waits for the blow.
    EQUIPSLOTS=EQUIPSLOTS or {HANDS="hands",BODY="body",HEAD="head"}
    do
        local d=package.loaded.wicker_dark
        local bag,moon,worn,fixed,bright,travel,day,leg=a.components.inventory,d.Moonlit,d.WornLightSeconds,d.FixedLightAt,d.BrightNightForecast,Survival.TravelLight,TheWorld.state.isday,package.loaded.wicker_field_safety.InterceptLeg
        local torch,former={components={lighter={},weapon={}}},step
        local pick={components={weapon={},equippable={equipslot=EQUIPSLOTS.HANDS,IsRestricted=no}}}
        a.components.inventory={GetEquippedItem=function() return torch end,FindItems=function(_,f) return f(pick) and {pick} or {} end}
        d.Moonlit,d.FixedLightAt,d.BrightNightForecast=no,no,yes
        d.WornLightSeconds=function(_,slot) return slot and 0 or 60 end
        local relit=0
        Survival.TravelLight=function() relit=relit+1 end
        package.loaded.wicker_field_safety.InterceptLeg=yes
        TheWorld.state.isday,TheWorld.state.isnight=false,true
        assert(Response.Draw(h,plan) and step.wickerStep=="DRAW_DEERCLOPS","walk first")
        d.FixedLightAt=yes
        assert(Response.Draw(h,plan) and step.wickerStep=="DRAW_DEERCLOPS","nor does the campfire at her side change that")
        d.FixedLightAt=no
        where=at(30)
        assert(Response.Draw(h,plan) and step.wickerStep=="DRAW_ARM","change hands within reach")
        relit=0
        Response.Draw(h,plan)
        assert(relit==0,"the torch stays down for the blow")
        local dim
        package.loaded.wicker_field_safety.InterceptLeg=function(_,_,_,night) dim=night;return true end
        d.BrightNightForecast,d.WornLightSeconds=no,function() return 0 end
        Response.Draw(h,plan)
        assert(dim==false,"nor are the last steps too dark once she is armed")
        a._wickerArming,step=nil,former
        where=at(40)
        TheWorld.state.isday,TheWorld.state.isnight=day,false
        a.components.inventory,d.Moonlit,d.WornLightSeconds,d.FixedLightAt,d.BrightNightForecast,Survival.TravelLight=bag,moon,worn,fixed,bright,travel
        package.loaded.wicker_field_safety.InterceptLeg=leg
    end
    -- The Bearger is given a moment to step clear of a building, not of its meal.
    do
        local Raid=package.loaded.wicker_raid or require("wicker_raid")
        local old=Raid.BuildingGap
        local kind,questions,leg,clock=plan.kind,TheWorld.components.wicker_survivor._raidQuestions,package.loaded.wicker_field_safety.InterceptLeg,GetTime
        questions.bearger=questions[kind]
        plan.kind="bearger"
        package.loaded.wicker_field_safety.InterceptLeg=yes
        local t=clock()+100
        GetTime=function() return t end
        local gap=3
        Raid.BuildingGap=function() return gap end
        where=at(40)
        assert(Response.Draw(h,plan) and step.point,"up to it first")
        where=at(32)
        local acted,_,_,signal=Response.Draw(h,plan)
        assert(acted==false and signal=="combat_cooldown","it idles beside a chest")
        boss.bufferedaction={}
        assert(Response.Draw(h,plan) and not step.point,"on its way to one it is struck")
        boss.bufferedaction,gap=nil,9
        assert(Response.Draw(h,plan) and not step.point,"clear of them it is struck")
        local original=a.components.combat
        a.components.combat={CalcAttackRangeSq=function() return 4^2 end}
        package.loaded.wicker_field_safety.InterceptLeg=function(_,_,to,_,foe)
            return foe==boss and to.x>=25
        end
        assert(Response.Draw(h,plan) and not step.point,"the near edge is reachable even if the centre is blocked")
        package.loaded.wicker_field_safety.InterceptLeg=function(_,_,to,_,foe)
            return foe==boss and to.z<0
        end
        assert(Response.Draw(h,plan) and step.point and step.point.z<0 and step.point:Dist(at(22))<4,
            "flank to the accessible side within striking range")
        a.components.combat=original
        package.loaded.wicker_field_safety.InterceptLeg=yes
        gap,t=3,t+9
        assert(Response.Draw(h,plan) and not step.point,"nor is it given for ever")
        Raid.BuildingGap,GetTime,plan.kind,questions.bearger=old,clock,kind,nil
        package.loaded.wicker_field_safety.InterceptLeg=leg
        where=at(40)
    end
    local animal={HasTag=no,components={health={IsDead=no}},IsValid=yes}
    boss.components.combat.target=animal
    assert(step.validfn() and Response.Draw(h,plan),"an animal in the yard does not end the siege")
    boss.components.combat.target=p
    assert(not step.validfn() and not Response.Draw(h,plan),"do not take a player's fight")
    boss.components.combat.target=animal
    boss.GetPosition=function() return at(95) end
    assert(not step.validfn() and not Response.Draw(h,plan),"do not chase a wildlife fight away from home")
    boss.GetPosition=function() return at(22) end
    where=at(29)
    boss.components.combat.target=a
    assert(not step.validfn(),"cancel the approach as soon as she is targeted")
    do
        local before=foes
        TheWorld.Map={CanDeployRecipeAtPoint=no}
        q.site,plan.site,q.rally,foes=fringe,fringe,at(29),{fringe}
        boss.GetPosition=function() return at(27) end
        assert(Response.Draw(h,plan) and step.wickerStep=="LEAD_DEERCLOPS" and step.point.x>where.x,
            "inside the fire glow with the pursuer still in the yard must not stall the lead")
        TheWorld.Map=map
        foes,q.site,plan.site=before,fire,fire
        boss.GetPosition=function() return at(22) end
    end
    assert(Response.Draw(h,plan) and step.wickerStep=="LEAD_DEERCLOPS" and step.point.x>where.x and step.validfn())
    package.loaded.wicker_combat_targets.AtFloor=yes
    assert(not Response.Draw(h,plan),"at the health floor the retreat owns the way out")
    package.loaded.wicker_combat_targets.AtFloor=no
    local oldProfiles=package.loaded.wicker_combat_profiles
    local recovering=true
    package.loaded.wicker_combat_profiles={Get=yes,Danger=yes,Recovering=function() return recovering end,
        ThreatRadius=function() return 10 end}
    boss.sg={}
    assert(Response.Draw(h,plan) and step.validfn(),"keep the same direction during the recovery frames")
    recovering=false
    assert(not step.validfn(),"interrupt for a real incoming strike")
    boss.sg=nil
    package.loaded.wicker_combat_profiles=oldProfiles
    owner.standby=true
    assert(not step.validfn() and not Response.Draw(h,plan))
    owner.standby=nil
    boss.components.combat.target=p
    assert(not step.validfn() and not Response.Draw(h,plan))
    boss.components.combat.target=a
    do
        where=at(55)
        boss.GetPosition=function() return at(45) end
        q.rally=nil
        assert(Response.Draw(h,plan) and step.wickerStep=="LEAD_DEERCLOPS" and step.point.z~=0,
            "rejoin the lit post on a flank after a dodge")
        assert(step.validfn() and Raid.SegmentGap(where,step.point,boss:GetPosition())>=Raid.SiteRange())
        boss.components.combat.target=p
        assert(not step.validfn())
        boss.components.combat.target=a
        local field=package.loaded.wicker_field_safety
        field.InterceptLeg=function(_,_,to) return to.z<0 end
        assert(Response.Draw(h,plan) and step.point.z<0)
        field.InterceptLeg=no
        assert(not Response.Draw(h,plan),"no open flank")
        field.InterceptLeg=yes
        local oldFoes,held=foes,q.holding
        foes,q.site,plan.site={},nil,nil
        assert(Response.Draw(h,plan) and step.point.z~=0 and step.validfn(),
            "the safe rally still guides a flank after losing the fire")
        assert(not Response.Holding(a,boss),"no equipment waiver at an unlit rally")
        q.site,plan.site,foes,q.holding=fire,fire,oldFoes,held
    end
    where=at(41)
    boss.GetPosition=function() return at(38) end
    assert(Response.Draw(h,plan) and target==boss,"the duel owns the post")
    local stage=Survival.StageFire
    local saved,watch=q.site,q.holding
    local previousFoes=foes
    q.site,q.holding,foes=nil,nil,{}
    local builds=0
    Survival.StageFire=function(_,_,localOnly) assert(localOnly); builds=builds+1;return true end
    where=at(49)
    boss.GetPosition=function() return at(42) end
    boss.components.combat.GetCooldown=function() return 2 end
    assert(Response.Draw(h,plan) and builds==1,"use the safe recovery window to place the fire")
    boss.components.combat.GetCooldown=function() return .1 end
    Response.Draw(h,plan)
    assert(builds==1,"do not build during the next windup")
    where=at(50)
    boss.GetPosition=function() return at(45) end
    local moved,_,_,signal=Response.Draw(h,plan)
    assert(not moved and signal=="combat_cooldown" or moved and step.wickerStep=="LEAD_DEERCLOPS"
        and Raid.SegmentGap(where,step.point,boss:GetPosition())>=where:Dist(boss:GetPosition()),
        "a dodge past the post must not trigger a return through the giant")
    do
        -- Out of moves within its reach, she fights instead of waiting there.
        local engage,seen=Response.Engage,0
        local swinging=false
        local kept=package.loaded.wicker_combat_profiles
        package.loaded.wicker_combat_profiles={Get=yes,Danger=function() return swinging end,Recovering=no,
            ThreatRadius=function() return 10 end}
        boss.sg={}
        Response.Engage=function() seen=seen+1;return true end
        local far=at(50)
        where,q.rally=far,far
        boss.GetPosition=function() return at(53) end
        local acted=Response.Draw(h,plan)
        assert(acted and seen==1,"no idle wait at 3 from the giant")
        Response.Engage=function() seen=seen+1;return false,"no weapon" end
        local _,why=Response.Draw(h,plan)
        assert(seen==2 and why~="no weapon","a declined fight falls back to the lead")
        -- No fire and nothing to build one: by day she fights where she stands.
        local builder=a.components.builder
        local has,buffered=builder.HasIngredients,builder.IsBuildBuffered
        builder.HasIngredients,builder.IsBuildBuffered=no,no
        where=at(70)
        boss.GetPosition=function() return at(73) end
        local count=0
        Response.Engage=function() count=count+1;return true end
        assert(Response.Draw(h,plan) and count==1,"do not tour the burnt-out post")
        do
            local temp,body=a.components.temperature,40
            a.components.temperature={GetCurrent=function() return body end}
            builder.HasIngredients=yes
            Response.Draw(h,plan)
            assert(count==2,"warm and in daylight she fights where they met")
            body=18
            Response.Draw(h,plan)
            assert(count==2,"cold, she takes it to the fire")
            builder.HasIngredients,a.components.temperature,count=no,temp,1
        end
        TheWorld.state.isday=false
        package.loaded.wicker_dark.BrightNightForecast=yes
        Response.Draw(h,plan)
        package.loaded.wicker_dark.BrightNightForecast=nil
        assert(count==1,"not in the dark")
        local dark=count
        step=nil
        builder.HasIngredients=yes
        TheWorld.state.isday=true
        boss.GetPosition=function() return at(81.5) end
        Response.Draw(h,plan)
        assert(count==dark and step and step.wickerStep=="LEAD_DEERCLOPS","materials in the pack still go to the post first")
        builder.HasIngredients,builder.IsBuildBuffered=has,buffered
        Response.Engage=engage
        local assist=package.loaded.wicker_combat_assist
        package.loaded.wicker_combat_assist={Defend=no}
        assert(not Response.Engage(h,plan) and watched==1,"a declined fight keeps watching for the next swing")
        package.loaded.wicker_combat_assist=assist
        boss.sg=nil
        package.loaded.wicker_combat_profiles=kept
    end
    boss.components.combat.GetCooldown=nil
    q.site,q.holding,foes,plan.site=saved,watch,previousFoes,saved
    Survival.StageFire=stage
    assert(guards>=2 and Response.Holding(a,boss),"keep reflexes through the handoff")
    owner.standby=true
    assert(not Response.Holding(a,boss))
    owner.standby=nil
    q.holding=nil
    boss.GetPosition,boss.components.combat.target=oldBoss,oldTarget
    a.GetPosition,a.IsNear,kit.Items=oldPos,oldNear,oldItems
    package.loaded.wicker_combat_duel=before
    plan.warning,plan.boss=true,nil
    q.foe,q.rally=previous,nil
    TheWorld.state.isday=nil
end
PLAYER_CAMERA_SEE_DISTANCE=40
assert(Raid.AllowsApproach(plan,at(46),at(41)))
assert(not Raid.AllowsApproach(plan,at(46),at(23)))
fire.components.burnable.IsBurning=no
assert(not Response.Site(h,plan))
assert(not Raid.AllowsApproach(plan,at(46),at(41)))
-- ccte5v7n: a depleted miner hat cannot take the responder past the
-- last house light. A carried berry counts only after the spell starts.
local berry=enemy("wormlight")
a.IsInLight=yes
a.components.sanity={current=100,GetMaxWithPenalty=function() return 200 end}
a.components.eater={CanEat=yes}
TUNING.SANITY_BECOME_SANE_THRESH=.15
berry.components.edible={GetSanity=function() return -10 end}
h.reserved=function() return 0 end
h.held=function(_,name) if name=="wormlight" then return berry end end
h.inventoryAction=function(_,item,action,valid,label)
    assert(item==berry and action==ACTIONS.EAT and valid() and label=="RAID_GLOW")
    return true
end
ACTIONS.EAT={}
local dark=package.loaded.wicker_dark
dark.BrightNightForecast=no
local equipped=package.loaded.wicker_equipped_light
package.loaded.wicker_equipped_light=nil
local real=require("wicker_equipped_light")
package.loaded.wicker_equipped_light={Active=no,Glow=real.Glow}
TheWorld.state.isnight=true
assert(not Response.Glow(a) and Response.Illuminate(h,plan))
a.wormlight={IsValid=yes,components={spell={active=true,lifetime=0,duration=240}}}
assert(not Response.Glow(a) and not Response.Illuminate(h,plan),"ambient light alone is not portable")
a.wormlight.fx={IsValid=yes,IsAsleep=no,entity={GetParent=function() return a end},
    Light={IsEnabled=yes,GetRadius=function() return 3 end}}
assert(Response.Glow(a)==240 and not Response.Illuminate(h,plan))
a.IsInLight=no
assert(not Response.Glow(a))
a.IsInLight=yes
a.wormlight=nil
h.reserved=function() return 1 end
assert(not Response.Illuminate(h,plan))
package.loaded.wicker_equipped_light=equipped
-- At 40.00046 on reload the giant is still visible. Keep it running
-- only through resident restoration, then give ownership to presence.
local init={}
Raid.RegisterWarnings(function(name,fn) init[name]=fn end)
TheWorld.ismastersim=true
local awake,scheduled
boss.entity={SetCanSleep=function(_,value) awake=not value end}
boss.DoTaskInTime=function(_,delay,fn) scheduled=fn end
boss.GetPosition=function() return at(80.00046) end
owner.record={x=40,z=0}
owner.actor=nil
init.deerclops(boss)
scheduled(boss)
assert(awake and not a._wickerNearby)
owner.actor,owner.record=a,nil
scheduled(boss)
assert(awake and a._wickerNearby[boss])
owner.actor,owner.record=nil,{x=0,z=0}
init.deerclops(boss)
scheduled(boss)
assert(not awake)
-- Finish the actual fight before putting away a sanity-draining weapon.
owner.actor=a
plan.warning=false
plan.boss=boss
observe()
local blade=enemy("nightsword")
blade.components.weapon={}
blade.components.equippable={ShouldPreventUnequipping=no}
EQUIPSLOTS={HANDS="hands",BODY="body",HEAD="head"}
a.components.inventory={GetEquippedItem=function() return blade end,CanAcceptCount=function() return 1 end}
a.components.combat={}
local prior=package.loaded.wicker_sanity
package.loaded.wicker_sanity={WornRate=function() return -.2 end}
ACTIONS.UNEQUIP={}
local check
h.inventoryAction=function(_,i,act,valid)
    assert(i==blade and act==ACTIONS.UNEQUIP and valid())
    check=valid
    return true
end
assert(not Response.AfterFight(h,plan))
plan.boss=nil
plan.deadline=500
observe()
assert(not Response.AfterFight(h,plan),"lost sight is not a kill")
boss.components.health.IsDead=yes
assert(Response.AfterFight(h,plan))
-- The actor can still have the killed enemy as its combat target.
a.components.combat.target=boss
assert(check())
a.components.combat.target=dog
assert(not check())
a.components.combat.target=nil
owner.moveOrder={}
assert(not check())
owner.moveOrder=nil
assert(Response.PackWeapon(h,yes))
wave=true
assert(not check())
-- Solo shelter can have a quiet interval after actual contact. Check
-- the order and the inbound pack again when the action executes.
owner._raidQuestions.hound={actor=a,id=shelter.event,choice="solo"}
foes={}
assert(Response.PackWeapon(h,yes,shelter))
foes={dog}
dog.components.combat.target=a
assert(not check())
foes={}
owner.moveOrder={}
assert(not check())
owner.moveOrder=nil
owner._raidQuestions.hound=nil
wave=false
a.components.inventory.GetEquippedItem=no
h.reserved=function() return 0 end
local priorMeals=package.loaded.wicker_meals
package.loaded.wicker_meals={SanityFood=yes,ForPlayer=no,IsReady=no,PromisedToFridge=no}
local snack=enemy("meat_dried")
snack.components.edible={GetSanity=function() return 15 end}
a.components.sanity.GetPercentWithPenalty=function() return .4 end
q=owner._raidQuestions.deerclops
q.snack=snack.prefab
h.held=function() return snack end
h.inventoryAction=function(_,i,action,valid)
    assert(i==snack and action==ACTIONS.EAT and valid())
    check=valid
    return true
end
assert(Response.AfterFight(h,plan))
h.reserved=function() return 1 end
assert(not check())
package.loaded.wicker_meals=priorMeals
package.loaded.wicker_sanity=prior
-- Only the selected raid enemy is exempt from the route hazard check.
package.loaded.wicker_field_safety=nil
package.loaded.wicker_brightshade={Near=no,Frozen=no}
package.loaded.wicker_land_navigation={Leg=yes,NearHole=no}
package.loaded.wicker_keepout={Contains=no}
local field=require("wicker_field_safety")
TheWorld.Map={IsAboveGroundAtPoint=yes}
a.components.combat={IsAlly=no}
vec.__index.Get=function(v) return v.x,0,v.z end
TheSim.GetLightAtPoint=function() return 0 end
boss.components.health.IsDead=no
foes={boss}
assert(not field.SafeLeg(a,at(40),at(30),false))
assert(field.InterceptLeg(a,at(40),at(30),false,boss))
assert(not field.InterceptLeg(a,at(40),at(30),true,boss))
foes={boss,dog}
assert(not field.InterceptLeg(a,at(40),at(30),false,boss))
print("raid_response OK")
