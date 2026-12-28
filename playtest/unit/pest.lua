-- SV1: near home a small hostile creature beside her is killed in passing.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local function vec(x,z) return {x=x,y=0,z=z,Dist=function(a,b) return math.sqrt((a.x-b.x)^2+(a.z-b.z)^2) end} end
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
    local v={prefab=prefab,at=vec(x,0),tags=tags,IsValid=function() return true end,GetPosition=function(s) return s.at end,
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
local function fresh() all={} h.pest,h.pestSkip=nil,nil end
local spider=make("spider",10,100,{spider=true})
assert(Pest.Near(h,home)==spider)
acts=true
assert(Pest.Work(h,spider)==true and assist.v==spider and assist.mode=="generic" and assist.valid())
spider.components.combat.target=actor assert(Pest.Near(h,home)==spider,"locked on her: hers to kill")
spider.components.combat.target={} assert(not Pest.Near(h,home),"somebody else's quarry")
fresh() make("spider",25,100,{spider=true}) assert(not Pest.Near(h,home),"not beside her work")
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
