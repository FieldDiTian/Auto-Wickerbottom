-- Only the local test launcher writes this file inside this shard. Clients
-- cannot name a target or grant invincibility through a network command.
local Observer={}
local ticketPath="server_temp/wicker_test_observer"

local function testWorld(w)
    return w and w==TheWorld and w.ismastersim and TheNet:IsDedicated() and TheNet:IsDedicatedOfflineCluster()
        and w.components.wicker_survivor
end

local function wilson(w,p)
    return p and p:IsValid() and p.prefab=="wilson" and p~=w.components.wicker_survivor.actor and p.Network
        and p:HasTag("player") and not p:HasTag("playerghost") and p.components.health and not p.components.health:IsDead()
end

local function connected(w,p,networkId,userid)
    if not wilson(w,p) or p.Network:GetNetworkID()~=networkId or (p.userid or "")~=userid then return false end
    if userid~="" then
        local entry=TheNet:GetClientTableForUser(userid)
        return entry and entry.userid==userid and (entry.prefab==nil or entry.prefab=="wilson")
    end
    -- A blank userid never grants standing permission. The actual observer's
    -- local HUD reported this exact replicated entity ID for this connection.
    for _,entry in ipairs(GetPlayerClientTable()) do
        if (entry.userid or "")=="" and entry.prefab=="wilson" then return true end
    end
    return false
end

local function protect(w,p)
    local state=w._wickerObserver
    state.player=p
    if not p._wickerObserverGuard then
        local id,user=p.Network:GetNetworkID(),p.userid or ""
        p._wickerObserverGuard=function(_,data)
            -- SGwilson clears its temporary invulnerability on exit. Keep the
            -- launcher's separate grant only for this authenticated connection.
            if data and not data.invincible and state.player==p and testWorld(w) and connected(w,p,id,user)
                and not p.components.health.invincible then
                p.components.health:SetInvincible(true)
            end
        end
        p:ListenForEvent("invincibletoggle",p._wickerObserverGuard)
    end
    if not p.components.health.invincible then p.components.health:SetInvincible(true) end
    return p.components.health.invincible==true
end

function Observer.Install(w)
    if not testWorld(w) then return end
    if w._wickerObserver then
        local state=w._wickerObserver
        for _,p in ipairs(AllPlayers) do
            if (p==state.player or state.userid and p.userid==state.userid) and wilson(w,p)
                and connected(w,p,p.Network:GetNetworkID(),p.userid or "") then
                protect(w,p)
                return
            end
        end
        return
    end
    local state={}
    w._wickerObserver=state
    local function probe()
        if not testWorld(w) then return end
        TheSim:CheckPersistentStringExists(ticketPath,function(exists)
            if not exists or not testWorld(w) then state.checking=nil; return end
            TheSim:GetPersistentString(ticketPath,function(ok,data)
                state.checking=nil
                if not ok or not testWorld(w) or type(data)~="string" then return end
                local token,id,user=data:match("^grant (%x+) (%d+) ([%w_%-]+)$")
                if token and #token==32 then
                    if user=="-" then user="" end
                    for _,p in ipairs(AllPlayers) do
                        if connected(w,p,tonumber(id),user) and protect(w,p) then
                            -- Keep only the explicitly identified account for
                            -- a normal reconnect in this same test world.
                            state.userid=user~="" and user or nil
                            print("[WickerTest] OBSERVER_PROTECTED "..id.." "..token)
                            return
                        end
                    end
                elseif not data:match("^wait %x+$") then return end
                if GetTime()<state.deadline then
                    state.checking=true
                    w:DoTaskInTime(.5,probe)
                end
            end)
        end)
    end
    local function joined(_,p)
        if not wilson(w,p) then return end
        if state.userid and p.userid==state.userid and connected(w,p,p.Network:GetNetworkID(),state.userid) then
            protect(w,p)
        end
        state.deadline=GetTime()+65
        if not state.checking then state.checking=true; probe() end
    end
    w:ListenForEvent("ms_playerjoined",joined)
    for _,p in ipairs(AllPlayers) do joined(w,p) end
end

return Observer
