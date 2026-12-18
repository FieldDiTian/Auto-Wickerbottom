-- A loose stack plus a natural work site outside the protected home radius.
-- Inventory, permission and stock targets are setup only. Native workers own
-- every operation, including selecting a site, crafting and the return trip.
assert(TheNet:IsDedicatedOfflineCluster())
local c=TheWorld.components
local f=assert(c.wicker_test_site.frame)
local owner,home=c.wicker_survivor,c.wicker_hearth
local actor=owner.actor
local inv=actor.components.inventory
assert(not actor.components.health:IsInvincible())
local origin=home:GetHome()
local tree
for i=0,31 do
    local x,z=f.x+34*math.cos(i*math.pi/16),f.z+34*math.sin(i*math.pi/16)
    if TheWorld.Map:IsPassableAtPoint(x,0,z) and TheWorld.Pathfinder:IsClear(f.x,0,f.z,x,0,z)
        and #TheSim:FindEntities(x,0,z,2,nil,{"INLIMBO","FX"})==0 then
        tree=assert(SpawnPrefab("evergreen_tall"))
        tree.Transform:SetPosition(x,0,z)
        break
    end
end
assert(tree,"no reachable tree fixture")
local pos=actor:GetPosition()
local loose=assert(SpawnPrefab("log"))
loose.components.stackable:SetStackSize(7)
loose.Transform:SetPosition(pos:Get())
local function provide(name,n)
    local v=SpawnPrefab(name)
    v.components.stackable:SetStackSize(n)
    assert(inv:GiveItem(v))
end
provide("flint",3)
provide("twigs",6)
local before=home.targets.log
owner.craftPermissions=owner.craftPermissions or {}
local permission=owner.craftPermissions.axe
owner.craftPermissions.axe=1
local function stored()
    local total=0
    for _,v in ipairs(TheSim:FindEntities(origin.x,0,origin.z,35,{"_container"})) do
        if v.prefab=="treasurechest" then
            for _,item in pairs(v.components.container.slots) do
                if item.prefab=="log" then total=total+item.components.stackable:StackSize() end
            end
        end
    end
    return total
end
local initial=stored()
local rec=require("wicker_recorder")
local note=rec.Note
local paths={}
local meals=0
local built,worked,pickup,homeGain=false,0,0,0
rec.Note=function(k,r)
    note(k,r)
    if k=="search" and (r.method=="meal" or r.method=="meal_choice") then
        meals=meals+1
        if r.status~="budget" or meals%50==0 then
            print("[WoodLive] food",r.method,r.status,r.expanded,r.rules,r.first)
        end
    end
    if k=="search" and r.method=="supply" and not paths[r.path] then
        paths[r.path]=true
        print("[WoodLive] search",r.search,r.status,r.path)
    elseif k=="outcome" then
        if r.status=="confirmed" then
            if r.action=="BUILD" and r.entity=="axe" then built=true end
            if r.action=="CHOP" then worked=worked+1 end
            if r.action=="PICKUP" and r.entity=="log" then pickup=pickup+1 end
        end
        homeGain=stored()-initial
        print("[WoodLive] action",r.status,r.action,r.entity,r.method,r.first,homeGain)
        if pickup>=2 and worked>0 and built and homeGain>=9 then
            rec.Note=note
            home.targets.log=before
            owner.craftPermissions.axe=permission
            local samples=0
            for key,v in pairs(c.wicker_experience.models) do
                if key:match("^primitive1/") and v.seconds then samples=samples+v.seconds.n end
            end
            assert(samples>0)
            print("[WoodLive] PASS",worked,pickup,homeGain,samples)
        end
    end
end
-- The hearth target includes carried inventory. Ask for nine in the
-- chest in addition to the normal portable fuel stock.
home:SetTarget("log",initial+9+require("wicker_camp_stock").WoodGoal())
print("[WoodLive] start",tree,tree:GetPosition(),loose,initial)
