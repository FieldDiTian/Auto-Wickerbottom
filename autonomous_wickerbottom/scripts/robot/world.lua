-- One read-only scene per deliberation. Only numeric/string facts cross
-- the boundary into search. Buckets are disjoint; reserves are claims.
local Account=require("robot/resource_account")
local World={}
local function location(v)
    local p=v and v.GetPosition and v:GetPosition()
    if p then return {x=p.x,z=p.z} end
end
function World.New(shard,at,actor)
    return {shard=shard,at=at,actor=actor,rows={},seen={},closed={},partial={},available={},room={},capacity={},stacks={},
        bag={},store={},ground={},transit={},blocked={},equipped={},reserved={},expiry={}}
end

function World.Add(w,place,name,n,id,point,source,expires)
    if n<=0 or not name or w.seen[id] then return end
    w.seen[id]=true
    w.rows[#w.rows+1]={place=place,name=name,n=n,id=id,point=point,source=source,at=w.at,shard=w.shard,expires=expires}
    w[place][name]=(w[place][name] or 0)+n
    if place=="bag" or place=="store" then w.available[name]=(w.available[name] or 0)+n end
    if expires then
        local k=place..":"..name
        w.expiry[k]=math.min(w.expiry[k] or math.huge,expires)
    end
end

function World.Count(w,place,name,now,ttl)
    if not w or not w[place] then return nil,"unknown" end
    if not w.at or not now then return nil,"unknown" end
    local age=now-w.at
    if age<0 or age>(ttl or 2) then return nil,"expired" end
    local deadline=w.expiry[place..":"..name]
    if deadline and deadline<=age then return nil,"expired" end
    if w[place][name] then return w[place][name],"present" end
    if w.closed[place] and not w.partial[place] then return 0,"absent" end
    return nil,"unknown"
end

-- Apply claims exactly once. A blocked or unobserved container never
-- manufactures an absence. A positive count is the visible lower bound.
function World.Spendable(w,name,now,h)
    local stored,ss=World.Count(w,"store",name,now)
    local carried,bs=World.Count(w,"bag",name,now)
    local keep=w.reserved[name] or 0
    -- Consumer queries start from raw slots. Recipe and tool searches
    -- supply their own owner-specific ledger and omit this parameter.
    if h and h.resourcePlanFacts then
        keep=math.max(keep,require("robot/resource_spend").Hold(h,name))
    end
    local bag,store=Account.Split(carried or 0,stored or 0,keep)
    return bag,store,bs,ss
end

local function read(w,place,item,point,source,actor)
    if not item or not item:IsValid() then return end
    if w.seen[item.GUID or item] then return end
    local c=item.components
    if c.inventoryitem and c.inventoryitem.islockedinslot then
        w.partial[place]=true
        place="blocked"
    end
    local count=c.stackable and c.stackable:StackSize() or 1
    local perish=c.perishable and c.perishable.perishremainingtime
    if perish and actor and (place=="store" or place=="bag") then
        local rate=require("wicker_perish").PerishRate
        local holder=c.inventoryitem and c.inventoryitem.owner
        perish=perish/math.max(.001,rate(actor,item,actor),holder and rate(actor,item,holder) or 0)
    end
    local name=item.prefab
    if place=="bag" then
        w.stacks[name]=(w.stacks[name] or 0)+1
        local max=c.stackable and c.stackable.maxsize or 1
        w.room[name]=(w.room[name] or 0)+math.max(0,max-count)
    end
    if c.stackable then w.capacity[name]=c.stackable.maxsize end
    World.Add(w,place,item.prefab,count,item.GUID or item,point,source,perish)
end

function World.Capture(h,s,now,storage)
    local shard=TheShard and tostring(TheShard:GetShardId()) or "local"
    local actor=h.actor
    local w=World.New(shard,GetTime(),{x=now.x,z=now.z,health=now.health,hunger=now.hunger,
        sanity=now.sanity,temperature=now.temperature,wetness=now.wetness,phase=now.phase,season=now.season})
    local inv=actor.components.inventory
    local function slots(c,holder,place,source)
        if not c or not c.GetNumSlots then return end
        local point=location(holder)
        for i=1,c:GetNumSlots() do
            local item=c:GetItemInSlot(i)
            if item then
                local protected=storage.IsPlayerSupply(item.prefab) or c.readonlycontainer
                if protected then w.partial[place]=true end
                read(w,protected and "blocked" or place,item,point,source,actor)
            end
        end
    end
    slots(inv,actor,"bag","pocket")
    if inv then
        slots(inv.GetOverflowContainer and inv:GetOverflowContainer(),actor,"bag","backpack")
        for _,item in pairs(inv.equipslots or {}) do read(w,"equipped",item,w.actor,"equipment") end
        if inv.GetActiveItem then read(w,"transit",inv:GetActiveItem(),w.actor,"cursor") end
        w.closed.bag=inv.GetNumSlots~=nil
    end
    w.free=h.freeSlots and h:freeSlots()
    if s.home and h.stores then
        for _,v in ipairs(h.stores) do
            local c=v:IsValid() and v.components.container
            if c and storage.AtHome(h,v,s.home) then
                local blocked=not storage.Usable(h,v)
                if blocked then w.partial.store=true end
                slots(c,v,blocked and "blocked" or "store",v.prefab)
            end
        end
        w.closed.store=true
    end
    local function scan(list)
    for _,v in ipairs(list or {}) do
        local c=v:IsValid() and v.components
        local item=c and c.inventoryitem
        if item and not item.owner and not v:IsInLimbo() then
            local can=item.canbepickedup and h:available(v)
            read(w,can and "ground" or "blocked",v,location(v),"scene")
        elseif c and c.stewer and c.container then
            slots(c.container,v,"transit","cooker")
        end
    end
    end
    scan(h.maintained)
    if h.nearby~=h.maintained then scan(h.nearby) end
    -- Ground visibility covers a local patch, never the entire world.
    local hearth=TheWorld.components.wicker_hearth
    for name,n in pairs(hearth and hearth.reserves or {}) do
        w.reserved[name]=n
        w.available[name]=math.max(0,(w.available[name] or 0)-n)
    end
    w.seen=nil
    return w
end
return World
