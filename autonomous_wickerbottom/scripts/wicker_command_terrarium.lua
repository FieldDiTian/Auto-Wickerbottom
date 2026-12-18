-- Explicit Guide orders only. A hunt on the same turf never changes the box.
local Area=require("wicker_command_area")
local Gear=require("wicker_combat_gear")
local Box={}
-- Activation disables trading and removes the trader tag. Track the same
-- ground item through that transition without serializing the entity.
local bound=setmetatable({},{__mode="k"})
local encounters=setmetatable({},{__mode="k"})
function Box.IsHunt(o)
    return o and (o.kind=="hunt_eye" or o.kind=="hunt_twins")
end
local function isTwins(o)
    return o.kind=="summon_twins" or o.kind=="hunt_twins"
end

local function find(o)
    local box
    for _,v in ipairs(TheSim:FindEntities(o.x,0,o.z,TILE_SCALE,nil,{"INLIMBO"})) do
        if v.prefab=="terrarium" and v:IsValid() and Area.InTile(o,v:GetPosition()) then
            if box then return nil end
            box=v
        end
    end
    if bound[o] and box~=bound[o] then return nil end
    -- Never attach a resumed hunt to another world entity after reload.
    if o.boxNights and not encounters[o] then return nil end
    bound[o]=box
    return box
end

local function ready(h,o,v,twins)
    local actor=h.actor
    local owner=TheWorld.components.wicker_survivor
    if owner.playerOrder~=o or o.cancel or owner.commitment or TheWorld:HasTag("cave")
        or not (TheWorld.state.isnight or TheWorld.state.isdusk) then
        return false,"请在地面黄昏或夜间召唤 / Summon on the surface at dusk or night"
    end
    local c=v.components
    if v.is_on or c.worldsettingstimer:ActiveTimerExists("cooldown")
        or not c.activatable:CanActivate(actor) or v.eyeofterror and not v.eyeofterror:IsInLimbo() then
        return false,"盒子正在使用、冷却或不可用 / Terrarium busy or cooling down"
    end
    local runtime=require("wicker_boss_commitment")
    local spec=runtime.Spec({prefab=twins and "twinofterror1" or "eyeofterror"})
    local plan={order=o.id,heal=spec.heal,armor=spec.armor,floor=spec.floor,phases={night=true,dusk=true}}
    local facts=runtime.Facts(actor,plan,v)
    local ok,missing=require("robot/commitment").Check(owner,plan,facts)
    if not ok then return false,"备战缺项 / Missing "..table.concat(missing,", ") end
    local lit,weapon,armor,heal=false,false,false,0
    for _,i in ipairs(actor.components.inventory:FindItems(function()return true end)) do
        if Gear.CanSpend(h,i) then
            local comp=i.components
            if Gear.DarkHelm(actor,i) or Gear.ChaseLamp(actor,i) then lit=true end
            if Gear.BossWeapon(actor,i,v,true) then weapon=true end
            if Gear.HuntArmor(h,i) then armor=true end
            local e=comp.edible
            if e and e:GetHealth(actor)>0 and actor.components.eater:PrefersToEat(i) then
                heal=heal+e:GetHealth(actor)*(comp.stackable and comp.stackable:StackSize() or 1)
            end
        end
    end
    if not lit or not weapon or not armor or heal<spec.heal then
        return false,"检查照明头装、武器、护甲和可用回血食物 / Check light, weapon, armor and usable healing"
    end
    return true
end

-- The player_order worker may be preempted by a hound during the warning.
-- Resolve only an arrival actually tracked by this order's own switch.
function Box.Arrival(o)
    if not o or o.cancel or not o.switched or (o.kind~="summon_eye" and o.kind~="summon_twins" and not Box.IsHunt(o)) then return end
    if TheWorld.components.wicker_survivor.playerOrder~=o then return end
    local v=find(o)
    if not v or not v.is_on or v._iscrimson:value()~=isTwins(o) then return end
    local eye=v.eyeofterror
    if eye and eye:IsValid() and not eye:IsInLimbo()
        and eye.prefab==(isTwins(o) and "twinmanager" or "eyeofterror")
        and (not encounters[o] or encounters[o]==eye) then return eye end
end

-- A returning eye may have an old pursuit timestamp. Use only this
-- Terrarium's current live target, never a nearby unrelated encounter.
function Box.Attacker(actor,source)
    local function focused(v)
        return v and v:IsValid() and not v:IsInLimbo() and not v.components.health:IsDead()
            and v.components.combat.target==actor and actor:IsNear(v,32)
    end
    if not source or not source:IsValid() or source:IsInLimbo() then return end
    if source.prefab=="eyeofterror" then
        if focused(source) then return source end
    elseif source.prefab=="twinmanager" then
        for n=1,2 do
            local v=source.components.entitytracker:GetEntity("twin"..n)
            if focused(v) then return v end
        end
    end
end

function Box.Matches(o,target)
    if not Box.IsHunt(o) then return false end
    local source=Box.Arrival(o)
    if not source then return false end
    if source==target then return source.prefab=="eyeofterror" end
    if source.prefab~="twinmanager" then return false end
    local tracker=source.components.entitytracker
    return tracker:GetEntity("twin1")==target or tracker:GetEntity("twin2")==target
end

function Box.Engaged(o)
    local source=Box.Arrival(o)
    if not source then return end
    encounters[o]=source
    o.summoned=true
    o.boxNights=(o.boxNights or 0)+1
    o.boxReturning=nil
    o.message="交战中 / Fighting"
    print("[Wickerbot] TERRARIUM engaged",o.id,o.boxNights,bound[o].GUID,source.GUID)
end

-- A daytime departure is the only withdrawal that permits another switch.
-- A new player request, death, lost route or manual recall takes priority.
function Box.Depart(owner,o,c,reason)
    local source=encounters[o]
    if reason~="withdraw: departure" or TheWorld.state.isnight or o.cancel
        or owner.moveOrder or owner.standby or owner.follow or #c.waiting>0 or c.control
        or owner.orderQueue and #owner.orderQueue>0
        or not source or not source:IsValid() then return false end
    o.switched,o.boxReturning,o.waited,o.waitingSeen=nil,true,nil,nil
    o.message="等待原目标离场 / Waiting for departure"
    return true
end

-- Between nights the duel no longer owns her meals. Keep the hunt's
-- climate supplies accessible to both the Guide and emergency workers.
local function resting(owner,o)
    local source=o and o.boxReturning and encounters[o]
    return source and owner.playerOrder==o and not o.cancel and not owner.moveOrder
        and not owner.commitment and source:IsValid() and source:IsInLimbo()
        and bound[o] and bound[o]:IsValid() and bound[o].eyeofterror==source
end

function Box.Rest(h,owner)
    local o=owner and owner.playerOrder
    if not resting(owner,o) then return false end
    local actor=h.actor
    local c=actor.components
    if not c.temperature or not c.health or actor.sg:HasStateTag("busy") then return false end
    local function thermal()
        return require("wicker_combat_champion").WarmingFood(h) or require("wicker_combat_duel").ClimateDish(h)
    end
    local meal=thermal()
    if meal then
        return h:inventoryAction(meal,ACTIONS.EAT,function()
            return resting(owner,o) and thermal()==meal and Gear.CanSpend(h,meal)
        end,"DUEL_TEMP")
    end
    -- Nettles need 85% health. Heal before body temperature crosses zero.
    local t=c.temperature
    if c.health:GetPercent()<.68 or c.health:GetPercent()<.85 and t.current<=15 and (t.rate or 0)<0 then
        return require("wicker_meals").TryHealingDish(h,c.health.maxhealth,true)
    end
    return false
end

function Box.RestingEye(owner)
    local o=owner and owner.playerOrder
    if o and o.kind=="hunt_eye" and resting(owner,o) then return encounters[o] end
end

function Box.Work(h,s,o)
    local owner=TheWorld.components.wicker_survivor
    if Box.IsHunt(o) and owner.commitment and owner.commitment.order==o.id then
        local acted,why,delay,signal=require("wicker_combat_response").Committed(h)
        if acted then return true end
        return false,why or "交战中 / Fighting",{delay=delay or .15,signal=signal or "combat_cooldown"}
    end
    local v=find(o)
    if not v then return "failed","标记一块只有一个盒中泰拉的地皮 / Mark one Terrarium on the ground" end
    local actor=h.actor
    local twins=isTwins(o)
    local red=v._iscrimson:value()
    local source=encounters[o]
    if source and (not source:IsValid() or source~=v.eyeofterror or red~=twins) then
        return "failed","原目标已丢失 / Lost the original encounter"
    end
    if o.boxReturning and Box.Rest(h,owner) then return true end
    if o.switched then
        if not v.is_on or red~=twins then return "failed","召唤被中断 / Summon interrupted" end
        local eye=v.eyeofterror
        if eye and eye:IsValid() and not eye:IsInLimbo() then
            if not Box.Arrival(o) then return "failed","召唤目标不符 / Unexpected summon" end
            if Box.IsHunt(o) then
                -- Runtime.Offer applies the normal aggro, gear and retreat gates.
                return false,"等待原目标接战 / Waiting for the marked opponent"
            end
            o.summoned=true
            return "done","已召唤 / Summoned"
        end
        -- Long autumn dusks can exceed the normal 120 s order timeout.
        -- Only the confirmed, still-active switch waits for nightfall.
        if TheWorld.state.isdusk then
            return false,"已开盒，等待入夜 / Waiting for nightfall",{delay=3,signal="player_order"}
        end
        return false,"等待降临 / Waiting for arrival"
    end
    if red and not twins then return "failed","猩红盒不能召普通眼 / Crimson Terrarium summons Twins" end
    if twins and not red and (o.fed or v.eyeofterror) then
        return "failed","不能覆盖未完成的战斗 / Cannot replace a prior encounter"
    end
    local function same()
        return v:IsValid() and find(o)==v and not o.cancel and owner.playerOrder==o
            and (not source or source:IsValid() and source==v.eyeofterror and source:IsInLimbo())
    end
    if o.boxReturning then
        if owner.moveOrder or owner.standby or owner.follow or owner.orderQueue and #owner.orderQueue>0 then
            return "failed","有新指令，结束续战 / New order ends this hunt"
        end
        if not source:IsInLimbo() or v.is_on then
            return false,"等待原目标离场 / Waiting for departure"
        end
    end
    if not actor:IsNear(v,4) then return h:walkOut(v,v:GetPosition(),same) end
    if o.boxReturning and TheWorld.state.isday then
        return false,"已返回原盒，等待黄昏 / At the original box until dusk",{delay=3,signal="player_order"}
    end
    local ok,why=ready(h,o,v,twins)
    if not ok then return "failed",why end
    local function available()
        return same() and v._iscrimson:value()==red and ready(h,o,v,twins)
    end
    if twins and not red then
        local fuel=actor.components.inventory:FindItem(function(i)
            return i.prefab=="nightmarefuel" and Gear.CanSpend(h,i)
        end)
        if not fuel then return "failed","缺一份可用噩梦燃料 / Need one unreserved Nightmare Fuel" end
        return h:action(v,ACTIONS.GIVE,fuel,function()
            local t=v.components.trader
            return available() and not v.eyeofterror and fuel:IsValid() and fuel.components.inventoryitem:GetGrandOwner()==actor
                and Gear.CanSpend(h,fuel) and t:AbleToAccept(fuel,actor) and t:WantsToAccept(fuel,actor)
        end,function()
            o.fed=v:IsValid() and v._iscrimson:value()
            return o.fed
        end,"TERRARIUM_FUEL")
    end
    return h:action(v,ACTIONS.ACTIVATE,nil,available,function()
        o.switched=v:IsValid() and v.is_on==true and v._iscrimson:value()==twins
        return o.switched
    end,"TERRARIUM_ON")
end
return Box
