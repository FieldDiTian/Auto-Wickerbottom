-- A server-controlled player has no nearby network client to wake the
-- native light. Keep the stock entities that illuminate this actor simulated.
local M={}
local supported={torch=true,lantern=true,minerhat=true,yellowamulet=true}
local hearths={firepit=true,campfire=true,coldfirepit=true,coldfire=true}
local omitted={"INLIMBO","burnt","smolder"}
local near=12
local function aloneOnServer()
    if not TheNet or not TheNet:IsDedicated() then return false end
    -- The dedicated process itself has a performance row (stock c_listplayers).
    local clients=TheNet:GetClientTable()
    if not clients then return false end
    for _,client in ipairs(clients) do
        if client.performance==nil then return false end
    end
    return true
end

-- Burnable:SpawnFX attaches firefx.light to the pit itself. The visual fire
-- may follow a symbol without being parented. Only visit its owner's actual
-- FX list, preserving the stock fuel, radius, timer and extinguish logic.
local function fixed(actor,watch,held)
    local x,y,z=actor.Transform:GetWorldPosition()
    local alone
    for _,v in ipairs(TheSim:FindEntities(x,y,z,near,{"campfire"},omitted)) do
        if hearths[v.prefab] then
            local b,f=v.components.burnable,v.components.fueled
            if b and f and f.consuming and f.currentfuel>0 and b:IsBurning() then
                for _,fx in ipairs(b.fxchildren or {}) do
                    local fire=fx:IsValid() and fx.components.firefx
                    local light=fire and fire.light
                    if light and light:IsValid() and light.Light then
                        local parent=light.entity:GetParent()
                        if (parent==v or parent==fx) and light.prefab=="firefx_light"
                            and (held and held[light] or light:IsAsleep()) and actor.Network
                            and not actor:IsAsleep() and not v:GetCurrentPlatform() then
                            if alone==nil then alone=aloneOnServer() end
                            if alone then
                                watch(light)
                                if not (held and held[light]) and light:IsAsleep() then
                                    -- A sleeping network parent can keep its native Light dormant
                                    -- despite SetCanSleep(false). An awake stock parent wakes this
                                    -- child. Return it unchanged before yielding to simulation or
                                    -- replication. The stock FireFX retains ownership throughout.
                                    local wx,wy,wz=light.Transform:GetWorldPosition()
                                    local lx,ly,lz=parent.entity:WorldToLocalSpace(wx,wy,wz)
                                    light.entity:SetParent(actor.entity)
                                    light.Transform:SetPosition(actor.entity:WorldToLocalSpace(wx,wy,wz))
                                    light.entity:SetParent(parent.entity)
                                    light.Transform:SetPosition(lx,ly,lz)
                                end
                            end
                        end
                    end
                end
            end
        end
    end
end

local function shines(actor,fx)
    return fx and fx:IsValid() and fx.entity:GetParent()==actor and not fx:IsAsleep()
        and fx.Light and fx.Light:IsEnabled() and fx.Light:GetRadius()>0
end

function M.Active(actor,item)
    if not item then
        for _,v in pairs(actor.components.inventory.equipslots) do
            if M.Active(actor,v) then return true end
        end
        return false
    end
    local c=item.components
    if not c.equippable or not c.equippable:IsEquipped() or c.fueled and c.fueled:IsEmpty() then return false end
    if item.prefab=="molehat" then return actor.components.playervision:HasNightVision() end
    if not supported[item.prefab] or not actor:IsInLight() then return false end
    if shines(actor,item._light) then return true end
    for _,fx in ipairs(item.fires or {}) do
        if fx:IsValid() and (shines(actor,fx._light) or shines(actor,fx)) then return true end
    end
    return false
end

-- Crossing a shard can restore an equipped hat and its running fuel before
-- its native light is awake. SetCanSleep(false) alone does not wake this
-- already dormant child. Restore its exact attachment within the same tick.
local function wakeAttached(actor,fx)
    if not (actor.Network and fx.Transform and fx.Light and fx.Light:IsEnabled() and fx.Light:GetRadius()>0)
        or actor:IsAsleep() or fx.entity:GetParent()~=actor then return end
    local x,y,z=fx.Transform:GetWorldPosition()
    local lx,ly,lz=actor.entity:WorldToLocalSpace(x,y,z)
    fx.entity:SetParent(nil)
    fx.Transform:SetPosition(x,y,z)
    fx.entity:SetParent(actor.entity)
    fx.Transform:SetPosition(lx,ly,lz)
    return not fx:IsAsleep()
end

function M.Settling(actor)
    local untilTime=actor._wickerLampSettleUntil
    local g=actor.components.grue
    return untilTime and GetTime()<untilTime and shines(actor,actor._wickerSettlingLamp)
        and (not g or not g.nextHitTime or g.nextHitTime>1)
end

function M.Sync(actor)
    local inv=actor.components.inventory
    local held=actor._wickerLightAwake
    local wanted
    local function watch(v)
        if not v or not v:IsValid() then return end
        if held and held[v] or v:IsAsleep() then
            wanted=wanted or {}
            wanted[v]=held and held[v] or true
            if not held or not held[v] then v.entity:SetCanSleep(false) end
        end
    end
    local function attached(v)
        if not v or not v:IsValid() or v.entity:GetParent()~=actor then return end
        local first=not held or not held[v]
        local asleep=v:IsAsleep()
        watch(v)
        local last=held and held[v]
        local woke
        if asleep and v:IsAsleep() and (type(last)~="number" or GetTime()>=last) then
            woke=wakeAttached(actor,v)
            if woke~=nil then wanted[v]=GetTime()+3 end
        end
        if asleep and (first or woke) and not v:IsAsleep() and shines(actor,v) then
            -- The native player's LightWatcher samples the refreshed emitter
            -- on a simulation update. Give that one update time to arrive.
            actor._wickerSettlingLamp,actor._wickerLampSettleUntil=v,GetTime()+.6
        end
    end
    if actor._wickerDarkFuel and actor:IsInLight() then actor._wickerDarkFuel=nil end
    if actor.Transform and TheSim and not actor:HasTag("playerghost")
        and not (actor.components.health and actor.components.health:IsDead()) then fixed(actor,watch,held) end
    for _,item in pairs(inv.equipslots or {}) do
        if supported[item.prefab] and item:IsValid() then
            if item.fires then
                for _,fx in ipairs(item.fires) do
                    if fx:IsValid() and fx.entity:GetParent()==actor then
                        watch(fx)
                        attached(fx._light)
                    end
                end
            end
            attached(item._light)
        end
    end
    for v in pairs(held or {}) do
        if v:IsValid() and not (wanted and wanted[v]) then v.entity:SetCanSleep(true) end
    end
    actor._wickerLightAwake=wanted
end

function M.Attach(actor)
    if actor._wickerWatchesLights then return end
    actor._wickerWatchesLights=true
    local function sync() M.Sync(actor) end
    actor:ListenForEvent("equip",sync)
    actor:ListenForEvent("unequip",sync)
    actor:ListenForEvent("onremove",function()
        for v in pairs(actor._wickerLightAwake or {}) do
            if v:IsValid() then v.entity:SetCanSleep(true) end
        end
        actor._wickerLightAwake=nil
    end)
end

return M
