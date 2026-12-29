-- A Brightshade kept beside an Ice Crystaleyezer guards the garden round it.
-- The ward holds it near freezing: a single ice staff shot can freeze it,
-- then she can harvest or withdraw fuel until it thaws. For a
-- worthwhile harvest, she picks the spiky bushes in bramble armor
-- if there is one and sweeps the rest with the shadow scythe (user, 2026-12-28).
-- The plant itself is never hurt.
local Shade=require("wicker_brightshade")
local Access=require("wicker_brightshade_access")
local Garden=require("wicker_garden")
local Thorns=require("wicker_thorns")
local Spare=require("wicker_spare_gear")
local Frost={}
local PLANT="lunarthrall_plant"
local fired=setmetatable({}, {__mode="k"})
local TOOLS={voidcloth_scythe=true,icestaff=true,armor_bramble=true}
local INNER=5.5         -- the frozen body still strikes within 4 as it thaws
local OUTER=(TUNING.LUNARTHRALL_PLANT_RANGE or 12)+2
local WORTH=20          -- ripe plants for the first shot
local EDGE=OUTER+.8
local LEAVE=2           -- seconds before the end when no new sweep starts

local function charged(item)
    local ii=item.components.inventoryitem
    if ii and ii.islockedinslot then return false end
    local uses=item.components.finiteuses
    return (uses~=nil and uses:GetUses()>=1 or uses==nil and item.components.armor~=nil) and not item:HasTag("broken")
end

-- Where the tool is: with her, in a chest, or lying about. Both often lie on the
-- ground inside the plant's own reach.
local function find(h,root,name)
    local inv=h.actor.components.inventory
    for _,v in pairs(inv.equipslots) do if v.prefab==name and charged(v) then return v,"carried" end end
    local held=inv:FindItem(function(v) return v.prefab==name and charged(v) end)
    if held then return held,"carried" end
    local stored
    h:eachStockOf(name,function(v) if not stored and charged(v) and h:available(v) then stored=v end end,true)
    if stored then return stored,"stock" end
    local p=root:GetPosition()
    for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,30,{"_inventoryitem"},{"INLIMBO","NOCLICK","FX"})) do
        if v.prefab==name and charged(v) and Spare.Unclaimed(h,v) then return v,"ground" end
    end
end

-- Seconds until it can strike again.
function Frost.Left(root)
    local f=root.components.freezable
    if not f or not f:IsFrozen() then return 0 end
    local left=f:GetTimeToWearOff() or 0
    return f:IsThawing() and left or left+f:ResolveWearOffTime(f.wearofftime)
end

-- The kept plant whose reach covers v, if any.
function Frost.Over(v)
    if not Shade.Present() then return end
    local p,found=v:GetPosition(),nil
    Shade.VisitNearby(p,OUTER,function(root)
        if root.prefab==PLANT and not found and Access.Ward(root) and p:DistSq(root:GetPosition())>INNER^2 then found=root end
    end)
    return found
end

-- What the scythe cut and she had no time to pick up. It keeps.
local CUT={cutgrass=true,cutreeds=true,twigs=true}
function Frost.Loose(root)
    local p,list=root:GetPosition(),{}
    for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,OUTER,{"_inventoryitem"},{"INLIMBO","NOCLICK","FX","fire","smolder"})) do
        if CUT[v.prefab] and v.components.inventoryitem.canbepickedup and p:DistSq(v:GetPosition())>INNER^2 then list[#list+1]=v end
    end
    return list
end

local function ripe(root)
    local p,n=root:GetPosition(),0
    for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,OUTER,{"pickable"},{"INLIMBO","FX","fire","smolder"})) do
        if Garden.Plants[v.prefab] and p:DistSq(v:GetPosition())>INNER^2 then n=n+1 end
    end
    return n+#Frost.Loose(root)
end

-- What the harvest there takes, the staff last. Nil when it cannot be done.
local function tools(h,root)
    if not find(h,root,"icestaff") then return end
    local p,sharp,plain=root:GetPosition(),false,false
    for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,OUTER,{"pickable"},{"INLIMBO","FX","fire","smolder"})) do
        if Garden.Plants[v.prefab] and p:DistSq(v:GetPosition())>INNER^2 then
            if Thorns.Sharp(v) then sharp=true else plain=true end
        end
    end
    local list={}
    local mail=sharp and Thorns.Tool(h)==Thorns.MAIL and find(h,root,Thorns.MAIL)~=nil
    if mail then list[1]=Thorns.MAIL end
    if (plain or not mail) and find(h,root,Thorns.SCYTHE) then list[#list+1]=Thorns.SCYTHE end
    if #list==0 then return end
    list[#list+1]="icestaff"
    return list
end

local function fit(h)
    local c=h.actor.components
    return TheWorld.state.isday and c.health:GetPercent()>=.8 and c.hunger:GetPercent()>.3
        and not c.temperature:IsFreezing() and not c.temperature:IsOverheating()
        and not h.actor:HasTag("groggy") and not (c.rider and c.rider:IsRiding())
end

-- Whether a ripe plant under the kept Brightshade is worth going for now.
function Frost.Ready(h,root)
    local left=Frost.Left(root)
    if left>0 then return left>LEAVE end
    if fired[root] or (h.frostRetry or 0)>GetTime() then return false end
    local seen=h.frostSeen
    if not seen or seen.root~=root or GetTime()-seen.at>2 then
        seen={root=root,at=GetTime()}
        seen.ok=fit(h) and ripe(root)>=WORTH and tools(h,root)~=nil
        h.frostSeen=seen
    end
    return seen.ok
end

-- The tools and a slot for what she reaps. Picking the scythe up filled the
-- pack, the harvest waited for room, and the scythe was put away to make it:
-- twenty times over (SV1).
function Frost.Room(h,root)
    local slots=1
    for _,name in ipairs(tools(h,root) or {}) do
        local _,where=find(h,root,name)
        if where~="carried" then slots=slots+1 end
    end
    return h:freeSlots()>=slots,slots
end

-- A ripe plant that only the kept Brightshade closes off.
function Frost.Offers(h,v)
    if not h.materialHome or not Garden.Plants[v.prefab] then return false end
    local root=Frost.Over(v)
    return root~=nil and Frost.Ready(h,root)
end

local function walk(h,q,valid,step)
    local a=BufferedAction(h.actor,nil,ACTIONS.WALKTO,nil,q)
    a.wickerStep,a.validfn=step,valid
    h.submit(a,function() h.frostRetry=GetTime()+120 end)
    return true
end

-- Go in: for these seconds neither the plant's reach nor its vine turns her back.
local function dash(h,root,seconds)
    h.actor._wickerFrostRoot=root
    Shade.Waive(root,seconds)
    h.actor._wickerFrostDash=GetTime()+seconds
    h.actor._wickerHeapDash=GetTime()+seconds
end

-- Stand just outside its reach, on the side of `goal`. Nil when already there or
-- already going in.
local function edge(h,root,goal,wanted)
    local actor=h.actor
    local p,q=actor:GetPosition(),root:GetPosition()
    if Shade.Waived(root) then return end
    local out=(goal-q):GetNormalized()
    if p:Dist(q)<=EDGE+1.5 and (p-q):GetNormalized():Dot(out)>.7 then return end
    local Nav=require("wicker_land_navigation")
    local base=math.atan2(out.z,out.x)
    for i=0,8 do
        local a=base+(i%2==0 and 1 or -1)*math.ceil(i/2)*math.pi/8
        local spot=q+Vector3(math.cos(a)*EDGE,0,math.sin(a)*EDGE)
        if Nav.Clearance(actor,spot) and not Shade.Near(spot) then
            if p:DistSq(spot)<=1.5^2 then return end
            return walk(h,spot,wanted,"APPROACH_KEPT_SHADE")
        end
    end
    h.frostRetry=GetTime()+240
    return false
end

-- Bring one of the tools. True when she holds it.
local function bring(h,root,name,wanted)
    local item,where=find(h,root,name)
    if not item then return false,false end
    if where=="carried" then
        -- Hers until the job is done: put away, it was fetched again each time.
        h.packedFor=h.packedFor or {}
        h.packedFor[item.GUID]=GetTime()+60
        return true
    end
    if where=="stock" then return false,h:fetch(name,1,wanted,function(i) return i==item end) end
    local p=item:GetPosition()
    if p:Dist(root:GetPosition())<=OUTER+.5 then
        local step=edge(h,root,p,wanted)
        if step~=nil then return false,step end
        if not Shade.Waived(root) then
            h.frostDash=(h.frostDash or 0)+1
            if h.frostDash>4 then h.frostDash,h.frostRetry=0,GetTime()+480; return false,false end
            dash(h,root,7)
        end
    end
    local a=h:pickup(item,wanted,nil,name=="icestaff" and "PICK_UP_ICE_STAFF" or "PICK_UP_FOR_THORNS",true)
    return false,a
end

-- The plant is frozen: sweep, gather what fell close by, sweep again. Nothing
-- else is begun until it stirs: a trip to the chest took fifteen of the twenty
-- seconds, and 45 grass stayed at its foot (SV1).
function Frost.Reap(h,root,v,wanted)
    local actor=h.actor
    actor._wickerFrostRoot=root
    actor._wickerFrostDash=GetTime()+math.max(0,Frost.Left(root)-LEAVE)
    local best,d
    for _,item in ipairs(Frost.Loose(root)) do
        local n=actor:GetDistanceSqToInst(item)
        if n<=4^2 and (not d or n<d) and h:available(item) and actor.components.inventory:CanAcceptCount(item,1)>0 then best,d=item,n end
    end
    if best then return h:pickup(best,function() return Frost.Left(root)>1 end,nil,"GATHER_FROZEN_HARVEST") end
    -- Armor left at home is not fetched now: the scythe, if she has it, will do.
    local function has(name) local _,where=find(h,root,name) return where=="carried" end
    if Thorns.Sharp(v) and Thorns.Tool(h)==Thorns.MAIL and has(Thorns.MAIL) then return Thorns.Work(h,v,wanted,Thorns.MAIL) end
    if has(Thorns.SCYTHE) then return Thorns.Work(h,v,wanted,Thorns.SCYTHE) end
    return not Thorns.Sharp(v) and h:action(v,ACTIONS.PICK,nil,wanted) or false
end

-- A native ATTACK completes before the projectile lands. Both jobs
-- share one shot per freeze cycle. Only a real thaw rearms the staff.
local function rearm(root)
    fired[root]=nil
    root:RemoveEventCallback("unfreeze",rearm)
end
local function shoot(h,root,v,wanted,forStock)
    local actor=h.actor
    local staff,where=find(h,root,"icestaff")
    if where~="carried" or not wanted() then return false end
    local reach=actor.components.combat.attackrange+(staff.components.weapon.attackrange or 0)+root:GetPhysicsRadius(0)-1
    if actor:GetPosition():Dist(root:GetPosition())>reach then
        local step=edge(h,root,v:GetPosition(),wanted)
        if step~=nil then return step end
    else dash(h,root,4) end
    if not staff.components.equippable:IsEquipped() then return h:inventoryAction(staff,ACTIONS.EQUIP,wanted,"EQUIP_ICE_STAFF") end
    -- The shot itself is refused a road to the plant's foot. She steps into the
    -- staff's range, and from there it needs none.
    local p,q=actor:GetPosition(),root:GetPosition()
    if p:Dist(q)>reach then
        dash(h,root,5)
        local spot=q+(p-q):GetNormalized()*(reach-.5)
        if not require("wicker_land_navigation").Clearance(actor,spot) or Shade.Near(spot) then h.frostRetry=GetTime()+60; return false end
        return walk(h,spot,wanted,"STEP_INTO_STAFF_RANGE")
    end
    if fired[root] then return false end
    if not Access.OneShot(root,staff) then
        -- The eye alone stops at 70% resistance. A new vine redirects
        -- coldness to its root after the next native targeting tick.
        -- Yield in staff range once, with no action or fuel receipt.
        if not forStock or p:DistSq(q)<=INNER^2 or p:DistSq(q)>TUNING.LUNARTHRALL_PLANT_RANGE^2 then return false end
        local aim,ward=h.frostAim,Access.Ward(root)
        if not ward then return false end
        if not aim or aim.root~=root or aim.ice~=ward.ice then
            aim={root=root,ice=ward.ice,untilTime=GetTime()+2}
            h.frostAim=aim
        end
        if GetTime()<aim.untilTime then return "continue" end
        return false
    end
    h.frostAim=nil
    if not Shade.Waived(root) then dash(h,root,4) end
    local a=BufferedAction(actor,root,ACTIONS.ATTACK)
    a.wickerStandoff=reach+1
    a.wickerStep,a.wickerShadeFight,a.wickerEffect="FREEZE_KEPT_SHADE",true,false
    a.wickerCombat={target=root,weapon=staff,onConfirmed=function() end}
    a.validfn=function()
        return wanted() and staff:IsValid() and charged(staff) and staff.components.equippable:IsEquipped()
            and Access.OneShot(root,staff) and not fired[root]
    end
    a:AddSuccessAction(function()
        if root:IsValid() and not fired[root] then
            fired[root]=true
            root:ListenForEvent("unfreeze",rearm)
        end
        a.wickerCombat.freezeUntil=GetTime()+1.5
    end)
    h.submit(a,function() h.frostRetry=GetTime()+60 end)
    return true
end

-- Freeze the plant so v can be reaped. False when nothing can be done.
function Frost.Freeze(h,root,v)
    local function wanted() return root:IsValid() and not fired[root] and Access.Ward(root) and Frost.Left(root)<=0 and v:IsValid() and v:HasTag("pickable") and fit(h) end
    if not wanted() then return false end
    local room,slots=Frost.Room(h,root)
    if not room then
        if require("wicker_storage").ShedGear(h,wanted,"the frozen harvest",slots,nil,TOOLS) then return true end
        h.frostRetry=GetTime()+240
        return false
    end
    -- Armor and scythe first: there is no time to fetch them once the plant is
    -- frozen. The staff last, and it is used from where she picks it up.
    local list=tools(h,root)
    if not list then h.frostRetry=GetTime()+240; return false end
    for _,name in ipairs(list) do
        local has,acted=bring(h,root,name,wanted)
        if not has then return acted end
    end
    -- The armor goes on outside the plant's reach, and her pack waits there.
    local mail=list[1]==Thorns.MAIL and find(h,root,Thorns.MAIL)
    if mail and not mail.components.equippable:IsEquipped() then
        local step=edge(h,root,v:GetPosition(),wanted)
        if step~=nil then return step end
        if Thorns.Don(h,mail,wanted,{voidcloth_scythe=true,icestaff=true}) then return true end
        h.frostRetry=GetTime()+240
        return false
    end
    return shoot(h,root,v,wanted)
end
-- A dash for the staff temporarily waives path avoidance. That is never
-- permission to open a chest. Allow time to approach, transfer and
-- get clear even if the ward stops cooling the plant.
function Frost.StockAccess(h,box)
    local p=box:GetPosition()
    local root,blocked
    Shade.VisitNearby(p,OUTER,function(v)
        local distance=p:DistSq(v:GetPosition())
        local radius=v.prefab==PLANT and TUNING.LUNARTHRALL_PLANT_RANGE or Shade.Radius(v,"box")
        if not radius or distance>radius^2 then return end
        local r=Access.Root(v)
        if not r or root and root~=r or v==r and distance<=6^2 then blocked=true end
        root=r
    end)
    if blocked then return false end
    if not root then return true end
    if not Access.Ward(root) then return false end
    if p:DistSq(root:GetPosition())>TUNING.LUNARTHRALL_PLANT_RANGE^2 then return false end
    local left=Frost.Left(root)
    if left<=0 then return false,root end
    local speed=h.actor.components.locomotor:GetRunSpeed()
    local distance=h.actor:GetPosition():Dist(p)+EDGE-p:Dist(root:GetPosition())
    return speed>0 and left>LEAVE+distance/speed
end

-- A protected chest can hold fuel or summer supplies. Only the staff and
-- space for the goods are needed. Recheck demand until the actual cast.
function Frost.OpenStock(h,root,box,needed,inspect)
    local function wanted()
        if not root:IsValid() or fired[root] or not box:IsValid() or not needed() or not fit(h)
            or (h.frostRetry or 0)>GetTime() or (h.retry[box] or 0)>GetTime()
            or not require("wicker_inventory").Openable(h,box) then return false end
        local _,guard=Frost.StockAccess(h,box)
        if guard~=root then return false end
        local p=box:GetPosition()
        if require("wicker_route_hazards").At(p.x,p.z,"box",true) then return false end
        local f=root.components.freezable
        return f and f.coldness>0
    end
    if not wanted() then return false end
    local staff,where=find(h,root,"icestaff")
    if not staff then return false end
    -- Native PICKUP equips an unrestricted ground staff into an empty
    -- hand. The next decision checks the actual free slot after pickup.
    local eq=staff.components.equippable
    local auto=where=="ground" and eq and h.actor:HasTag("player") and not eq:IsRestricted(h.actor)
        and not h.actor.components.inventory:GetEquippedItem(eq.equipslot)
    if h:freeSlots()<((where=="carried" or auto) and 1 or 2) then return false end
    if inspect then return true end
    local held,acted=bring(h,root,"icestaff",wanted)
    if not held then return acted end
    return shoot(h,root,box,wanted,true)
end
return Frost
