-- A round reserves ingredients only until the pot accepts them. The pot's
-- receipt then owns that batch independently of the active order.
local Job={}

function Job.New(intent,plan,extra)
    local job={intent=intent,pots=plan.pots,total=plan.total}
    for k,v in pairs(extra or {}) do job[k]=v end
    return job
end

function Job.EndOrder(h,id)
    local job=h.cookJob
    if job and job.intent=="order" and job.orderId==id then h.cookJob=nil end
end

function Job.Planned(h)
    local job=h.cookJob
    if not job then return {} end
    if job.intent=="order" then
        local owner=TheWorld.components.wicker_survivor
        local head=owner and owner.playerOrder
        if not head or head.cancel or head.id~=job.orderId then return {} end
    end
    return job.total
end

function Job.Started(o,receipt,dish)
    o.serial=(o.serial or 0)+1
    local key=tostring(o.serial)
    receipt.orderId,receipt.orderBatch=o.id,key
    o.cook[key]={phase="cooking",dish=dish}
    o.made=(o.made or 0)+1
end

function Job.Harvested(o,receipt,ours,before,received)
    local row=o and o.id==receipt.orderId and o.cook and receipt.orderBatch and o.cook[receipt.orderBatch]
    if not row or row.phase~="cooking" then return end
    if ours and received>0 then
        row.phase,row.due,row.keep="carried",received,before
    else row.phase="taken" end
end

return Job
