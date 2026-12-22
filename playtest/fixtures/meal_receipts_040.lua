-- Run only in a fresh offline TEST_HOME. Set up the pantry and a native
-- damage event. Never invoke the worker or mutate health, hunger or sanity.
assert(TheNet:IsDedicatedOfflineCluster())
local c=TheWorld.components
local f=assert(c.wicker_test_site.frame)
local owner=c.wicker_survivor
local a=assert(owner.actor)
local inv,hp=a.components.inventory,a.components.health
assert(not hp:IsInvincible())
local recorder=require("wicker_recorder")
local note=recorder.Note
local subjects={}
local phase,case,paid,picked,harvested,cooked,start,waiting,first,ice
local menu=owner.preferredDishes
local keep={}
for _,name in ipairs({"berries","berries_juicy","honey","kelp","fig","banana","fish","blue_cap","green_cap","potato","tomato","corn","dragonfruit"}) do
    keep[name]=c.wicker_hearth.reserves[name] or false
    c.wicker_hearth:SetReserve(name,1000)
end
local function add(name,n)
    local v=assert(SpawnPrefab(name))
    if n>1 then v.components.stackable:SetStackSize(n) end
    assert(inv:GiveItem(v))
    return v
end
local function count(name) return select(2,inv:Has(name,1)) end
local function startCase(id)
    case,phase,paid,picked,cooked,harvested,waiting,first=id,"planning",0,0,0,0,nil,nil
    owner.preferredDishes={"perogies"}
    assert(not hp:IsInvincible() and hp.currenthealth>=85)
    local n=id==2 and 3 or 2
    assert(count("monstermeat")==0 and count("bird_egg")==0)
    add("monstermeat",n)
    add("carrot",1)
    if id<=2 then ice=add("ice",1) end
    if id==4 then add("bird_egg",2) end
    a.components.combat:GetAttacked(nil,hp.currenthealth-70)
    start=hp.currenthealth
    assert(start>0 and hp:GetPercentWithPenalty()<.65)
    print("[MealLive] start",id,n,count("ice"),count("bird_egg"),start)
end
local function pass()
    print("[MealLive] confirmed",case,paid,picked,cooked,harvested,start,hp.currenthealth)
    phase="settling"
    a:DoTaskInTime(1,function()
        if case==4 then
            recorder.Note=note
            owner.preferredDishes=menu
            for name,n in pairs(keep) do c.wicker_hearth.reserves[name]=n or nil end
            print("[MealLive] PASS")
        else startCase(case+1) end
    end)
end
recorder.Note=function(k,r)
    note(k,r)
    if phase=="settling" or not phase then return end
    assert(not hp:IsInvincible() and not hp:IsDead())
    if k=="search" and (r.method=="meal" or r.method=="meal_choice") and r.status=="budget" and r.search%25==0 then
        print("[MealLive] budget",r.method,r.search,r.expanded,r.rules)
    end
    if k=="action" then
        subjects[r.token]=r.target
    elseif k=="search" and r.method=="meal" and r.status~="budget" then
        print("[MealLive] search",case,r.status,r.search,r.path)
        if not first then
            first=r.status
            local feeds=select(2,r.path:gsub("feed/",""))
            if case==3 then
                assert(first=="unavailable" and count("monstermeat")==2 and feeds==0)
                phase="short"
                -- Hold the shortfall for a decision. The next case uses
                -- a real donation, with the remaining meat kept for cooking.
                a:DoTaskInTime(1,function()
                    assert(paid==0 and count("monstermeat")==2 and not owner.exchange)
                    local meat=inv:FindItem(function(i)return i.prefab=="monstermeat" end)
                    meat.components.stackable:Get(1):Remove()
                    if count("carrot")==0 then add("carrot",1) end
                    add("bird_egg",2)
                    print("[MealLive] confirmed",3,paid,picked,cooked,harvested,start,hp.currenthealth)
                    case,phase,first,start=4,"planning",nil,hp.currenthealth
                    print("[MealLive] donation",count("monstermeat"),count("bird_egg"))
                end)
                return
            end
            assert(first=="found" and feeds==(case==4 and 0 or 1))
        end
        if case==2 and paid==1 and r.path:find("feed/") then waiting=true end
    elseif k=="outcome" then
        local entity=r.entity or subjects[r.token] or r.estimate:match("/"..r.action.."/([^/]+)")
        subjects[r.token]=nil
        print("[MealLive] action",case,r.status,r.method,r.action,entity,r.token,r.first)
        if r.status~="confirmed" then return end
        if r.action=="GIVE" and entity=="birdcage" then
            paid=paid+1
            if case==2 and paid==1 then
                assert(ice:IsValid() and ice.components.inventoryitem:GetGrandOwner()==a)
                ice:Remove()
                print("[MealLive] ice removed after first payment")
            end
        elseif r.action=="PICKUP" and entity=="bird_egg" then picked=picked+1
        elseif r.action=="COOK" and r.method=="kitchen" and r.first:find("cook/") then cooked=cooked+1
        elseif r.action=="HARVEST" and count("perogies")>0 then harvested=harvested+1
        elseif r.action=="EAT" and entity=="perogies" then
            assert(first=="found" and paid==(case==1 and 1 or case==2 and 2 or 0))
            assert(picked==paid and harvested==1 and cooked==1 and (case~=2 or waiting))
            assert(hp.currenthealth>start)
            pass()
        end
    end
end
-- Use two units with ice so that no meal leaves spare meat.
startCase(1)
