-- Learning node. Everything here is O(1) per event and bounded in size.
--
-- 1. Hazard map: a sparse grid of places where she was hurt, fled or died.
--    Weights decay with a three-day half-life. Routine chores whose target
--    lies in a hot cell pay a travel penalty, so the planner prefers the same
--    chore elsewhere or later. Commands and survival never pay it.
-- 2. Command durations: an exponential average per Guide order kind, shown as
--    an ETA in the Guide status.
-- 3. Skill outcomes: success, failure and interruption counts per task id and
--    season. A routine chore with no more specific failure estimate may
--    use these counts once there are at least three completed trials.
-- Data lives on the world's wicker_experience component and saves with it.
local Learning={}

local CELL=16              -- world units (four turf tiles)
local CAP=256              -- cells kept
local HALF_LIFE=3          -- days
local MAX_PENALTY=15       -- score points, about 4 minutes of travel
local ORDER_SMOOTHING=.3

local function store()
    local exp=TheWorld and TheWorld.components.wicker_experience
    if not exp then return nil end
    exp.robot=exp.robot or {}
    local r=exp.robot
    r.hazard=r.hazard or {}
    r.orders=r.orders or {}
    r.skills=r.skills or {}
    return r
end
Learning.Store=store

local function enabled()
    local model=TheWorld and TheWorld.components.wicker_experience
    return model and model.enabled
end

local function today()
    local w=TheWorld and TheWorld.state
    if w and w.cycles then return w.cycles+(w.time or 0) end
    return (GetTime and GetTime() or 0)/((TUNING and TUNING.TOTAL_DAY_TIME) or 480)
end
local function cellKey(x,z) return math.floor(x/CELL)..","..math.floor(z/CELL) end
Learning.CellKey=cellKey

local function decayed(row,now)
    if not row then return 0 end
    return row.w*0.5^(math.max(0,now-row.day)/HALF_LIFE)
end

function Learning.Hazard(x,z)
    local r=store()
    return r and decayed(r.hazard[cellKey(x,z)],today()) or 0
end

function Learning.MarkHazard(x,z,weight,kind)
    local r=store()
    if not r or type(x)~="number" or type(z)~="number" or not weight or weight<=0 then return end
    local key,now=cellKey(x,z),today()
    local row=r.hazard[key]
    if not row then
        local count,weakest,weakestW=0,nil,math.huge
        for k,v in pairs(r.hazard) do
            count=count+1
            local w=decayed(v,now)
            if w<weakestW then weakest,weakestW=k,w end
        end
        if count>=CAP and weakest then r.hazard[weakest]=nil end
        row={w=0,day=now,n=0}
        r.hazard[key]=row
    end
    row.w=decayed(row,now)+weight
    row.day,row.n=now,row.n+1
    row.kind=kind or row.kind
end

local function targetPoint(option)
    local t=option and option.target
    if type(t)~="table" then return end
    local e=t.entity
    if e and e.IsValid and e:IsValid() then
        if e.Transform then
            local x,_,z=e.Transform:GetWorldPosition()
            return x,z
        end
        local p=e.GetPosition and e:GetPosition()
        if p then return p.x,p.z end
    end
    local p=t.point
    if p and p.x and p.z then return p.x,p.z end
    if type(t.x)=="number" and type(t.z)=="number" then return t.x,t.z end
end

-- A score penalty for routine chores. Zero for unknown or safe places.
function Learning.TravelPenalty(option)
    if not enabled() then return 0 end
    local x,z=targetPoint(option)
    if not x then return 0 end
    local w=Learning.Hazard(x,z)
    if w<.5 then return 0 end
    return math.min(MAX_PENALTY,4*w)
end

function Learning.Attach(actor)
    if actor._wickerLearning or not actor.ListenForEvent then return end
    actor._wickerLearning=true
    actor:ListenForEvent("attacked",function(inst,data)
        local damage=data and data.damage or 0
        local x,_,z=inst.Transform:GetWorldPosition()
        Learning.MarkHazard(x,z,math.max(.25,damage/25),data and data.attacker and data.attacker.prefab or "attack")
    end)
    actor:ListenForEvent("death",function(inst,data)
        local x,_,z=inst.Transform:GetWorldPosition()
        Learning.MarkHazard(x,z,5,data and data.cause or "death")
    end)
end

-- Guide order timing -------------------------------------------------------
local function seconds() return today()*((TUNING and TUNING.TOTAL_DAY_TIME) or 480) end

function Learning.OrderStarted(o)
    if o and not o.startedAt then o.startedAt=seconds() end
end

function Learning.OrderFinished(o,ok)
    local r=store()
    if not r or not o or not o.startedAt or not o.kind then return end
    local elapsed=seconds()-o.startedAt
    if elapsed<0 or elapsed>4800 then return end
    local row=r.orders[o.kind] or {n=0,ok=0}
    r.orders[o.kind]=row
    row.n=row.n+1
    if ok then
        row.ok=row.ok+1
        row.mean=row.mean and row.mean+ORDER_SMOOTHING*(elapsed-row.mean) or elapsed
    end
end

function Learning.OrderETA(kind)
    if not enabled() then return nil end
    local r=store()
    local row=r and r.orders[kind]
    return row and row.mean and row.ok>=1 and row.mean or nil
end

-- Task outcomes ------------------------------------------------------------
function Learning.TaskOutcome(id,event)
    local r=store()
    if not r or type(id)~="string" then return end
    if event~="completed" and event~="failed" and event~="interrupted" then return end
    local key=id.."/"..tostring(TheWorld.state and TheWorld.state.season)
    local row=r.skills[key]
    if not row then
        local count=0
        for _ in pairs(r.skills) do count=count+1 end
        if count>=192 then return end
        row={completed=0,failed=0,interrupted=0}
        r.skills[key]=row
    end
    row[event]=row[event]+1
end

-- Laplace-smoothed success rate, or nil when there are too few trials.
function Learning.SuccessRate(id)
    local r=store()
    local row=r and r.skills[id.."/"..tostring(TheWorld.state and TheWorld.state.season)]
    if not row then return nil end
    local n=row.completed+row.failed
    if n<3 then return nil end
    return (row.completed+1)/(n+2)
end

function Learning.FailureRisk(model,key,id,tier)
    if not model.enabled then return 0 end
    local specific=model:Predict(key,"failure",nil)
    if specific~=nil then return specific end
    local rate=tier and tier<=2 and Learning.SuccessRate(id)
    return rate and 1-rate or 0
end

return Learning
