local Knowledge=require("wicker_knowledge")
local Surface=require("wicker_surface_bulbs")
local Fuel={}
-- One prefab of her stock; mock houses without the index walk it all.
local function stockOf(h,name,fn)
    if h.eachStockOf then return h:eachStockOf(name,fn) end
    h:eachStock(function(v,held) if v.prefab==name then fn(v,held) end end)
end
local BASE_RADIUS=28
local IGNORE={"INLIMBO","FX","playerghost"}
local SIGHT=21
local function worldTime()
    local state=TheWorld.state
    return ((state.cycles or 0)+(state.time or 0))*TUNING.TOTAL_DAY_TIME
end

-- PopulateWorld applies saved map component data before it spawns saved ground
-- entities. An unmarked swarm in an existing world has no reliable provenance.
function Fuel.TrackWorld(world)
    world._wickerFuelTracking=true
    local previous=world.OnPreLoad
    world.OnPreLoad=function(inst,data,...)
        inst._wickerFuelSavedWorld=true
        if previous then return previous(inst,data,...) end
    end
end

function Fuel.TrackFireflies(inst)
    inst._wickerWildFireflies=not POPULATING or TheWorld._wickerFuelTracking and not TheWorld._wickerFuelSavedWorld or false
    local previousSave,previousLoad=inst.OnSave,inst.OnLoad
    inst.OnSave=function(v,data,...)
        data.wickerWildFireflies=v._wickerWildFireflies==true
        if previousSave then return previousSave(v,data,...) end
    end
    inst.OnLoad=function(v,data,...)
        if data and data.wickerWildFireflies~=nil then v._wickerWildFireflies=data.wickerWildFireflies==true
        elseif TheWorld._wickerFuelSavedWorld then v._wickerWildFireflies=false end
        if previousLoad then return previousLoad(v,data,...) end
    end
    local function handled(v) v._wickerWildFireflies=false end
    inst:ListenForEvent("ondropped",handled)
    inst:ListenForEvent("onputininventory",handled)
    inst:ListenForEvent("onpickup",function(v,data)
        handled(v)
        v._wickerLightCollector=data and data.owner
    end)
    inst:ListenForEvent("stacksizechange",function(v,data) if data.stacksize>1 then handled(v) end end)
end

Fuel.IsSupply=require("wicker_fire_fuel").IsSupply

function Fuel.IsBulbPlant(v)
    local p=v and v:IsValid() and v.components.pickable
    return p and p.product=="lightbulb" or false
end

function Fuel.Remember(h)
    local origin=h.actor:GetPosition()
    local view=h.bulbSight
    if view and GetTime()<view.untilTime and origin:DistSq(view.origin)<9 then return view.items end
    local owner=TheWorld.components.wicker_survivor
    local patches=owner.bulbPatches or {}
    owner.bulbPatches=patches
    local seen,items={},{}
    local now=worldTime()
    for _,v in ipairs(TheSim:FindEntities(origin.x,0,origin.z,SIGHT,nil,IGNORE,{"plant","pickable","_inventoryitem"})) do
        if Fuel.IsBulbPlant(v) then
            local at=v:GetPosition()
            local key=math.floor(at.x*2+.5).."/"..math.floor(at.z*2+.5)
            seen[key]=true
            local p=v.components.pickable
            local ripe=p:CanBePicked() and p.caninteractwith and not p.stuck
            local delay=not ripe and p.targettime and p.targettime-GetTime()
            if not ripe and not delay and p.regentimerexists and p.regentimerexists(v) then delay=p.getregentimertime(v) end
            if ripe or delay and delay>0 then patches[key]={x=at.x,z=at.z,ready=now+(delay or 0),amount=p.numtoharvest or 1}
            else patches[key]=nil end
            if ripe then items[#items+1]=v end
        elseif v.prefab=="lightbulb" or v.prefab=="fireflies" or v.prefab=="slurtleslime" then
            items[#items+1]=v
        end
    end
    for key,p in pairs(patches) do
        if not seen[key] and (origin.x-p.x)^2+(origin.z-p.z)^2<=(SIGHT-3)^2 then patches[key]=nil end
    end
    h.bulbSight={items=items,origin=origin,untilTime=GetTime()+2}
    return items
end

-- Two trail charges remain usable even if a new lamp is crafted from home
-- supplies. A depleted lamp needs extra fruit to reach two thirds of its
-- native capacity without consuming those charges or a teammate's reserve.
-- Refillable light gear she carries or wears (wicker_light_gear).
local function refillables(h)
    local Gear=require("wicker_light_gear")
    local list,seen={},{}
    local function add(v)
        if not seen[v] and Gear.Refillable(v) then seen[v]=true;list[#list+1]=v end
    end
    for _,v in pairs(h.actor.components.inventory.equipslots or {}) do add(v) end
    if h.eachStock then h:eachStock(function(v,held) if held then add(v) end end) end
    return list
end

function Fuel.BulbReserve(h)
    local refill=0
    for _,item in ipairs(refillables(h)) do
        local f=item and item.components.fueled
        if f and (TUNING.MED_LARGE_FUEL or 0)>0 then
            local value=TUNING.MED_LARGE_FUEL*(f.bonusmult or 1)
            if value>0 then refill=math.max(refill,math.ceil((f.maxfuel*.65-f.currentfuel)/value)) end
        end
    end
    return h:reserved("lightbulb")+2+refill
end

local GROUP=40
local function bulbSample(h)
    local sample=h:held("lightbulb")
    if not sample or sample.skinname then
        sample=nil
        stockOf(h,"lightbulb",function(v) if not sample and not v.skinname then sample=v end end)
    end
    return sample
end

-- CanAcceptCount(item,80) assumes the incoming entity is already a stack
-- of 80 and returns 80 for a single empty slot. Fresh picks arrive as normal
-- stacks. Count actual slots and the remaining space in compatible piles.
local function slotRoom(c,sample,stockFilter)
    if not c or c.readonlycontainer then return 0 end
    local stack=sample and sample.components.stackable
    local limit=stack and (stack.originalmaxsize or stack.maxsize) or TUNING.STACK_SIZE_SMALLITEM or GROUP
    local room=0
    for i=1,c:GetNumSlots() do
        local v=c:GetItemInSlot(i)
        local accepted=sample and c:CanTakeItemInSlot(sample,i) or not sample and (not c.itemtestfn or c.itemtestfn==stockFilter)
        if accepted then
            if not v then
                room=room+(c.acceptsstacks==false and 1 or c.infinitestacksize and 2*GROUP or limit)
            elseif v.prefab=="lightbulb" and not v.skinname then
                local s=v.components.stackable
                if s and sample and s:CanStackWith(sample) then room=room+s:RoomLeft() end
            end
        end
    end
    return room
end

local function coldRoom(h,sample)
    local stores=require("wicker_inventory")
    local config=package.loaded.containers
    local icebox=config and config.params and config.params.icebox
    local room=0
    for _,v in ipairs(h.stores or {}) do
        if v.prefab=="icebox" then
            local c=stores.Usable(h,v)
            if c then room=room+slotRoom(c,sample,icebox and icebox.itemtestfn) end
        end
    end
    return room
end

local function packRoom(h,sample)
    local inv=h.actor.components.inventory
    return slotRoom(inv,sample)+slotRoom(inv:GetOverflowContainer(),sample)
end
function Fuel.BulbPackRoom(h) return packRoom(h,bulbSample(h)) end

function Fuel.BulbGoal(h)
    local configured=h:target("lightbulb",nil)
    if configured==nil then configured=coldRoom(h,bulbSample(h))>0 and GROUP*2 or 6 end
    return math.max(Fuel.BulbReserve(h),configured)
end

local function stockAge(h,counts,horizon)
    local total=counts and counts.lightbulb or 0
    local expiring=0
    h:eachStock(function(v)
        if v.prefab=="lightbulb" then
            local n=v.components.stackable and v.components.stackable:StackSize() or 1
            if not counts then total=total+n end
            local p=v.components.perishable
            if p and p.perishremainingtime then
                local holder=v.components.inventoryitem.owner or h.actor
                local rate=require("wicker_perish").PerishRate(h.actor,v,holder)
                if rate>0 and p.perishremainingtime<=rate*(horizon or TUNING.SEG_TIME) then expiring=expiring+n end
            end
        end
    end)
    return total,expiring
end

function Fuel.BulbGap(h,counts)
    if h.playerOrder and h.playerOrder.kind=="bulbs" then return h.playerOrder.remaining end
    local goal=Fuel.BulbGoal(h)
    if counts and (counts.lightbulb or 0)<goal then return goal-(counts.lightbulb or 0) end
    local total,expiring=stockAge(h,counts)
    -- Replace a nearly rotten stack once. Its visible units still cap the
    -- extra stock at the lighting reserve while waiting for native spoilage.
    return math.max(0,math.min(goal-total+expiring,goal+Fuel.BulbReserve(h)-total))
end

local function stacks(pack,cold,limit)
    if math.min(pack,cold)<GROUP then return 0,pack,cold end
    return math.min(pack,cold,limit)>=2*GROUP and 2*GROUP or GROUP,pack,cold
end

-- One recharge is the departure trigger, not the size of the harvest.
function Fuel.LightingBatch(h,counts)
    local target=h:target("lightbulb",2*GROUP)
    if target==0 then return 0,0,0 end
    local charge=0
    for _,lamp in ipairs(refillables(h)) do
        local f=lamp.components.fueled
        local per=(TUNING.MED_LARGE_FUEL or 0)*(f.bonusmult or 1)
        if per>0 then charge=math.max(charge,math.ceil(f.maxfuel/per)) end
    end
    if charge==0 then return 0,0,0 end
    local total,expiring=stockAge(h,counts,TUNING.TOTAL_DAY_TIME)
    local usable=total-expiring-h:reserved("lightbulb")
    if usable>=charge then return 0,0,0 end
    local sample=bulbSample(h)
    local pack,cold=packRoom(h,sample),coldRoom(h,sample)
    return stacks(pack,cold,target)
end

function Fuel.ExpeditionBatch(h,counts)
    local target=h:target("lightbulb",2*GROUP)
    local o=h.playerOrder
    if target==0 and not (o and o.kind=="bulbs") then return 0,0,0 end
    local sample=bulbSample(h)
    local pack,cold=packRoom(h,sample),coldRoom(h,sample)
    if o and o.kind=="bulbs" then
        local deliver=math.min(o.remaining,cold)
        if deliver<=0 then return 0,pack,cold end
        -- Storage retains two fuel charges for a carried lamp. Plan the
        -- new harvest against the actual bag, and limit only the delivery
        -- portion by refrigerator space.
        local reserve=#refillables(h)>0 and 2 or 0
        local _,carried=h.actor.components.inventory:Has("lightbulb",1)
        local collect=math.max(0,deliver+reserve-carried)
        return math.min(80,pack,collect),pack,cold
    end
    target=math.max(target,Fuel.BulbReserve(h))
    local total,expiring=stockAge(h,counts)
    local deficit=target-(total-expiring)
    local trigger=math.min(GROUP,math.max(1,math.ceil(target/2)))
    if deficit<trigger then return 0,pack,cold end
    return stacks(pack,cold,deficit)
end

local function needed(h)
    local hat=h:held("minerhat")
    if not hat or not hat.components.fueled then return end
    local f=hat.components.fueled
    local owned={}
    local spare=0
    h:eachStock(function(v)
        if Fuel.IsSupply(hat,v) then
            owned[v.prefab]=(owned[v.prefab] or 0)+(v.components.stackable and v.components.stackable:StackSize() or 1)
        end
    end)
    for name,n in pairs(owned) do spare=spare+math.max(0,n-h:reserved(name)) end
    -- One spare charge allows refuelling in the field. An accepted item in
    -- shared storage can already supply the existing refuelling task.
    if spare==0 and f:GetPercent()<.65 then return hat end
end

local function unclaimed(v)
    return v.components.inventoryitem and not v.components.inventoryitem.owner and not v:IsInLimbo()
end

local function nearSettlement(v,home)
    local p=v:GetPosition()
    if p:DistSq(home)<=BASE_RADIUS^2 then return true end
    return #TheSim:FindEntities(p.x,0,p.z,12,{"structure"},IGNORE)>0
end

local function safeLeg(a,b,actor)
    if not TheWorld.Map:IsPassableAtPoint(b:Get()) or require("wicker_land_navigation").NearHole(TheWorld.Map,b) then return false end
    if not TheWorld.Pathfinder:IsClear(a.x,0,a.z,b.x,0,b.z,{ignorewalls=false,ignorecreep=true,allowocean=false}) then return false end
    local dx,dz=b.x-a.x,b.z-a.z
    local length=a:Dist(b)
    local n=math.max(1,math.ceil(length/6))
    for i=0,n do
        local t=i/n
        if not TheWorld.Map:IsPassableAtPoint(a.x+dx*t,0,a.z+dz*t) then return false end
    end
    local here=actor:GetPosition()
    for _,v in ipairs(TheSim:FindEntities(here.x,0,here.z,SIGHT,nil,IGNORE,
        {"hostile","fire","tentacle","_combat"})) do
        if v~=actor and (v:HasTag("fire") and not v:HasTag("campfire") or v:HasTag("tentacle")
            or not require("wicker_brightshade").Frozen(v) and (v:HasTag("hostile")
            or v.components.combat and v.components.combat.target==actor)) then
            local p=v:GetPosition()
            local t=math.max(0,math.min(1,((p.x-a.x)*dx+(p.z-a.z)*dz)/math.max(.001,length*length)))
            if (a.x+dx*t-p.x)^2+(a.z+dz*t-p.z)^2<=7^2 then return false end
        end
    end
    return true
end

local function duration(item)
    local f=item and item.components.fueled
    if f and not f:IsEmpty() then return f.currentfuel/math.max(.01,f.rate*f.rate_modifiers:Get()) end
    return 0
end

local function nightGear(h,seconds,usesHands)
    local actor,inv=h.actor,h.actor.components.inventory
    local head=inv:GetEquippedItem(EQUIPSLOTS.HEAD)
    local body=inv:GetEquippedItem(EQUIPSLOTS.BODY)
    local hand=inv:GetEquippedItem(EQUIPSLOTS.HANDS)
    local Gear=require("wicker_light_gear")
    if TheWorld.state.isfullmoon and not TheWorld:HasTag("cave") then return true end
    -- Worn off the hands (a hat, the body slot), light gear keeps shining
    -- while she works; light in her hands counts only when they stay free.
    for _,v in ipairs({head,body}) do
        if Gear.On(v) and Gear.Seconds(v)>=seconds then return true end
    end
    if actor.components.playervision and actor.components.playervision:HasNightVision()
        and not Gear.OwnNightVision(actor) then return true end
    if not usesHands and hand and Gear.On(hand) and Gear.Seconds(hand)>=seconds then return true end
    local light=inv:FindItem(function(v)
        local eq=v.components.equippable
        return Gear.Is(v) and eq and eq.equipslot~=EQUIPSLOTS.HANDS and Gear.Seconds(v)>=seconds
    end)
    return light~=nil,light
end

local function source(h,s,v,hat,gap)
    if not v:IsValid() or not h:available(v) or v:IsInLimbo() then return end
    local p=v.components.pickable
    if gap>0 and p and p.product=="lightbulb" and p:CanBePicked() and p.caninteractwith and not p.stuck
        and h:canReceive("lightbulb") then return "pick","lightbulb" end
    if not unclaimed(v) or h.actor.components.inventory:CanAcceptCount(v,1)<1 then return end
    if v.prefab=="lightbulb" then
        if gap>0 and v.components.inventoryitem.canbepickedup~=false then return "pickup",v.prefab end
        return
    end
    if not Fuel.IsSupply(hat,v) then return end
    if v.prefab=="slurtleslime" then return "pickup",v.prefab end
    if v.prefab=="fireflies" and v._wickerWildFireflies and TheWorld.state.isnight and not nearSettlement(v,s.home) then
        local w=v.components.workable
        if w and w:CanBeWorked() and w:GetWorkAction()==ACTIONS.NET then return "catch","fireflies" end
    end
end

local function trip(h,s,v,method,site)
    local actor=h.actor
    local a,b=actor:GetPosition(),site or v:GetPosition()
    local out=a:Dist(b)/math.max(1,actor.components.locomotor:GetRunSpeed())
    local back=b:Dist(s.home)/math.max(1,actor.components.locomotor:GetRunSpeed())
    local seconds=(out+back)*1.4+8
    local hounds=TheWorld.components.hounded
    if s.hounds or hounds and (hounds:GetWarning() or hounds:GetAttacking()) then return end
    -- Return to the actor's side of the solid hearth, not its collision centre.
    local dist=math.max(1,b:Dist(s.home))
    local endPoint=Vector3(s.home.x+2*(b.x-s.home.x)/dist,0,s.home.z+2*(b.z-s.home.z)/dist)
    if not safeLeg(a,b,actor) or not safeLeg(b,endPoint,actor) then return end
    local clock=TheWorld.net and TheWorld.net.components.clock
    local untilNight=not TheWorld.state.isnight and clock and clock:GetTimeUntilPhase("night")
    local night=TheWorld:HasTag("cave") or TheWorld.state.isnight or not untilNight or seconds>=untilNight
    local dark=require("wicker_dark")
    if dark.BrightNightForecast() and (not TheWorld.state.isnight or dark.Moonlit(actor)) then night=false end
    if method=="catch" and clock and out*1.4+2>=clock:GetTimeUntilPhase("day") then return end
    local light
    if night then
        local safe
        safe,light=nightGear(h,seconds,method=="catch")
        if not safe then return end
    end
    return seconds,light
end

local function option(h,s,v,hat,gap)
    local method,name=source(h,s,v,hat,gap)
    if not method then return end
    local seconds,light=trip(h,s,v,method)
    if not seconds then return end
    if method=="catch" and not Knowledge.FindTool(h,ACTIONS.NET) and not Knowledge.Plan(h,"bugnet") then return end
    return {kind="light_fuel",entity=v,item=name,method=method,gear=light,roundTrip=seconds,
        seconds=3,distance=h.actor:GetPosition():Dist(v:GetPosition()),urgency=method=="catch" and 62 or hat and 73 or 57,
        reason=method=="catch" and "net wild fireflies for the miner hat" or name=="lightbulb" and "gather lightbulbs for home lighting"
            or "restock accessible miner hat fuel"}
end

local function shortPickup(h,s,v)
    return h.actor:GetPosition():DistSq(v:GetPosition())<=8^2 or (s.counts.lightbulb or 0)<Fuel.BulbReserve(h)
end
function Fuel.NearbyBulbs(h,s)
    for _,v in ipairs(Fuel.Remember(h)) do
        if v:IsValid() and (Fuel.IsBulbPlant(v) or v.prefab=="lightbulb") and shortPickup(h,s,v) then
            local method=source(h,s,v,nil,1)
            if method and trip(h,s,v,method) then return true end
        end
    end
    return false
end

function Fuel.Observe(h,s,area,choices)
    if not s.home then return end
    local commanded=h.playerOrder and h.playerOrder.kind=="bulbs"
    local hat=not commanded and needed(h) or nil
    local gap=Fuel.BulbGap(h,s.counts)
    local view=Fuel.Remember(h)
    local bulk=Surface.Observe(h,s,Fuel,view,trip,choices)
    if bulk then return bulk end
    if not hat and gap<=0 then return end
    local best,checked=nil,{}
    local loc=h.actor:GetPosition()
    local function consider(v)
        if checked[v] or not v:IsValid() or loc:DistSq(v:GetPosition())>SIGHT^2 then return end
        checked[v]=true
        if (Fuel.IsBulbPlant(v) or v.prefab=="lightbulb") and not commanded and not shortPickup(h,s,v) then return end
        local p=option(h,s,v,hat,gap)
        if choices and p then choices[#choices+1]=p end
        if p and (not best or p.urgency>best.urgency or p.urgency==best.urgency and p.distance<best.distance) then best=p end
    end
    for _,v in ipairs(area) do consider(v) end
    for _,v in ipairs(view) do consider(v) end
    return best
end

function Fuel.Work(h,s,plan)
    if plan.surfaceBatch then return Surface.Work(h,s,plan,Fuel,trip) end
    local v=plan.entity
    local function feasible()
        local hat=needed(h)
        if source(h,s,v,hat,Fuel.BulbGap(h))==plan.method then return trip(h,s,v,plan.method) end
    end
    local seconds,gear=feasible()
    if not seconds then return false end
    local function stillNeeded()
        local time,equipFirst=feasible()
        return time~=nil and equipFirst==nil
    end
    if gear then return h:inventoryAction(gear,ACTIONS.EQUIP) end
    if plan.method=="pickup" then return h:pickup(v,stillNeeded) end
    local inv=h.actor.components.inventory
    local _,before=inv:Has(plan.item,1)
    local function confirmed(action)
        local _,after=inv:Has(plan.item,1)
        if after<=before then return false end
        if plan.method=="catch" then
            if v:IsValid() then return v.components.inventoryitem:IsHeldBy(h.actor) end
            return v._wickerLightCollector==h.actor
        end
        return action~=nil and action.wickerPicked==true and (not v:IsValid() or not v.components.pickable:CanBePicked())
    end
    if plan.method=="pick" then return h:action(v,ACTIONS.PICK,nil,stillNeeded,confirmed,"PICK_LIGHT_FUEL") end
    local net,own,loose,blocked=Knowledge.FindTool(h,ACTIONS.NET)
    if not net then
        if blocked then h:needRoom(blocked); return false end
        return h:craft("bugnet",function()
            local found,_,_,full=Knowledge.FindTool(h,ACTIONS.NET)
            return not found and not full and stillNeeded()
        end)
    end
    local function same() return stillNeeded() and Knowledge.FindTool(h,ACTIONS.NET)==net end
    if loose then return h:pickup(net,same,nil,"GET_TOOL") end
    if not own then
        local _,count=inv:Has(net.prefab,1)
        return h:fetch(net.prefab,count+1,same,function(item)return item==net end)
    end
    if inv:GetEquippedItem(EQUIPSLOTS.HANDS)~=net then return h:inventoryAction(net,ACTIONS.EQUIP,same) end
    local function canNet() return inv:GetEquippedItem(EQUIPSLOTS.HANDS)==net and stillNeeded() end
    return h:action(v,ACTIONS.NET,net,canNet,confirmed,"NET_LIGHT_FUEL")
end

return Fuel
