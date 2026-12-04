-- Capture only loot spawned by this player during a confirmed native crop pick.
local function watch(h)
    if h.watchCropHarvest then return end
    h.watchCropHarvest=true
    h.actor:ListenForEvent("performaction",function(_,data)
        local a=data and data.action
        if not a or (a.wickerStep~="HARVEST_MARKED_CROP" and a.wickerStep~="HARVEST_FIELD_CROP") or a.action~=ACTIONS.PICK or not a.target
            or not a.target.components.lootdropper then return end
        local plant=a.target
        a.wickerDropped={}
        local function add(_,event)
            if event and event.loot then a.wickerDropped[#a.wickerDropped+1]=event.loot end
        end
        plant:ListenForEvent("loot_prefab_spawned",add)
        -- 'performaction' precedes the synchronous stock Pickable:Pick.
        -- Remove this listener even when that action fails its final guard.
        h.actor:DoTaskInTime(0,function() if plant:IsValid() then plant:RemoveEventCallback("loot_prefab_spawned",add) end end)
    end)
end

return watch
