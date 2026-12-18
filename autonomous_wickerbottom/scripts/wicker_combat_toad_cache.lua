-- Only a store explicitly assigned with this cap may support the fight.
-- A transfer uses an open container and never creates or replaces an item.
local Cache={}
local Live=require("wicker_commitment_live")
local function count(store,name)
    local _,n=store:Has(name,1)
    return n or 0
end

function Cache.Valid(chest,cap)
    if not chest or not chest:IsValid() or chest:IsInLimbo() or chest.prefab~="dragonflychest"
        or not chest.components.container or chest.components.container.readonlycontainer then return false end
    local r=chest:GetPosition():Dist(cap:GetPosition())
    return r>=13 and r<=21 and chest.components.container.infinitestacksize==true
end

function Cache.Take(actor,chest,name,request)
    local box,inv=chest.components.container,actor.components.inventory
    if chest:IsInLimbo() or not box or not box:IsOpenedBy(actor) or box:IsOpenedByOthers(actor) or not actor:IsNear(chest,4) then return 0 end
    local item=box:FindItem(function(i) return i.prefab==name end)
    if not item then return 0 end
    local stack=item.components.stackable
    local n=math.min(request,stack and stack:StackSize() or 1,
        stack and (stack.originalmaxsize or stack.maxsize) or 1)
    if n<=0 or inv:CanAcceptCount(item,n)<n then return 0 end
    local before,stock=count(inv,name),count(box,name)
    box:MoveItemFromCountOfSlot(box:GetItemSlot(item),actor,n,actor)
    if count(inv,name)-before~=n or stock-count(box,name)~=n then return 0 end
    return n
end

local function charges(inv,name)
    local total=0
    for _,i in ipairs(inv:FindItems(function(i) return i.prefab==name end)) do
        total=total+i.components.finiteuses:GetUses()
    end
    return total
end
local function slots(inv)
    local free=0
    for k=1,inv:GetNumSlots() do if not inv:GetItemInSlot(k) then free=free+1 end end
    return free
end

-- Refill in one visit. Keep a slot for a weapon swap and, near the end,
-- leave room for two hat plans, two other plans and a stack of skins.
local function needs(f)
    local actor=f.actor
    local inv,box=actor.components.inventory,f.chest.components.container
    local hp=f.v.components.health.currenthealth
    local song=charges(inv,"panflute")
    local demand,urgent={},false
    local function need(name,amount,low)
        if amount>0 and count(box,name)>0 then
            demand[#demand+1]={name,amount}
            urgent=urgent or low
        end
    end
    if actor.components.hunger:GetPercent()<.35 or actor.components.health:GetPercent()<.62 then need("dragonpie",3-count(inv,"dragonpie"),true) end
    local light=actor.wormlight and actor.wormlight:IsValid() and actor.wormlight.components.spell
    if not light or light.duration-light.lifetime<40 then need("wormlight",1-count(inv,"wormlight"),true) end
    if song<=7 then need("panflute",1,song<=3) end
    if charges(inv,"moonglassaxe")<22 then need("moonglassaxe",1,true) end
    return demand,urgent,slots(inv)>(hp<=4200 and 5 or 0)
end

function Cache.Fetch(h,f,walk,blocked)
    local chest,actor=f.chest,h.actor
    if not chest or f.pile and f.pile:IsValid() or GetTime()<(f.restockAfter or 0) then return false end
    if not Cache.Valid(chest,f.p) then f.chest=nil return false end
    local here,goal=actor:GetPosition(),chest:GetPosition()
    local function safe()
        return Live.Bound(f.v) and Cache.Valid(chest,f.p) and not actor:HasDebuff("sporebomb")
            and not f.v.sg:HasStateTag("pounding") and not f.v:IsNear(chest,6)
            and not chest.components.container:IsOpenedByOthers(actor)
    end
    if not safe() then return false end
    local demand,urgent,room=needs(f)
    if not room or #demand==0 or not urgent and not actor:IsNear(chest,5) then return false end
    if not actor:IsNear(chest,2.4) then
        local dest=goal+(here-goal):GetNormalized()*1.4
        if blocked(here,dest,f.dangers) or not require("wicker_combat_duel").ClearLeg(actor,here,dest) then return false end
        return walk(h,f,dest,"TOAD_RESTOCK")
    end
    if h:atContainer(chest,function()
        local moved=0
        for _,pair in ipairs(demand) do
            local name,amount=pair[1],pair[2]
            while amount>0 and safe() do
                local got=Cache.Take(actor,chest,name,amount)
                if got<=0 then break end
                amount=amount-got
                moved=moved+got
            end
        end
        f.restockAfter=GetTime()+(moved>0 and 5 or 12)
        return moved>0
    end,safe,"TOAD_SUPPLY") then return true end
    -- Keep the torch equipped for its light FX to settle instead of
    -- walking back to the ring and swapping the torch away immediately.
    local held=actor.components.inventory:GetEquippedItem(EQUIPSLOTS.HANDS)
    if held and held.prefab=="torch" and GetTime()>(f.lastWait or 0)+4 then f.lastWait=GetTime() end
    if f.lastWait and GetTime()-f.lastWait<.8 then return false,true end
    f.restockAfter=GetTime()+3
    return false
end
return Cache
