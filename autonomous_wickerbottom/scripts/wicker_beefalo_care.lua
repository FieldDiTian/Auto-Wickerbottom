local Pen=require("wicker_beefalo_pen")
local Knowledge=require("wicker_knowledge")
local Storage=require("wicker_storage")
local Forage=require("wicker_foraging")
local Training=require("wicker_beefalo_training")
local Care={}

-- A bell kept by a different player, including one left on the ground,
-- remains their bond. No binding, unbinding or unseating as part of care.
function Care.Trainee(actor,cow,assign)
    local c=cow:IsValid() and cow.components
    local d=c and c.domesticatable
    if not d or d:IsDomesticated() or (d:GetDomestication()<=0 and not assign and not Training.Goal(cow)) or not c.health or c.health:IsDead()
        or not c.rideable or c.rideable:IsBeingRidden() or Pen.UnsafeCow(cow) then return false end
    local leader=c.follower and c.follower.leader
    return not leader or leader==actor or cow.GetBeefBellOwner and cow:GetBeefBellOwner()==actor
end

local function home(h) return h.currentHome and h.currentHome() or h.materialHome end

function Care.AtHome(h,cow)
    local at=home(h)
    if not at or cow:GetPosition():DistSq(at)>Storage.RADIUS^2 then return false end
    if cow.GetBeefBellOwner and cow:GetBeefBellOwner()==h.actor then return true end
    for _,v in ipairs(h.nearby) do
        if v.prefab=="saltlick" and v:IsValid() and cow:IsNear(v,TUNING.SALTLICK_CHECK_DIST) then return true end
    end
    local pen,blocked=Pen.Find(h,cow)
    return pen~=nil or blocked==true
end

function Care.Resident(h,cow,assign)
    if not Care.Trainee(h.actor,cow,assign) then return false end
    local at=home(h)
    return Training.Goal(cow) and at and cow:GetPosition():DistSq(at)<=Storage.RADIUS^2 or Care.AtHome(h,cow)
end

local function brushDue(cow)
    local b=cow.components.brushable
    if not b or not b.brushable or b:CalculateNumPrizes()<=0 then return false end
    local dom=cow.components.domesticatable
    if dom:GetDomestication()<1 then return true end
    local method=Training.Method(cow)
    return (method=="rider" or method=="ornery") and not cow.components.rideable:TestObedience()
end

local function supplies(h,name,noCraft)
    local held,shared,total=nil,nil,0
    local function visit(item,carried)
        if item and item.prefab==name and item:IsValid() and h:available(item)
            and not item.components.inventoryitem.islockedinslot
            and (not item.components.finiteuses or item.components.finiteuses:GetUses()>0) then
            total=total+1
            if carried then held=held or item else shared=shared or item end
        end
    end
    visit(h.actor.components.inventory:GetEquippedItem(EQUIPSLOTS.HANDS),true)
    h:eachStock(visit)
    local keep=h:reserved(name)
    if held and total>keep then return "use",held end
    if total+1>keep then
        local loose=require("wicker_spare_gear").Find(h,function(v)
            if v.prefab==name and (not v.components.finiteuses or v.components.finiteuses:GetUses()>0) then return 1 end
        end)
        if loose then return "pickup",loose end
    end
    if shared and total>keep then return "fetch",shared end
    if not noCraft and Knowledge.Plan(h,name,false,true) then return "craft" end
end

local function saddle(h)
    local best,bestItem,bestName
    local rank={use=3,pickup=2,fetch=1}
    for _,name in ipairs({"saddle_basic","saddle_war","saddle_race","saddle_shadow","saddle_wathgrithr"}) do
        local method,item=supplies(h,name,true)
        if method=="use" then return method,item,name end
        if method and (not best or rank[method]>rank[best]) then best,bestItem,bestName=method,item,name end
    end
    if best then return best,bestItem,bestName end
    if Knowledge.Plan(h,"saddle_basic",false,true) then return "craft",nil,"saddle_basic" end
end

local function mountable(actor,cow)
    local c=cow.components
    return actor.components.rider and not actor.components.rider:IsRiding() and c.rideable:TestRider(actor)
        and not cow.hitchingspot and not (c.hitchable and c.hitchable:GetHitch())
        and not (c.freezable and c.freezable:IsFrozen()) and not (c.beard and c.beard.bits==0)
        and not (c.sleeper and c.sleeper:IsAsleep())
end

local function wantsRide(h,cow,counts)
    if not mountable(h.actor,cow) then return false end
    local mode=Training.Method(cow)
    if mode=="ornery" then return Training.Partner(h,cow,cow:GetPosition())~=nil end
    if mode then return mode=="rider" end
    -- A digesting animal without a selected tendency is already gaining.
    return cow.components.hunger:GetPercent()<=0 and cow.components.domesticatable:GetDomestication()<1
        and (counts.beefalofeed or 0)<=h:reserved("beefalofeed")
end

local function snackNeeded(h,cow,counts)
    if not Training.Goal(cow) or not Training.CanFeed(cow) or Training.WantsMeal(cow) then return false end
    return cow.components.domesticatable.domestication_latch or
        not cow.components.rideable:TestObedience() and wantsRide(h,cow,counts)
end

-- A small obedience or finalization bite avoids filling a riding animal with
-- a second full steamed-twig meal. Hungry animals still get steamed twigs.
local function snack(h,cow)
    for _,name in ipairs({"twigs","cutgrass","beefalofeed"}) do
        local count=(h:counts()[name] or 0)-h:reserved(name)
        if count>0 then
            local held=h:held(name)
            if held and Training.CanFeed(cow,held) then return "use",held,name end
            local stored
            h:eachStock(function(v,carried)
                if not carried and v.prefab==name and not stored and Training.CanFeed(cow,v) then stored=v end
            end)
            if stored then return "fetch",stored,name end
        end
    end
end

local function target(h,cow,kind,method,item,pen)
    return {entity=cow,kind=kind,method=method,item=item,pen=pen,distance=math.sqrt(h.actor:GetDistanceSqToInst(cow))}
end

local function record(cow,kind,before,after)
    if after<=before then return end
    TheWorld.components.wicker_survivor.lastBeefaloCare={kind=kind,guid=cow.GUID,before=before,after=after,
        day=TheWorld.state.cycles,time=TheWorld.state.time}
end

local function mounted(h,s,cow)
    local session=h.careRide
    if session and session.cow==cow and session.method then
        local pos=h.actor:GetPosition()
        local mode=Training.Method(cow)
        local current=Training.Points(cow,session.method)
        if current>session.initialPoints and not session.observed then
            session.observed=true
            record(cow,session.method,session.initialPoints,current)
        end
        local safe=not session.interrupted and not s.hounds and not s.need and not s.prepare and not s.treatment
            and not s.retreat and TheWorld.state.isday and not Pen.UnsafeCow(cow)
        local working=safe and not (h.playerOrder or s.playerOrder) and not (s.field and s.field.urgent)
            and mode==session.method and GetTime()<session.untilTime and pos:DistSq(session.point)<=14^2
        if working and mode=="rider" and Forage.SafePoint(h.actor,pos) then
            return {entity=cow,kind="ride_wait",mounted=true,distance=0}
        elseif working and mode=="ornery" and session.hits<4 then
            local partner=Training.Partner(h,cow,session.point)
            if partner then return {entity=cow,kind="spar",partner=partner,mounted=true,distance=0} end
        end
        if safe and pos:DistSq(session.point)>2^2 and pos:DistSq(session.point)<=14^2
            and GetTime()<session.untilTime+4 and Forage.SafePoint(h.actor,session.point)
            and require("wicker_land_navigation").Leg(h.actor,pos,session.point,true) then
            return {entity=cow,kind="ride_home",mounted=true,distance=0}
        end
        return {entity=cow,kind="dismount",mounted=true,distance=0}
    end
    local dom=cow.components.domesticatable:GetDomestication()
    local onSite=session and session.cow==cow and not session.interrupted and
        h.actor:GetPosition():DistSq(session.point)<4 and GetTime()<=session.untilTime
    local endRide=not onSite or cow.components.domesticatable:IsDomesticated()
        or GetTime()>=session.untilTime or not TheWorld.state.isday or s.hounds or s.need
        or (s.counts.beefalofeed or 0)>h:reserved("beefalofeed") or s.feedPotState=="ready"
        or Pen.UnsafeCow(cow) or not Forage.SafePoint(h.actor,h.actor:GetPosition())
    if onSite and dom>session.before then
        if not session.observed and cow.components.hunger:GetPercent()<=0 then
            record(cow,"riding",session.before,dom)
            session.observed=true
        end
        endRide=true
    end
    return {entity=cow,kind=endRide and "dismount" or "ride_wait",mounted=true,distance=0}
end

function Care.Observe(h,s)
    local rider=h.actor.components.rider
    local mount=rider and rider:GetMount()
    if mount and mount.prefab=="beefalo" then return mounted(h,s,mount) end
    if h.careRide then h.nextBeefaloRide=GetTime()+TUNING.SEG_TIME;h.careRide=nil end
    if mount or not s.home or s.need or s.hounds or not TheWorld.state.isday then return end
    for _,cow in ipairs(h.nearby) do
        if cow.prefab=="beefalo" and h:available(cow) and Care.Resident(h,cow) and Forage.SafePoint(h.actor,cow:GetPosition()) then
            local pen,blocked=Pen.Find(h,cow)
            if not blocked and (not pen or Pen.Safe(h,pen)) then
                if brushDue(cow) then
                    local method,item=supplies(h,"brush")
                    if method then return target(h,cow,"brush",method,item,pen) end
                end
                if snackNeeded(h,cow,s.counts) then
                    local method,item,name=snack(h,cow)
                    if method then
                        local p=target(h,cow,"snack",method,item,pen)
                        p.name=name
                        return p
                    end
                end
                if (not h.nextBeefaloRide or GetTime()>=h.nextBeefaloRide) and wantsRide(h,cow,s.counts)
                    and (Training.Goal(cow) or s.feedPotState~="ready") then
                    local r=cow.components.rideable
                    if r:IsSaddled() and r.canride and r:TestObedience() then return target(h,cow,"mount","use",nil,pen) end
                    if not r:IsSaddled() and r.saddleable and (Training.Goal(cow) or r:TestObedience()) then
                        local method,item,name=saddle(h)
                        if method then
                            local p=target(h,cow,"saddle",method,item,pen)
                            p.name=name
                            return p
                        end
                    end
                end
            end
        end
    end
end

-- The stock brushable emits this before the beefalo applies its own
-- domestication delta. It identifies the doer even with two brushes in use.
local function observeBrush(cow)
    if cow._wickerBrushSample then return cow._wickerBrushSample end
    local sample={serial=0}
    cow._wickerBrushSample=sample
    cow:ListenForEvent("brushed",function(_,data)
        sample.serial=sample.serial+1
        sample.doer,sample.prizes=data.doer,data.numprizes
        local dom=cow.components.domesticatable
        sample.before=dom:GetDomestication()
        sample.obedience=dom.GetObedience and dom:GetObedience()
    end)
    return sample
end

function Care.Work(h,s,p)
    local actor,cow=h.actor,p.entity
    local rider=actor.components.rider
    if p.mounted then
        if not rider or rider:GetMount()~=cow then return false end
        local urgent=s.prepare or s.retreat or s.field and s.field.urgent or s.treatment or s.playerOrder or h.playerOrder
        if p.kind=="spar" and not urgent then return Training.Strike(h,h.careRide,p.partner) end
        if p.kind=="ride_home" then
            local session=h.careRide
            return h:walkOut(cow,session.point,function() return rider:GetMount()==cow and not session.interrupted and GetTime()<session.untilTime+4 end)
        end
        if p.kind=="ride_wait" and not urgent then
            return false,"waiting for native beefalo domestication",1,"beefalo_ride"
        end
        local session=h.careRide
        return h:action(actor,ACTIONS.DISMOUNT,nil,function() return rider:GetMount()==cow end,function(a)
            -- DISMOUNT requests the stock stategraph. ActualDismount follows
            -- later in the animation; Brain confirms the rider in that frame.
            a.wickerDismountUntil=GetTime()+3
            a.wickerRideAdvanced=session and session.cow==cow and session.observed or false
            return true
        end,"DISMOUNT_HOME_BEEFALO")
    end
    local function needed()
        if not Care.Resident(h,cow) or not TheWorld.state.isday or not Forage.SafePoint(actor,cow:GetPosition())
            or p.pen and (not Pen.Contains(p.pen,cow) or not Pen.Safe(h,p.pen)) then return false end
        if p.kind=="brush" then return brushDue(cow) end
        local r=cow.components.rideable
        if p.kind=="snack" then return snackNeeded(h,cow,h:counts()) end
        return wantsRide(h,cow,h:counts()) and ((p.kind=="mount" and r:IsSaddled() and r.canride and r:TestObedience())
            or (p.kind=="saddle" and not r:IsSaddled() and r.saddleable))
    end
    if not needed() then return false end
    local name=p.name or "brush"
    local function source()
        if p.kind=="snack" then return snack(h,cow) end
        if p.kind=="saddle" then return saddle(h) end
        return supplies(h,name)
    end
    if p.method=="craft" then return Knowledge.Craft(h,name,false,function()return needed() and source()=="craft" end,true) end
    if p.method=="pickup" then
        return require("wicker_spare_gear").Work(h,p.item,function()
            local method,item=source()
            return needed() and method=="pickup" and item==p.item
        end)
    end
    if p.method=="fetch" then
        local _,held=actor.components.inventory:Has(name,1)
        return h:fetch(name,held+1,function()
            local method,item=source()
            return needed() and method=="fetch" and item==p.item
        end,function(item) return item==p.item end)
    end
    local function ready()
        if not needed() then return false end
        if p.kind=="mount" then return true end
        local kind,item=source()
        return kind=="use" and item==p.item
    end
    local moving=Pen.Enter(h,p.pen,ready)
    if moving~=nil then return moving end
    local function allowed() return ready() and (not p.pen or Pen.Inside(h,p.pen)) end
    local function leave()
        if p.pen and not h.openGate then h.penVisit={pen=p.pen,leaving=true} end
    end
    if p.kind=="snack" then
        local _,before=actor.components.inventory:Has(name,1)
        local obedience=cow.components.domesticatable:GetObedience()
        return h:action(cow,ACTIONS.GIVE,p.item,function()
            return allowed() and cow.components.trader:AbleToAccept(p.item,actor,1)
                and cow.components.trader:WantsToAccept(p.item,actor,1)
        end,function()
            leave()
            local _,after=actor.components.inventory:Has(name,1)
            return after<before and cow:IsValid() and (cow.components.domesticatable:IsDomesticated()
                or cow.components.domesticatable:GetObedience()>obedience)
        end,"FEED_BEEFALO_TRAINING_BITE")
    end
    if p.kind=="brush" then
        local sample=observeBrush(cow)
        local previous=sample.serial
        return h:action(cow,ACTIONS.BRUSH,p.item,allowed,function()
            leave()
            if not cow:IsValid() then return false end
            local now=cow.components.domesticatable:GetDomestication()
            if sample.serial<=previous or sample.doer~=actor or sample.prizes<=0 then return false end
            if now>sample.before then record(cow,"brushing",sample.before,now);return true end
            local obey=sample.obedience and cow.components.domesticatable:GetObedience()
            if obey and obey>sample.obedience then record(cow,"brushing_obedience",sample.obedience,obey);return true end
            return false
        end,"BRUSH_HOME_BEEFALO")
    elseif p.kind=="saddle" then
        return h:action(cow,ACTIONS.SADDLE,p.item,allowed,function()
            return cow:IsValid() and cow.components.rideable.saddle==p.item
        end,"SADDLE_HOME_BEEFALO")
    end
    return h:action(cow,ACTIONS.MOUNT,nil,allowed,function()
        if rider:GetMount()~=cow or cow.components.rideable:GetRider()~=actor then return false end
        local method=Training.Method(cow)
        h.careRide={cow=cow,point=actor:GetPosition(),method=method,hits=0,
            initialPoints=method and Training.Points(cow,method),before=cow.components.domesticatable:GetDomestication(),
            untilTime=GetTime()+(method and 24 or 12)}
        leave()
        return true
    end,"MOUNT_HOME_BEEFALO")
end

return Care
