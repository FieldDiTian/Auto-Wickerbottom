-- SV1: near home a small hostile creature beside her is killed in passing.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local mt={}
local function vec(x,z) return setmetatable({x=x,y=0,z=z,Dist=function(a,b) return math.sqrt((a.x-b.x)^2+(a.z-b.z)^2) end},mt) end
mt.__sub=function(a,b) return vec(a.x-b.x,a.z-b.z) end
mt.__add=function(a,b) return vec(a.x+b.x,a.z+b.z) end
mt.__mul=function(a,k) return vec(a.x*k,a.z*k) end
local now=0
function GetTime() return now end
EQUIPSLOTS={BODY="body",HEAD="head",HANDS="hands"}
TUNING={SPIDER_DAMAGE=20,SPIDER_WARRIOR_DAMAGE=20,FROG_DAMAGE=10,LUNARFROG_DAMAGE=10,HOUND_DAMAGE=20,BEE_DAMAGE=10,SPIDER_HEALTH=100,SPIDER_WARRIOR_HEALTH=400}
TheWorld={state={isday=true},HasTag=function() return false end}
local gear={{components={weapon={damage=34}}},{components={armor={absorb_percent=.8},equippable={equipslot="body"}}}}
package.loaded.wicker_combat_gear={Items=function() return gear end}
package.loaded.wicker_pond_threat={RainFrog=function(v) return v.rain end}
local warned=false
package.loaded.wicker_field_trip={HoundWarning=function() return warned end}
package.loaded.wicker_land_navigation={Leg=function() return true end}
local assist,acts
package.loaded.wicker_combat_targets={Assist=function(v,_,mode,valid) assist={v=v,mode=mode,valid=valid} end}
package.loaded.wicker_combat={Work=function() return acts end}
local all={}
local function make(prefab,x,hp,tags,extra)
    local v={prefab=prefab,GetPhysicsRadius=function() return .5 end,at=vec(x,0),tags=tags,IsValid=function() return true end,GetPosition=function(s) return s.at end,
        components={health={currenthealth=hp,IsDead=function(s) return s.currenthealth<=0 end},combat={}}}
    for k,e in pairs(extra or {}) do v[k]=e end
    all[#all+1]=v
    return v
end
TheSim={FindEntities=function(_,x,_,z,r,must)
    local list={}
    for _,v in ipairs(all) do
        local ok=v.at:Dist(vec(x,z))<=r
        for _,t in ipairs(must) do if t~="_combat" and not v.tags[t] then ok=false end end
        if ok then list[#list+1]=v end
    end
    return list
end}
local hp=1
local actor={components={health={maxhealth=125,GetPercentWithPenalty=function() return hp end},combat={CanTarget=function() return true end}},
    GetPosition=function() return vec(5,0) end}
local h={actor=actor}
local home=vec(0,0)
local Pest=require("wicker_pest")
local function fresh() all={} h.pest,h.pestSkip,h.pestWatch=nil,nil,nil end
local spider=make("spider",10,100,{spider=true})
assert(Pest.Near(h,home)==spider)
acts=true
assert(Pest.Work(h,spider)==true and assist.v==spider and assist.mode=="generic" and assist.valid())
spider.components.combat.target=actor assert(Pest.Near(h,home)==spider,"locked on her: hers to kill")
spider.components.combat.target={} assert(not Pest.Near(h,home),"somebody else's quarry")
fresh() make("spider",25,100,{spider=true}) assert(not Pest.Near(h,home),"not beside her work")
fresh()
ACTIONS={GOHOME={}}
local den=make("spiderden",0,250,{spiderden=true})
local fence=make("fence",15,1,{wall=true})
local returning=make("spider",30,100,{spider=true},{
    GUID=42,GetPhysicsRadius=function() return .5 end,
    GetBufferedAction=function() return {action=ACTIONS.GOHOME,target=den} end})
returning.components.combat.CanTarget=function(_,wall) return wall==fence end
local near=make("spider",9,100,{spider=true})
assert(Pest.Near(h,home)==returning and h.pest.wall==15,"cover the fence first")
assert(Pest.Near(h,home)==returning,"keep approaching while it is on course")
fence.at.z=4
assert(Pest.Near(h,home)==near,"no extended chase after the path clears")
h.pest,h.pestSkip,h.pestWatch=nil,nil,nil
fence.at.z=0
returning.bedazzled=true
assert(Pest.Near(h,home)==near,"decorated spiders do not attack walls")
returning.bedazzled=nil
returning.components.follower={GetLeader=function() return actor end}
h.pest,h.pestSkip,h.pestWatch=nil,nil,nil
assert(Pest.Near(h,home)==near,"do not intercept a follower")
do
    local left,edge,issued=30,10
    local function reset() h.pest,h.pestSkip,h.pestWatch=nil,nil,nil end
    local oldDark,oldField=package.loaded.wicker_dark,package.loaded.wicker_field_safety
    TheWorld.state.isday,TheWorld.state.isnight=false,true
    TheWorld.net={components={clock={GetTimeUntilPhase=function(_,phase) assert(phase=="day"); return left end}}}
    package.loaded.wicker_dark={CoveredLeg=function(_,from,to,seconds) return seconds==left and to.x<=edge end}
    package.loaded.wicker_field_safety={SafeLeg=function() return true end}
    local old=returning.GetBufferedAction
    returning.GetBufferedAction,returning.components.follower=nil,nil
    returning.components.homeseeker={home=den}
    den.components.childspawner={}
    reset()
    assert(not Pest.Near(h,home),"no general night patrol")
    left=6
    returning.summoned=true
    assert(not Pest.Near(h,home),"summoned spiders will not go home")
    returning.summoned=nil
    reset()
    den.components.freezable={IsFrozen=function() return true end}
    assert(not Pest.Near(h,home),"no forecast for an unavailable den")
    den.components.freezable=nil
    reset()
    assert(Pest.Near(h,home)==returning and h.pest.dawn,"a den route crosses this fence")
    local previous=assist
    ACTIONS.WALKTO={}
    BufferedAction=function(_,_,kind,_,p) assert(kind==ACTIONS.WALKTO);return {point=p} end
    h.submit=function(walk) issued=walk end
    assert(Pest.Work(h,returning) and issued.point.x>5 and issued.point.x<=edge and issued.validfn())
    assert(assist==previous,"never initiate combat on a forecast")
    edge=4
    assert(not issued.validfn() and not Pest.Near(h,home),"release the guard if the light fails")
    edge=10
    reset()
    assert(Pest.Near(h,home)==returning)
    TheWorld.state.isday,TheWorld.state.isnight=true,false
    returning.GetBufferedAction=old
    assert(Pest.Near(h,home)==returning and not h.pest.dawn and Pest.Work(h,returning),"recheck the live return immediately at dawn")
    TheWorld.net,h.submit=nil,nil
    package.loaded.wicker_dark,package.loaded.wicker_field_safety=oldDark,oldField
end
do
    fresh()
    local oldDark,oldVec=package.loaded.wicker_dark,Vector3
    local covered,heading,running=true,180,true
    Vector3=function(x,y,z) return vec(x,z) end
    TheWorld.state.isday,TheWorld.state.isnight=false,true
    TheWorld.net={components={clock={GetTimeUntilPhase=function() return 30 end}}}
    package.loaded.wicker_dark={CoveredLeg=function(_,_,_,_,slot)
        assert(slot==EQUIPSLOTS.HANDS)
        return covered
    end,StrikeAccess=function() return true end}
    local wall=make("fence",10,1,{wall=true})
    local stray=make("spider",18,100,{spider=true},{GUID=54,
        sg={HasStateTag=function(_,tag) return running and tag=="moving" end},
        Transform={GetRotation=function() return heading end}})
    stray.components.locomotor={walkspeed=3}
    stray.components.combat.CanTarget=function(_,target) return target==wall end
    assert(Pest.Near(h,home)==stray and not h.pest.dawn and Pest.Work(h,stray))
    heading=0
    assert(not assist.valid() and not Pest.Near(h,home),"do not follow a turn away from the wall")
    heading,covered,h.pestWatch=180,false,nil
    assert(not Pest.Near(h,home),"hand light cannot prove the blade approach")
    covered,running,h.pestWatch=true,false,nil
    assert(not Pest.Near(h,home),"facing the wall while idle does not start a fight")
    running,h.pestWatch=true,nil
    stray.bedazzled=true
    assert(not Pest.Near(h,home),"decorated spiders will not hit walls")
    TheWorld.net,TheWorld.state.isday,TheWorld.state.isnight=nil,true,false
    package.loaded.wicker_dark,Vector3=oldDark,oldVec
end
fresh()
do
    local first=make("spider",8,100,{spider=true})
    local helper=make("spider",33,100,{spider=true},{GUID=52,GetPhysicsRadius=function() return .5 end})
    local wall=make("fence",22,1,{wall=true})
    helper.components.combat.CanTarget=function(_,t) return t==wall end
    assert(not Pest.Near(h,home),"a hit would draw an idle spider 25 away through a home fence")
    helper.components.combat.target={}
    assert(Pest.Near(h,home)==first,"a spider with its own target cannot be recruited")
    helper.components.combat.target=nil
    assert(not Pest.Work(h,first),"recheck recruits immediately before striking")
    h.pest,h.pestSkip,h.pestWatch=nil,nil,nil
    helper.components.combat.target=actor
    assert(Pest.Near(h,home)==helper and h.pest.wall==11,"an actual pursuer can threaten the wall without a GOHOME action")
end
fresh() for i=1,6 do make("spider",9+i*.2,100,{spider=true}) end assert(not Pest.Near(h,home),"too many")
fresh() make("spider",9,100,{spider=true}) make("spiderden",12,1000,{spiderden=true},{data={stage=3}})
gear[1].components.weapon.damage=34 local n=Pest.Knot(h,all[1]) assert(not n or n==4,"the web's own spiders are counted")
fresh() make("frog",9,100,{frog=true}) assert(Pest.Near(h,home))
fresh() make("frog",9,100,{frog=true},{rain=true}) assert(not Pest.Near(h,home),"never a frog rain")
fresh() make("hound",9,150,{hound=true}) assert(Pest.Near(h,home))
make("firehound",12,100,{hound=true}) h.pest=nil assert(not Pest.Near(h,home),"a fire hound would burn")
fresh() make("killerbee",9,100,{killer=true}) assert(Pest.Near(h,home))
make("wasphive",12,250,{hive=true}) h.pest=nil assert(not Pest.Near(h,home))
fresh() local bee=make("killerbee",9,100,{killer=true})
hp=.5 assert(not Pest.Near(h,home)) hp=1
warned=true assert(not Pest.Near(h,home)) warned=false
assert(not Pest.Near(h,home,{playerOrder={}}),"an order comes first")
TheWorld.state.isday=false assert(not Pest.Near(h,home)) TheWorld.state.isday=true
local spear=table.remove(gear,1) assert(not Pest.Near(h,home),"never bare-handed") table.insert(gear,1,spear)
assert(Pest.Near(h,home)==bee) acts=false
assert(not Pest.Work(h,bee) and not Pest.Near(h,home),"no footing: back to the chore, not again at once")
now=21 assert(Pest.Near(h,home)==bee) now=37 assert(not Pest.Near(h,home),"a chase ends after fifteen seconds")
-- A third-stage den's first wave: more than a spear and a log suit carry.
local wave=3*400+3*100
assert(Pest.Loss(6,wave,20,3.5,34,.8)>125*.5 and Pest.Loss(6,wave,20,3.5,68,.8)<=125*.5)
print("pest ok")
