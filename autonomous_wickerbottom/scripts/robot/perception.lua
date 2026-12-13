-- Perception helpers shared by the observers.
--
-- A stock version counts inventory and container changes. Expensive derived
-- views (stock counts, crafting stock) are memoized on (sim time, version):
-- within one decision pass they are computed once, and any transfer the mod
-- performs in the same frame bumps the version so the next read is fresh.
-- Static map facts (walkable footing) use a short time-to-live cache instead.
local Perception={}

local version=0
local watched=setmetatable({},{__mode="k"})
local function clock() return GetTime and GetTime() or 0 end

function Perception.Bump() version=version+1 end
function Perception.Version() return version end

local function bump() version=version+1 end
-- Containers and the resident push these when a slot changes owner.
function Perception.Watch(ent)
    if not ent or watched[ent] or not ent.ListenForEvent then return end
    watched[ent]=true
    ent:ListenForEvent("itemget",bump)
    ent:ListenForEvent("itemlose",bump)
    -- A partial stack added or taken (forwarded by the item to its owner).
    ent:ListenForEvent("stacksizechange",bump)
    ent:ListenForEvent("onclose",bump)
end

-- Terrain changes (a turf dug or placed, a dock, a sinkhole) clear the
-- cached footing. The world pushes onterraform; the kernel forwards it.
local terrain=0
function Perception.TerrainChanged() terrain=terrain+1 end
function Perception.TerrainVersion() return terrain end

-- memo[name] = {at=time, version=v, value=...}
local memo={}
function Perception.Memo(name,owner,fn)
    local now=clock()
    local slot=memo[name]
    if not slot then slot=setmetatable({},{__mode="k"}); memo[name]=slot end
    local row=slot[owner]
    if row and row.at==now and row.version==version then return row.value,row.extra end
    local value,extra=fn()
    slot[owner]={at=now,version=version,value=value,extra=extra}
    return value,extra
end

-- Time-to-live cache with a hard size bound, for facts that change rarely.
function Perception.TTLCache(ttl,limit)
    local cache={data={},size=0,epoch=nil,terrain=terrain}
    local function expire(self)
        local now=clock()
        if not self.epoch or now-self.epoch>ttl or now<self.epoch or self.size>limit or self.terrain~=terrain then
            self.data,self.size,self.epoch,self.terrain={},0,now,terrain
        end
    end
    function cache:Get(key)
        expire(self)
        return self.data[key]
    end
    function cache:Set(key,value)
        expire(self)
        if self.data[key]==nil then self.size=self.size+1 end
        self.data[key]=value
    end
    return cache
end

return Perception
