-- Rolling estimates for this world. The decision policy still owns eligibility,
-- reservations, safety thresholds and all native-action postconditions.
local Experience=Class(function(self,inst)
    self.inst=inst
    self.models={}
    self.workRoutes={}
    self.serial=0
    self.enabled=false
end)

function Experience:SetLearning(enabled)
    self.enabled=enabled==true
    self.override=self.enabled
end

function Experience:Predict(key,metric,default,minSamples)
    local row=self.enabled and self.models[key]
    local sample=row and row[metric]
    return sample and (not minSamples or sample.n>=minSamples) and sample.mean or default
end

local function record(self,rows,capacity,key,metric,value)
    if type(key)~="string" or type(value)~="number" or value~=value or math.abs(value)==math.huge then return end
    local row=rows[key]
    if not row then
        local count,oldest,oldSerial=0,nil,math.huge
        for k,v in pairs(rows) do
            count=count+1
            if v.serial<oldSerial then oldest,oldSerial=k,v.serial end
        end
        if count>=capacity then rows[oldest]=nil end
        row={}
        rows[key]=row
    end
    self.serial=self.serial+1
    row.serial=self.serial
    local a=row[metric]
    if not a then row[metric]={n=1,mean=value}; return end
    a.n=a.n+1
    a.mean=a.mean+(value-a.mean)/math.min(8,a.n)
end

function Experience:RecordMetric(key,metric,value)
    record(self,self.models,384,key,metric,value)
end

-- Local chore routes have their own budget. A large base must not displace
-- crop, kitchen or expedition estimates as it discovers new areas.
function Experience:RecordWorkMetric(key,metric,value)
    record(self,self.workRoutes,128,key,metric,value)
end

function Experience:WorkRoute(key)
    return self.enabled and self.workRoutes[key] or nil
end

function Experience:OnSave()
    return {models=self.models,workRoutes=self.workRoutes,serial=self.serial,override=self.override,robot=self.robot}
end

function Experience:OnLoad(data)
    self.models,self.workRoutes,self.serial=data.models or {},data.workRoutes or {},data.serial or 0
    -- Hazard map, order durations and task outcomes (robot/learning.lua).
    self.robot=type(data.robot)=="table" and data.robot or nil
    if data.override~=nil then self:SetLearning(data.override) end
end

return Experience
