-- Only a home Ice Crystalizer's temperature-driven boulders belong to this
-- chore. A normal glacier is never a reason to leave home.
local Storage=require("wicker_inventory")
local Range=require("wicker_home_range")
local Field=require("wicker_field_safety")
local Ice={}
local skip={"INLIMBO","FX","NOCLICK","fire","outofreach"}
local targets={"MINE_workable","_inventoryitem"}
local function radius() return TUNING.DEERCLOPSEYEBALL_SENTRYWARD_ROCK_ICE_MAX_DENSITY_RAD end
local function atHome(h,ward)
    return ward:IsValid() and not ward:IsInLimbo() and not ward:HasTag("burnt")
        and Range.Contains(h.materialHome,ward:GetPosition(),Storage.RADIUS)
end
local function ready(h,ward,v)
    if not atHome(h,ward) or not v:IsValid() or v:IsInLimbo() or not h:available(v) then return false end
    local p=v:GetPosition()
    if v.prefab=="ice" then
        local item=v.components.inventoryitem
        if not item or item.owner or not item.canbepickedup or item.islockedinslot
            or ward:GetPosition():DistSq(p)>(radius()+4)^2 then return false end
    elseif v.prefab=="rock_ice_temperature" then
        local w=v.components.workable
        if not w or not w:CanBeWorked() or w:GetWorkAction()~=ACTIONS.MINE
            or ward:GetPosition():DistSq(p)>radius()^2 then return false end
    else return false end
    return Field.SafeAt(h.actor,p)
end

-- Check for a vacant slot or an existing stack before knocking ice loose.
local function fridgeSpace(h)
    for _,box in ipairs(h.stores or {}) do
        local c=box.prefab=="icebox" and Storage.Usable(h,box)
        if c then
            for i=1,c:GetNumSlots() do
                local v=c:GetItemInSlot(i)
                if not v or v.prefab=="ice" and v.components.stackable:RoomLeft()>0 then return true end
            end
        end
    end
end

-- Deliver only the ice actually picked up. A cooking or watering supply
-- already in the pack may have merged with it.
local function delivery(h)
    local load=h.crystalIce
    if not load then return end
    local _,held=h.actor.components.inventory:Has("ice",1)
    local due=math.min(load.n,held-load.before)
    if due<=0 then h.crystalIce=nil;return end
    for _,r in ipairs(Storage.Locations(h)) do
        if r.id=="ice" then
            local box,n=Storage.Destination(h,r.item,math.min(r.n,due),"icebox")
            if box then return box,r,n end
        end
    end
end

function Ice.Observe(h,s,offer,hasTool)
    local box=delivery(h)
    local ward,rock,drop,rockWard
    local inv=h.actor.components.inventory
    for _,w in ipairs(h.nearby or {}) do
        if w.prefab=="deerclopseyeball_sentryward" and atHome(h,w) then
            local p=w:GetPosition()
            -- A hit scatters ice outside the spawn circle. Look again after
            -- every native hit instead of waiting for the next home survey.
            for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,radius()+4,nil,skip,targets)) do
                if v.prefab=="ice" and (not drop or h.actor:GetDistanceSqToInst(v)<h.actor:GetDistanceSqToInst(drop))
                    and (not h.crystalIce or h.crystalIce.point:DistSq(v:GetPosition())<=6^2)
                    and ready(h,w,v) and inv:CanAcceptCount(v,1)>0 and Storage.Destination(h,v,1,"icebox") then
                    drop,ward=v,w
                elseif not h.crystalIce and v.prefab=="rock_ice_temperature"
                    and (not rock or h.actor:GetDistanceSqToInst(v)<h.actor:GetDistanceSqToInst(rock))
                    and ready(h,w,v) then
                    rock,rockWard=v,w
                end
            end
        end
    end
    local site=string.format("crystal_ice/%.1f/%.1f",s.home.x,s.home.z)
    if drop then
        offer(drop,"crystal_ice","ice",92,2,"collect the crystalizer ice",{stage="pickup",ward=ward,stockSite=site})
    elseif box then
        offer(box,"crystal_ice","ice",96,4,"refrigerate the fresh ice",{stage="chill",stockSite=site})
    elseif rock and not s.full and fridgeSpace(h) and hasTool("MINE",rock) then
        offer(rock,"crystal_ice","ice",62,5,"mine ice at the home crystalizer",{stage="mine",ward=rockWard,stockSite=site})
    end
end

function Ice.Work(h,plan)
    local v=plan.entity
    if plan.stage=="mine" then
        return h:work(v,ACTIONS.MINE,"pickaxe",function()
            return ready(h,plan.ward,v) and not h.crystalIce and fridgeSpace(h)
        end)
    elseif plan.stage=="pickup" then
        local p=v:GetPosition()
        return h:pickup(v,function()
            return ready(h,plan.ward,v) and Storage.Destination(h,v,1,"icebox")~=nil
        end,function(gained)
            local _,held=h.actor.components.inventory:Has("ice",1)
            local load=h.crystalIce or {before=held-gained,n=0,point=p}
            load.n=load.n+gained
            h.crystalIce=load
        end,"COLLECT_CRYSTAL_ICE")
    elseif plan.stage=="chill" then
        return h:atContainer(v,function()
            local moved=0
            while true do
                local box,row,n=delivery(h)
                if box~=v then break end
                local put=Storage.Put(h,row.src,row.slot,row.item,v,n)
                if put<=0 then break end
                moved=moved+put
                h.crystalIce.n=h.crystalIce.n-put
            end
            if moved>0 then print("[Wickerbot] CRYSTAL_ICE chilled="..moved) end
            return moved>0
        end,function() return delivery(h)==v end,"CHILL_CRYSTAL_ICE")
    end
end
return Ice
