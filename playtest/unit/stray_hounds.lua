-- Lua 5.1. Hounds left from old waves are cleared off the trees by day, in
-- small knots, only when wood is short; never beside a fire hound.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local native=assert(os.getenv("DST_SCRIPTS"),"set DST_SCRIPTS")
dofile(native.."/class.lua");package.loaded.class=true
dofile(native.."/vector3.lua")
TUNING={HOUND_HEALTH=150,SPIDER_HEALTH=100,SPIDER_DAMAGE=20}
EQUIPSLOTS={BODY="body",HEAD="head",HANDS="hands"}
local warning,armed,windowOpen=false,true,true
local offshore
package.loaded.wicker_land_navigation={Leg=function(actor,p,q,walls)
    assert(walls and p:Dist(actor:GetPosition())==0)
    return q~=offshore
end}
package.loaded.wicker_field_trip={HoundWarning=function() return warning end}
package.loaded["robot/homeostasis"]={Hunger={URGENT=.2}}
package.loaded.wicker_light_budget={NightWindow=function() return 300 end}
package.loaded.wicker_food_policy={HungerSeconds=function() return windowOpen and 900 or 1 end}
package.loaded.wicker_climate={Trip=function() end}
package.loaded.wicker_combat_gear={PreparationWeapon=function() return armed and 34 end,WearLeft=function() return 100 end,PreparationArmor=function() return true end}
package.loaded.wicker_knowledge={Plan=function() return true end}
TheWorld={state={isday=true},components={},HasTag=function() return false end}
local all={}
package.loaded.wicker_home_range={StorageRadius=28}
TheSim={FindEntities=function(_,x,_,z,r,must,_,any)
    local out={}
    for _,v in ipairs(all) do local hit=must and v.tag==must[1]
        for _,t in ipairs(any or {}) do hit=hit or v.tag==t end
        if hit and v.pos:DistSq(Vector3(x,0,z))<=r*r then out[#out+1]=v end end
    return out
end}
local function hound(name,x,z)
    local v={prefab=name,tag="hound",pos=Vector3(x,0,z),components={health={IsDead=function() return false end},combat={}}}
    v.IsValid=function() return true end;v.GetPosition=function() return v.pos end
    all[#all+1]=v;return v
end
local function trees(x,z,n) for i=1,n do all[#all+1]={tag="tree",pos=Vector3(x+i,0,z)} end end
local pct=.95
local spear={components={equippable={},inventoryitem={}}}
local suit={components={equippable={equipslot="body"},inventoryitem={},armor={absorb_percent=.8,GetPercent=function() return 1 end}}}
local actor={HasTag=function() return false end,GetPosition=function() return Vector3(0,0,0) end,components={
    health={maxhealth=125,GetPercentWithPenalty=function() return pct end},hunger={GetPercent=function() return .8 end},
    locomotor={GetRunSpeed=function() return 6 end},inventory={equipslots={spear,suit},CanAcceptCount=function() return 1 end}}}
local h={actor=actor,woodShort=true,available=function() return true end,eachStock=function() end}
local H=require("wicker_spider_hunt")
local s={home=Vector3(0,0,0)}
local function why() end
local lone=hound("hound",40,0);trees(40,0,5)
local plan=H.Stray(h,s,why)
assert(plan and plan.kind=="stray" and plan.entity==lone and plan.count==1)
h.woodShort=false;assert(not H.Stray(h,s,why),"wood enough");h.woodShort=true
pct=.8;assert(not H.Stray(h,s,why),"whole first");pct=.95
warning=true;assert(not H.Stray(h,s,why));warning=false
s.raid={};assert(not H.Stray(h,s,why));s.raid=nil
TheWorld.state.isday=false;assert(not H.Stray(h,s,why));TheWorld.state.isday=true
TheWorld.state.israining=true;assert(not H.Stray(h,s,why),"dry weather");TheWorld.state.israining=nil
armed=false;assert(H.Stray(h,s,why).kind=="craft","a weapon first");armed=true
local fire=hound("firehound",50,0);assert(not H.Stray(h,s,why),"not beside a fire hound");fire.tag=nil
for i=1,5 do hound("hound",45,i) end
assert(not H.Stray(h,s,why),"six at once are too many")
local far=hound("hound",-60,0);assert(not H.Stray(h,s,why),"no trees there")
trees(-60,0,4);assert(H.Stray(h,s,why).entity==far)
-- Four or more round the yard are thinned out with wood in plenty and no trees by.
all={};h.woodShort=false;h.strayCrowd=nil
local lone4={hound("hound",50,0),hound("icehound",-50,0),hound("hound",0,50)}
assert(not H.Stray(h,s,why),"three are left alone")
hound("firehound",0,-50);h.strayCrowd=nil
local thin=H.Stray(h,s,why);assert(thin and thin.count==1 and thin.reason:find("thin out"),"four are thinned out")
all={};h.strayCrowd=nil
for _,q in ipairs({{33,0},{-33,0},{0,33},{0,-33}}) do hound("firehound",q[1],q[2]) end
assert(not H.Stray(h,s,why),"no fire hound struck down beside the buildings")
-- SV1 plant-demon day 210: between two blows the wait came back as a table, and
-- the server went down on it. Text, seconds and signal, as every worker returns.
do
    all={};h.woodShort=true;h.strayCrowd=nil
    local one=hound("hound",40,0);trees(40,0,5)
    local go=H.Stray(h,s,why);assert(go and go.kind=="stray" and go.entity==one)
    local guard
    package.loaded.wicker_combat_targets={Assist=function(_,_,_,fn) guard=fn end}
    package.loaded.wicker_combat={Work=function() return false,"waiting to open the fight",.5,"combat_cooldown" end}
    go.stray=true -- as Hunt.Plan marks it
    GetTime=function() return 0 end
    local acted,text,delay,signal=H.Work(h,s,go)
    assert(acted==false and text=="waiting to open the fight" and delay==.5 and signal=="combat_cooldown")
    assert(guard())
    offshore=one.pos
    assert(not H.Stray(h,s,why),"do not clear a stray across a boat gap")
    assert(not guard() and not H.Work(h,s,go),"a walking target can leave the bank after selection")
    local other=hound("hound",-48,0);trees(-48,0,5)
    assert(H.Stray(h,s,why).entity==other,"a nearer unreachable hound cannot hide a land target")
end
print("PASS stray hounds: need, health, hour, pack size, fire hounds, trees")
