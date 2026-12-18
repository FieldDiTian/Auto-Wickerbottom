-- Shared actions for the cave organ encounters. A walk remains tied
-- to the current live target. Equipment changes require native readback.
local Live=require("wicker_commitment_live")
local Gear=require("wicker_combat_gear")
local Move=require("wicker_combat_movement")
local function find(h,match)
    return h.actor.components.inventory:FindItems(function(i) return match(i) and Gear.CanSpend(h,i) end)[1]
end
local function equip(h,i)
    if not i or not i.components.equippable then return false end
    local inv,slot=h.actor.components.inventory,i.components.equippable.equipslot
    if inv:GetEquippedItem(slot)~=i then Move.Equip(h,i) end
    return inv:GetEquippedItem(slot)==i
end
local function armor(h,slot)
    local cur=h.actor.components.inventory:GetEquippedItem(slot)
    local rating=cur and cur.components.armor
    if rating and rating.condition>110 then return true end
    local i=find(h,function(item)
        local c=item.components
        return c.armor and c.armor.condition>110 and c.equippable and c.equippable.equipslot==slot
    end)
    return i and equip(h,i) or rating and rating.condition>0
end
local function submit(h,f,act,step)
    act.wickerStep,act.wickerDuelTarget=step,Live.Get(f.c)
    h.submit(act)
    return true
end
local function eat(h,f,name,healStep)
    local i=find(h,function(item)
        return item.prefab==name and h.actor.components.eater:CanEat(item)
            and not (item.components.perishable and item.components.perishable:IsSpoiled())
    end)
    if i then return h:inventoryAction(i,ACTIONS.EAT,function() return Live.Bound(Live.Get(f.c)) end,
        name=="wormlight" and "DUEL_LIGHT" or name=="jellybean" and "DUEL_REGEN" or healStep or "ROCK_HEAL") end
end
local function walk(h,f,pt,step)
    local act=BufferedAction(h.actor,nil,ACTIONS.WALKTO,nil,pt)
    local untilTime=GetTime()+.7
    act.validfn=function() return Live.Bound(f.v) and GetTime()<untilTime end
    return submit(h,f,act,step)
end
-- Duel walks bypass automatic waypoint selection. Route the escort to
-- dry ground inside the Stalker's search radius, even if the boss
-- wandered to the other side of a chasm during the ritual.
local function approach(a,v)
    local Nav=require("wicker_land_navigation")
    local p,q=a:GetPosition(),v:GetPosition()
    local d=p:Dist(q)
    if d<=5 then return end
    local dx,dz=(p.x-q.x)/d,(p.z-q.z)/d
    local candidates={}
    local function step(pt)
        local length=p:Dist(pt)
        if length<.6 then return end
        local nextpt=p+(pt-p)*(math.min(4,length)/length)
        if Nav.Leg(a,p,nextpt,true) then return nextpt end
    end
    for _,k in ipairs({0,1,-1,2,-2,3,-3,4,-4}) do
        local x,z=math.cos(k*math.pi/8),math.sin(k*math.pi/8)
        local dest=q+Vector3(dx*x-dz*z,0,dz*x+dx*z)*math.min(7,d-1)
        if Nav.Leg(a,p,dest,true) then return step(dest) end
        if TheWorld.Map:IsPassableAtPoint(dest:Get()) then candidates[#candidates+1]=dest end
    end
    for _,dest in ipairs(candidates) do
        local path=Nav.Itinerary(a,p,dest,true)
        if path and path[1] then
            local pt=step(path[1])
            if pt then return pt end
        end
    end
end
return {find=find,equip=equip,armor=armor,submit=submit,eat=eat,walk=walk,approach=approach}
