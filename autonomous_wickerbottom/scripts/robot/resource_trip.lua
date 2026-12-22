-- Work and travel share a time budget. The caller supplies measured route
-- lengths, including the return route to the current safe destination.
local Trip={}
function Trip.Check(r)
    if not r.source then return nil,"source unconfirmed" end
    if r.unsafe then return nil,"unsafe site" end
    if not r.outward or not r.back or not r.speed or r.speed<=0 then return nil,"no return route" end
    if not r.room then return nil,"no capacity" end
    if r.hits and r.hits>0 then
        if not r.uses or r.uses<=0 then return nil,"missing tool" end
        if r.uses<r.hits then return nil,"insufficient durability" end
    end
    local arrival=r.outward/r.speed+(r.prepare or 0)
    local total=arrival+(r.work or 0)+r.back/r.speed+(r.margin or 8)
    if r.expires and r.expires<=arrival then return nil,"source expired" end
    if r.food and r.food<=total then return nil,"insufficient food" end
    if r.daylight and total>r.daylight and (r.light or 0)<total-r.daylight+6 then
        return nil,"insufficient light"
    end
    if r.climate and r.climate(total) then return nil,"unsafe temperature" end
    return total
end

return Trip
