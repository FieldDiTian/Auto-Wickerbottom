-- A partial construction must never request already-paid materials.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
ACTIONS={MINE={}}
TUNING={ROCKS_MINE=6}
local recipe={{type="moonstorm_static_item",amount=1},{type="moonglass_charged",amount=20},{type="moonrockseed",amount=1}}
CONSTRUCTION_PLANS={moon_device_construction2=recipe}
local stock,paid={},{}
for _,m in ipairs(recipe) do stock[m.type]=m.amount end
local uses,lit,occupied,cursor=6,true,false,nil
local pick={components={tool={CanDoAction=function(_,a) return a==ACTIONS.MINE end},
    finiteuses={GetUses=function() return uses end}}}
local lamp={components={}}
local inv={
    Has=function(_,k,n) return (stock[k] or 0)>=n end,
    GetActiveItem=function() return cursor end,
    FindItem=function(_,match) return match(pick) and pick or match(lamp) and lamp end,
}
local a={components={inventory=inv,constructionbuilder={}},IsNear=function() return true end}
local site={prefab="moon_device_construction2",IsValid=function() return true end,
    components={constructionsite={IsEnabled=function() return true end,HasBuilder=function() return occupied end,
        GetMaterialCount=function(_,k) return paid[k] or 0 end}}}
local gear=require("wicker_combat_gear")
gear.ChaseLamp=function(_,i) return lit and i==lamp end
gear.DarkHelm=function() return false end
local champion=require("wicker_combat_champion")
local function refusal(reason)
    local plan,why=champion.Plan(a,site)
    assert(not plan and why==reason,tostring(why))
end
occupied=true
refusal("unavailable site")
occupied,cursor=false,{}
refusal("clear cursor")
cursor=nil
uses=5
refusal("need mining tool")
uses,lit=6,false
refusal("need hands-free light")
lit=true
for _,m in ipairs(recipe) do
    stock[m.type]=m.amount-1
    refusal("need "..m.type)
    paid[m.type]=1
    local plan,v=champion.Plan(a,site)
    assert(v==site and plan.key=="celestial_champion" and plan.moon and #plan.chain==3)
    assert(plan.armor and plan.floor==.35 and plan.heal==150)
end

-- Use a live temperature trend and the real gland buff. A cooled-down pie
-- does not justify a second dose. Do not spend an order's last ingredient.
TheWorld={state={temperature=-10,iswinter=true}}
EQUIPSLOTS={HEAD="head",BODY="body"}
local active,spoiled,reserved,edible=false,false,false,true
local gland={prefab="mitegland",components={edible={},perishable={IsSpoiled=function()return spoiled end}}}
local hat={prefab="beefalohat",components={equippable={equipslot="head",IsRestricted=function() return false end}}}
local body={components={armor={condition=600}}}
local t={current=10,rate=-1}
a.components.temperature=t
a.components.eater={CanEat=function()return edible end}
a.HasDebuff=function(_,name) return name=="mitegland_debuff" and active end
inv.equipslots={body=body,head=hat}
inv.GetEquippedItem=function(self,k)return self.equipslots[k] end
inv.FindItems=function(_,fn)
    local result={}
    for _,i in ipairs({hat,gland}) do if fn(i) then table.insert(result,i) end end
    return result
end
local h={actor=a,reserved=function(_,name)return name=="mitegland" and reserved and 1 or 0 end,
    eachStock=function(_,fn)fn(gland)end}
assert(champion.WeatherHat(h))
body.components.armor.condition=280
assert(not champion.WeatherHat(h))
body.components.armor.condition=600
TheWorld.state={temperature=78,issummer=true}
t.current=62
hat.prefab="eyebrellahat"
assert(champion.WeatherHat(h))
t.current=1
assert(not champion.WarmingFood(h))
assert(not champion.WarmingFood(h,true))
t.current=9
assert(not champion.WarmingFood(h))
TheWorld.state.temperature=-8
assert(not champion.WarmingFood(h))
for _,flag in ipairs({"active","spoiled","reserved","inedible"}) do
    active,spoiled,reserved,edible=flag=="active",flag=="spoiled",flag=="reserved",flag~="inedible"
    assert(not champion.WarmingFood(h),flag)
end
edible=true
t.bellytemperaturedelta=20
assert(not champion.WarmingFood(h))
t.bellytemperaturedelta=nil
t.rate=1
assert(not champion.WarmingFood(h))
t.rate=-1
a.components.eater.eatsrawmeat=true
assert(not champion.WarmingFood(h))

do
    local nettle={prefab="firenettles_dried",components={edible={}}}
    local hp,toxin=.85,false
    a.components.eater.eatsrawmeat=false
    a.components.health={GetPercent=function()return hp end}
    a.components.sanity={current=55}
    a.HasDebuff=function(_,key)return key=="firenettle_toxin" and toxin end
    inv.FindItems=function(_,fn)return fn(nettle) and {nettle} or {} end
    assert(champion.WarmingFood(h)==nettle)
    toxin=true
    assert(not champion.WarmingFood(h))
    toxin,hp=false,.84
    assert(not champion.WarmingFood(h))
    hp,a.components.sanity.current=1,54
    assert(not champion.WarmingFood(h))
end
local dt,gap,speed=.6,6,6
local v={sg={currentstate={name="spin_pre"},GetTimeInState=function() return dt end}}
a.IsNear=function(_,target,n) assert(target==v) return gap<=n end
a.components.locomotor={GetRunSpeed=function() return speed end}
local check=champion.WatchWalk(a,v)
assert(not check())
dt=.87
assert(check(),"rethink the early step before spin contact")
assert(not champion.WatchWalk(a,v)(),"do not cancel the replacement walk in a loop")
v.sg.currentstate.name="spin_loop"
gap=12
check=champion.WatchWalk(a,v)
assert(not check())
gap=8.9
assert(check(),"full speed does not prove a safe gap")
gap,speed=14,3
assert(check(),"a new slow effect needs an earlier check")
v.sg.currentstate.name="spin_pst"
assert(not check() and not champion.WatchWalk(a,v))
local function position(x)
    return {x=x,z=0,DistSq=function(self,q)return (self.x-q.x)^2 end,Dist=function(self,q)return math.abs(self.x-q.x) end}
end
local now,here=10,position(0)
GetTime=function()return now end
a.GetPosition=function() return here end
v.sg.currentstate.name="atk_summon"
speed,gap=7.5,12
local recheck=champion.WatchWalk(a,v)
now=10.2
assert(not recheck())
now,here=10.4,position(2)
assert(not recheck())
now=10.8
assert(recheck(),"a moving animation with stationary feet is not an escape")
a.components.slipperyfeet={started=false,slippiness=0}
v.sg.currentstate.name="spin_loop"
local spin=champion.WatchWalk(a,v)
a.components.slipperyfeet.started=true
a.components.slipperyfeet.slippiness=3
assert(spin(),"sliding at full speed")
TheWorld.Map={IsOceanIceAtPoint=function(_,x)return x==9 end}
TheSim={FindEntities=function()return {{components={slipperyfeettarget={
    IsSlipperyAtPosition=function(_,x)return x==4 end}}}}end}
assert(champion.SlickLeg(a,position(0),position(7)))
assert(champion.SlickLeg(a,position(9),position(9)))
assert(not champion.SlickLeg(a,position(5),position(8)))

-- Give the route planner a normal retrieval action before selecting the
-- checked combat leg. Do not resubmit an unreachable pickup every tick.
do
    local nav=require("wicker_land_navigation")
    local old=nav.Plan
    local bound,route,why,visited,pushed,success=true,position(4),nil,0
    local shard={GetPosition=function()return position(8)end}
    local take={target=shard,validfn=function()return bound end,
        AddSuccessAction=function(_,fn)success=fn end}
    h.submit=function(act)pushed=act end
    nav.Plan=function(_,act,_,short)
        assert(act==take and not act.wickerDuelTarget and short)
        visited=visited+1
        return route,why
    end
    BufferedAction=function(_,_,what,_,q)return {action=what,dest=q} end
    ACTIONS.WALKTO={}
    a.components.sanity={current=30}
    local f={a=a,c={}}
    local function recover()return champion.RecoverLoot(h,f,take,"MOON_RECOVER")end
    assert(recover() and pushed.wickerStep=="MOON_DETOUR" and pushed.dest==route and pushed.validfn())
    bound=false
    assert(not pushed.validfn())
    bound,route,why=true,nil,nav.NoRoute
    assert(not recover() and visited==2)
    now=now+.9
    assert(not recover() and visited==2)
    now,why=now+1.2,nil
    assert(recover() and pushed==take and visited==3)
    now=now+2.9
    success()
    now=now+.5
    assert(recover(),"a successful mining swing counts as progress")
    now=now+3.5
    assert(not recover(),"stationary failed action must back off")
    nav.Plan=old
end
