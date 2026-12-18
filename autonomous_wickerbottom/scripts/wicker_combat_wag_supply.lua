-- Arena reserve. Unwrapping creates four loose stacks. Their contents
-- never enter the combat inventory until native pickup succeeds.
local Live=require("wicker_commitment_live")
local Gear=require("wicker_combat_gear")
local Cave=require("wicker_combat_cave")
local R={}

function R.Matches(i)
    local u=i.prefab=="bundle" and i.components.unwrappable
    local items=u and u.canbeunwrapped and u.itemdata
    if not items or #items~=4 then return false end
    local bombs,staves=0,0
    for _,data in ipairs(items) do
        local saved=data.data or {}
        if data.prefab=="bomb_lunarplant" and saved.stackable and saved.stackable.stack==20 then
            bombs=bombs+1
        elseif data.prefab=="orangestaff" and not saved.finiteuses then
            staves=staves+1
        else return false end
    end
    return bombs==2 and staves==2
end

function R.Find(inv)
    local i=inv:FindItems(R.Matches)[1]
    if i and R.Matches(i) then return i end
end

function R.Room(inv)
    if inv:GetActiveItem() then return false end
    local n=0
    for slot=1,inv:GetNumSlots() do
        if not inv:GetItemInSlot(slot) then n=n+1 end
    end
    return n>=3 -- the bundle itself occupies the fourth slot
end

local function loose(item)
    return item:IsValid() and not item:IsInLimbo() and item.components.inventoryitem
        and not item.components.inventoryitem.owner
end

function R.Start(f)
    local item=R.Find(f.a.components.inventory)
    if not item or not R.Matches(item) then return end
    f.reserve=item
    Live.Hook(f.c,item,"unwrapped",function(_,data)
        f.reserve=nil
        if not data or data.doer~=f.a then return end
        local p=f.a:GetPosition()
        local group={}
        local staves,bombs=0,0
        -- Unwrappable emits this synchronously after creating all entries.
        -- Ignore loot already on the ground and reject ambiguous groups.
        for _,e in ipairs(TheSim:FindEntities(p.x,0,p.z,3,nil,{"INLIMBO","FX"})) do
            if (e.prefab=="orangestaff" or e.prefab=="bomb_lunarplant") and e:GetTimeAlive()==0 and loose(e) then
                if e.prefab=="orangestaff" and e.components.finiteuses:GetPercent()==1 then staves=staves+1
                elseif e.prefab=="bomb_lunarplant" and e.components.stackable:StackSize()==20 then bombs=bombs+1 end
                group[#group+1]=e
            end
        end
        if #group==4 and staves==2 and bombs==2 then f.loose=group end
        if TheWorld._wickerDuelTrace then print("[Wickerbot] RESERVE released",#group,staves,bombs) end
    end)
end

-- If the expedition brought loose materials, pack before dropping
-- the travel bag. Use only full stacks and full staves from her own
-- inventory. The paper has already been crafted, not built here.
function R.Select(inv,h)
    local fullAmmo=inv:Has("bomb_lunarplant",180)
    if inv:GetActiveItem() or not fullAmmo and not inv:Has("bomb_lunarplant",160)
        or h:reserved("bomb_lunarplant")>0 or h:reserved("orangestaff")>0
        or h:reserved("bundlewrap")>0 or h:reserved("bundle")>0 then return end
    local supplies={}
    for _,key in ipairs({"bomb_lunarplant","orangestaff"}) do
        local rows={}
        local function scan(bag)
            for slot=1,bag:GetNumSlots() do
                local i=bag:GetItemInSlot(slot)
                if i and i.prefab==key and not i.components.inventoryitem.islockedinslot
                    and (key=="bomb_lunarplant" and i.components.stackable:StackSize()==20
                        or key=="orangestaff" and i.components.finiteuses:GetPercent()==1) then
                    rows[#rows+1]={bag=bag,slot=slot,item=i}
                end
            end
        end
        scan(inv)
        local pack=inv:GetOverflowContainer()
        if pack then scan(pack) end
        -- One stack of temperature supplies takes the fifth staff's
        -- pocket. Always keep two full staves outside the sealed parcel.
        -- With eight bomb stacks the freed slot must carry a full
        -- fifth staff. Do not accept a smaller stock of both resources.
        local required=key=="orangestaff" and (fullAmmo and 4 or 5) or (fullAmmo and 9 or 8)
        if #rows<required then return end
        supplies[#supplies+1]=rows[1]
        supplies[#supplies+1]=rows[2]
    end
    return supplies
end

local function cancel(f,why)
    local bundler=f.a.components.bundler
    if bundler and bundler.bundlinginst and bundler.itemprefab=="bundlewrap" then
        bundler:StopBundling()
    end
    f.failed=why
    return false,why,.1,"combat_cooldown"
end

function R.Pack(h,f)
    if f.reserve then return end
    local a=f.a
    local inv=a.components.inventory
    local machine=a.components.bundler
    if not machine then return end
    if f.packing then
        if R.Find(inv) then
            R.Start(f)
            f.packing=nil
            return false,"bundle confirmed",.1,"combat_cooldown"
        end
        local box=machine.bundlinginst
        if box and machine:IsBundling(box) and machine.itemprefab=="bundlewrap" then
            local pack=box.components.container
            if not pack or not pack:IsOpenedBy(a) or not pack:IsEmpty() or inv:GetActiveItem()
                or not Live.Bound(f.robot) or not R.Select(inv,h) then return cancel(f,"invalid wrapping slot") end
            for _,row in ipairs(f.packing) do
                if row.bag:GetItemInSlot(row.slot)~=row.item then return cancel(f,"wrapping supplies moved") end
                row.bag:MoveItemFromAllOfSlot(row.slot,box,a)
                if not pack:GetItemSlot(row.item) then return cancel(f,"not accepted by wrap") end
            end
            local act=BufferedAction(a,box,ACTIONS.WRAPBUNDLE)
            if not act:Do() then return cancel(f,"wrap refused") end
            return false,"sealing reserve",.1,"combat_cooldown"
        end
        if GetTime()>f.packingAt+5 then return cancel(f,"wrapping interrupted") end
        return false,"waiting for wrap",.1,"combat_cooldown"
    end
    local paper=Cave.find(h,function(i) return i.prefab=="bundlewrap" end)
    if not paper then return end
    local rows=R.Select(inv,h)
    if not rows then return end
    if not h:inventoryAction(paper,ACTIONS.BUNDLE,function()
        return Live.Bound(f.robot) and f.m:GetStateString()=="LEVER" and not inv:GetActiveItem()
    end,"WAG_PACK") then return cancel(f,"cannot start wrapping") end
    f.packing,f.packingAt=rows,GetTime()
    -- An order or a hit can release this commitment before the next
    -- brain step. Never leave her waiting in the wrapping screen.
    a:DoTaskInTime(5,function()
        if f.packing==rows and machine.itemprefab=="bundlewrap" and machine:IsBundling(machine.bundlinginst)
            and (Live.Get(f.c)~=f.robot or not Live.Bound(f.robot)) then
            machine:StopBundling()
        end
    end)
    return true
end

local function safe(f,v)
    return Live.Bound(v) and v==f.robot and v:IsValid() and v.sg
        and (v.sg:HasStateTag("missiles") or f.fired and GetTime()-f.fired<4.4)
        and not f.a:IsNear(v,18.1)
end

function R.Work(h,f,v)
    if not (f.reserve or f.loose) or not safe(f,v) then return end
    local a=h.actor
    local inv=a.components.inventory
    if f.reserve then
        local i=f.reserve
        if not i:IsValid() then f.reserve=nil return end
        if not R.Room(inv) or not R.Matches(i) or not Gear.CanSpend(h,i) then return end
        return h:inventoryAction(i,ACTIONS.UNWRAP,function()
            return safe(f,v) and R.Room(inv) and R.Matches(i) and Gear.CanSpend(h,i)
        end,"WAG_UNWRAP")
    end
    local p,b=a:GetPosition(),v:GetPosition()
    local best,score
    for _,i in ipairs(f.loose) do
        if loose(i) and a:IsNear(i,5) then
            local pt=i:GetPosition()
            local cost=p:DistSq(pt)
            local count=i.components.stackable and i.components.stackable:StackSize() or 1
            if (not score or cost<score) and pt:DistSq(b)>18.3^2 and inv:CanAcceptCount(i,count)>=count
                and TheWorld.Map:IsPointInWagPunkArena(pt:Get()) and h:available(i)
                and require("wicker_combat_duel").ClearLeg(a,p,pt) and Gear.BlastPath(a,p,pt) then
                best,score=i,cost
            end
        end
    end
    if not best then return end
    local act=BufferedAction(a,best,ACTIONS.PICKUP)
    act.validfn=function()
        return safe(f,v) and loose(best) and not best:IsNear(v,18.1) and h:available(best)
            and inv:CanAcceptCount(best,1)>0
    end
    return Cave.submit(h,f,act,"WAG_RESERVE")
end
return R
