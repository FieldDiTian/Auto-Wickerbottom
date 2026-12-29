local Forage=require("wicker_field_safety")
local Hunger=require("robot/homeostasis").Hunger
local Summer={ALARM_MARGIN=12,WORK_MARGIN=20}

function Summer.Risk(actor,prepare)
    local t=actor.components.temperature
    if not t or not t.overheattemp then return false end
    local current=t:GetCurrent()
    if current>t.overheattemp then return true end
    local margin=t.overheattemp-current
    local window=30
    if margin>Summer.ALARM_MARGIN or not t.rate or t.rate<=0 then return false end
    if t.delta and t.delta>=margin and margin/t.rate<=window then return true end
    -- Night insulation ends at dawn. Allow the same preparation window
    -- at the native maximum warming rate, but never raise a combat alarm
    -- or abandon an errand on the forecast alone.
    local clock=prepare and TheWorld.state.issummer and TheWorld.state.isnight
        and TheWorld.net and TheWorld.net.components.clock
    if not clock or TheWorld:HasTag("cave") then return false end
    return clock:GetTimeUntilPhase("day")+margin<=window
end

local function coolingStone(item,actor)
    local c=item.components
    if item.prefab~="heatrock" or not c.heater or not c.temperature or require("wicker_worn_out").Is(item) then return false end
    -- Stock HeatFn refreshes the heater's thermic mode on this call.
    local heat,mult=c.heater:GetCarriedHeat(actor)
    local t,w=actor.components.temperature,TheWorld.state
    if not heat or mult<=0 then return false end
    if c.heater:IsEndothermic() then return heat<t:GetCurrent(),heat end
    -- Native heatrock.HeatFn compares the stone with local air. In a
    -- -10 degree yard the refrigerated stone is neutral until she leaves.
    -- Keep it for the hot field, but never treat it as active heat relief.
    local temp=c.temperature:GetCurrent()
    if w.issummer and w.isday and w.temperature and w.temperature>=t.overheattemp
        and w.temperature-temp>=30 and GetLocalTemperature and not Summer.Risk(actor) then
        local air=GetLocalTemperature(item)
        -- The carried stone may briefly warm the cooled yard while it
        -- still has the strongest cooling effect outdoors. Exchanging it
        -- then sent her straight back to the same fridge every few seconds.
        local ii=c.inventoryitem
        if temp<=10 and math.abs(temp-air)<=10
            or air<TUNING.STARTING_TEMP and ii and ii:GetGrandOwner()==actor then return true,-10 end
    end
    return false
end

-- In hot weather a low cold fire levels off above the target. She waited there
-- through whole days, let the harvest go and starved. Twenty seconds without
-- another degree is all this fire gives; warmCharge in wicker_climate does the
-- same for a small winter fire.
-- The measure holds while she steps off for more nitre: reset by every such
-- walk, it kept her there for two days at 50 degrees until she starved.
local function leveled(h)
    local t=h.actor.components.temperature
    if not h.summerCooling then h.summerLow=nil;return false end
    local low,now=h.summerLow,t:GetCurrent()
    -- The walk to the fire is no measure of it.
    if not low and now>=t.overheattemp-15 then return false end
    if not low or now<low.t-1 then h.summerLow={t=now,at=GetTime()};return false end
    -- A round trip to a chest can outlast the observation window. A
    -- source still taking degrees off her is not a plateau on return.
    return GetTime()-low.at>20 and (t.rate or 0)>=-.05
end

local function campTarget(h)
    local actor=h.actor
    local t=actor.components.temperature
    if leveled(h) and not t:IsOverheating() and t:GetCurrent()<t.overheattemp-15 then return t.overheattemp end
    -- A hungry resident may have to walk to a distant pantry and open it.
    -- Use the cooling still available from the lit pit before setting out.
    if h.summerCooling and h.summerPit and h.summerPit:IsValid() and actor:IsNear(h.summerPit,4)
        and actor.components.hunger:GetPercent()<.5 and (t.rate or 0)<-.2 and (t.delta or 0)<-3 then
        return math.max(t.overheattemp-45,t:GetCurrent()+t.delta+2)
    end
    -- Cool well below the heat before leaving: summer air warms her again
    -- the moment she steps away from the cold fire.
    if actor.components.hunger:GetPercent()<Hunger.URGENT then return t.overheattemp-30 end
    return t.overheattemp-45
end

local function keepChilling(h,stone)
    local pit=h.summerPit
    if not stone or not pit or not pit:IsValid() or not h.actor:IsNear(pit,4)
        or not pit.components.burnable:IsBurning() or h.actor.components.hunger:GetPercent()<.45
        or h.actor.components.temperature:GetCurrent()<=12 then return false end
    local t=stone.components.temperature
    return t:GetCurrent()>20 and (t.rate or 0)<-.05 and (t.delta or 0)<-2
end

local function freeFood(h,v)
    local e=v.components.edible
    local ii=v.components.inventoryitem
    if not ii or ii.islockedinslot or not e or (e.temperaturedelta or 0)>=0 or (e.temperatureduration or 0)<=0
        or (e.chill or 0)>=1 or not require("wicker_meals").SafeFood(h.actor,v) or not h:available(v) then return false end
    if h.pendingTrade and h.pendingTrade.item==v then return false end
    local n=require("wicker_cook_job").Planned(h)[v.prefab] or 0
    local keep=math.max(h:reserved(v.prefab),h.tripFood and h.tripFood[v.prefab] or 0,n)
    return keep==0 or (h:counts()[v.prefab] or 0)>keep
end

local function bellyActive(t)
    return t.bellytemperaturedelta and t.bellytemperaturedelta<0 and t.bellytime and t.bellytime>GetTime()+1
end

local function fridge(h,box)
    local c=box:IsValid() and box.components.container
    return c and box:HasTag("fridge") and not box:HasOneOfTags("nocool","fire","smolder","burnt")
        and not c:IsOpenedByOthers(h.actor) and h:available(box)
end

local function near(h,box,rescue,prepare,from)
    local a=h.actor
    local p,q=from or a:GetPosition(),box:GetPosition()
    local d=p:Dist(q)
    if d>20 then
        -- A reachable cold stone across the yard beats a detour to fetch
        -- grass. Allow time to free a slot and take it before heat damage.
        local t=a.components.temperature
        if not rescue or t.rate<=0 or (d-2)/a.components.locomotor:GetRunSpeed()+2>
            (t.overheattemp-t:GetCurrent())/t.rate then return false end
    end
    q=d>2 and q+(p-q)*(2/d) or p
    if not TheWorld.Pathfinder:IsClear(p.x,0,p.z,q.x,0,q.z,a.components.locomotor.pathcaps or {}) then return false end
    local steps=math.max(1,math.ceil(p:Dist(q)/3))
    local dark=false
    for i=1,steps do
        local mid=p+(q-p)*(i/steps)
        if not Forage.SafePoint(a,mid) then return false end
        if TheWorld.state.isnight and TheSim:GetLightAtPoint(mid.x,0,mid.z,.075)<.075 then dark=true end
    end
    if not dark then return true end
    if not prepare then return false end
    local lit,lamp=require("wicker_dark").WorkAccess(a,box,nil,nil,nil,h)
    return lit or lamp~=nil,lamp
end

local function startPair(h,box)
    local a,w=h.actor,TheWorld.state
    local t=a.components.temperature
    if not (w.issummer and w.isday and w.temperature and w.temperature>TUNING.STARTING_TEMP)
        or (h:counts().heatrock or 0)-h:reserved("heatrock")<2 then return false end
    if t:GetCurrent()>=TUNING.STARTING_TEMP then return true end
    if w.temperature<t.overheattemp or not t.rate then return false end
    -- At an ice ward, waiting for a plateau meant leaving both stones in
    -- the fridge. Budget the approach, transfer and crossing the cold field.
    local loss=0
    if t.rate<-.05 then
        local p=a:GetPosition()
        local radius=TUNING.DEERCLOPSEYEBALL_SENTRYWARD_RADIUS
        if not (radius and GetTemperatureAtXZ and GetTemperatureAtXZ(p.x,p.z)<=0) then return false end
        local speed=a.components.locomotor:GetRunSpeed()
        if speed<=0 then return false end
        loss=-t.rate*(2+(p:Dist(box:GetPosition())+2*radius)/speed)
    end
    return require("wicker_climate").AboveColdFloor(t,loss)
end

-- Exchange only when the fresh stone provides a stronger cooling effect.
local function rotating(h,old,fresh)
    local a=h.actor
    if not old:IsValid() or not fresh:IsValid() or not h:available(fresh)
        or old.components.inventoryitem.islockedinslot or fresh.components.inventoryitem.islockedinslot
        or old.components.inventoryitem:GetGrandOwner()~=a then return false end
    local ready,heat=coolingStone(fresh,a)
    local temp=fresh.components.temperature:GetCurrent()
    if not ready or temp>=old.components.temperature:GetCurrent() or temp>10 and not Summer.Risk(a) then return false end
    local working,output=coolingStone(old,a)
    return (not working or heat<output) and (h:counts().heatrock or 0)-h:reserved("heatrock")>=2
end

-- No intermediate free slot is required, even with a full backpack and
-- full fridge. Only touch the cursor while the native container is open.
local function exchange(h,box,old,fresh)
    local a=h.actor
    local inv,c=a.components.inventory,box.components.container
    local src,slot=inv,inv:GetItemSlot(old)
    if not slot then src=inv:GetOverflowContainer();slot=src and src:GetItemSlot(old) end
    local dest=c:GetItemSlot(fresh)
    if not slot or not dest or inv:GetActiveItem() or not c:IsOpenedBy(a)
        or not src:CanTakeItemInSlot(fresh,slot) or not c:CanTakeItemInSlot(old,dest) then return false end
    local before,after=old.components.temperature:GetCurrent(),fresh.components.temperature:GetCurrent()
    src:TakeActiveItemFromAllOfSlot(slot,a)
    if inv:GetActiveItem()==old then c:SwapActiveItemWithSlot(dest,a) end
    -- A refused swap puts the original stone back in its own slot.
    local active=inv:GetActiveItem()
    if active==old or active==fresh then
        src:PutAllOfActiveItemInSlot(slot,a)
        if inv:GetActiveItem()==active then inv:ReturnActiveItem(src==inv and slot or nil) end
    end
    if inv:GetActiveItem() or not old:IsValid() or not fresh:IsValid() or c:GetItemInSlot(dest)~=old
        or fresh.components.inventoryitem:GetGrandOwner()~=a or not coolingStone(fresh,a) then return false end
    print(string.format("[Wickerbot] STONE_SWAP icebox=%d stored=%d temp=%.1f carried=%d temp=%.1f",
        box.GUID,old.GUID,before,fresh.GUID,after))
    return true
end

local function looseStone(h)
    if not h.actor.Transform then return end
    return require("wicker_spare_gear").Find(h,function(v)
        if v.prefab=="heatrock" and not require("wicker_worn_out").Is(v) then return 1 end
    end)
end

-- A Dragonfly Furnace has a container but is not a pantry. In summer
-- withdraw only an existing thermal stone, never put supplies into it.
local function furnaceStone(h)
    if not (TheWorld.state.issummer or TheWorld.state.isspring) or h:reserved("heatrock")>0
        or (h:counts().heatrock or 0)>=2 then return end
    for _,v in ipairs(h.nearby or {}) do
        if v.prefab=="dragonflyfurnace" and v:IsValid() and h:available(v) then
            local c=require("wicker_inventory").Openable(h,v)
            -- A furnace can be just outside vine reach while the
            -- approach still crosses the safety margin. Wait for ice.
            if c and Forage.SafePoint(h.actor,v:GetPosition()) and near(h,v) then
                for slot=1,c:GetNumSlots() do
                    local stone=c:GetItemInSlot(slot)
                    if stone and stone.prefab=="heatrock" and h:available(stone)
                        and not stone.components.inventoryitem.islockedinslot
                        and not require("wicker_worn_out").Is(stone) then return stone end
                end
            end
        end
    end
end

local function campPlan(h,home)
    local function needed() return h.actor.components.temperature:GetCurrent()>campTarget(h) end
    if require("wicker_climate").SeekSource(h,home,"hot",needed,require("wicker_fire_fuel").UseFuel,true) then
        return {kind="camp",preparation="cooling",reason="cool down at the summer fire before leaving"}
    end
end

function Summer.Plan(h,home,request)
    local a=h.actor
    local t=a.components.temperature
    local risk=Summer.Risk(a)
    local atSummerBase=home and TheWorld.state.issummer and a:GetPosition():DistSq(home)<=24^2
    local campReach=home and TheWorld.state.issummer and GetTemperatureAtXZ and (a:GetPosition():DistSq(home)<=60^2 or h.summerPit and h.summerPit:IsValid() and a:GetDistanceSqToInst(h.summerPit)<=(a.components.locomotor:GetRunSpeed()*30)^2)
    local knownPit=home and TheWorld.state.issummer and h.summerPit and h.summerPit:IsValid()
    local pitDistance=knownPit and math.sqrt(a:GetDistanceSqToInst(h.summerPit)) or 0
    local returnTemp=pitDistance>60 and 40 or t.overheattemp and t.overheattemp-15
    local returning=knownPit and GetTemperatureAtXZ and pitDistance>24
        and (h.summerCooling and t:GetCurrent()>campTarget(h)
            or returnTemp and t:GetCurrent()>=returnTemp and GetTemperatureAtXZ(a:GetPosition().x,a:GetPosition().z)>=t.overheattemp)
    if not risk and not request and not atSummerBase and not campReach and not returning then return end
    local prepare=risk or atSummerBase and Summer.Risk(a,true)
    local leavingWarm=atSummerBase and TheWorld.state.isday and (t:GetCurrent()>=t.overheattemp-20
        or GetTemperatureAtXZ and GetTemperatureAtXZ(home.x,home.z)>=t.overheattemp-3)
    local inv=a.components.inventory
    local delivery=h.thermalDelivery
    if delivery then
        local item,box=delivery.item,delivery.box
        if item:IsValid() and fridge(h,box) and near(h,box)
            and box.components.container:CanAcceptCount(item,1)>0 then
            if item.components.inventoryitem:GetGrandOwner()==a and not item.components.inventoryitem.islockedinslot
                and not risk then
                return {kind="chill",item=item,box=box,delivery=delivery,reason="refrigerate the stored thermal stone"}
            end
        end
        if not item:IsValid() or not box:IsValid() or item.components.inventoryitem.owner~=delivery.source then
            h.thermalDelivery=nil
        end
    end
    local cold,warm,food,benefit=nil,nil,nil,0
    for _,v in ipairs(inv:FindItems(function(i) return i.prefab=="heatrock" or risk and i.components.edible end)) do
        local ii=v.components.inventoryitem
        if ii and not ii.islockedinslot then
            if v.prefab=="heatrock" then
                if coolingStone(v,a) then
                    if cold and cold.components.temperature:GetCurrent()<=v.components.temperature:GetCurrent() then
                        warm=v
                    else
                        warm,cold=cold or warm,v
                    end
                else warm=v end
            elseif not bellyActive(t) and freeFood(h,v) then
                local e=v.components.edible
                local strength=-e.temperaturedelta*(1-(e.chill or 0))*math.min(30,e.temperatureduration)
                if strength>benefit then food,benefit=v,strength end
            end
        end
    end
    if risk and t.rate<-.05 and (cold or bellyActive(t) or t.sheltered and t:GetCurrent()+t.delta<t.overheattemp-2)
        or campReach and h.summerCooling and t:GetCurrent()>campTarget(h)
            and require("wicker_climate").CoolingGround(a) then
        return {kind="recover",reason="body temperature is falling under native cooling"}
    end
    if risk and food and t:IsOverheating() and not (cold and t.rate<0) then
        return {kind="eat",item=food,reason="eat a cooling food to relieve heat damage"}
    end
    local pit=h.summerPit
    local grounded=h.chillingAtPit
    if grounded and (not grounded:IsValid() or grounded.components.inventoryitem.owner) then
        h.chillingAtPit=nil
    elseif grounded and pit and pit:IsValid() and a:IsNear(pit,8) and a:IsNear(grounded,6)
        and coolingStone(grounded,a) and inv:CanAcceptCount(grounded,1)>0 then
        return {kind="recover_stone",box=pit,item=grounded,reason="collect the chilled stone beside the endothermic fire"}
    end
    local chilled,recharge,lowest,nearest,needsSlot,emptyFridge
    local transfers={}
    local pair,iceCount=nil,0
    local carried=warm or cold
    if home and (atSummerBase or risk or carried or request) then
        for _,box in ipairs(h.stores or {}) do
            local c=fridge(h,box) and box.components.container
            local storedStones=0
            -- A stone in a different fridge across the yard is still
            -- cooling. Crossing the approach radius must not source a third.
            if c then
                for i=1,c:GetNumSlots() do
                    local item=c:GetItemInSlot(i)
                    if item and item.prefab=="heatrock" and not item.components.inventoryitem.islockedinslot
                        and not require("wicker_worn_out").Is(item) then storedStones=storedStones+1 end
                end
                iceCount=iceCount+storedStones
            end
            if c and near(h,box,risk and not cold,prepare) then
                if a:GetDistanceSqToInst(box)<=20^2 and storedStones<2 and (not c.IsFull or not c:IsFull()) and (not emptyFridge or a:GetDistanceSqToInst(box)<a:GetDistanceSqToInst(emptyFridge)) then
                    emptyFridge=box
                end
                -- With a spare already chilling, start the rotation on a
                -- warm summer day instead of leaving both stones in storage
                -- until her body reaches the single-stone departure limit.
                local start=storedStones>0 and not carried and atSummerBase and startPair(h,box)
                if prepare or request or leavingWarm or start or carried and TheWorld.state.issummer then
                    for i=1,c:GetNumSlots() do
                        local item=c:GetItemInSlot(i)
                        if item and item.prefab=="heatrock" and not item.components.inventoryitem.islockedinslot
                            and h:available(item) and coolingStone(item,a) and (risk or item.components.temperature:GetCurrent()<=10) then
                            local temp=item.components.temperature:GetCurrent()
                            if carried and not (warm and cold) and TheWorld.state.issummer
                                and rotating(h,carried,item) and not inv:GetActiveItem()
                                and c:CanTakeItemInSlot(carried,i) then
                                if not pair or temp<pair.item.components.temperature:GetCurrent() then
                                    pair={kind="swap",box=box,item=item,outgoing=carried,
                                        preparation="provision",reason="exchange the warming stone for the refrigerated one"}
                                end
                            elseif not carried and inv:CanAcceptCount(item,1)<=0 then
                                needsSlot=needsSlot or {item=item,box=box,kind="stone_space",start=start and not prepare,
                                    reason="free a slot for a chilled stone"}
                            elseif not carried then
                                local r={kind="take",box=box,item=item,start=start and not (prepare or request or leavingWarm),
                                    preparation="provision",reason="carry a chilled thermal stone"}
                                transfers[#transfers+1]={kind="take",id="take/"..item.GUID,entity=box,
                                    action="RUMMAGE",plan=r,penalty=math.max(0,temp+10)*.15}
                                if not lowest or temp<lowest then lowest,chilled=temp,r end
                            end
                        end
                    end
                end
                if warm and a:GetDistanceSqToInst(box)<=20^2 and c:CanAcceptCount(warm,1)>0 then
                    local dist=a:GetDistanceSqToInst(box)
                    local r={kind="chill",box=box,item=warm,spare=cold,reason="refrigerate the spent thermal stone"}
                    transfers[#transfers+1]={kind="chill",entity=box,action="RUMMAGE",plan=r,penalty=5}
                    if not nearest or dist<nearest then nearest,recharge=dist,r end
                end
            end
        end
    end
    if pair then return pair end
    -- Putting a spent stone away gives no cooling on the trip to the
    -- fridge. Keep the transfer if it makes room for a ready cold stone.
    local fire=risk and campReach and recharge and not needsSlot and campPlan(h,home)
    local canStore=needsSlot or not (t:IsOverheating() or fire)
    if recharge then recharge.exchange=needsSlot and needsSlot.item end
    if h.context and h.context.world and #transfers>0 then
        local options={}
        for _,r in ipairs(transfers) do
            if r.kind=="take" and (h:counts().heatrock or 0)>h:reserved("heatrock")
                or r.kind=="chill" and canStore then
                if r.kind=="chill" then r.plan.exchange=needsSlot and needsSlot.item end
                options[#options+1]=r
            end
        end
        if #options>0 then
            local pick=require("robot/methods").Select(h,h.context,"summer_stone",options,nil,false)
            if pick then return pick.plan end
            return
        end
        chilled,recharge=nil,nil
    end
    if chilled or needsSlot then
        local keep=h:reserved("heatrock")
        if keep>0 and (h:counts().heatrock or 0)<=keep then needsSlot=false
        elseif chilled then return chilled end
    end
    if risk and food and not cold then return {kind="eat",item=food,reason="eat a cooling food before overheating"} end
    if fire then return fire end
    if recharge and canStore then return recharge end
    if needsSlot and home and (needsSlot.start and h.deposit
        or prepare and require("wicker_survival").ThermalRoom(h,home,true,needsSlot.item,true)) then
        return needsSlot
    end
    -- A neutral stone in an ordinary chest never chills there. Use the same
    -- stock reservation and container transfer as for other household items.
    local byFire=not emptyFridge and pit and pit:IsValid() and not cold
    if atSummerBase and (emptyFridge or byFire) and not warm and iceCount+(cold and 1 or 0)<2 and not t:IsOverheating() and h.eachStock then
        local spare
        h:eachStock(function(v,held)
            if not held and v.prefab=="heatrock" and not v.components.inventoryitem.islockedinslot
                and h:available(v) and v.components.inventoryitem.owner and not v.components.inventoryitem.owner:HasTag("fridge")
                and (byFire or emptyFridge.components.container:CanAcceptCount(v,1)>0) and inv:CanAcceptCount(v,1)>0 then
                if not spare or a:GetDistanceSqToInst(v.components.inventoryitem.owner)<a:GetDistanceSqToInst(spare.components.inventoryitem.owner) then spare=v end
            end
        end)
        if not spare and emptyFridge and not grounded and h:reserved("heatrock")==0 then
            local loose=looseStone(h)
            if loose then return {kind="pickup",item=loose,box=emptyFridge,reason="recover a spare thermal stone for the fridge"} end
            local stone=not risk and TheWorld.state.isday and furnaceStone(h)
            if stone then
                -- Choose a reachable ice box from the pickup site. The
                -- fridge nearest her starting point may be across a wall.
                local source=stone.components.inventoryitem.owner:GetPosition()
                local best
                for _,dest in ipairs(h.stores) do
                    if fridge(h,dest) and dest.components.container:CanAcceptCount(stone,1)>0
                        and (not best or source:DistSq(dest:GetPosition())<source:DistSq(best:GetPosition()))
                        and near(h,dest,nil,nil,source) then best=dest end
                end
                if best then return {kind="stage",item=stone,box=best,furnace=true,reason="move a furnace stone to the ice box"} end
            end
        end
        if spare and (h:counts().heatrock or 0)>h:reserved("heatrock") then
            if byFire then return {kind="fire_stone",item=spare,box=pit,preparation="provision",reason="carry a thermal stone to the endothermic fire"} end
            return {kind="stage",item=spare,box=emptyFridge,reason="move a stored thermal stone to the ice box"}
        end
    end
    if warm and not h.chillingAtPit and pit and pit:IsValid() and a:IsNear(pit,3)
        and pit.components.burnable:IsBurning() and warm.components.temperature:GetCurrent()>t:GetCurrent()+5 then
        return {kind="ground_stone",box=pit,item=warm,reason="leave the hot stone beside the cold fire"}
    end
    if campReach and keepChilling(h,warm or cold) then
        return {kind="cool_stone",item=warm or cold,reason="wait for the thermal stone to cool at the endothermic fire"}
    end
    -- Walk back through short navigable legs before targeting the fuel
    -- slot. An ADDFUEL aimed across the entire settlement can never start.
    local temporary=h.summerFire
    if campReach and not risk and not request and temporary and temporary:IsValid()
        and temporary:GetPosition():DistSq(home)<=require("wicker_home_range").StorageRadius^2
        and near(h,temporary) and require("wicker_fire_fuel").KeepColdFire(h,temporary,true) then
        return {kind="sustain",box=temporary,reason="keep the last outdoor cold fire lit"}
    end
    -- Once the fridge is cooling her, the old walk to a pit is no
    -- longer needed. The heat forecast can still request emergency help.
    if cold and not risk and (t.rate or 0)<=0 then
        h.summerCooling,h.summerLow=nil,nil
        return
    end
    if returning and require("wicker_climate").ReturnToColdPit(h,true) then
        return {kind="return_pit",reason="return to the endothermic fire while there is time to reach camp"}
    end
    if campReach and t:GetCurrent()>(h.summerCooling and campTarget(h) or t.overheattemp-16) and (h.summerCooling or GetTemperatureAtXZ(a:GetPosition().x,a:GetPosition().z)>=t.overheattemp-3)
        and (h.summerCooling or t:GetCurrent()>=t.overheattemp-15 and t.rate>0) then
        return campPlan(h,home)
    elseif not returning then
        h.summerCooling=nil
    end
end

function Summer.Work(h,home,plan,request,stillNeeded)
    if plan.kind=="sustain" then
        return plan.box:IsValid() and near(h,plan.box)
            and require("wicker_fire_fuel").KeepColdFire(h,plan.box,false)
    end
    local a=h.actor
    local inv,t=a.components.inventory,a.components.temperature
    if plan.kind=="stone_space" then
        local item,box=plan.item,plan.box
        -- Before heat stress, stow surplus by the normal household rules.
        -- A full pack must not turn a safe visit into an emergency drop.
        if plan.start then
            local function stillCold()
                return (not stillNeeded or stillNeeded()) and startPair(h,box) and not inv:Has("heatrock",1)
                    and fridge(h,box) and item:IsValid() and box.components.container:GetItemSlot(item)
                    and h:available(item) and not item.components.inventoryitem.islockedinslot
                    and item.components.temperature:GetCurrent()<=10 and coolingStone(item,a) and near(h,box)
            end
            return stillCold() and h:deposit({recipeParts={heatrock=true},slots=1,needed=stillCold})
        end
        local function needed()
            if (not stillNeeded or stillNeeded()) and Summer.Risk(a,true) and fridge(h,box)
                and item:IsValid() and box.components.container:GetItemSlot(item) and h:available(item)
                and not item.components.inventoryitem.islockedinslot and coolingStone(item,a)
                and (h:counts().heatrock or 0)>h:reserved("heatrock") then
                return near(h,box,true,true)
            end
            return false
        end
        local ready,lamp=needed()
        if not ready then return false end
        -- Equipping a lamp from a full pack can free the slot itself.
        if lamp then
            return require("wicker_light_control").Equip(h,lamp,box,nil,function()
                local _,current=needed()
                return current==lamp
            end,"EQUIP_FOR_DARK_ROUTE")
        end
        return require("wicker_survival").ThermalRoom(h,home,true,item,false,needed)
    end
    if plan.kind=="cool_stone" then return "continue" end
    if plan.kind=="return_pit" then
        h.summerCooling=true
        local climate=require("wicker_climate")
        local cover,exposure=climate.SummerCover(h,home,true)
        if cover and climate.WearSummerCover(h,home,cover,exposure,true) then return true end
        return climate.ReturnToColdPit(h)
    end
    if plan.kind=="camp" then
        if h.summerPit and a:IsNear(h.summerPit,3) and a:IsInLight() and not t:IsOverheating()
            and a.components.hunger:GetPercent()<Hunger.CRITICAL and require("wicker_meals").CampRation(h) then return true end
        local function needed() return t:GetCurrent()>campTarget(h) and (not stillNeeded or stillNeeded()) end
        h.summerCooling=true
        local acted,resting=require("wicker_climate").SeekSource(h,home,"hot",needed,require("wicker_fire_fuel").UseFuel)
        if resting then return "continue" end
        return acted
    end
    if plan.kind=="recover" then return false,plan.reason,1,"temperature" end
    local item,box=plan.item,plan.box
    local function valid()
        if not item:IsValid() or stillNeeded and not stillNeeded() then return false end
        -- Planned anew at every step, another of five ice boxes came nearer as
        -- she walked and the trip was off: six in a row on her last morning,
        -- the stone never chilled (E05). Judge this transfer by itself.
        if plan.kind=="swap" then
            return TheWorld.state.issummer and fridge(h,box) and box.components.container:GetItemSlot(item)
                and not inv:GetActiveItem() and rotating(h,plan.outgoing,item)
                and near(h,box,Summer.Risk(a) and not coolingStone(plan.outgoing,a),Summer.Risk(a,true))
        end
        if plan.kind=="chill" or plan.kind=="take" then
            local ii,c=item.components.inventoryitem,box:IsValid() and box.components.container
            if not c or ii.islockedinslot or not fridge(h,box) or not near(h,box,plan.kind=="take" and Summer.Risk(a),plan.kind=="take" and Summer.Risk(a,true)) or not h:available(item) then return false end
            if plan.kind=="take" then
                if plan.start and not Summer.Risk(a) and (not startPair(h,box) or inv:Has("heatrock",1)) then return false end
                local keep=h:reserved("heatrock")
                return (keep<=0 or (h:counts().heatrock or 0)>keep) and c:GetItemSlot(item)~=nil and coolingStone(item,a) and inv:CanAcceptCount(item,1)>0
            end
            local swap=plan.exchange
            if Summer.Risk(a) and not (swap and swap:IsValid() and coolingStone(swap,a) and inv:CanAcceptCount(swap,1)<=0)
                and (t:IsOverheating() or home and TheWorld.state.issummer and GetTemperatureAtXZ and campPlan(h,home)) then return false end
            local spare=plan.spare
            return ii:GetGrandOwner()==a and c:CanAcceptCount(item,1)>0 and (not coolingStone(item,a)
                or plan.delivery and h.thermalDelivery==plan.delivery
                or spare and spare:IsValid() and spare.components.inventoryitem:GetGrandOwner()==a and coolingStone(spare,a))
        end
        local again=Summer.Plan(h,home,request)
        return again and again.kind==plan.kind and again.item==item and again.box==box
    end
    if plan.kind=="ground_stone" then
        local origin=a:GetPosition()
        return h:point(origin,item,ACTIONS.DROP,valid,function()
            if item:IsValid() and not item.components.inventoryitem.owner and item:IsNear(box,5) then
                h.chillingAtPit=item
                return true
            end
        end,"COOL_STONE_AT_FIRE")
    end
    if plan.kind=="recover_stone" then
        return h:pickup(item,valid,function() h.chillingAtPit=nil end,"RECOVER_CHILLED_STONE")
    end
    if plan.kind=="fire_stone" then
        local function usable(v)
            return v==item and v:IsValid() and h:available(v) and not v.components.inventoryitem.islockedinslot
        end
        return h:fetch("heatrock",1,function()
            return box:IsValid() and not t:IsOverheating() and usable(item) and (h:counts().heatrock or 0)>h:reserved("heatrock")
        end,usable)
    end
    if plan.kind=="pickup" then
        return require("wicker_spare_gear").Work(h,item,function()
            return not t:IsOverheating() and valid() and inv:CanAcceptCount(item,1)>0
        end,"RECOVER_THERMAL_STONE")
    end
    if plan.kind=="stage" then
        local source=item.components.inventoryitem.owner
        local function canStage()
            return (not stillNeeded or stillNeeded()) and item:IsValid() and source and source:IsValid()
                and item.components.inventoryitem.owner==source and not item.components.inventoryitem.islockedinslot
                and not t:IsOverheating() and fridge(h,box) and h:available(item)
                and box.components.container:CanAcceptCount(item,1)>0
                and (plan.furnace and not Summer.Risk(a) and TheWorld.state.issummer
                    and h:reserved("heatrock")==0 and (h:counts().heatrock or 0)<2
                    and require("wicker_inventory").Openable(h,source) and h:available(source)
                    and Forage.SafePoint(a,source:GetPosition()) and not require("wicker_worn_out").Is(item)
                    and near(h,box,nil,nil,source:GetPosition())
                    or not plan.furnace and (h:counts().heatrock or 0)>h:reserved("heatrock"))
        end
        if plan.furnace then
            if inv:CanAcceptCount(item,1)<=0 then
                return require("wicker_storage").ShedGear(h,canStage,"heatrock",1,nil,{heatrock=true})
            end
            return h:atContainer(source,function()
                local c=source.components.container
                local slot=c:GetItemSlot(item)
                if not slot or not canStage() or inv:CanAcceptCount(item,1)<=0 then return false end
                c:MoveItemFromCountOfSlot(slot,a,1,a)
                if not item:IsValid() or item.components.inventoryitem:GetGrandOwner()~=a then return false end
                h.thermalDelivery={item=item,box=box,source=source}
                return true
            end,canStage,"WITHDRAW_FURNACE_STONE")
        end
        local _,held=inv:Has("heatrock",1)
        -- Store the destination on submission. Harmless observations while the
        -- native withdrawal is in flight must not erase the promised delivery.
        h.thermalDelivery={item=item,box=box,source=source}
        return h:fetch("heatrock",held+1,canStage,function(v)return v==item end)
    end
    if plan.kind=="eat" then
        if not valid() then return false end
        local picker=a.components.playeractionpicker
        local act=h.findAction(picker:GetInventoryActions(item,false),ACTIONS.EAT) or h.findAction(picker:GetInventoryActions(item,true),ACTIONS.EAT)
        if not act then return false end
        act.wickerStep="EAT_COOLING_FOOD"
        local native=act.validfn
        act.validfn=function(action)return (not native or native(action)) and valid() end
        act:AddSuccessAction(function() act.wickerEffect=bellyActive(t) and true or false end)
        h.submit(act,function()h:failed(item)end)
        return true
    end
    if plan.kind=="swap" then
        return h:atContainer(box,function()
            if not valid() or not exchange(h,box,plan.outgoing,item) then return false end
            h.summerCooling,h.summerLow=nil,nil
            return true
        end,valid,"SWAP_THERMAL_STONES")
    end
    return h:atContainer(box,function()
        if not valid() then return false end
        local c=box.components.container
        if plan.kind=="take" then
            local slot=c:GetItemSlot(item)
            if not slot then return false end
            c:MoveItemFromCountOfSlot(slot,a,1,a)
            if not item:IsValid() or item.components.inventoryitem:GetGrandOwner()~=a or not coolingStone(item,a) then return false end
            h.summerCooling,h.summerLow=nil,nil
            return true
        end
        local src,slot=inv,inv:GetItemSlot(item)
        if not slot then src=inv:GetOverflowContainer();slot=src and src:GetItemSlot(item) end
        if not slot then return false end
        src:MoveItemFromCountOfSlot(slot,box,1,a)
        return item:IsValid() and c:GetItemSlot(item)~=nil
    end,valid,plan.kind=="take" and "TAKE_CHILLED_STONE" or "CHILL_THERMAL_STONE")
end

local shade={"eyebrellahat","umbrella","grass_umbrella","strawhat"}
local portable={}
for _,name in ipairs(shade) do portable[name]=true end

-- A single unreserved stone suffices at an endothermic fire. An ice
-- box can cool the second while the first one is being carried.
local function stoneStock(h,stock)
    local count=stock and stock.heatrock or 0
    local onIce,carried=0,0
    if h.eachStockOf then
        count=0
        h:eachStockOf("heatrock",function(v,held)
            local ii=v.components.inventoryitem
            if ii and not ii.islockedinslot and not require("wicker_worn_out").Is(v) then
                count=count+1
                if held then carried=carried+1
                elseif ii.owner and fridge(h,ii.owner) then onIce=onIce+1 end
            end
        end)
    end
    return math.max(0,count-h:reserved("heatrock")),onIce>0,onIce+carried
end

-- Two in ordinary chests cannot cool anyone. One must already be in a
-- working fridge, the other carried or also chilling.
function Summer.HasRotation(h)
    if not h.eachStockOf then return false end
    local count,onIce,paired=stoneStock(h)
    return onIce and count>=2 and paired>=2
end

function Summer.StoneGap(h,stock,pit,forecast)
    local count,onIce=stoneStock(h,stock)
    if count>=2 then return 0 end
    local canRotate=onIce
    if not canRotate then
        for _,box in ipairs(h.stores or {}) do
            -- Food can fill the fridge at dawn and leave it at the next meal.
            -- Require an actual slot for crafting, not for a spring ore trip.
            if fridge(h,box) and (forecast or not box.components.container:IsFull()) then canRotate=true;break end
        end
    end
    if not canRotate and (not pit or count>=1) then return 0 end
    if h.chillingAtPit and h.chillingAtPit:IsValid() then return 0 end
    if looseStone(h) or furnaceStone(h) then return 0 end
    return (canRotate and 2 or 1)-count
end

function Summer.NeedsStone(h,stock,pit)
    return Summer.StoneGap(h,stock,pit)>0
end

-- A recipe can be fully stocked and still fail the accessible-stock
-- check. Prefer any usable umbrella or unguarded recipe to a staff trip.
local function guardedPart(h,why)
    local part=why and why:match("^missing:(.+)")
    if not part or not h.eachStockOf or not require("wicker_brightshade").Present() then return end
    local frost=require("wicker_frost_harvest")
    local guard
    h:eachStockOf(part,function(v,held)
        local ii=v.components.inventoryitem
        local box=ii and ii.owner
        if held or guard or not box or not box.components.container or ii.islockedinslot
            or v:HasTag("nocrafting") or not h:available(v) then return end
        local _,root=frost.StockAccess(h,box)
        if root and frost.OpenStock(h,root,box,function()return true end,true) then
            guard={root=root,box=box,item=v}
        end
    end)
    return guard
end

-- Make portable shade and a rechargeable stone while there is still
-- daylight to visit the supplies and the science station.
function Summer.Recipe(h,home)
    local state=TheWorld.state
    local range=require("wicker_home_range")
    if not home or not state.isday or not (state.issummer or state.isspring and (state.remainingdaysinseason or 99)<=3)
        or not range.Contains(home,h.actor:GetPosition(),range.StorageRadius)
        or h.actor.components.hunger:GetPercent()<.55 then return false end
    local stock=h:counts()
    local know=require("wicker_knowledge")
    local haveShade,haveUmbrella=false,false
    local function shadeFound(name)
        haveShade=true
        if name=="eyebrellahat" or name=="umbrella" then haveUmbrella=true end
    end
    for _,name in ipairs(shade) do
        if h:held(name) or (stock[name] or 0)>h:reserved(name) then shadeFound(name) end
    end
    -- Sorting gear onto the ground frees a slot. Before crafting
    -- another copy, check the same pickup route even when the pack is full.
    if not haveUmbrella then
        require("wicker_recovery").Loose(h,home,function(v)
            if not haveUmbrella and portable[v.prefab] and (stock[v.prefab] or 0)+1>h:reserved(v.prefab)
                and not require("wicker_worn_out").Is(v) and require("wicker_spare_gear").Ground(h,v,require("wicker_climate").SUMMER_GEAR_SIGHT) then
                shadeFound(v.prefab)
            end
        end)
    end
    if not haveUmbrella then
        local mod=h.actor.components.builder.ingredientmod
        local torch=GetValidRecipe("torch")
        local lightReserve={}
        for _,part in ipairs(torch and torch.ingredients or {}) do
            lightReserve[part.type]=2*math.max(1,RoundBiasedUp(part.amount*mod))
        end
        local protected,guard
        for _,name in ipairs(shade) do
            if haveShade and name~="eyebrellahat" and name~="umbrella" then break end
            if guard and name~="umbrella" then break end
            local recipe=GetValidRecipe(name)
            if recipe then
                local supplied=true
                for _,ing in ipairs(recipe.ingredients) do
                    local spare=(stock[ing.type] or 0)-h:reserved(ing.type)-(lightReserve[ing.type] or 0)
                    if spare<math.max(1,RoundBiasedUp(ing.amount*mod)) then supplied=false;break end
                end
                if supplied then
                    local plan,why=know.Plan(h,name)
                    if plan then return name end
                    if not guard and state.issummer and (name=="eyebrellahat" or name=="umbrella") then
                        guard=guardedPart(h,why)
                        if guard then protected=name end
                    end
                end
            end
        end
        if guard then return protected,guard end
    end
    if (stock.rocks or 0)-h:reserved("rocks")<10 then return end
    if Summer.NeedsStone(h,stock,h.summerPit and h.summerPit:IsValid()) and know.Plan(h,"heatrock") then return "heatrock" end
end

function Summer.CoolingNow(h,home)
    local t=h.actor.components.temperature
    if home and TheWorld.state.issummer and t.overheattemp and t.rate
        and (Summer.Risk(h.actor,true) or h.summerCooling or h.summerPit and t:GetCurrent()>=40) then
        return Summer.Plan(h,home)
    end
end
return Summer
