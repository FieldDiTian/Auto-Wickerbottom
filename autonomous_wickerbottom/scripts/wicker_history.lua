local History={}

-- All snapshots must be plain save data. Combine stacks so a ground or bag
-- merge does not look like consumption, and retain the oldest perishable lot.
function History.Pack(actor)
    local bag,oldest={},{}
    local function observe(item)
        local name=item.prefab
        local stack=item.components.stackable
        bag[name]=(bag[name] or 0)+(stack and stack:StackSize() or 1)
        local perishable=item.components.perishable
        if perishable then
            local fraction=perishable:GetPercent()
            oldest[name]=math.floor(100*math.min((oldest[name] or 100)/100,fraction)+.00001)
        end
    end
    actor.components.inventory:ForEachItem(observe)
    return bag,next(oldest) and oldest
end

function History.Changes(before,after)
    if not before or not after then return end
    local changes={}
    for _,key in ipairs({"hunger","health","sanity","light","temperature","wetness"}) do
        if before[key] and after[key] and before[key]~=after[key] then changes[key]=after[key]-before[key] end
    end
    if before.bag and after.bag then
        local items={}
        for name,n in pairs(before.bag) do
            if after.bag[name]~=n then items[name]=(after.bag[name] or 0)-n end
        end
        for name,n in pairs(after.bag) do
            if not before.bag[name] then items[name]=n end
        end
        if next(items) then changes.items=items end
    end
    return next(changes) and changes
end
local function cell(x,z)
    return x and string.format("%d.%d",math.floor(x/4),math.floor(z/4)) or "away"
end

function History.Route(here,there)
    return "gold-route/"..cell(here.x,here.z).."/"..cell(there.x,there.z)
end

-- Keep the forecast that actually caused the choice. Items, coordinates
-- and routes in a live plan may be replaced before the native act settles.
function History.Intent(option)
    local p=option.target or {}
    local note={eta=option.eta,risk=option.risk,tier=option.tier,reason=option.reason}
    for _,key in ipairs({"kind","action","stage","name","bookName","plot","round","phase","product","distance","stageLeft","roundTrip","quantity"}) do
        local value=p[key]
        if type(value)=="string" or type(value)=="number" then note[key]=value end
    end
    local place=p.point or p.tile
    if place and type(place)=="table" then note.x,note.z=place.x,place.z end
    local target=p.entity
    if target then note.target=target.prefab end
    if p.lane then note.route=p.lane.key end
    local item=p.item
    if type(item)=="string" then note.input=item
    elseif type(item)=="table" and item.prefab then
        note.input=item.prefab
        local perish=item.components and item.components.perishable
        if perish then note.freshness=perish:GetPercent() end
    end
    if p.growth then
        note.coverage=p.growth.coverage
        note.sanity=p.growth.sanity
        note.expected={}
        for name,units in pairs(p.growth.expected or {}) do note.expected[name]=units end
    end
    return note
end

function History.Key(option,now)
    local plan=option.target or {}
    local destination=plan.entity
    local focus=plan.kind or plan.book or plan.reason or option.reason
    if type(focus)~="string" then focus=option.reason end
    if option.id=="gold_trade" and plan.lane then
        focus=plan.lane.key
    elseif option.id=="farm" and plan.round then
        focus="field/"..plan.round
    elseif option.id=="farm" and plan.plot then
        focus="plot/"..plan.plot
    elseif option.id=="read_book" and plan.name and plan.point then
        focus=plan.name.."/"..cell(plan.point.x,plan.point.z)
    elseif destination and destination:IsValid() then
        local x,_,z=destination.Transform:GetWorldPosition()
        local site=destination.prefab.."/"..cell(x,z)
        focus=(option.id=="resources" or option.id=="forage_supplies") and (focus or "-").."/"..site or site
    elseif option.target and option.target.tile then
        local tile=option.target.tile
        focus=(focus or "-").."/"..cell(tile.x,tile.z)
    end
    return table.concat({option.id,cell(now.homeX,now.homeZ),now.season,focus or "-"},"/")
end

local disruption={pursuit=true,["hound warning"]=true,hot=true,cold=true,dark=true,fire=true,
    ["target removed"]=true,["item taken by another player"]=true,["container in use"]=true,
    ["pot occupied"]=true,["plant no longer ripe"]=true,timeout=true}

local function absolute(at)
    return at and at.day and at.time and (at.day+at.time)*TUNING.TOTAL_DAY_TIME
end

local function checkpoint(task)
    if task.confirmed and task.confirmed>0 and task.last and task.last.action then
        -- Group only like steps at similar progress; a first withdrawal and
        -- a tenth tending action have different remaining workloads.
        return "remaining/"..math.min(task.confirmed,12).."/"..task.last.action
    end
end

function History.Remaining(model,task,key,estimate)
    if not task or task.estimateKey~=key then return estimate end
    local step=checkpoint(task)
    if not step then return estimate end
    local remainder=model:Predict(key,step,nil,2)
    if remainder then return math.min(estimate,math.max(1,remainder)) end
    if not task.disrupted and model:Predict(key,"seconds",nil,2) then
        return math.max(1,estimate-(task.activeSeconds or 0))
    end
    return estimate
end

function History.Task(model,event,task,reason,at)
    if not model or not task.estimateKey then return end
    local key=task.estimateKey
    if event=="step" and task.last and task.last.seconds then
        model:RecordMetric(key,"action/"..task.last.action,task.last.seconds)
        task.activeSeconds=(task.activeSeconds or 0)+task.last.seconds
        local mark=absolute(at)
        if mark and not task.disrupted then
            task.timingMarks=task.timingMarks or {}
            local marks=task.timingMarks
            if #marks>=12 then table.remove(marks,1) end
            marks[#marks+1]={key=checkpoint(task),at=mark}
        end
    elseif event=="interrupted" or event=="failed" then
        task.disrupted=true
        if disruption[reason] then model:RecordMetric(key,"failure",1) end
    elseif event=="completed" and at and not task.disrupted then
        local begin=task.start
        local dt=((at.day-begin.day)+(at.time-begin.time))*TUNING.TOTAL_DAY_TIME
        if dt>=0 then model:RecordMetric(key,"seconds",dt) end
        model:RecordMetric(key,"failure",0)
        for _,mark in ipairs(task.timingMarks or {}) do
            local rest=absolute(at)-mark.at
            if mark.key and rest>=0 then model:RecordMetric(key,mark.key,rest) end
        end
        if at.light and begin.light and begin.light>=at.light and
            begin.lightStock==at.lightStock and begin.phase==at.phase and begin.phase~="day" then
            model:RecordMetric(key,"lightUse",begin.light-at.light)
        end
    end
end

return History
