-- While a giant is only heard, she packs two doses worth having.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
function Vector3(x,y,z)
    local P={}; P.__index=P
    P.Dist=function(a,b) return math.sqrt((a.x-b.x)^2+(a.z-b.z)^2) end
    P.__sub=function(a,b) return Vector3(a.x-b.x,0,a.z-b.z) end
    P.__add=function(a,b) return Vector3(a.x+b.x,0,a.z+b.z) end
    P.__mul=function(a,k) return Vector3(a.x*k,0,a.z*k) end
    return setmetatable({x=x,y=y,z=z},P)
end
local safe=true
package.loaded["robot/resource_spend"]={Hold=function(_,k) return k=="held_dish" and 9 or 0 end}
package.loaded["wicker_knowledge"]={}
package.loaded["wicker_meals"]={IsReady=function(_,v) return v.ready end,ForPlayer=function(_,v) return v.prefab=="player_pie" end}
package.loaded["wicker_inventory"]={Usable=function() return true end}
package.loaded["wicker_field_safety"]={SafeAt=function() return safe end}
package.loaded["wicker_field_trip"]={SupplyTrip=function() return {} end}
package.loaded["robot/homeostasis"]={Hunger={CRISIS=.1}}
local Medicine=require("wicker_medicine")
local pack,store={},{}
local function box(x) return {prefab="treasurechest",GetPosition=function() return Vector3(x,0,0) end} end
local function item(name,health,owner,healer)
    return {prefab=name,ready=not healer,IsValid=function() return true end,components={inventoryitem={owner=owner},
        edible=not healer and {GetHealth=function() return health end} or nil,healer=healer and {health=health} or nil}}
end
local actor={GetPosition=function() return Vector3(0,0,0) end,components={locomotor={},health={IsDead=function() return false end},
    inventory={CanAcceptCount=function() return 1 end,Has=function() return false,0 end,
        FindItems=function(_,f) local o={} for _,v in ipairs(pack) do if f(v) then o[#o+1]=v end end return o end}}}
local asked
local h={actor=actor,currentHome=function() return Vector3(0,0,0) end,available=function() return true end,
    counts=function() local n={} for _,v in ipairs(store) do n[v.prefab]=(n[v.prefab] or 0)+1 end return n end,
    eachStock=function(_,f) for _,v in ipairs(store) do f(v,false) end end,
    fetch=function(_,name,n,needed) asked=name; return needed() end}
local raid={warning=true}
store={item("spidergland",8,box(3),true),item("dragonpie",40,box(10)),item("player_pie",40,box(1)),item("held_dish",40,box(1)),item("berries",1,box(1))}
assert(Medicine.PackForRaid(h,raid) and asked=="dragonpie","a gland of 8 is no dose")
store[#store+1]=item("jellybean",2,box(12)); asked=nil
assert(Medicine.PackForRaid(h,raid) and asked=="jellybean","slow healing counts for more")
assert(not Medicine.PackForRaid(h,{}),"only while it is heard")
local warned=true
local wave={warning=true,wave=function() return warned end}
assert(Medicine.PackForRaid(h,wave) and asked=="spidergland","against a pack, many small doses")
warned=false
assert(not Medicine.PackForRaid(h,wave));warned=true
pack={};for i=1,6 do pack[i]=item("spidergland",8,nil,true) end
assert(not Medicine.PackForRaid(h,wave),"six are enough")
pack={}
pack={item("dragonpie",40),item("bandage",30,nil,true)}
assert(not Medicine.PackForRaid(h,raid),"two are enough")
pack={}; safe=false
assert(not Medicine.PackForRaid(h,raid),"no trip into danger")
print("PASS two doses packed for a giant")
-- Starving at 22 health beside 98 glands (E05).
do
    safe=true;pack={};store={item("spidergland",8,box(3),true),item("dragonpie",40,box(10))}
    local hp,food=.18,.05
    actor.HasTag=function() return false end
    actor.components.health={canheal=true,currenthealth=22,IsDead=function() return false end,
        GetPercentWithPenalty=function() return hp end,GetMaxWithPenalty=function() return 125 end}
    actor.components.hunger={GetPercent=function() return food end}
    actor.components.eater={}
    h.reserved=function() return 0 end
    package.loaded["wicker_meals"].PromisedToFridge=function() return false end
    package.loaded["wicker_cooking"]={CanHeal=function() return true end}
    package.loaded["wicker_meals"].ReadyServings=function() return 0 end
    local home=Vector3(0,0,0)
    local plan=Medicine.Plan(h,{home=home,need="hunger"})
    assert(plan and plan.name=="spidergland","an empty stomach does not hide the wound")
    assert(not Medicine.Plan(h,{home=home,need="health"}),"a meal that heals comes first when only hurt")
    store[2]=item("jammypreserves",3,box(1))
    assert(Medicine.Plan(h,{home=home,need="health"}).name=="spidergland",
        "do not wait for a recipe when a dose heals more than the ready meal")
    store[2]=nil
    assert(Medicine.Plan(h,{home=home,need="health"}).name=="spidergland")
    actor.components.health.currenthealth=60
    hp=.54
    assert(not Medicine.Plan(h,{home=home,need="hunger"}),"a lighter wound waits for food")
end
print("PASS glands while starving")
