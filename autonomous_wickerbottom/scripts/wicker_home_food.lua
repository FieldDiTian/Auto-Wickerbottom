-- Honey comes from a built bee box; stone fruit is stored hard and opened
-- one portion at a time. Both native callbacks retain their own yields.
local Stone=require("wicker_stone_fruit")
local HomeFood={}
local function safe(h,v)
    return require("wicker_field_safety").SafeAt(h.actor,v:GetPosition())
end
local function honeyShort(h,s)
    return math.max(h:target("honey",6),h:reserved("honey"))-(s.counts.honey or 0)
end
local function defend(h,s,box,options,chosen)
    if box.prefab~="beebox" or not box:IsValid() or box:HasAnyTag("burnt","fire") or
        not require("wicker_home_range").Contains(s.home,box:GetPosition(),28) or s.hounds or not safe(h,box) then return end
    local c=box.components
    local crop=c.harvestable
    if not crop or crop.product~="honey" or not crop:CanBeHarvested() or not h:canReceive("honey") then return end
    local spawner=c.childspawner
    local inside=spawner and (spawner.childreninside or 0)+(spawner.emergencychildreninside or 0) or 0
    local p=box:GetPosition()
    for _,bee in ipairs(TheSim:FindEntities(p.x,0,p.z,12,{"bee"},{"INLIMBO","playerghost"})) do
        if bee.components.combat and (bee.components.combat.target or TheWorld.state.isspring or bee.prefab=="killerbee") then return end
    end
    if inside==0 or TheWorld.state.iswinter then return "harvest" end
    -- A disturbing harvest sends the resident bees after the picker. Wait
    -- for a worthwhile box and daylight, and do not lead the swarm to others.
    if not TheWorld.state.isday or crop.produce<math.min(honeyShort(h,s),crop.maxproduce) then return end
    for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,12,nil,{"INLIMBO","playerghost"},{"player","companion","beefalo"})) do
        if v~=h.actor then return end
    end
    local function sound(hat)
        local armor=hat and hat:IsValid() and hat.prefab=="beehat" and hat.components.armor
        if not armor then return false end
        local blows=2*inside*TUNING.BEE_DAMAGE
        return armor.condition>=blows*armor.absorb_percent and
            h.actor.components.health.currenthealth-blows*(1-armor.absorb_percent)>.65*h.actor.components.health:GetMaxWithPenalty()
    end
    local worn=h.actor.components.inventory:GetEquippedItem(EQUIPSLOTS.HEAD)
    if sound(worn) then return "harvest" end
    if (s.counts.beehat or 0)<=h:reserved("beehat") then return end
    local best,held
    h:eachStock(function(v,carried)
        if options and sound(v) then options[#options+1]={hat=v,stage=carried and "equip" or "fetch"} end
        if (not chosen or chosen==v) and sound(v) and (not best or carried and not held or carried==held and v.components.armor.condition>best.components.armor.condition) then
            best,held=v,carried
        end
    end)
    if best then return held and "equip" or "fetch",best end
end

function HomeFood.Observe(h,s,offer)
    local boxes={}
    for _,v in ipairs(h.nearby or {}) do
        if v.prefab=="beebox" and h:available(v) then boxes[#boxes+1]=v end
    end
    if honeyShort(h,s)>0 then
        for _,box in ipairs(boxes) do
            local options={}
            local stage=defend(h,s,box,options)
            if stage=="harvest" then options[1]={stage=stage} end
            for _,row in ipairs(options) do
                offer(box,"honey","honey",row.stage=="harvest" and 64 or 59,4,"collect honey from the home bee box",row)
            end
        end
    end
    Stone.Observe(h,s,offer)
end

function HomeFood.Work(h,s,plan)
    local v=plan.entity
    local function fresh() return {home=s.home,hounds=s.hounds,need=s.need,kitchen=s.kitchen,counts=h:counts()} end
    if plan.kind=="honey" then
        local function stage()
            local now=fresh()
            if honeyShort(h,now)>0 then return defend(h,now,v,nil,plan.hat) end
        end
        local next,hat=stage()
        if next=="equip" then
            return h:inventoryAction(hat,ACTIONS.EQUIP,function()local a,b=stage();return a=="equip" and b==hat end)
        elseif next=="fetch" then
            local _,held=h.actor.components.inventory:Has("beehat",1)
            return h:fetch("beehat",held+1,function()local a,b=stage();return a=="fetch" and b==hat end,function(i)return i==hat end)
        elseif next=="harvest" then
            local before
            local function allowed()
                if stage()~="harvest" then return false end
                local _,n=h.actor.components.inventory:Has("honey",1);before=n
                return true
            end
            return h:action(v,ACTIONS.HARVEST,nil,allowed,function()
                local _,n=h.actor.components.inventory:Has("honey",1)
                return n>before and v:IsValid() and v.components.harvestable.produce==0
            end,"COLLECT_HONEY")
        end
        return false
    end
    return Stone.Work(h,s,plan)
end

return HomeFood
