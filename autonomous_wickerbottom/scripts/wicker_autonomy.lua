-- The shard selects its optional goal sources once, before spawning a
-- resident. Keep this leaf independent of the workers consuming them.
local A={}
local function none() return nil end

function A.Configure(enabled,version)
    A.enabled=enabled==true
    A.Target,A.Observe,A.TripWanted,A.TripEnded,A.Update,A.Facts=none,none,none,none,none,none
    A.Work,A.index=nil,nil
    if not A.enabled then return end
    local mission=require("wicker_mission")
    local steps=require("wicker_mission_steps")
    local facts=require("wicker_mission_facts")
    mission.VERSION=version
    A.index=require("robot/guide_index")
    A.Target,A.Observe,A.Work=mission.Target,steps.Observe,steps.Work
    A.TripWanted,A.TripEnded=steps.TripWanted,steps.TripEnded
    A.Update=mission.Update
    A.Facts=function(actor,nearby,danger)
        if danger then facts.Attach(actor)
        else facts.Observe(actor,nearby,actor:GetPosition()) end
    end
end

function A.CaveOrder(order)
    return A.enabled or order and order.kind=="bulbs" and not order.cancel
end

A.Configure(false)
return A
