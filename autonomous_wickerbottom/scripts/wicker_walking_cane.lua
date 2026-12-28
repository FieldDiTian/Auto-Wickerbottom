local Dark=require("wicker_dark")
local Rain=require("wicker_rain")
local Climate=require("wicker_climate")
local Knowledge=require("wicker_knowledge")
local Spare=require("wicker_spare_gear")
local Storage=require("wicker_inventory")
local Cane={}
local label="EQUIP_WALKING_CANE"
local ordinary={return_home=true,scout_pig_king=true,gold_trade=true,gather=true,harvest=true,store=true}

local function machine()
    local survivor=TheWorld.components.wicker_survivor
    return survivor and survivor.machine
end

local function speed(item)
    local eq=item and item.components.equippable
    return eq and eq:GetWalkSpeedMult() or 1
end

local function usable(h,item)
    if not item or item.prefab~="cane" or not item:IsValid() then return false end
    local c=item.components
    local eq,ii=c.equippable,c.inventoryitem
    local user=c.linkeditem and c.linkeditem:GetOwnerUserID()
    return ii and not ii.islockedinslot and not c.curseditem and eq and eq.equipslot==EQUIPSLOTS.HANDS
        and not eq:IsRestricted(h.actor) and (not user or user==h.actor.userid) and speed(item)>1
end

local function freeHand(h,s)
    if not s or s.need or s.danger or s.retreat or s.raid or s.hounds or s.prepare
        or s.holdShelter or s.holdNightLight or s.treatment or h.openGate then return false end
    local actor=h.actor
    local c=actor and actor.components
    if not c or not c.playeractionpicker or not c.inventory or not actor.IsInLight then return false end
    local inv=c.inventory
    if actor:HasTag("playerghost") or c.rider and c.rider:IsRiding()
        or inv:IsHeavyLifting() or inv:GetActiveItem() or Dark.Unsafe(actor)
        or c.health and (c.health:IsDead() or c.health.takingfiredamage)
        or c.combat and c.combat.target then return false end
    local hounds=TheWorld.components.hounded
    if hounds and (hounds:GetWarning() or hounds:GetAttacking()) then return false end
    local hand=inv:GetEquippedItem(EQUIPSLOTS.HANDS)
    if hand then
        local gear=hand.components
        if hand.prefab=="cane" or gear.curseditem or gear.inventoryitem.islockedinslot or gear.equippable.preventunequipping
            or Dark.NeedsEquippedLight(actor,hand,nil) or (gear.waterproofer or gear.insulator) and
                (Rain.NeedsWornCover(actor,hand) or Climate.NeedsCover(h,hand)) then return false end
    end
    local w=h.workTool
    local m=machine()
    if w and hand==w.item and m and m:OwnsTool(w.task)
        -- Tilling records a ground point instead of a target entity.
        and (w.target and w.target:IsValid() or not w.target and w.point) and (not w.valid or w.valid()) then return false end
    return true
end

-- House stock includes the overflow backpack and accessible, player-placed
-- stores. A reserved spare is still counted when deciding if another can be worn.
local function inventory(h)
    local count,held,stored=0,nil,nil
    h:eachStock(function(item,carried)
        if usable(h,item) then
            count=count+1
            if h:available(item) then
                if carried then held=held or item
                elseif not stored then
                    local owner=item.components.inventoryitem.owner
                    local box=owner and owner.components.container
                    if box and box.canbeopened~=false and not box.readonlycontainer and h:available(owner) then stored=item end
                end
            end
        end
    end)
    return count,held,stored
end

-- Native EQUIP swaps the torch into the slot vacated by the cane. Only
-- use one already carried, with the same restrictions as a walking leg.
function Cane.Carried(h)
    local inv=h.actor.components.inventory
    if not inv:Has("cane",1) or inv:IsHeavyLifting() or inv:GetActiveItem() then return end
    local n,v=inventory(h)
    if n>h:reserved("cane") then return v end
end

local function nearHome(s)
    return s.home and (s.homeDistance or math.huge)<=Storage.RADIUS
end

local function busyStoreHasCane(h)
    for _,v in ipairs(h.stores or {}) do
        if Storage.AtHome(h,v,h.materialHome) then
            local box=v.components.container
            if box and box:IsOpenedByOthers(h.actor) and box:FindItem(function(item) return usable(h,item) end) then return true end
        end
    end
end

local function plan(kind,item,distance)
    local target=kind=="fetch" and item.components.inventoryitem.owner or item
    return {kind=kind,item=item,entity=target,distance=distance,eta=2,
        reason=kind=="equip" and "equip the carried walking cane" or kind=="pickup" and "collect a spare walking cane"
            or kind=="fetch" and "take a spare walking cane from home" or "make a walking cane from available stock"}
end

-- The tusk in her pack makes way for the cane. Counted as a full pack, the tusk
-- went back to its chest each time she had fetched it (SV1).
local function room(h)
    return h:canReceive("cane") or h.actor.components.inventory:Has("walrus_tusk",1) and true or false
end

-- Holding a cane takes a free hand and no other job. Making one does not. With
-- three tusks in the chest those checks let it through five times in ten days,
-- never when it could be done, and she met the Deerclops without it (SV1).
Cane.RECHECK=5
local function make(h,s,making)
    local actor=h.actor
    local c=actor and actor.components
    if not s or s.need or s.danger or s.retreat or s.raid or s.hounds or s.holdShelter or s.treatment or h.openGate
        or not nearHome(s) or not c or not c.builder or not c.inventory or not actor.IsInLight
        or actor:HasTag("playerghost") or c.rider and c.rider:IsRiding() or c.inventory:IsHeavyLifting()
        or c.combat and c.combat.target or Dark.Unsafe(actor) then return end
    local now=GetTime()
    local last=h.caneMake
    local count=inventory(h)
    if count>0 then return end
    if not making and last and now>=last.at and now-last.at<Cane.RECHECK then return last.plan end
    local p
    if h:reserved("cane")==0 and not busyStoreHasCane(h) and Knowledge.Plan(h,"cane",false,true) then
        if room(h) then p=plan("craft",nil,0)
        elseif h.needRoom and now-(h.caneRoom or -math.huge)>60 then
            -- Ask the storage chore for one slot, as other blocked jobs do.
            h.caneRoom=now
            local tusk
            h:eachStock(function(v,held) if v.prefab=="walrus_tusk" and not held then tusk=tusk or v end end)
            if tusk then h:needRoom(tusk) end
        end
    end
    h.caneMake={at=now,plan=p}
    return p
end

function Cane.Observe(h,s,rows)
    local m=machine()
    local active=m and m:Current()
    local making=active and active.id=="prepare_walking_cane"
    if active and not making or not freeHand(h,s) then return make(h,s,making) end
    local hspeed=speed(h.actor.components.inventory:GetEquippedItem(EQUIPSLOTS.HANDS))
    local count,held,stored=inventory(h)
    local keep=h:reserved("cane")
    if held and count>keep then
        if speed(held)>hspeed then return plan("equip",held,0) end
        return
    end
    if hspeed>1 then return end
    local function acceptable(v) return usable(h,v) and 1 or nil end
    if rows and count+1>keep then
        Spare.Each(h,acceptable,function(v)
            rows[#rows+1]=plan("pickup",v,math.sqrt(h.actor:GetDistanceSqToInst(v)))
        end)
    else
        local loose=Spare.Find(h,acceptable)
        if loose and count+1>keep then return plan("pickup",loose,math.sqrt(h.actor:GetDistanceSqToInst(loose))) end
    end
    local atHome=nearHome(s)
    if stored and count>keep then
        local store=stored.components.inventoryitem.owner
        if atHome and h.actor.components.inventory:CanAcceptCount(stored,1)>0 and Dark.WorkAccess(h.actor,store) then
            local p=plan("fetch",stored,math.sqrt(h.actor:GetDistanceSqToInst(store)))
            if not rows then return p end
            rows[#rows+1]=p
        end
        return rows and rows[1]
    end
    if rows and rows[1] then return rows[1] end
    if count~=keep or busyStoreHasCane(h) or not h.actor.components.builder or not room(h) then return end
    if Knowledge.Plan(h,"cane",not atHome,true) then return plan("craft",nil,0) end
end

function Cane.Work(h,s)
    local rows=s.world and {}
    local p=Cane.Observe(h,s,rows)
    if not p then return false end
    if rows and rows[1] then
        local status
        p,status=require("robot/equipment").Choose(h,s,"cane",rows)
        if not p then
            if status=="budget" then return "continue" end
            return false
        end
    end
    local seen={}
    for _,r in ipairs(rows or {}) do if r.item then seen[r.item]=r.kind end end
    local function needed()
        local choices=rows and {}
        local fresh=Cane.Observe(h,s,choices)
        local selected=false
        for _,r in ipairs(choices or {}) do
            -- An additional gift, or a move to another source, changes
            -- the acquisition options. Reprice them on the next tick.
            if seen[r.item]~=r.kind then return false end
            if r.kind==p.kind and r.item==p.item then selected=true end
        end
        return selected or fresh and fresh.kind==p.kind and fresh.item==p.item
    end
    if p.kind=="equip" then return h:inventoryAction(p.item,ACTIONS.EQUIP,needed,label) end
    if p.kind=="pickup" then return Spare.Work(h,p.item,needed,"PICK_UP_WALKING_CANE") end
    if p.kind=="fetch" then
        local _,n=h.actor.components.inventory:Has("cane",1)
        return h:fetch("cane",n+1,needed,function(v) return v==p.item end)
    end
    return Knowledge.Craft(h,"cane",not nearHome(s),needed,true)
end

local expeditionWalk={BULB_SURVEY=true,BULB_TOWARD=true,BULB_HOME=true,BULB_RETURN_PATH=true}
local resourceWalk={PASTURE_RETURN=true,PASTURE_OUTBOUND=true,REVISIT_LIGHT_FLOWERS=true,
    PIG_VILLAGE_DEPART=true,PIG_VILLAGE_OUTBOUND=true,PIG_VILLAGE_RETURN=true}
local function route(h,a,task)
    if not task or task.wickerChoseHandGear or a.wickerDuelTarget or a.wickerRetreat or a.invobject or a.wickerStep=="CHANGE_APPROACH" then return false end
    local id=task.id
    local target=a.target
    if a.action==ACTIONS.WALKTO then
        -- Unlabelled resource and food-storage walks are ordinary homeward legs.
        if not ordinary[id] and not (id=="resources" and (not a.wickerStep or resourceWalk[a.wickerStep]))
            and not (id=="bulb_expedition" and expeditionWalk[a.wickerStep])
            and not (id=="food_storage" and not a.wickerStep) then return false end
    elseif not ((id=="gather" or id=="harvest" or id=="store") and target
        and (a.action==ACTIONS.PICK or a.action==ACTIONS.PICKUP or a.action==ACTIONS.HARVEST or a.action==ACTIONS.RUMMAGE)) then return false end
    if target and not target:IsValid() then return false end
    local point=target and target:GetPosition() or a:GetActionPoint()
    if point and h.actor:GetPosition():DistSq(point)>=12^2 then return point end
end

-- Return just the equipment action. The caller recomputes the original leg
-- after the native EQUIP result, including its destination and validity.
function Cane.ForWalk(h,s,a,task)
    -- Once the task itself replaces its cane with a tool or gear, keep that
    -- hand choice through subsequent positioning legs of this same task.
    if task and (a.action==ACTIONS.EQUIP or a.action==ACTIONS.UNEQUIP) then
        local item=a.invobject
        local eq=item and item.components.equippable
        if eq and eq.equipslot==EQUIPSLOTS.HANDS and item.prefab~="cane" and a.action==ACTIONS.EQUIP
            or item and item.prefab=="cane" and a.action==ACTIONS.UNEQUIP then
            a:AddSuccessAction(function() if not a.wickerCancelled then task.wickerChoseHandGear=true end end)
        end
        return
    end
    local point=route(h,a,task)
    if not point or not freeHand(h,s) then return end
    local actor=h.actor
    if not actor.components.inventory:Has("cane",1) then return end
    local count,item=inventory(h)
    if not item or count<=h:reserved("cane") or speed(item)<=speed(actor.components.inventory:GetEquippedItem(EQUIPSLOTS.HANDS))
        or not Dark.WorkAccess(actor,a.target,point) then return end
    local picker=actor.components.playeractionpicker
    local equip=h.findAction(picker:GetInventoryActions(item,false),ACTIONS.EQUIP)
        or h.findAction(picker:GetInventoryActions(item,true),ACTIONS.EQUIP)
    if not equip then return end
    local native=equip.validfn
    equip.validfn=function(act)
        if native and not native(act) or not freeHand(h,s) or not route(h,a,task) or not Dark.WorkAccess(actor,a.target,point)
            or not usable(h,item) or item.components.inventoryitem:GetGrandOwner()~=actor or not h:available(item) then return false end
        local m=machine()
        if m and m:Current()~=task then return false end
        return h:reserved("cane")==0 or inventory(h)>h:reserved("cane")
    end
    equip.wickerStep=label
    return equip
end
return Cane
