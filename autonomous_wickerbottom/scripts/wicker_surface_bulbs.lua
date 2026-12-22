-- An observed surface flower bed can supply the same load as a cave trip.
-- Retain positions and counted stock, never a save-time entity or prediction.
local Storage=require("wicker_inventory")
local Surface={}
local CELL=16
local function time() return (TheWorld.state.cycles or 0)*TUNING.TOTAL_DAY_TIME+(TheWorld.state.time or 0)*TUNING.TOTAL_DAY_TIME end
local function owner() return TheWorld.components.wicker_survivor end
local function cell(x) return math.floor(x/CELL) end
local function inPatch(job,x,z) return math.abs(cell(x)-job.i)<=1 and math.abs(cell(z)-job.j)<=1 end
local function key(i,j) return i.."/"..j end
local function amount(v) return math.max(1,v.components.pickable.numtoharvest or 1) end
local function held(h) local _,n=h.actor.components.inventory:Has("lightbulb",1);return n end
local function left(job,total)
    return math.max(0,job.goal-math.max(job.picked,total-job.base))
end
local function draft(h,s,fuel,patches,route)
    local cells,total={},0
    local tick=time()
    local here=h.actor:GetPosition()
    for _,r in pairs(patches) do
        if r.ready<=tick and (r.retry or 0)<=tick then
            local i,j=cell(r.x),cell(r.z)
            local k=key(i,j)
            local p=Vector3(r.x,0,r.z)
            local d=here:DistSq(p)
            local row=cells[k] or {i=i,j=j,n=0,p=p,d=d}
            if d<row.d then row.p,row.d=p,d end
            row.n=row.n+(r.amount or 1)
            cells[k]=row;total=total+(r.amount or 1)
        end
    end
    local command=h.playerOrder and h.playerOrder.kind=="bulbs"
    local minBatch=command and 1 or 40
    if total<minBatch then return end
    local requested=fuel.ExpeditionBatch(h,s.counts)
    if requested==0 then return end
    local candidates={}
    for _,c in pairs(cells) do
        local n=0
        for i=c.i-1,c.i+1 do for j=c.j-1,c.j+1 do
            local neighbor=cells[key(i,j)]
            if neighbor then n=n+neighbor.n end
        end end
        if n>=minBatch then c.yield=n;candidates[#candidates+1]=c end
    end
    table.sort(candidates,function(a,b) return a.d<b.d end)
    for _,c in ipairs(candidates) do
        if route(h,s,h.actor,"visit",c.p) then
            return {i=c.i,j=c.j,orderId=command and h.playerOrder.id or nil,
                goal=math.min(requested,command and c.yield or c.yield>=80 and 80 or 40),picked=0,chilled=0,
                base=s.counts.lightbulb or 0,carried=held(h),homeX=s.home.x,homeZ=s.home.z}
        end
    end
end
local function cargo(h,job)
    local remaining=math.min(job.picked-job.chilled,held(h)-job.carried)
    if remaining<=0 then return end
    local free,rows=Storage.PackSurplus(h,"lightbulb")
    if free<=0 then return end
    for _,r in ipairs(rows) do
        if r.id=="lightbulb" and r.n>r.keep then
            local dest,n=Storage.Destination(h,r.item,math.min(r.n-r.keep,remaining),"icebox")
            if dest then return r,dest,n end
        end
    end
end
local function plan(job,method,entity,point,seconds,gear)
    return {kind="light_fuel",item="lightbulb",method=method,entity=entity,point=point,gear=gear,
        surfaceBatch=job,stockSite="surface_bulbs/"..key(job.i,job.j),urgency=82,
        seconds=3,roundTrip=seconds,reason=method=="chill" and "refrigerate the collected surface lightbulbs"
        or "collect the observed light-flower bed for home lighting"}
end
function Surface.Observe(h,s,fuel,view,route,rows)
    local o=owner()
    local raid=TheWorld.components.hounded
    if s.hounds or raid and (raid:GetWarning() or raid:GetAttacking()) then return end
    local job=o.surfaceBulbs
    if job and job.orderId and (not h.playerOrder or h.playerOrder.id~=job.orderId or h.playerOrder.cancel) then
        o.surfaceBulbs=nil
        return
    end
    if job and (job.homeX~=s.home.x or job.homeZ~=s.home.z or not (h.playerOrder and h.playerOrder.kind=="bulbs") and h:target("lightbulb",nil)==0) then
        o.surfaceBulbs=nil;return
    end
    local patches=o.bulbPatches
    job=job or draft(h,s,fuel,patches,route)
    if not job then return end
    local remaining=left(job,s.counts.lightbulb or 0)
    local room=fuel.BulbPackRoom(h)
    if not job.delivery and room>0 and remaining>0 then
        local at=h.actor:GetPosition()
        local choices={}
        local function offer(v,p,method,record)
            choices[#choices+1]={v=v,p=p,method=method,r=record,d=at:DistSq(p)}
        end
        for _,v in ipairs(view) do
            if fuel.IsBulbPlant(v) then
                local p=v:GetPosition();local pick=v.components.pickable
                if inPatch(job,p.x,p.z) and h:available(v) and pick:CanBePicked() and pick.caninteractwith and not pick.stuck
                    and amount(v)<=room and job.picked+amount(v)<=80
                    and (amount(v)<=remaining or job.picked<40) then offer(v,p,"pick") end
            end
        end
        local tick=time()
        for _,r in pairs(patches) do
            if inPatch(job,r.x,r.z) and r.ready<=tick and (r.retry or 0)<=tick then
                local p=Vector3(r.x,0,r.z)
                if at:DistSq(p)>18^2 then offer(h.actor,p,"visit",r) end
            end
        end
        table.sort(choices,function(a,b)return a.d<b.d end)
        local first
        for _,c in ipairs(choices) do
            local seconds,gear=route(h,s,c.v,c.method,c.p)
            if seconds then
                local result=plan(job,c.method,c.v,c.p,seconds,gear)
                result.record=c.r
                if not rows then return result end
                first=first or result
                rows[#rows+1]=result
            end
        end
        if first then return first end
        if #choices>0 then return end -- light or the route can become safe again
    end
    if o.surfaceBulbs~=job then return end
    job.delivery=true
    local _,fridge=cargo(h,job)
    if fridge then return plan(job,"chill",fridge,fridge:GetPosition()) end
    -- The cooler may have filled while away. Ordinary storage will retry
    -- as soon as it is available, including for partial or protected loads.
    o.surfaceBulbs=nil
end
function Surface.Work(h,s,p,fuel,route)
    local o,job=owner(),p.surfaceBatch
    if o.surfaceBulbs and o.surfaceBulbs~=job then return false end
    local fresh=o.surfaceBulbs==nil
    if fresh and (job.homeX~=s.home.x or job.homeZ~=s.home.z or fuel.ExpeditionBatch(h)<job.goal) then return false end
    local function active()
        return o.surfaceBulbs==job and (h.playerOrder and h.playerOrder.kind=="bulbs" or h:target("lightbulb",nil)~=0)
    end
    o.surfaceBulbs=job
    local function act()
        if p.method=="chill" then
            return h:atContainer(p.entity,function(a)
                local r,c,n=cargo(h,job)
                if not r or c~=p.entity then return false end
                local moved=Storage.Put(h,r.src,r.slot,r.item,c,n)
                if moved<=0 then return false end
                job.chilled=job.chilled+moved
                if not cargo(h,job) then
                    o.surfaceBulbs=nil
                    if a then a.wickerBulbBatchDone=true end
                end
                return true
            end,function() return active() and Storage.Usable(h,p.entity)~=nil end,"CHILL_SURFACE_LIGHTBULBS")
        end
        local function eligible()
            if not active() or job.delivery or left(job,h:counts().lightbulb or 0)<=0 then return end
            if p.method=="pick" then
                local plant=p.entity
                if not fuel.IsBulbPlant(plant) or not plant.components.pickable:CanBePicked() or not plant.components.pickable.caninteractwith
                    or plant.components.pickable.stuck or not h:available(plant)
                    or amount(plant)>fuel.BulbPackRoom(h) or job.picked+amount(plant)>80 then return end
            elseif not p.record or p.record.ready>time() or (p.record.retry or 0)>time() then return end
            return route(h,s,p.entity,p.method,p.point)
        end
        local secs,gear=eligible()
        if not secs then return false end
        if gear then return h:inventoryAction(gear,ACTIONS.EQUIP) end
        local function ready() local a,b=eligible();return a~=nil and b==nil end
        if p.method=="visit" then
            local here=h.actor:GetPosition();local d=here:Dist(p.point)
            if d<=18 then h.bulbSight=nil;return false end
            local scale=math.min(12,d-16)/d
            local pt=Vector3(here.x+(p.point.x-here.x)*scale,0,here.z+(p.point.z-here.z)*scale)
            local a=BufferedAction(h.actor,nil,ACTIONS.WALKTO,nil,pt)
            a.wickerStep="REVISIT_LIGHT_FLOWERS";a.validfn=ready
            local function failed() if not a.wickerCancelled then p.record.retry=time()+TUNING.SEG_TIME end end
            a:AddFailAction(failed);h.submit(a,failed);return true
        end
        local before,n=held(h),amount(p.entity)
        local counted=false
        return h:action(p.entity,ACTIONS.PICK,nil,ready,function(a)
            local gained=math.min(n,held(h)-before)
            if counted or not a.wickerPicked or gained<=0 or p.entity:IsValid() and p.entity.components.pickable:CanBePicked() then return false end
            job.picked=job.picked+gained;counted=true;h.bulbSight=nil
            return true
        end,"PICK_SURFACE_LIGHTBULBS")
    end
    local acted=act()
    if fresh and not acted and job.picked==0 then o.surfaceBulbs=nil end
    return acted
end
return Surface
