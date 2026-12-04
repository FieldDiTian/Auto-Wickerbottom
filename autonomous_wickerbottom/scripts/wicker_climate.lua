local Forage=require("wicker_foraging")
local Knowledge=require("wicker_knowledge")
local Climate={}
local heaters={hot={coldfire=true,coldfirepit=true,staffcoldlight=true},cold={campfire=true,firepit=true,stafflight=true}}
local lamps={minerhat=true,torch=true,lantern=true,molehat=true,yellowamulet=true}
local reserveDegrees=3

local function life(actor,item)
    local c=item.components
    local f=c.fueled
    local left=math.huge
    if f then
        if f:IsEmpty() then return 0 end
        local rate=f.rate*f.rate_modifiers:Get()
        if rate>0 then left=f.currentfuel/rate end
    end
    local p=c.perishable
    if p and p.perishremainingtime then
        local rate=require("wicker_rations").PerishRate(actor,item)
        if rate>0 then left=math.min(left,p.perishremainingtime/rate) end
    end
    return left
end

local function insulation(item,season)
    local ins=item and item.components.insulator
    if ins and ins:IsType(season) then return ins:GetInsulation() end
    return 0
end

local function reference(temp,hot)
    return hot and temp.overheattemp-reserveDegrees or reserveDegrees
end

function Climate.NeedsCover(h,item)
    local a=h.actor
    local t=a.components.temperature
    if not t or not t.overheattemp or not GetTemperatureAtXZ or not item.components.insulator
        or not item.components.insulator:IsType(SEASONS.SUMMER) then return false end
    local p=a:GetPosition()
    if GetTemperatureAtXZ(p.x,p.z)>=reference(t,true) then return true end
    local trip=h.climateCover
    return trip and trip.item==item and trip.untilTime>GetTime() and (not trip.entity or trip.entity:IsValid())
end

-- Forecast away from the current campfire or tree. Use the stock rate cap
-- for worn insulation, splitting the trip whenever a garment or stone expires.
-- Positive/negative carried heat represents a temporary change in equilibrium.
local function projected(a,ambient,hot,seconds)
    local c=a.components
    local temperature=c.temperature
    local season=hot and SEASONS.SUMMER or SEASONS.WINTER
    local winter,summer=temperature:GetInsulation()
    local ins=hot and summer or winter
    if hot then
        if temperature.sheltered then ins=ins-temperature.shelterinsulation end
        if not TheWorld:HasTag("cave") then
            if TheWorld.state.isdusk then ins=ins-TUNING.DUSK_INSULATION_BONUS
            elseif TheWorld.state.isnight then ins=ins-TUNING.NIGHT_INSULATION_BONUS end
        end
    end
    local equipment,changes={},{}
    local function add(untilTime,insulationLoss,heat,weight)
        if untilTime<=0 then return end
        equipment[#equipment+1]={untilTime=untilTime,insulation=insulationLoss,heat=heat,weight=weight}
        if untilTime<seconds then changes[#changes+1]=untilTime end
    end
    for _,item in pairs(c.inventory.equipslots) do
        local left=life(a,item)
        local n=insulation(item,season)
        if n>0 and left<seconds then ins=ins-n;add(left,n) end
        local heater=item.components.heater
        if heater then
            local heat,mult=heater:GetEquippedHeat(a)
            if heat and mult>0 and (hot and heater:IsEndothermic() or not hot and heater:IsExothermic()) then
                add(left,0,heat,mult)
            end
        end
    end
    for _,item in ipairs(c.inventory:FindItems(function(v)return v.prefab=="heatrock" end)) do
        local stone,heater=item.components.temperature,item.components.heater
        if stone and heater then
            local heat,mult=heater:GetCarriedHeat(a)
            local diff=hot and ambient-stone:GetCurrent() or stone:GetCurrent()-ambient
            if diff>10 and heat and mult>0 and (hot and heater:IsEndothermic() or not hot and heater:IsExothermic()) then
                local coldIns,hotIns=stone:GetInsulation()
                local rate=TUNING.SEG_TIME/(TUNING.SEG_TIME+(hot and hotIns or coldIns))
                -- Stock thermal stones turn neutral within ten degrees of ambient.
                -- Of the two useful stages, budget only the weaker emitted heat.
                add((diff-10)/rate,0,hot and math.max(10,heat) or math.min(40,heat),mult)
            end
        end
    end
    changes[#changes+1]=seconds
    table.sort(changes)
    local current,start=temperature:GetCurrent(),0
    local base=ambient+temperature.totalmodifiers+temperature:GetMoisturePenalty()
    for _,finish in ipairs(changes) do
        if finish>start then
            local clothing,power,weight=ins,0,0
            for _,e in ipairs(equipment) do
                if e.untilTime>start then
                    clothing=clothing+e.insulation
                    if e.heat and (hot and e.heat<current or not hot and e.heat>current) then
                        power,weight=power+e.heat*e.weight,weight+e.weight
                    end
                end
            end
            local equilibrium=(base+power)/(1+weight)
            local rate=TUNING.SEG_TIME/(TUNING.SEG_TIME+math.max(0,clothing))
            -- Only budget exposure in the adverse direction. A beneficial
            -- heater must actually change body temperature before departure.
            if hot and equilibrium>current then current=math.min(equilibrium,current+(finish-start)*rate)
            elseif not hot and equilibrium<current then current=math.max(equilibrium,current-(finish-start)*rate) end
            start=finish
        end
    end
    return current
end

local function location(target)
    if not target then return end
    local p=target.destination or target.point or target.tile
    if p and p.x and p.z then return p end
    return target.entity and target.entity:IsValid() and target.entity:GetPosition()
end

-- The surface worldtemperature component adds a sine wave over each native
-- clock phase (day +5, dusk 0, night -6). Use known phase boundaries only;
-- weather noise and a custom local temperature override stay observational.
local function comingPhase(seconds)
    local clock=TheWorld.net and TheWorld.net.components.clock
    local s=TheWorld.state
    if not clock or not s.timeinphase or TheWorld:HasTag("cave") then return 0,0 end
    local amplitude={day=5,dusk=0,night=-6}
    local now=(amplitude[s.phase] or 0)*math.sin(math.pi*s.timeinphase)
    local low,high=now,now
    local day=TUNING.TOTAL_DAY_TIME
    for i,phase in ipairs({"day","dusk","night"}) do
        local nextPhase=({"dusk","night","day"})[i]
        local start=clock:GetTimeUntilPhase(phase)
        local finish=clock:GetTimeUntilPhase(nextPhase)
        if phase==s.phase then
            if s.timeinphase<1 then start=-finish*s.timeinphase/(1-s.timeinphase) end
        elseif finish<start or nextPhase==s.phase then finish=finish+day end
        local span=finish-start
        if span>0 then
            for cycle=0,1 do
                local begin=start+cycle*day
                local first,last=math.max(0,-begin/span),math.min(1,(seconds-begin)/span)
                if last>=first then
                    local a,b=amplitude[phase]*math.sin(math.pi*first),amplitude[phase]*math.sin(math.pi*last)
                    low,high=math.min(low,a,b),math.max(high,a,b)
                    if first<=.5 and last>=.5 then low,high=math.min(low,amplitude[phase]),math.max(high,amplitude[phase]) end
                end
            end
        end
    end
    return low-now,high-now
end

function Climate.Trip(h,home,seconds,target)
    local a=h.actor
    local t=a.components.temperature
    if not t or not t.GetInsulation or not TUNING.SEG_TIME or type(TheWorld.state.temperature)~="number" then return end
    local pos=a:GetPosition()
    local ambient=GetTemperatureAtXZ(pos.x,pos.z)
    local lower,upper=ambient,ambient
    local globalLow,globalHigh=comingPhase(seconds)
    local function sample(p)
        if p then
            local value=GetTemperatureAtXZ(p.x,p.z)
            local surface=math.abs(value-TheWorld.state.temperature)<.01
            lower=math.min(lower,value+(surface and globalLow or 0))
            upper=math.max(upper,value+(surface and globalHigh or 0))
        end
    end
    local dest=location(target)
    sample(pos);sample(home);sample(dest)
    if dest then sample({x=(pos.x+dest.x)*.5,z=(pos.z+dest.z)*.5}) end
    local offset=t.totalmodifiers+t:GetMoisturePenalty()
    for _,direction in ipairs({"cold","hot"}) do
        local hot=direction=="hot"
        local env=hot and upper or lower
        local limit=reference(t,hot)
        if hot and env+offset>=limit or not hot and env+offset<=limit then
            local endTemp=projected(a,env,hot,seconds)
            if hot and endTemp>=limit or not hot and endTemp<=limit then
                return {direction=direction,seconds=seconds,destination=dest,entity=target and target.entity,
                    projected=endTemp,reason=hot and "cool down before heat exposure" or "warm up before cold exposure"}
            end
        end
    end
end

function Climate.Local(h)
    local risk=Climate.Trip(h,nil,24)
    if risk then risk.localOnly=true end
    return risk
end

local function safeLeg(a,pt)
    local p=a:GetPosition()
    if not TheWorld.Pathfinder:IsClear(p.x,0,p.z,pt.x,0,pt.z,a.components.locomotor.pathcaps or {}) then return false end
    if (TheWorld.state.isnight or TheWorld:HasTag("cave")) and not require("wicker_dark").SafeApproach(a,pt,
        p:Dist(pt)/math.max(.1,a.components.locomotor:GetRunSpeed())) then return false end
    local steps=math.max(1,math.ceil(p:Dist(pt)/4))
    for i=1,steps do if not Forage.SafePoint(a,p+(pt-p)*(i/steps)) then return false end end
    return true
end

local function approach(a,target,stop)
    local p,q=a:GetPosition(),target:GetPosition()
    local distance=p:Dist(q)
    if distance>45 then return end
    if distance<=stop+.3 then return Forage.SafeAt(a,p) and p or nil end
    local angle=math.atan2(p.z-q.z,p.x-q.x)
    for _,offset in ipairs({0,.65,-.65,1.3,-1.3}) do
        local pt=Vector3(q.x+stop*math.cos(angle+offset),0,q.z+stop*math.sin(angle+offset))
        if safeLeg(a,pt) then return pt end
    end
end

local Spare=require("wicker_spare_gear")
local function stock(h,request,home)
    local a=h.actor
    local inv=a.components.inventory
    local hot=request.direction=="hot"
    local season=hot and SEASONS.SUMMER or SEASONS.WINTER
    local counts=h:counts()
    local best,score
    local function value(v)
        if not v then return 0 end
        local benefit=insulation(v,season)
        local heater=v.components.heater
        if heater then
            local emitted,mult=heater:GetEquippedHeat(a)
            local current=a.components.temperature:GetCurrent()
            if emitted and mult>0 and (hot and heater:IsEndothermic() and emitted<current
                or not hot and heater:IsExothermic() and emitted>current) then
                benefit=benefit+math.abs(emitted-current)*mult
            end
        end
        return benefit*math.min(1,life(a,v)/request.seconds)
    end
    local function benefit(v,held,loose)
        local c=v.components
        local ii,eq=c.inventoryitem,c.equippable
        if not ii or ii.islockedinslot or not h:available(v) or (counts[v.prefab] or 0)+(loose and 1 or 0)<=h:reserved(v.prefab) then return end
        local gain,stone=0,false
        if eq and (c.insulator or c.heater) and not eq:IsRestricted(a) then
            local worn=inv:GetEquippedItem(eq.equipslot)
            if worn==v or worn and (worn.components.container or worn.components.equippable.preventunequipping
                or lamps[worn.prefab] and (not TheWorld.state.isday or require("wicker_dark").NeedsEquippedLight(a,worn,v))
                or require("wicker_rain").KeepCover(a,worn,v)) then return end
            if worn and TheWorld.state.israining and worn.components.waterproofer and
                worn.components.waterproofer:GetEffectiveness()>(c.waterproofer and c.waterproofer:GetEffectiveness() or 0) then return end
            gain=value(v)-value(worn)
            if life(a,v)<5 then return end
        elseif not held and v.prefab=="heatrock" and c.heater and c.temperature then
            local heat,mult=c.heater:GetCarriedHeat(a)
            local temp=a.components.temperature:GetCurrent()
            if heat and mult>0 and (hot and c.heater:IsEndothermic() and heat<temp or not hot and c.heater:IsExothermic() and heat>temp) then
                stone=true;gain=math.abs(heat-temp)*mult
                for _,own in ipairs(inv:FindItems(function(i)return i.prefab=="heatrock" end)) do
                    if own.components.temperature and (hot and own.components.temperature:GetCurrent()<=c.temperature:GetCurrent()
                        or not hot and own.components.temperature:GetCurrent()>=c.temperature:GetCurrent()) then return end
                end
            end
        end
        if gain<=0 then return end
        local value=gain
        if not held and not loose then
            local box=ii.owner
            if not home or not box or not box.components.container or box.components.container:IsOpenedByOthers(a)
                or not box:IsValid() or not h:available(box) or inv:CanAcceptCount(v,1)<=0 or not approach(a,box,2) then return end
            value=value/(1+math.sqrt(a:GetDistanceSqToInst(box))/12)
        end
        return value,stone
    end
    local function consider(v,held,loose)
        local rating,stone=benefit(v,held,loose)
        local source=held and 1 or loose and 2 or 3
        if rating and (not best or source<best.source or source==best.source and
            (rating>score or rating==score and v.GUID<best.item.GUID)) then
            best,score={kind=held and "equip" or loose and "pickup" or "fetch",item=v,stone=stone,source=source},rating
        end
    end
    h:eachStock(consider)
    if not best or best.source>1 then
        local loose=Spare.Find(h,function(v) return benefit(v,false,true) end)
        if loose then consider(loose,false,true) end
    end
    return best
end

function Climate.Work(h,home,request,refuel)
    local a=h.actor
    local function active()
        if request.entity and not request.entity:IsValid() then return false end
        if home and h.currentHome then
            local current=h.currentHome()
            if not current or current:DistSq(home)>1 then return false end
        end
        local plan
        if request.localOnly then plan=Climate.Local(h)
        else plan=Climate.Trip(h,home,request.seconds,{point=request.destination,entity=request.entity}) end
        return plan and plan.direction==request.direction
    end
    if not active() then return false end
    local nextGear=stock(h,request,home)
    if nextGear then
        local v=nextGear.item
        local function same()
            if not active() then return false end
            local chosen=stock(h,request,home)
            return chosen and chosen.item==v and chosen.kind==nextGear.kind
        end
        if nextGear.kind=="equip" then
            local submitted=h:inventoryAction(v,ACTIONS.EQUIP,same,"EQUIP_CLIMATE_GEAR")
            if submitted and request.direction=="hot" and not request.localOnly then
                h.climateCover={item=v,entity=request.entity,untilTime=GetTime()+request.seconds}
            end
            return submitted
        end
        if nextGear.kind=="pickup" then return Spare.Work(h,v,same,"PICK_UP_CLIMATE_GEAR") end
        local _,n=a.components.inventory:Has(v.prefab,1)
        return h:fetch(v.prefab,n+1,same,function(item)return item==v end)
    end
    local hot=request.direction=="hot"
    local p=a:GetPosition()
    local sources=TheSim:FindEntities(p.x,0,p.z,45,{"HASHEATER"},{"INLIMBO","burnt"})
    -- An extinguished home pit can have its HASHEATER tag disabled.
    if home then for _,v in ipairs(h.nearby or {}) do if heaters[request.direction][v.prefab] then sources[#sources+1]=v end end end
    table.sort(sources,function(x,y)return a:GetDistanceSqToInst(x)<a:GetDistanceSqToInst(y) end)
    local resting
    for _,v in ipairs(sources) do
        local heater=v:IsValid() and heaters[request.direction][v.prefab] and v.components.heater
        if heater and h:available(v) then
            local radius=math.min(2.2,(heater:GetHeatRadiusCutoff() or 5)*.7)
            local point=approach(a,v,radius)
            local function useful()
                if not v:IsValid() then return false end
                local heat=heater:GetHeat(a)
                return heat and (hot and heater:IsEndothermic() and heat<a.components.temperature:GetCurrent()-1
                    or not hot and heater:IsExothermic() and heat>a.components.temperature:GetCurrent()+1)
            end
            local f=v.components.fueled
            local travel=p:Dist(v:GetPosition())/math.max(1,a.components.locomotor:GetRunSpeed())
            local fuelNeeded=f and (travel+8)*f.rate*f.rate_modifiers:Get()
            if point and useful() and (not f or f.currentfuel>=fuelNeeded) then
                if p:DistSq(point)>.25 then
                    return h:walkOut(v,point,function()return active() and useful() and safeLeg(a,point) end)
                end
                resting=true
                break
            elseif point and f and (f.currentfuel<fuelNeeded or f:IsEmpty()) and refuel(h,v,home~=nil,true,function()
                    return active() and approach(a,v,radius) and math.max(0,fuelNeeded-f.currentfuel)>0
                end) then return true end
        end
    end
    if hot and home then
        local summer=require("wicker_summer")
        local ice=summer.Plan(h,home,request)
        if ice and (ice.kind=="chill" or ice.kind=="eat" or ice.kind=="take") then
            return summer.Work(h,home,ice,request,active)
        end
    end
    local pattern=hot and "strawhat" or "winterhat"
    if home then
        local counts=h:counts()
        local recipes={pattern}
        if not hot then recipes[#recipes+1]="earmuffshat" end
        local charge=resting
        if hot and not charge then
            for _,v in ipairs(h.stores or {}) do
                if v:IsValid() and v:HasTag("fridge") and not v:HasTag("nocool") and h:available(v)
                    and not v.components.container:IsFull() and approach(a,v,2) then charge=true;break end
            end
        end
        if charge then recipes[#recipes+1]="heatrock" end
        local function usefulRecipe(name,stock)
            if (stock[name] or 0)>0 then return false end
            if name=="heatrock" then return true end
            local worn=a.components.inventory:GetEquippedItem(EQUIPSLOTS.HEAD)
            if not worn then return true end
            if worn.components.equippable.preventunequipping or
                lamps[worn.prefab] and not TheWorld.state.isday then return false end
            local expected=name=="winterhat" and TUNING.INSULATION_MED or TUNING.INSULATION_SMALL
            return insulation(worn,hot and SEASONS.SUMMER or SEASONS.WINTER)*math.min(1,life(a,worn)/request.seconds)<expected
        end
        for _,name in ipairs(recipes) do
            if usefulRecipe(name,counts) and Knowledge.Plan(h,name,false,true) then
                return Knowledge.Craft(h,name,false,function()
                    return active() and not stock(h,request,home) and usefulRecipe(name,h:counts())
                end,true)
            end
        end
    end
    if resting then return false,hot and "cooling beside an endothermic source" or "warming beside a heat source",2,"temperature" end
    return false,"waiting for safe temperature or usable climate supplies",3,"temperature"
end

return Climate
