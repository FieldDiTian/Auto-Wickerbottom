-- Native-container contract for the current three-slot rack, without a server.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local R=require("wicker_drying")
TUNING={TOTAL_DAY_TIME=480}
local function yes()return true end
local function no()return false end
local function item(name,n,product)
    local v={prefab=name,units=n or 1,components={inventoryitem={},perishable={GetPercent=function()return .7 end}},IsValid=yes}
    v.components.stackable={StackSize=function()return v.units end}
    if product then
        v.components.dryable={GetProduct=function()return product end,GetDryTime=function()return 480 end}
    else v.components.edible={GetHunger=function()return 25 end} end
    return v
end
package.loaded.wicker_food_policy={SafeFood=function(_,v)return v.components.edible~=nil end}
local bag,slots,pantry={},{},{}
local inv={GetOverflowContainer=no,CanAcceptCount=function()return 1 end}
local c={GetNumSlots=function()return 3 end,IsOpenedByOthers=no,CanTakeItemInSlot=yes}
function c:GetItemInSlot(i)return slots[i] end
function inv:GetItemSlot(v)for i,it in pairs(bag) do if v==it then return i end end end
function inv:Has(name,n)
    local count=0
    for _,v in pairs(bag) do if v.prefab==name then count=count+v.units end end
    return count>=n,count
end
local dry={enabled=true,GetContainer=function()return c end,dryinginfo={}}
local rack={prefab="meatrack",IsValid=yes,HasOneOfTags=no,components={container=c,dryingrack=dry}}
local hunger=.9
local actor={components={inventory=inv,hunger={GetPercent=function()return hunger end}},GetDistanceSqToInst=function()return 1 end}
local h={actor=actor,nearby={rack},available=yes,reserve={},goal={}}
function h:target(k,default)if self.goal[k]~=nil then return self.goal[k] end;return default end
function h:reserved(k)return self.reserve[k] or 0 end
function h:eachStock(fn)for _,it in pairs(bag) do fn(it,true) end;for _,it in pairs(pantry) do fn(it,false) end end
function h:counts()
    local t={preparedfood=0}
    h:eachStock(function(v)t[v.prefab]=(t[v.prefab] or 0)+v.units end)
    return t
end
function inv:MoveItemFromCountOfSlot(i,target,n,who)
    assert(target==rack and n==1 and who==actor)
    local from=bag[i]
    for slot=1,3 do if not slots[slot] then
        local it=item(from.prefab,1,from.components.dryable:GetProduct())
        slots[slot]=it; dry.dryinginfo[it]={task={}}
        from.units=from.units-1
        if from.units==0 then bag[i]=nil end
        return
    end end
end
function c:MoveItemFromCountOfSlot(i,target,n,who)
    assert(target==actor and n==1 and who==actor)
    bag[8],slots[i]=slots[i],nil
end
local validate,commit
function h:atContainer(_,fn,valid,label)validate,commit=valid,fn;return valid() end
local function observe(need)return R.Observe(h,{need=need,counts=h:counts()}) end
local meat=item("meat",3,"meat_dried")
bag={meat,item("monstermeat",9,"monstermeat_dried")}
h.reserve.meat=3
do -- monster meat is dried for the pot, and the racks fill past two pieces
    local m=observe(); assert(m.stage=="hang" and m.source.prefab=="monstermeat")
    slots[1],slots[2]=item("meat_dried"),item("monstermeat_dried"); hunger=.9
    assert(R.STOCK>2 and observe().stage=="collect")
    slots[1],slots[2]=nil,nil
end
h.goal.monstermeat_dried,h.goal.driedfood=0,2
assert(not observe())
h.reserve.meat=0; h.goal.meat_dried=0;assert(not observe());h.goal.meat_dried=nil
local p=observe();assert(p.stage=="hang" and p.source==meat)
assert(R.Work(h,{},p)); slots[p.slot]=item("monstermeat",1,"monstermeat_dried"); assert(not validate())
slots[p.slot]=nil; assert(validate());hunger=.2;assert(not validate());hunger=.9
assert(commit()); assert(meat.units==2 and slots[1].prefab=="meat")
p=observe(); assert(p.stage=="hang" and p.slot==2 and R.Work(h,{},p) and commit())
assert(not observe(),"both hanging units count toward target; one meat stays for the pot")
h.goal.driedfood=6;assert(not observe(),"preserve last kitchen ingredient")
meat.units=2;dry.dryingpaused=true;assert(not observe(),"don't start fresh meat when rain halts drying")
slots[1]=item("meat_dried");p=observe("hunger");assert(p.stage=="collect")
assert(R.Work(h,{},p)); local done=slots[1]; slots[1]=nil
assert(not validate(),"a teammate already took the portion")
slots[1]=done;assert(validate() and commit())
assert(inv:Has("meat_dried",1) and slots[1]==nil)
bag={}; slots={}; dry.dryingpaused=false
local chest={components={container={}}}
local fish=item("fishmeat",3,"fishmeat_dried")
fish.components.inventoryitem.owner=chest;pantry={fish}
p=observe();assert(p.stage=="fetch" and p.source==fish)
function h:fetch(name,n,still,eligible)
    assert(name=="fishmeat" and n==1 and eligible(fish) and still())
    fish.components.inventoryitem.owner=nil
    assert(not still(),"a stack removed en route is never picked up off the floor")
    return false
end
assert(not R.Work(h,{},p))
print("PASS three rack slots, team/meal reserves, rainy pauses, pending portions, retrieval and teammate races")
