-- Items a creature knocked out of her inventory in a fight. A frog's landed
-- tongue drops one item beside her (frog OnHitOther -> thief:StealItem ->
-- inventory:DropItem, "onitemstolen"); a lunar frog drops two to four. The
-- marks are taken back once the fight is over.
local Stolen={}
local KEEP=180          -- seconds a mark is followed
local RANGE=20          -- only marks this close to her are offered

function Stolen.Track(a)
    a:ListenForEvent("onitemstolen",function(_,data)
        local v=data and data.item
        if not v or not v:IsValid() then return end
        local marks=a._wickerStolen or setmetatable({},{__mode="k"})
        a._wickerStolen=marks
        marks[v]=GetTime()
        print(string.format("[Wickerbot] STOLEN %s by %s",v.prefab,data.thief and data.thief.prefab or "?"))
        local function taken()
            marks[v]=nil
            v:RemoveEventCallback("onputininventory",taken)
        end
        v:ListenForEvent("onputininventory",taken)
    end)
end

-- A giant that breaks an enlarged chest leaves a heap with nearly all of its
-- contents inside. She passed one for twenty days with 1282 stone fruit and
-- her last gold and flint in it, and starved (E05). Each rummage of the heap
-- gives back one stack; the store chore empties her pack in between.
-- The heap lay 8.7 from a Brightshade the player keeps beside an Ice
-- Crystaleyezer, which she must spare. Its vine needs three moves and a
-- windup to get that far: from outside its reach she runs in, takes one
-- stack and runs out again.
local VINES={"lunarthrall_plant_vine_end"}
-- A vine hits for 65 and 10 more that armor does not stop.
local function plate(a)
    local inv=a.components.inventory
    local worn=inv:GetEquippedItem(EQUIPSLOTS.BODY)
    if worn and worn.components.armor then return worn,true end
    if worn and worn.components.container then return end
    for _,item in pairs(inv.itemslots) do
        local eq=item.components.equippable
        if item.components.armor and eq and eq.equipslot==EQUIPSLOTS.BODY and not eq:IsRestricted(a)
            and not require("wicker_amulet").Is(item) then return item,false end
    end
end
local ESSENTIAL={goldnugget=20,flint=10,rocks=10,twigs=20,cutgrass=20,log=20,charcoal=6,rock_avocado_fruit=20,
    -- Seventeen banana bushes stood picked out for want of the 189 rot in the
    -- heap, and the pigskin and silk of a calming hat lay there too.
    spoiled_food=10,pigskin=2,silk=6}
local function lacking(h,v)
    local counts=h:counts()
    for _,item in pairs(v.chest.components.container.slots) do
        if (counts[item.prefab] or 0)<(ESSENTIAL[item.prefab] or 0) then return true end
    end
    return false
end
-- Hungry, only a heap with food in it is worth a run past the vines: sixteen
-- runs for gold and logs took the last of her health while she starved (E05).
local function feeds(a,v)
    local hunger,eater=a.components.hunger,a.components.eater
    if not hunger or not eater or hunger:GetPercent()>=require("robot/homeostasis").Hunger.CRITICAL then return true end
    for _,item in pairs(v.chest.components.container.slots) do
        if item.prefab=="rock_avocado_fruit" or item.components.edible and eater:PrefersToEat(item) then return true end
    end
    return false
end
local dashPoint
local function dash(h,v)
    if not lacking(h,v) or not feeds(h.actor,v) then return end
    return dashPoint(h.actor,v)
end
function dashPoint(a,v)
    local Shade,Nav=require("wicker_brightshade"),require("wicker_land_navigation")
    local p=v:GetPosition()
    if not Shade.Near(p) or not TheWorld.state.isday or a.components.health.currenthealth<(plate(a) and 45 or 95)
        or #TheSim:FindEntities(p.x,0,p.z,7,VINES)>0 then return end
    for _,e in ipairs(TheSim:FindEntities(p.x,0,p.z,8,nil,{"INLIMBO","FX"},{"hostile","fire","tentacle"})) do
        if e.prefab~="lunarthrall_plant" and (e.components.combat or e:HasTag("fire") and not e.components.heater)
            and not a.components.combat:IsAlly(e) then return end
    end
    local close=false
    Shade.VisitNearby(p,14,function(plant)
        if plant.prefab~="lunarthrall_plant" or plant:GetPosition():DistSq(p)<7^2 then close=true end
    end)
    if close then return end
    local here=a:GetPosition()
    local function clear(q) return not Shade.Near(q) and Nav.Leg(a,q,p,false,nil,true) end
    if here:DistSq(p)<=10^2 and clear(here) then return here,true end
    local best,score
    for i=0,15 do
        for r=5,9,2 do
            local q=p+Vector3(r*math.cos(i*math.pi/8),0,r*math.sin(i*math.pi/8))
            local n=r*3+here:Dist(q)
            if (not score or n<score) and clear(q) and Nav.Clearance(a,q) then best,score=q,n end
        end
    end
    return best
end

-- Three stood round the saltbox with 53 potatoes and 23 bananas in it, the
-- nearest 8 off. She starved twelve steps away with 124 health and ruins
-- armor (SV1). Hungry, with nothing to eat on her, she runs in for a stack.
Stolen.HUNGRY=.25
function Stolen.PantryRun(h,home)
    local a=h.actor
    local hunger,eater,inv=a.components.hunger,a.components.eater,a.components.inventory
    local Shade=require("wicker_brightshade")
    if not home or not hunger or not eater or not Shade.Present() or not TheWorld.state.isday then return false end
    local function hungry() return hunger:GetPercent()<Stolen.HUNGRY end
    if not hungry() or a:GetPosition():DistSq(home)>40^2 then return false end
    local function food(item)
        local e=item and item.components.edible
        return e and eater:PrefersToEat(item) and (e.healthvalue or 0)>=0 and e:GetHunger(a)>0
            and not item.components.inventoryitem.islockedinslot and e:GetHunger(a) or nil
    end
    local best,item,most
    for _,v in ipairs(TheSim:FindEntities(home.x,0,home.z,28,nil,{"INLIMBO","burnt","fire"})) do
        local c=(v.prefab=="saltbox" or v.prefab=="icebox") and v.components.container
        if c and (h.retry and h.retry[v] or 0)<=GetTime() and not c:IsOpenedByOthers(a) and Shade.Near(v:GetPosition(),"box") then
            for i=1,c:GetNumSlots() do
                local held=c:GetItemInSlot(i)
                local n=food(held)
                n=n and n*(held.components.stackable and held.components.stackable:StackSize() or 1)
                if n and (not most or n>most) and dashPoint(a,v) then best,item,most=v,held,n end
            end
        end
    end
    if not best then return false end
    if inv:CanAcceptCount(item,1)<1 then return require("wicker_storage").ShedGear(h,hungry,"food") end
    local from,ready=dashPoint(a,best)
    if not ready then
        local act=BufferedAction(a,nil,ACTIONS.WALKTO,nil,from)
        act.wickerStep="APPROACH_SHUT_PANTRY"
        act.validfn=function() return hungry() and best:IsValid() and dashPoint(a,best)~=nil end
        h.submit(act)
        return true
    end
    local armor,on=plate(a)
    if armor and not on and h:inventoryAction(armor,ACTIONS.EQUIP,function() return dashPoint(a,best)~=nil end,"EQUIP_HEAP_ARMOR") then return true end
    local box=best.components.container
    local act=BufferedAction(a,best,ACTIONS.RUMMAGE)
    local untilTime=GetTime()+4
    a._wickerHeapDash=untilTime
    act.wickerStep,act.wickerShadeFight="RAID_SHUT_PANTRY",true
    act.validfn=function()
        local p=a:GetPosition()
        return GetTime()<untilTime and best:IsValid() and #TheSim:FindEntities(p.x,0,p.z,4,VINES)==0
    end
    local function out() a._wickerHeapDash=nil;h.retry=h.retry or {};h.retry[best]=GetTime()+15 end
    act:AddFailAction(out)
    act:AddSuccessAction(function()
        out()
        if not best:IsValid() or not box:IsOpenedBy(a) then return end
        for i=1,box:GetNumSlots() do
            if box:GetItemInSlot(i)==item then
                local n=inv:CanAcceptCount(item,item.components.stackable and item.components.stackable:StackSize() or 1)
                if n>0 then
                    local name=item.prefab
                    box:MoveItemFromCountOfSlot(i,a,n,a)
                    act.wickerEffect=true
                    print(string.format("[Wickerbot] PANTRY_RUN %s x%d from %s",name,n,best.prefab))
                end
                break
            end
        end
        box:Close(a)
    end)
    h.submit(act)
    return true
end

local function heap(h)
    local home=h.materialHome
    if not home or h.actor:GetPosition():DistSq(home)>40^2 then return end
    local inv=h.actor.components.inventory
    if not inv or not inv.NumItems or inv:IsFull() and not (inv:GetOverflowContainer() and not inv:GetOverflowContainer():IsFull()) then return end
    if TheWorld.state.isnight and not h.actor:IsInLight() then return end
    for _,v in ipairs(TheSim:FindEntities(home.x,0,home.z,28,{"pickable_rummage_str"},{"INLIMBO","fire"})) do
        local pick=v.components.pickable
        if v.chest and v.chest.components.container and pick and pick:CanBePicked() and not ((h.retry and h.retry[v] or 0)>GetTime())
            and (require("wicker_field_safety").SafeAt(h.actor,v:GetPosition()) or dash(h,v)) then return v end
    end
end

local function contents(v)
    local n=0
    for _,item in pairs(v.chest.components.container.slots) do
        n=n+(item.components.stackable and item.components.stackable:StackSize() or 1)
    end
    return n
end

-- The nearest marked item still lying loose near her.
function Stolen.Observe(h,options)
    local a=h.actor
    local rubble=heap(h)
    if rubble then
        local row={entity=rubble,heap=true}
        if options then options[#options+1]=row end
        return row
    end
    local marks=a._wickerStolen
    if not marks then return end
    local now=GetTime()
    local best,dist
    for v,at in pairs(marks) do
        local item=v:IsValid() and v.components.inventoryitem
        if not item or item.owner or now-at>KEEP then
            marks[v]=nil
        else
            local d=a:GetDistanceSqToInst(v)
            if d<=RANGE*RANGE then
                if options and require("wicker_pond_threat").WorkRoute(a,v:GetPosition()) then
                    options[#options+1]={entity=v}
                end
                if not dist or d<dist then best,dist=v,d end
            end
        end
    end
    return best and {entity=best} or nil
end

function Stolen.Work(h,target)
    local v=target and target.entity
    if not v or not v:IsValid() then return false end
    local a=h.actor
    if target.heap then
        local before=contents(v)
        local from,ready=dash(h,v)
        if from and not ready then
            local act=BufferedAction(a,nil,ACTIONS.WALKTO,nil,from)
            act.wickerStep="APPROACH_BROKEN_CHEST"
            act.validfn=function() return v:IsValid() and dash(h,v)~=nil end
            h.submit(act)
            return true
        elseif from then
            local armor,on=plate(a)
            if armor and not on and h:inventoryAction(armor,ACTIONS.EQUIP,function() return dash(h,v)~=nil end,"EQUIP_HEAP_ARMOR") then return true end
            local act=BufferedAction(a,v,ACTIONS.PICK)
            local untilTime=GetTime()+4
            a._wickerHeapDash=untilTime
            act.wickerStep,act.wickerShadeFight="RUMMAGE_BROKEN_CHEST",true
            act.validfn=function()
                local p=a:GetPosition()
                return GetTime()<untilTime and v:IsValid() and #TheSim:FindEntities(p.x,0,p.z,4,VINES)==0
            end
            local function out() a._wickerHeapDash=nil end
            act:AddFailAction(out)
            act:AddSuccessAction(function() out();act.wickerEffect=not v:IsValid() or contents(v)<before end)
            h.submit(act)
            return true
        end
        return h:action(v,ACTIONS.PICK,nil,function() return v:IsValid() and v.components.pickable:CanBePicked() and heap(h)~=nil end,
            function() return not v:IsValid() or contents(v)<before end,"RUMMAGE_BROKEN_CHEST")
    end
    return h:pickup(v,function()
        local item=v:IsValid() and v.components.inventoryitem
        return item and not item.owner and require("wicker_pond_threat").WorkRoute(a,v:GetPosition())
    end,nil,"RECOVER_STOLEN_ITEM")
end

return Stolen
