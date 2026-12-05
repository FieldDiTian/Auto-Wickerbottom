-- The primary shard allocates the one physical Guide. Its key survives native
-- player saves, wrapping and migration; player IDs never own the allocation.
local Registry=Class(function(self,world)
    self.inst=world
    self.serial=0
    self.items={}
    self.releases={}
    world:ListenForEvent("ms_playerdespawnanddelete",function(_,player) player._wickerDeletingSession=true end)
    world:DoPeriodicTask(3,function() self:Poll() end)
end)

local function here()
    return Shard_IsMaster() and tostring(SHARDID.MASTER) or tostring(TheShard:GetShardId())
end

function Registry:NewKey()
    self.serial=self.serial+1
    return table.concat({self.inst.meta.session_identifier,here(),self.serial},"/")
end

function Registry:Send(to,op,key,other)
    if to==here() then
        self:Receive(to,op,key,other)
    elseif self.send and Shard_IsWorldAvailable(to) then
        self.send(to,op,key,other)
    end
end

function Registry:Primary(op,key,other)
    self:Send(tostring(SHARDID.MASTER),op,key,other)
end

function Registry:Release(key)
    if self.issued==key then self.issued=nil end
    self.releases[key]=true
    self:Primary("release",key)
end

-- The item is present before OnLoad supplies its saved key. A freshly crafted
-- item binds synchronously in onPreBuilt, before vanilla spends ingredients.
function Registry:Track(item)
    if item._wickerTracked or not item:IsValid() then return end
    local key=item._wickerGuideKey or self:NewKey()
    item._wickerGuideKey=key
    local old=self.items[key]
    if old and old~=item and old:IsValid() then item:Remove();return end
    self.items[key]=item
    item._wickerTracked=true
    self:Primary("claim",key)
end

function Registry:Removed(item)
    local key=item._wickerGuideKey
    if not key or self.items[key]~=item then return end
    self.items[key]=nil
    if item._wickerStored or item._wickerSavedInPack==GetTick() then
        self:Primary("park",key)
    else
        self:Release(key)
    end
end

function Registry:Receive(sender,op,key,other)
    sender=tostring(sender)
    if type(key)~="string" or key=="" then return end
    local primary=tostring(SHARDID.MASTER)
    local record=self.record
    if Shard_IsMaster() then
        if op=="reserve" or op=="claim" then
            if not record then
                record={key=key,shard=sender,reserved=op=="reserve"}
                self.record=record
            end
            if record.key~=key or op=="reserve" and not record.reserved then
                self:Send(sender,op=="reserve" and "refuse" or "deny",key)
            elseif record.shard and record.shard~=sender then
                self:Send(record.shard,"locate",key,sender)
            else
                record.shard=sender
                -- The cave may consume materials after receiving this reply.
                -- First commit its allocation on the primary, so a restart
                -- cannot hand the same crafting slot to a surface player.
                if sender~=primary and (self.durableKey~=key or self.durableShard~=sender) then
                    if not self.saveRequested or GetTime()-self.saveRequested>6 then
                        self.saveRequested=GetTime()
                        self.inst:PushEvent("ms_save")
                    end
                    return
                end
                if op=="claim" then record.reserved=nil end
                self:Send(sender,op=="claim" and "accept" or "grant",key)
            end
            return
        elseif op=="park" or op=="release" then
            if record and record.key==key and record.shard==sender then
                if op=="release" then self.record=nil else record.shard=nil end
            end
            if op=="release" then self:Send(sender,"released",key) end
            return
        elseif op=="located" or op=="absent" then
            if not record or record.key~=key or record.shard~=sender then return end
            if op=="absent" then record.shard=nil
            elseif other then self:Send(other,"deny",key) end
            return
        end
    end
    if sender~=primary then return end
    local pending=self.pending
    local item=self.items[key]
    if op=="accept" and item then
        item._wickerGuideActive=true
        self.issued=key
    elseif op=="grant" and pending and pending.key==key and not pending.ready then
        pending.ready=true
        pending.start=GetTime()
        if pending.builder.inst:IsValid() then pending.resume() end
    elseif op=="refuse" or op=="deny" then
        if op=="refuse" and pending and pending.key==key then
            self.pending=nil
            local actor=pending.builder.inst
            if actor:IsValid() and actor.components.talker then
                actor.components.talker:Say(STRINGS.CHARACTERS.GENERIC.ACTIONFAIL.BUILD.WICKER_GUIDE_EXISTS)
            end
        end
        if op=="deny" and item then
            self.items[key]=nil
            if self.issued==key then self.issued=nil end
            item._wickerGuideActive=nil
            item:Remove()
        end
    elseif op=="released" then
        self.releases[key]=nil
    elseif op=="locate" then
        local present=item~=nil or pending and pending.key==key
        self:Primary(present and "located" or "absent",key,other)
    elseif op=="checkreserve" then
        if item or self.issued==key then self:Primary("claim",key)
        elseif not pending or pending.key~=key then self:Release(key) end
    end
end

function Registry:Poll()
    local pending=self.pending
    if pending then
        if GetTime()-pending.start>=15 or not pending.builder.inst:IsValid() then
            self.pending=nil
            self:Release(pending.key)
        elseif not pending.ready then self:Primary("reserve",pending.key) end
    end
    for key in pairs(self.releases) do self:Primary("release",key) end
    for key,item in pairs(self.items) do
        if not item._wickerGuideActive or not Shard_IsMaster() then self:Primary("claim",key) end
    end
    local r=self.record
    if Shard_IsMaster() and r and r.reserved then self:Send(r.shard,"checkreserve",r.key) end
end

function Registry:RequestCraft(builder,resume)
    if self.pending or next(self.items) then
        if builder.inst.components.talker then
            builder.inst.components.talker:Say(STRINGS.CHARACTERS.GENERIC.ACTIONFAIL.BUILD.WICKER_GUIDE_EXISTS)
        end
        return
    end
    local key=self:NewKey()
    self.pending={key=key,builder=builder,resume=resume,start=GetTime()}
    self:Primary("reserve",key)
end

function Registry:CanCraft(builder)
    local p=self.pending
    if p and p.ready and p.builder==builder then return true end
    return Shard_IsMaster() and not self.record and not next(self.items), "WICKER_GUIDE_EXISTS"
end

function Registry:Built(item,builder)
    local p=self.pending
    if p and p.ready and p.builder==builder then
        item._wickerGuideKey=p.key
        self.pending=nil
        -- The grant already pins this key to this shard before the native build.
        item._wickerGuideActive=true
        self.issued=p.key
    end
    self:Track(item)
end

function Registry:OnSave()
    local travel=self.inst.components.wicker_shard_travel
    if self.record and travel and travel.serializing then
        travel.serializing.guideKey=self.record.key
        travel.serializing.guideShard=self.record.shard
    end
    return {serial=self.serial,record=self.record,issued=self.issued,releases=self.releases}
end

function Registry:OnLoad(data)
    if data then
        self.serial=data.serial or 0
        self.record,self.issued=data.record,data.issued
        self.durableKey=self.record and self.record.key
        self.durableShard=self.record and self.record.shard
        self.releases=data.releases or {}
    end
end

return Registry
