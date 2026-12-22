-- Use the actual shard recipe registry and pot, no actual ingredients spent.
assert(TheNet:IsDedicatedOfflineCluster())
local c=TheWorld.components
local f=c.wicker_test_site.frame
local actor=c.wicker_survivor.actor
local pot=assert(TheSim:FindEntities(f.x,0,f.z,30,{"stewer"})[1])
local cage
for _,v in ipairs(TheSim:FindEntities(f.x,0,f.z,30)) do
    if v.prefab=="birdcage" then cage=v end
end
assert(require("robot/causes").Bird(assert(cage))=="bird_egg")
local K=require("robot/knowledge")
local N=require("robot/nutrition")
local C=require("wicker_cooking")
local function check(ice,meat,egg,want,feeds)
    local left={monstermeat=meat,carrot=1,ice=ice,bird_egg=egg}
    local rows={}
    for k,v in pairs(left) do if v>0 then rows[k]={fresh=1,worth=10,count=v,carried=v,name=k} end end
    local h={actor=actor}
    local w=require("robot/world").New("1",GetTime(),{season="autumn"})
    w.bag,w.closed.bag,w.closed.store=left,true,true
    local s={world=w,speed=6,
        mealExchange={item={prefab="monstermeat"},entity=cage}}
    local req=C.OrderRequests({"perogies"})
    local b,t,status=N.Plan(h,s,"health",rows,left,{pot},req,200,function(r) return r end,function() return 20 end)
    print("[Meal040]",ice,meat,egg,status,h.proposal and h.proposal.path)
    assert(status==want,status)
    assert(select(2,h.lastMealSearch.path:gsub("feed/",""))==feeds)
    if status=="unavailable" then assert(not h.proposal) end
    if b then assert(K.Cook(pot.prefab,b.batch)[1].product=="perogies") end
end
check(1,3,0,"exchange",1)
check(0,3,0,"exchange",2)
check(0,2,0,"unavailable",0)
check(0,1,2,"cook",0)
print("[Meal040] PASS")
