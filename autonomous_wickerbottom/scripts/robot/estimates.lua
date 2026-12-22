-- Primitive estimates augment the existing task, trip and hazard models.
-- Keys are scoped to this settlement, season and destination cell. No GUIDs.
local Learning=require("robot/learning")
local Estimates={}
local function cell(x,z)
    if not x or not z then return "-" end
    return math.floor(x/16)..","..math.floor(z/16)
end
function Estimates.Key(skill,world,home,point)
    return table.concat({"primitive1",world.shard,world.actor.season or "-",cell(home and home.x,home and home.z),
        skill,cell(point and point.x,point and point.z)},"/")
end
function Estimates.Predict(model,key,seconds,point)
    local fallback=math.max(0,seconds)
    if not model or not model.enabled or not model.Predict then return fallback,0,0 end
    local duration=model:Predict(key,"seconds",fallback,2)
    local risk=model:Predict(key,"failure",0,2)
    local hazard=point and Learning.Hazard(point.x,point.z) or 0
    return math.max(.05,duration),math.min(1,math.max(0,risk)),math.min(15,math.max(0,hazard))
end
function Estimates.Cost(model,key,seconds,point)
    local duration,risk,hazard=Estimates.Predict(model,key,seconds,point)
    return duration+12*risk+hazard
end
function Estimates.Record(model,key,event,seconds,point)
    if not key or not model or model.enabled==false or not model.RecordMetric then return end
    if event=="intervention" or event=="interrupted" then
        model:RecordMetric(key,event,1)
        return
    end
    if event~="confirmed" and event~="failed" then return end
    model:RecordMetric(key,"failure",event=="failed" and 1 or 0)
    if event=="confirmed" then
        if seconds and seconds>0 then model:RecordMetric(key,"seconds",seconds) end
    elseif point then Learning.MarkHazard(point.x,point.z,.25,"route") end
end
return Estimates
