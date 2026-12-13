-- Village trips remember actual sites, paid feed, native consumption and
-- collected output. Undelivered ingredients never count as harvested manure.
local V={}
local Bait=require("wicker_pig_bait")
local Search=require("wicker_trade_search")
local Field=require("wicker_pig_field")
local Hunt=require("wicker_werepig_hunt")
local Gear=require("wicker_village_gear")
local Storage=require("wicker_inventory")
local omit={"INLIMBO","FX","NOCLICK"}
local function owner() return TheWorld.components.wicker_survivor end
local function clock() return (TheWorld.state.cycles+TheWorld.state.time)*TUNING.TOTAL_DAY_TIME end
local function pt(v) return Vector3(v.x,0,v.z) end
local function units(v) return v.components.stackable and v.components.stackable:StackSize() or 1 end
local function held(h,n) local _,v=h.actor.components.inventory:Has(n,1); return v or 0 end
local function stock() local o=owner();o.pigVillage=o.pigVillage or {sites={}};return o.pigVillage end
local function coords(p) return math.floor(p.x/16)..","..math.floor(p.z/16) end
local function meat(h,s)
    return Bait.Spare(h,s.counts,"monstermeat")+Bait.Spare(h,s.counts,"cookedmonstermeat")
end
local function budget(h,s,site,batch)
    local speed=math.max(1,s.speed or h.actor.components.locomotor:GetRunSpeed())
    local distance=h.actor:GetPosition():Dist(pt(site))
    return distance,1.4*(distance+pt(site):Dist(s.home))/speed+44+1.7*(batch or 40)
end
local function window(s,seconds)
    return not s.hounds and not s.danger and TheWorld.state.isday and (s.untilDark or 0)>seconds+5
        and (s.foodSeconds or 0)>seconds+6
end
-- A pig she may feed: awake, not hibernating, not were, nobody's
-- follower and not fighting. The game hibernates entities away from
-- players, so a pig at a village nobody is near never counts.
local function eligible(v)
    return v.prefab=="pigman" and v:IsValid() and v.components.werebeast and not Hunt.Protected(v)
        and not v.components.health:IsDead() and not v:IsAsleep() and not v.components.werebeast:IsInWereState()
        and not Field.Leader(v) and (v.components.werebeast.triggeramount or 0)==0
        and not v.components.combat.target and not (v.components.sleeper and v.components.sleeper:IsAsleep())
end
-- Manure runs go to the active pig nearest home, wherever it stands: pigs
-- wander and need no village. At least 40 from home, so the werepig never
-- fights at home. A spot where a recent run failed waits for its retry.
V.PIG_RANGE=120
local function pigSite(h,s,book)
    local best,d
    for _,v in ipairs(TheSim:FindEntities(s.home.x,0,s.home.z,V.PIG_RANGE,{"pig"},omit)) do
        local p=v:GetPosition()
        local dd=p:DistSq(s.home)
        local old=book.sites[coords(p)]
        if dd>40^2 and (not d or dd<d) and not (old and old.retry and old.retry>clock()) and eligible(v) then best,d=v,dd end
    end
    if not best then return end
    local p=best:GetPosition()
    return {key=coords(p),x=p.x,z=p.z,vx=p.x,vz=p.z}
end
-- Keep the trip's goal on the nearest active pig around it as the pig walks.
local function follow(site)
    local p=pt(site)
    local best,d
    for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,40,{"pig"},omit)) do
        local dd=v:GetPosition():DistSq(p)
        if eligible(v) and (not d or dd<d) then best,d=v,dd end
    end
    if best then
        local q=best:GetPosition()
        site.x,site.z,site.vx,site.vz=q.x,q.z,q.x,q.z
    end
    return best
end
function V.Remember(h,home,danger)
    if not home or not h.actor.Transform then return end
    local here=h.actor:GetPosition()
    if h.villageScan and GetTime()<h.villageScan then return end
    h.villageScan=GetTime()+3
    local book=stock()
    for _,v in ipairs(TheSim:FindEntities(here.x,0,here.z,28,nil,omit,{"structure","king"})) do
        if v.prefab=="pigking" or v.prefab=="pighouse" and v._wickerPigHut=="wild" then
            local p=v:GetPosition()
            if p:DistSq(home)>40^2 then
                local k=coords(p)
                book.sites[k]=book.sites[k] or {key=k,x=p.x,z=p.z,vx=here.x,vz=here.z}
            end
        end
    end
    -- Trade's pigKing cache comes only from the survivor's own sight.
    local king=owner().pigKing
    if king and king.visitX and home:DistSq(pt(king))>40^2 then
        local k=coords(king)
        book.sites[k]=book.sites[k] or {key=k,x=king.x,z=king.z,vx=king.visitX,vz=king.visitZ}
    end
    local t=book.trip
    if t and (danger=="ghost" or danger=="fire" or danger=="cold" or danger=="hot") then t.back=danger end
end

-- Manure runs follow active pigs, not remembered villages, and a village
-- nobody stands near has only hibernating pigs. Scouting for one never
-- makes a run possible.
function V.NeedsSurvey() return false end
local function viableBatch(h,s,site)
    local order=h.playerOrder
    if order and order.kind=="manure" then
        local n=math.min(80,order.remaining)
        if n<1 then return 0 end
        local _,eta=budget(h,s,site,n)
        if not window(s,eta) then return 0 end
        return Bait.CommandBatch(h,s.counts,eta-1.7*n,n)
    end
    local _,one=budget(h,s,site,40)
    if not window(s,one) then return 0 end
    local _,two=budget(h,s,site,80)
    -- Bait's seconds cover preparation and travel before the first bite.
    -- It accounts for the subsequent native eating time for each unit.
    local first=math.max(12,one-1.7*40)
    local maximum=window(s,two) and 80 or 40
    local hunt=Bait.HuntBatch(h,s.counts,first,maximum)
    if hunt>=40 then return hunt,true end
    return Bait.Batch(h,s.counts,first,nil,maximum),false
end
function V.StoneBait(h,s,gap)
    if not s.home or not h.eachStock or gap<=0 or meat(h,s)<4 then return 0 end
    local book=owner().pigVillage
    if not book or book.trip then return 0 end
    local site=pigSite(h,s,book)
    if not site or h.actor:GetPosition():DistSq(s.home)>28^2 then return 0 end
    local _,one=budget(h,s,site,40)
    if not window(s,one) then return 0 end
    local _,two=budget(h,s,site,80)
    return Bait.StoneNeeded(h,s.counts,one-1.7*40,window(s,two) and 80 or 40)
end
function V.IsBait(item)
    local b=owner().pigVillage
    return b and b.trip and b.trip.bait[item] and not item.components.inventoryitem.owner or false
end
local Claims=require("wicker_pig_claims")
local lootUnits=Claims.LootUnits
V.Trip,V.OwnRecruit,V.Killed,V.IsFieldStock=Claims.Trip,Claims.OwnRecruit,Claims.Killed,Claims.IsFieldStock
function V.TripSite()
    local b=owner().pigVillage
    return b and b.trip and pt(b.sites[b.trip.site])
end

local currentMeal
-- Transient combat inputs; only the trip receipts and pig reference are saved.
local encounter
function V.SpawnedManure(item)
    if currentMeal then currentMeal[#currentMeal+1]=item end
end
local function claim(t,kind,item,n)
    t[kind][item]=n
    if not item.ListenForEvent or item._wickerVillageClaim then return end
    item._wickerVillageClaim=true
    item:ListenForEvent("onputininventory",function(v)
        local trip=V.Trip()
        if trip then trip.bait[v],trip.poop[v]=nil,nil end
    end)
end
-- Observe only actual native changes involving our already marked ground
-- stacks. Never claim a teammate's stack if auto-stacking mixes ownership.
function V.WatchStackable(class)
    if class._wickerVillageStacks then return end
    class._wickerVillageStacks=true
    local put=class.Put
    class.Put=function(self,donor,...)
        local t=V.Trip()
        local receiver=self.inst
        local kind=receiver.prefab=="poop" and "poop" or "bait"
        local ledger=t and t[kind]
        if not ledger or not ledger[receiver] and not ledger[donor] then return put(self,donor,...) end
        local old,amount=self:StackSize(),units(donor)
        local ours,source=ledger[receiver]==old,ledger[donor]==amount
        local function reconcile(...)
            local moved=self:StackSize()-old
            if moved>0 then
                ledger[receiver]=ours and source and old+moved or nil
                ledger[donor]=source and donor:IsValid() and amount>moved and amount-moved or nil
            end
            return ...
        end
        return reconcile(put(self,donor,...))
    end
end
local function spend(t,name,n)
    local o=t.orderId and owner().playerOrder
    if o and o.id==t.orderId and o.material==name then o.remaining=math.max(0,o.remaining-n) end
    if t.pack then t.pack[name]=math.max(0,(t.pack[name] or 0)-n) end
end
local function followMeals(pig)
    if pig._wickerVillageMeals then return end
    local eater=pig.components.eater
    if not eater or not eater.oneatfn then return end
    pig._wickerVillageMeals=true
    pig:ListenForEvent("transformnormal",function(v)
        local t=V.Trip()
        if t and t.pig==v then t.ownedWere=nil end
    end)
    pig:ListenForEvent("trade",function(v,data)
        local t=V.Trip()
        if not t or t.pig~=v or not data or data.giver~=owner().actor or not data.item then return end
        local food=data.item
        if food.prefab=="monstermeat" or food.prefab=="cookedmonstermeat" then
            t.meatItem=food
            t.given=(t.given or 0)+1
            spend(t,food.prefab,1)
        end
    end)
    local native=eater.oneatfn
    eater:SetOnEatFn(function(v,food,...)
        local t=V.Trip()
        if not t or t.pig~=v then return native(v,food,...) end
        local were=v.components.werebeast
        local wasWere,initial=were:IsInWereState(),were.triggeramount
        local paid=t.bait[food]
        local eatsBait=paid and paid==units(food) and Bait.Edible(food,v)
        local previous=currentMeal
        currentMeal=eatsBait and {} or nil
        local ok,result=pcall(native,v,food,...)
        local spawned=currentMeal
        currentMeal=previous
        if not ok then error(result,0) end
        if eatsBait then
            t.bait[food]=paid>1 and paid-1 or nil
            t.eaten=t.eaten+1
            if wasWere then t.wereEaten=(t.wereEaten or 0)+1 end
            for _,pile in ipairs(spawned) do
                if pile:IsValid() and not pile.components.inventoryitem.owner and pile:GetPosition():DistSq(v:GetPosition())<1 then
                    t.produced=t.produced+1
                    if units(pile)==1 then claim(t,"poop",pile,1) end
                    if wasWere then t.wereProduced=(t.wereProduced or 0)+1 end
                    break
                end
            end
        elseif food==t.meatItem and (initial~=were.triggeramount or not wasWere and were:IsInWereState()) then
            t.meatEaten=t.meatEaten+1;t.meatItem=nil
            if t.selectedWild and not wasWere and were:IsInWereState() and initial==3
                and t.given==4 and t.meatEaten==4 and not Hunt.Protected(v) then
                t.ownedWere=true
                if encounter and encounter.trip==t then encounter.arm() end
            end
        end
        if not wasWere and were:IsInWereState() then t.transformed=true;t.field={x=v:GetPosition().x,z=v:GetPosition().z} end
        return result
    end)
end

function V.ArmDrop(h,pig,item,action)
    local trip=V.Trip()
    if not trip or trip.pig~=pig then return end
    if not h.villageDropWatch then
        h.villageDropWatch=true
        h.actor:ListenForEvent("dropitem",function(actor,d)
            local act=actor:GetBufferedAction()
            local current=V.Trip()
            if not current or not act or act~=h.villageDropAction or not d or not d.item then return end
            local dropped=d.item
            if dropped.prefab~=act.wickerBaitName then return end
            h.villageDropAction=nil
            local n=units(dropped)
            local p=dropped:GetPosition()
            current.feedPoint=current.feedPoint or {x=p.x,z=p.z}
            current.dropped=current.dropped+n
            spend(current,dropped.prefab,n)
            act.wickerSpentBait=n
            claim(current,"bait",dropped,n)
        end)
    end
    action.wickerBaitName=item.prefab
    local before=held(h,item.prefab)
    action:AddSuccessAction(function()
        if V.Trip()==trip and not action.wickerSpentBait then
            -- A third-party merge can consume the dropped entity before its
            -- event is observed. Count the expenditure but do not credit a
            -- particular pig meal or pay again for an unidentifiable pile.
            local n=math.max(0,before-held(h,action.wickerBaitName))
            trip.dropped=trip.dropped+n;spend(trip,action.wickerBaitName,n)
        end
        if h.villageDropAction==action then h.villageDropAction=nil end
    end)
    h.villageDropAction=action
end
function V.Ground(trip,pig,entireField)
    local n=0
    for v,limit in pairs(trip.bait) do
        if not v:IsValid() or v.components.inventoryitem.owner then trip.bait[v]=nil
        elseif units(v)~=limit then trip.bait[v]=nil
        elseif (entireField or pig:GetPosition():DistSq(v:GetPosition())<=9^2) and Bait.Edible(v,pig) then n=n+math.min(limit,units(v)) end
    end
    return n
end
local function groundPickup(h,t,danger,kind)
    local pig=t.pig
    local were=pig and pig:IsValid() and not pig.components.health:IsDead() and pig.components.werebeast:IsInWereState()
    local radius=were and (SpringCombatMod(TUNING.PIG_TARGET_DIST)+3)^2
    local candidates={}
    local ledger=kind=="loot" and owner().fauna or t[kind]
    for v,n in pairs(ledger or {}) do
        if kind=="loot" then n=lootUnits(t,v) end
        if n and (not v:IsValid() or v.components.inventoryitem.owner or units(v)~=n) then ledger[v]=nil
        elseif n and (not were or v:GetPosition():DistSq(pig:GetPosition())>radius) and h.actor.components.inventory:CanAcceptCount(v,1)>0 then
            candidates[#candidates+1]=v
        end
    end
    local at=h.actor:GetPosition()
    table.sort(candidates,function(a,b)return at:DistSq(a:GetPosition())<at:DistSq(b:GetPosition()) end)
    local unsafe={}
    for _,v in ipairs(candidates) do
        local p=v:GetPosition()
        -- For a remembered field, approach in short hazard-checked legs and
        -- inspect the pickup area once it is actually within local sight.
        if at:DistSq(p)>24^2 then return v end
        local cell=math.floor(p.x).."/"..math.floor(p.z)
        if not unsafe[cell] then
            if not danger(p,h.actor) then return v end
            unsafe[cell]=true
        end
    end
end
local function hasLoot(t)
    if not t.huntKilled then return false end
    for v in pairs(owner().fauna or {}) do if lootUnits(t,v) then return true end end
    return false
end
local function gather(h,t,nearDanger,recoverBait)
    for _,kind in ipairs({"loot","poop","bait"}) do
        if kind=="poop" or kind=="loot" and t.huntKilled or kind=="bait" and recoverBait then
            local v=groundPickup(h,t,nearDanger,kind)
            if v then return v,kind end
        end
    end
end
local function pickupTime(h,s,p)
    return 8+1.4*(h.actor:GetPosition():Dist(p)+p:Dist(s.home))/math.max(1,s.speed or 6)
end
local function paid(t) return (t.given or 0)>0 or (t.dropped or 0)>0 or (t.produced or 0)>0 end
local function packing(t,meats,baits)
    local pack={}
    local function keep(rows,n)
        for _,inPack in ipairs({true,false}) do
            for _,row in ipairs(rows) do if row.held==inPack then
                local take=math.min(n,row.units)
                pack[row.name]=(pack[row.name] or 0)+take;n=n-take
                if n<=0 then return end
            end end
        end
    end
    keep(meats,4);keep(baits,t.batch)
    t.pack=pack
end
local function visiblePig(h,site)
    local pos=h.actor:GetPosition()
    local nearest,dist
    for _,v in ipairs(TheSim:FindEntities(pos.x,0,pos.z,30,{"pig"},omit)) do
        if eligible(v) then
            local d=v:GetPosition():DistSq(pt(site))
            if d<32^2 and (not dist or d<dist) then nearest,dist=v,d end
        end
    end
    return nearest
end
local function choice(site,stage,goal,d,seconds,row)
    return {kind="pig_village",stage=stage,site=site,goal=goal,stockSite="pig_village/"..site.key,
        distance=d,seconds=4,roundTrip=seconds,stayAtSite=true,following=stage~="prepare",observeHere=stage=="select_pig" or stage=="watch",urgency=stage=="return" and 78 or 70,
        reason="pig village manure: "..stage,row=row}
end
local function waypoint(h,goal)
    local p=h.actor:GetPosition()
    local dx,dz=goal.x-p.x,goal.z-p.z
    local distance=math.sqrt(dx*dx+dz*dz)
    if distance<2 then return end
    local angle=math.atan2(dz,dx)
    for _,length in ipairs({math.min(17,distance),math.min(8,distance)}) do
        for _,offset in ipairs({0,.45,-.45,.9,-.9}) do
            local q=Vector3(p.x+length*math.cos(angle+offset),0,p.z+length*math.sin(angle+offset))
            if q:DistSq(goal)<p:DistSq(goal) and Search.LocalRoute(h,q) then return q end
        end
    end
end
-- A surveyed route contains only waypoints reached during the native village
-- search. Retrace the actual outbound walk if the return aims at the same base.
local function knownRoad(h,home,site)
    local best,length
    for _,road in ipairs(Search.TradePaths(owner(),home,pt(site))) do
        local d,prev=0,home
        for _,v in ipairs(road.points) do local q=pt(v); d=d+prev:Dist(q);prev=q end
        d=d+prev:Dist(pt(site))
        if not length or d<length then best,length=road.points,d end
    end
    return best
end
local function routeGoal(h,s,p,t)
    local here=h.actor:GetPosition()
    if p.stage=="return" and t.hx==s.home.x and t.hz==s.home.z and t.trace then
        local at=t.retIndex or #t.trace
        while at>0 and here:DistSq(pt(t.trace[at]))<=5^2 do at=at-1 end
        t.retIndex=at
        if at>0 then return pt(t.trace[at]) end
    elseif p.stage=="depart" or p.stage=="outbound" then
        local at=t.roadIndex or 1
        while t.road and t.road[at] and here:DistSq(pt(t.road[at]))<=5^2 do at=at+1 end
        t.roadIndex=at
        if t.road and t.road[at] then return pt(t.road[at]) end
    end
    return p.goal
end
local function arrival(site) return Vector3(site.vx,0,site.vz) end
local products={"meat","pigskin","poop"}
local function harvested(t,name)
    return name=="poop" and (t.picked or 0) or t.lootPicked and t.lootPicked[name] or 0
end
local function checkIn(h,t)
    if t.arrived then return end
    t.arrived=true
    t.unload,t.homeLoot=t.unload or {},t.homeLoot or {}
    for _,id in ipairs(products) do
        local baseline=id=="poop" and (t.baseDung or 0) or t.baseLoot and t.baseLoot[id] or 0
        local previous=id=="poop" and (t.priorPicked or 0) or t.priorLoot and t.priorLoot[id] or 0
        local n=math.min(harvested(t,id)-previous,math.max(0,held(h,id)-baseline))
        if n>0 then
            t.unload[id]=(t.unload[id] or 0)+n
            if id=="poop" then t.brought=(t.brought or 0)+n else t.homeLoot[id]=(t.homeLoot[id] or 0)+n end
        end
    end
end
local function deposit(h,t)
    if not t.unload or not h.stores or not h.stores[1] then return end
    for _,id in ipairs(products) do
        local due=math.min(t.unload[id] or 0,held(h,id))
        if due>0 then
            local _,rows=Storage.PackSurplus(h,id)
            for _,row in ipairs(rows) do if row.id==id and row.n>row.keep then
                local store,n=Storage.Destination(h,row.item,math.min(due,row.n-row.keep))
                if store then return {item=row.item,id=id,src=row.src,slot=row.slot,store=store,n=n} end
            end end
        end
    end
end

local function huntContext(h,s,t,nearDanger,exit)
    local pig=t.pig
    return {
        allowed=function()
            local pack=TheWorld.components.hounded
            if V.Trip()~=t or not t.ownedWere or t.back or t.parked or t.huntKilled or s.hounds
                or pack and (pack:GetWarning() or pack:GetAttacking())
                or not pig or pig~=t.pig or not pig:IsValid() or pig.components.health:IsDead()
                or not pig.components.werebeast:IsInWereState() or Hunt.Protected(pig) then return false end
            return t.dropped>=t.batch and ((t.wereProduced or 0)>0 or V.Ground(t,pig)>0)
                and not nearDanger(pig:GetPosition(),h.actor,pig)
                and not Field.Unsafe(h,s,pig,exit)
        end,
        readyToStrike=function() return (t.wereProduced or 0)>0 end,
        hasBait=function() return pig:IsValid() and V.Ground(t,pig,true)>0 end,
        canFinish=function() return (t.wereProduced or 0)>=t.batch or pig:IsValid() and V.Ground(t,pig,true)==0 end,
        exit=function() return exit(h,pig) end,
        onHit=function() t.huntHits=(t.huntHits or 0)+1 end,
        onWithdraw=function() t.huntWithdrawals=(t.huntWithdrawals or 0)+1 end,
    }
end
-- Brain calls Remember before it arbitrates a pursuit. The fourth native
-- meal may make this same pig acquire the actor before Resources.Observe
-- gets another turn. Prepare only this paid encounter, even across a reload.
function V.ArmEncounter(h,home,danger,nearDanger,exit)
    local t=V.Trip()
    local prev=h.feedingHunt and h.feedingHunt.pig
    if prev and (not t or prev~=t.pig or not t.ownedWere or t.huntKilled or t.back
        or not prev:IsValid() or prev.components.health:IsDead() or not prev.components.werebeast:IsInWereState()) then
        h.feedingHunt=nil
        if prev._wickerFeedingHouse==h then prev._wickerFeedingHouse=nil end
    end
    if not t or not home or t.back or t.parked or t.huntKilled or not t.pig
        or danger and danger~="pursuit" then encounter=nil;return end
    if not encounter or encounter.trip~=t or encounter.h~=h or home:DistSq(encounter.home)>1 then
        local pig=t.pig
        local ctx=huntContext(h,{home=home},t,nearDanger,exit)
        encounter={trip=t,h=h,home=home,arm=function()
            if t.ownedWere and (not h.feedingHunt or h.feedingHunt.pig~=pig) and ctx.allowed() then
                Hunt.FeedingStrike(h,pig,ctx)
            end
        end}
    end
    encounter.arm()
end
function V.Observe(h,s,gap,manurePlan,nearDanger,exit)
    local book=owner().pigVillage
    if not book then return end
    local t=book.trip
    local site=t and book.sites[t.site] or pigSite(h,s,book)
    if not site then return end
    local here=h.actor:GetPosition()
    local order=h.playerOrder and h.playerOrder.kind=="manure" and h.playerOrder
    local minimum=order and 1 or 40
    local d,seconds=budget(h,s,site,t and t.batch or order and math.min(order.remaining,80) or 40)
    if t and t.arrived and here:DistSq(s.home)<=Storage.RADIUS^2 then
        local row=deposit(h,t)
        if row then
            local p=choice(site,"unload",row.store:GetPosition(),here:Dist(row.store:GetPosition()),5)
            p.row,p.entity=row,row.store;return p
        end
    end
    -- Dawn, rations or a safe route can become available after retreat. Keep
    -- only the original paid field and its actual credited manure on this trip.
    if t and t.parked then
        local pile,kind=gather(h,t,nearDanger,true)
        if not next(t.poop) and not next(t.bait) and not hasLoot(t) then
            for name in pairs(t.unload or {}) do
                t.unload[name]=math.min(t.unload[name],held(h,name))
                if t.unload[name]<=0 then t.unload[name]=nil end
            end
            if not next(t.unload or {}) then book.trip=nil end
            return
        end
        if not pile or not window(s,d/math.max(s.speed or 6,1)*2+15) then return end
        local distance=here:Dist(pile:GetPosition())
        local p=choice(site,distance>16 and "revisit" or "collect",pile:GetPosition(),distance,pickupTime(h,s,pile:GetPosition()))
        p.entity,p.resume,p.claimKind=pile,true,kind;return p
    end
    if not t then
        if gap<=0 or meat(h,s)<4 or not window(s,seconds) or here:DistSq(s.home)>28^2 then return end
        local n=viableBatch(h,s,site)
        if n<minimum then return end
        local _,eta=budget(h,s,site,n)
        local p=choice(site,"prepare",s.home,0,eta);p.batch=n;return p
    end
    local back=here:Dist(s.home)
    if not t.back and (gap<=0 and not paid(t) or s.hounds or here:DistSq(s.home)>28^2 and
        not window(s,back/math.max(s.speed or 6,1)+12) or s.home.x~=t.hx or s.home.z~=t.hz) then t.back="conditions changed" end
    if t.back then return choice(site,"return",s.home,back,back/math.max(s.speed or 6,1)+3) end
    if not t.departed then
        -- The pig may have gone idle or out of reach while she packed.
        if not follow(site) then t.back="no active pig nearby";return choice(site,"return",s.home,back,5) end
        local batch,hunt=viableBatch(h,s,site)
        t.batch=math.min(t.batch,batch)
        d,seconds=budget(h,s,site,t.batch)
        if not window(s,seconds) then t.back="insufficient daylight or rations";return choice(site,"return",s.home,back,5) end
        local beforeFirst=seconds-1.7*t.batch
        local rows,n,packed=Bait.Stock(h,s.counts,beforeFirst,nil,t.batch)
        if t.batch<minimum or n<t.batch or meat(h,s)<4 then t.back="supplies taken";return choice(site,"return",s.home,back,5) end
        local meats,viable,carrying=Bait.Meat(h,s.counts,beforeFirst)
        packing(t,meats,rows)
        if viable<4 then t.back="meat will not last the journey"; return choice(site,"return",s.home,back,5) end
        local gear=hunt and Gear.Plan(h)
        if gear then local p=choice(site,"pack_gear",s.home,0,seconds);p.gear=gear;return p end
        if carrying<4 then
            for _,r in ipairs(meats) do if not r.held then
                local p=choice(site,"pack_meat",s.home,0,seconds,r)
                p.name,p.count=r.name,held(h,r.name)+math.min(4-carrying,r.units);return p
            end end
        end
        if packed<t.batch then
            for _,r in ipairs(rows) do if not r.held then
                local p=choice(site,"pack_bait",s.home,0,seconds,r)
                p.name,p.count=r.name,held(h,r.name)+math.min(r.units,t.batch-packed);return p
            end end
        end
        return choice(site,"depart",arrival(site),d,seconds)
    end
    if not t.pig and not t.startedPig and not t.recoverOnly then
        follow(site)
        if here:DistSq(arrival(site))>12^2 then return choice(site,"outbound",arrival(site),d,seconds) end
        local pig=visiblePig(h,site)
        if pig then local p=choice(site,"select_pig",pig:GetPosition(),0,seconds);p.entity=pig;return p end
        t.back="no unowned active pig at village"
        return choice(site,"return",s.home,back,seconds)
    end
    local pig=t.pig
    if pig and (not pig:IsValid() or pig.components.health:IsDead()) then pig=nil end
    if t.pig and not t.pig:IsValid() then t.pig=nil end
    if pig and pig.components.werebeast:IsInWereState() then t.transformed=true end
    if pig and exit and t.ownedWere then
        local ctx=huntContext(h,s,t,nearDanger,exit)
        if ctx.allowed() then
            local step=Hunt.FeedingStrike(h,pig,ctx)
            if step then
                local p=choice(site,"hunt",pig:GetPosition(),here:Dist(pig:GetPosition()),seconds)
                p.entity,p.observeHere,p.reason=pig,true,"use a safe opening on the expedition's fed werepig";return p
            end
        end
    end
    local recoverBait=t.recoverOnly or not pig or t.transformed and not pig.components.werebeast:IsInWereState()
    local available,claimKind=gather(h,t,nearDanger,recoverBait)
    if available then
        local distance=here:Dist(available:GetPosition())
        local p=choice(site,distance>16 and "revisit" or "collect",available:GetPosition(),distance,pickupTime(h,s,available:GetPosition()))
        p.entity,p.claimKind=available,claimKind;return p
    end
    if not t.recoverOnly and not t.transformed and pig and t.dropped<=t.batch and t.picked<t.batch then
        local p=manurePlan(h,s,pig,t)
        if p then
            p.entity,p.stockSite,p.site,p.village=pig,"pig_village/"..site.key,site,true
            p.distance,p.roundTrip,p.stayAtSite=here:Dist(pig:GetPosition()),seconds,true
            p.following,p.observeHere=true,true
            return p
        end
    end
    if pig and (t.transformed or t.dropped>0) and (next(t.poop) or V.Ground(t,pig)>0) then
        if here:DistSq(pig:GetPosition())<(SpringCombatMod(TUNING.PIG_TARGET_DIST)+4)^2 then
            return {kind="withdraw",entity=pig,stockSite="pig_village/"..site.key,urgency=96,seconds=4,distance=0,
                reason="retreat from village feeding ground",following=true,stayAtSite=true}
        end
        if clock()<(t.deadline or t.started+seconds+TUNING.SEG_TIME*4+45) then
            local p=choice(site,"watch",here,0,pickupTime(h,s,here));p.observeHere=back>28;return p
        end
    end
    t.back=t.picked>0 and "collected manure" or "pig, feed or remaining safe window unavailable"
    return choice(site,"return",s.home,back,seconds)
end

function V.Work(h,s,p,gap,nearDanger,exit)
    local b=stock()
    local t=b.trip
    if not t then
        if p.stage~="prepare" or gap<=0 then return false end
        local counts=h:counts()
        local n=viableBatch(h,s,p.site)
        local order=h.playerOrder and h.playerOrder.kind=="manure" and h.playerOrder
        if n<(order and 1 or 40) then return false end
        local first=p.roundTrip-1.7*n
        b.sites[p.site.key]=p.site
        local t={orderId=order and order.id,site=p.site.key,hx=s.home.x,hz=s.home.z,started=clock(),deadline=clock()+p.roundTrip+TUNING.SEG_TIME*4+45,
            batch=n,batchVersion=1,road=knownRoad(h,s.home,p.site),trace={},
            bait={},poop={},lootPicked={},stored={},dropped=0,eaten=0,produced=0,picked=0,meatEaten=0,given=0,
            baseDung=held(h,"poop"),baseLoot={meat=held(h,"meat"),pigskin=held(h,"pigskin")}}
        local meats=Bait.Meat(h,counts,first)
        local baits=Bait.Stock(h,counts,first,nil,n)
        packing(t,meats,baits)
        b.trip=t
        return false,"packing for the observed pig village",.1,"village"
    end
    if p.resume then
        local n=p.claimKind=="loot" and lootUnits(t,p.entity) or t[p.claimKind or "poop"] and t[p.claimKind or "poop"][p.entity]
        if not t.parked or not p.entity or not p.entity:IsValid()
            or not n or h.actor:GetPosition():DistSq(p.entity:GetPosition())<=24^2
                and nearDanger(p.entity:GetPosition(),h.actor) then return false end
        t.back,t.parked,t.retIndex,t.recoverOnly=nil,nil,nil,true
        t.hx,t.hz,t.priorPicked,t.baseDung=s.home.x,s.home.z,t.picked,held(h,"poop")
        t.arrived=nil;t.priorLoot={};t.baseLoot={}
        for _,id in ipairs({"meat","pigskin"}) do t.priorLoot[id]=harvested(t,id);t.baseLoot[id]=held(h,id) end
    end
    if p.stage=="pack_gear" then
        return Gear.Work(h,p.gear,function() return b.trip==t and not t.departed and not t.back end)
    end
    if p.stage=="pack_meat" or p.stage=="pack_bait" then
        local function valid()
            local counts=h:counts()
            if b.trip~=t or t.back or require("wicker_farm_nutrients").VillageSupplyGap(h,counts)<=0 then return false end
            local eta=math.max(8,p.roundTrip-1.7*t.batch)
            local rows,total,carried
            local goal=t.batch
            if p.stage=="pack_meat" then goal=4;rows,total,carried=Bait.Meat(h,counts,eta)
            else rows,total,carried=Bait.Stock(h,counts,eta,nil,goal) end
            local missing=p.count-held(h,p.name)
            if missing<=0 or total<goal or goal-carried<missing then return false end
            for _,r in ipairs(rows) do
                if not r.held and r.item==p.row.item then return r.units>=missing end
            end
            return false
        end
        return h:fetch(p.name,p.count,valid,p.row and function(v)
            local eligible=p.stage=="pack_meat" and Bait.MeatEligible or Bait.Eligible
            return v==p.row.item and eligible(h,v,math.max(8,p.roundTrip-1.7*t.batch))~=nil
        end or nil)
    end
    if p.stage=="select_pig" then
        if p.entity~=visiblePig(h,p.site) then return false end
        t.pig,t.startedPig,t.selectedWild=p.entity,true,true;followMeals(t.pig)
        return false,"wild village pig observed",.1,"village"
    end
    if p.stage=="watch" then return false,"waiting outside werepig range for safe manure",2,"village" end
    if p.stage=="hunt" and t.pig==p.entity and exit then
        return Hunt.WorkFeedingStrike(h,p.entity,huntContext(h,s,t,nearDanger,exit))
    end
    if p.stage=="unload" then
        local row=p.row
        local function current()
            if b.trip~=t or not t.arrived then return end
            local now=deposit(h,t)
            if now and now.store==p.entity and now.item==row.item then return now end
        end
        return h:atContainer(p.entity,function()
            local r=current()
            local n=r and Storage.Put(h,r.src,r.slot,r.item,r.store,r.n) or 0
            if n<=0 then return false end
            t.unload[r.id]=t.unload[r.id]-n
            if t.unload[r.id]<=0 then t.unload[r.id]=nil end
            t.stored=t.stored or {};t.stored[r.id]=(t.stored[r.id] or 0)+n
            if t.parked and b.last then b.last.stored=t.stored end
            return true
        end,current,"STORE_VILLAGE_"..string.upper(row.id))
    end
    if p.stage=="collect" then
        local kind=p.claimKind or "poop"
        if kind=="loot" then
            local v=p.entity
            local limit=lootUnits(t,v)
            if not limit then return false end
            local name=v.prefab
            return h:pickup(v,function()return b.trip==t and lootUnits(t,v)==units(v)
                and not nearDanger(v:GetPosition(),h.actor) end,function(n)
                n=math.min(n,limit)
                t.lootPicked=t.lootPicked or {};t.lootPicked[name]=(t.lootPicked[name] or 0)+n
                local r=owner().huntResult
                if r and r.id==t.huntKilled then r.collected[name]=(r.collected[name] or 0)+n end
            end,"COLLECT_WEREPIG_LOOT")
        end
        local limit=t[kind][p.entity]
        if not limit then return false end
        return h:pickup(p.entity,function() return t[kind][p.entity]==units(p.entity) and
            not nearDanger(p.entity:GetPosition(),h.actor) end,function(n)
                local taken=math.min(limit,n)
                if kind=="poop" then t.picked=t.picked+taken else t.recoveredBait=(t.recoveredBait or 0)+taken end
                t[kind][p.entity]=p.entity:IsValid() and not p.entity.components.inventoryitem.owner and limit>taken and limit-taken or nil
            end,kind=="poop" and "COLLECT_VILLAGE_MANURE" or "RECOVER_VILLAGE_BAIT")

    end
    if p.stage=="return" and h.actor:GetPosition():DistSq(s.home)<=8^2 then
        checkIn(h,t)
        if deposit(h,t) then return false,"unloading the returned village harvest",.1,"village" end
        local result=owner().huntResult
        local loot=result and t.huntKilled==result.id and result.produced or t.huntLoot
        local brought=t.brought or 0
        b.last={orderId=t.orderId,brought=brought,batch=t.batch,recoveredBait=t.recoveredBait or 0,given=t.given,wereEaten=t.wereEaten or 0,wereProduced=t.wereProduced or 0,site=t.site,dropped=t.dropped,eaten=t.eaten,produced=t.produced,picked=t.picked,meatEaten=t.meatEaten,
            huntKilled=t.huntKilled,huntLoot=loot,lootPicked=t.lootPicked or {},homeLoot=t.homeLoot or {},stored=t.stored or {},
            huntHits=t.huntHits or 0,huntWithdrawals=t.huntWithdrawals or 0,
            transformed=t.transformed or false,seconds=clock()-t.started,reason=t.back}
        b.sites[t.site].retry=clock()+(t.picked>0 and 60 or TUNING.SEG_TIME*4)
        if next(t.poop) or next(t.bait) or hasLoot(t) or next(t.unload or {}) then
            t.parked=true
        else b.trip=nil end
        local success=brought>0 or next(t.homeLoot or {})~=nil
        return success and "completed" or "failed",success and "brought the village harvest home" or t.back
    end
    local goal=routeGoal(h,s,p,t)
    local dest=waypoint(h,goal)
    if not dest and goal~=p.goal then dest=waypoint(h,p.goal) end
    if not dest then
        if p.stage~="return" then t.back="no clear route to village" end
        return false,"waiting for a safe pig village route",3,"village"
    end
    local a=BufferedAction(h.actor,nil,ACTIONS.WALKTO,nil,dest)
    a.wickerStep="PIG_VILLAGE_"..string.upper(p.stage)
    a.validfn=function()return b.trip==t and (p.stage=="return" or not t.back) and Search.LocalRoute(h,dest) end
    a:AddSuccessAction(function()
        a.wickerEffect=h.actor:GetPosition():DistSq(dest)<=4
        if a.wickerEffect and (p.stage=="depart" or p.stage=="outbound") then
            t.departed=true;t.trace=t.trace or {}
            local reached=h.actor:GetPosition()
            t.trace[#t.trace+1]={x=reached.x,z=reached.z}
        end
    end)
    a:AddFailAction(function()if not a.wickerCancelled and p.stage~="return" then t.back="village approach failed" end end)
    h.submit(a,function() if p.stage~="return" then t.back="village approach timed out" end end)
    return true
end

function V.Save(o)
    local b=o.pigVillage
    if not b then return nil,{} end
    local data={sites=b.sites,last=b.last}
    local refs={}
    if b.trip then
        local t={}
        for k,v in pairs(b.trip) do
            if k~="pig" and k~="meatItem" and k~="bait" and k~="poop" then t[k]=v end
        end
        if b.trip.pig and b.trip.pig:IsValid() then t.pig=b.trip.pig.GUID;refs[#refs+1]=t.pig end
        local meat=b.trip.meatItem
        if meat and meat:IsValid() then t.meatItem=meat.GUID;refs[#refs+1]=meat.GUID end
        for _,kind in ipairs({"bait","poop"}) do
            t[kind]={}
            for v,n in pairs(b.trip[kind]) do if v:IsValid() and not v.components.inventoryitem.owner then
                t[kind][#t[kind]+1]={v.GUID,n}; refs[#refs+1]=v.GUID
            end end
        end
        data.trip=t
    end
    return data,refs
end
function V.Restore(o,data,ents)
    if not data then return end
    local b={sites=data.sites or {},last=data.last}
    o.pigVillage=b
    local t=data.trip
    if not t then return end
    local pig=t.pig and ents[t.pig]
    t.pig=pig and pig.entity or nil
    local meat=t.meatItem and ents[t.meatItem];t.meatItem=meat and meat.entity or nil
    if not t.batchVersion and not t.departed and not paid(t) then b.trip=nil;return end
    for _,kind in ipairs({"bait","poop"}) do
        local claims={}
        for _,entry in ipairs(t[kind] or {}) do
            local rec=ents[entry[1]]
            local v=rec and rec.entity
            if v and v:IsValid() and v.components.inventoryitem and not v.components.inventoryitem.owner then
                if units(v)==entry[2] then claims[v]=entry[2] end
            end
        end
        t[kind]=claims
    end
    b.trip=t
    for _,kind in ipairs({"bait","poop"}) do for v in pairs(t[kind]) do claim(t,kind,v,t[kind][v]) end end
    if t.pig then followMeals(t.pig) end
end
return V
