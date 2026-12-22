-- Facts the mission criteria read (E08), from vanilla state only. Kept in
-- the shard's atlas (map.facts), so they are saved with it and travel to
-- the other shard with the atlas envelope: a cave discovery still counts
-- when she is back on the surface.
--   seen[shard][prefab]=day      prefabs from discover rules she has seen
--   rooms[shard][topologyid]=1   topology nodes she has stood in
--   killed[prefab]=day           deaths on this shard (entity_death)
--   events["event:prefab"]=day   her builditem / equip events
--   minSanity                    lowest sanity fraction observed
--   state[key]={v=bool,shard=}   last entity-state result, where seen
--   hermit={level=,tasks={}}     the Crabby Hermit's friendlevels, last seen
--   places[shard][prefab]={{x=,z=,day=},...}  where watched prefabs stood
--                                when she saw them (E11): leads to walk to
local Criteria=require("robot/mission_criteria")
local Facts={}
local STATE_TTL=10
-- E11: what she sees is what stands within sight of her, wherever she is
-- (the house scene only covers the home). Looked at every LOOK_PERIOD.
Facts.SIGHT=30
local LOOK_PERIOD=2
local PLACES=4       -- remembered places per prefab
local PLACE_GRID=8   -- sightings closer than this are one place

local function shard() return TheWorld:HasTag("cave") and "cave" or "surface" end
local function day() return TheWorld.state.cycles or 0 end

-- Prefabs any discover rule names: only these are recorded.
local watched
local function watch()
    if watched then return watched end
    watched={}
    local function walk(r)
        if r[1]=="any" or r[1]=="all" then for _,x in ipairs(r[2]) do walk(x) end
        elseif r[1]=="discover" then for _,p in ipairs(r[2]) do watched[p]=true end end
    end
    for _,r in pairs(Criteria) do walk(r) end
    -- E11: and the prefabs the mission steps act on.
    local Steps=require("robot/steps")
    for _,steps in pairs(require("robot/mission_steps")) do Steps.Prefabs(steps,watched) end
    return watched
end
Facts.Watched=watch

function Facts.Store(world)
    local map=require("robot/atlas").Local(world or TheWorld)
    if not map then return end
    local f=map.facts
    if type(f)~="table" then f={};map.facts=f end
    f.seen=f.seen or {};f.rooms=f.rooms or {};f.killed=f.killed or {};f.events=f.events or {};f.state=f.state or {}
    f.places=f.places or {}
    return f,map
end

---------------------------------------------------------------- Sight (E11)
local NOT_SEEN={"INLIMBO","FX","DECOR"}
-- Entities of the given prefabs within sight now, nearest first, each
-- {entity=,distance=}.
function Facts.InSight(actor,prefabs,radius)
    local out={}
    if not (actor and actor.Transform and TheSim) then return out end
    local want={}
    for _,p in ipairs(prefabs) do want[p]=true end
    local x,_,z=actor.Transform:GetWorldPosition()
    for _,v in ipairs(TheSim:FindEntities(x,0,z,radius or Facts.SIGHT,nil,NOT_SEEN)) do
        if want[v.prefab] and v:IsValid() and v~=actor then
            out[#out+1]={entity=v,distance=math.sqrt(actor:GetDistanceSqToInst(v))}
        end
    end
    table.sort(out,function(a,b) return a.distance<b.distance end)
    return out
end

local function remember(f,sh,prefab,x,z)
    f.places[sh]=f.places[sh] or {}
    local list=f.places[sh][prefab] or {}
    f.places[sh][prefab]=list
    for _,p in ipairs(list) do
        if (p.x-x)^2+(p.z-z)^2<PLACE_GRID^2 then p.x,p.z,p.day=x,z,day();return end
    end
    if #list>=PLACES then table.remove(list,1) end
    list[#list+1]={x=x,z=z,day=day()}
end

-- Remembered places of the prefabs on this shard, nearest to `from`
-- first: her own sightings, then the atlas's named points.
function Facts.Places(prefabs,from)
    local f,map=Facts.Store()
    local out={}
    if not f then return out end
    local known=f.places[shard()] or {}
    for _,prefab in ipairs(prefabs) do
        for _,p in ipairs(known[prefab] or {}) do out[#out+1]={x=p.x,z=p.z,prefab=prefab,day=p.day} end
    end
    for _,p in ipairs(require("robot/atlas").Named(map,prefabs)) do
        local dup=false
        for _,q in ipairs(out) do
            if (q.x-p.x)^2+(q.z-p.z)^2<PLACE_GRID^2 then dup=true break end
        end
        if not dup then out[#out+1]={x=p.x,z=p.z,prefab=p.name,day=p.day,atlas=p.kind} end
    end
    for _,p in ipairs(out) do
        p.distance=from and math.sqrt((p.x-from.x)^2+(p.z-from.z)^2) or 0
    end
    table.sort(out,function(a,b) return a.distance<b.distance end)
    return out
end

-- The thing is no longer at a remembered place: drop the lead.
function Facts.ForgetPlace(prefabs,place)
    local f,map=Facts.Store()
    if not f then return end
    local known=f.places[shard()] or {}
    for _,prefab in ipairs(prefabs) do
        local list=known[prefab] or {}
        for i=#list,1,-1 do
            if (list[i].x-place.x)^2+(list[i].z-place.z)^2<PLACE_GRID^2 then table.remove(list,i) end
        end
    end
    if place.atlas then require("robot/atlas").Forget(map,place.atlas,place) end
end

-- Entity-state results are cached for STATE_TTL; after her own action
-- changed something, read this shard's states afresh.
function Facts.Refresh()
    local f=Facts.Store()
    if not f then return end
    local sh=shard()
    for _,c in pairs(f.state) do
        if type(c)=="table" and c.shard==sh then c.at=nil end
    end
end

-- Every fact table: this shard's and the ones received from the others.
local function all(f,map)
    local out={f}
    for _,peer in pairs(map and map.peers or {}) do
        if type(peer)=="table" and type(peer.facts)=="table" then out[#out+1]=peer.facts end
    end
    return out
end

local attached=setmetatable({},{__mode="k"})
function Facts.Attach(actor)
    local w=TheWorld
    if not w.ListenForEvent then return end
    if not attached[w] then
        attached[w]=true
        w:ListenForEvent("entity_death",function(_,data)
            local v=data and data.inst
            -- OnLostAtrium kills a despawning Fuelweaver too. It
            -- gives no loot and must never satisfy shadow_S038.
            if v and v.prefab=="stalker_atrium" and
                (v.atriumdecay or v.IsAtriumDecay and v:IsAtriumDecay()) then return end
            local f=v and v.prefab and Facts.Store(w)
            if f and not f.killed[v.prefab] then
                f.killed[v.prefab]=day()
                if v:HasTag("epic") then print("[Wickerbot] MISSION fact killed "..v.prefab) end
            end
        end)
    end
    if actor and actor.ListenForEvent and not attached[actor] then
        attached[actor]=true
        local function record(name,item)
            local f=item and item.prefab and Facts.Store(w)
            if f then f.events[name..":"..item.prefab]=f.events[name..":"..item.prefab] or day() end
        end
        actor:ListenForEvent("builditem",function(_,data) record("builditem",data and data.item) end)
        actor:ListenForEvent("equip",function(_,data) record("equip",data and data.item) end)
    end
end

-- Called from the atlas observation each brain step: the room she stands
-- in, her sanity, and the watched prefabs among the nearby entities.
function Facts.Observe(actor,nearby,pos)
    -- Offline brain tests run with a partial world: nothing to record.
    if not (TheWorld and TheWorld.HasTag and TheWorld.Map and actor and pos) then return end
    Facts.Attach(actor)
    local f=Facts.Store()
    if not f then return end
    local sh=shard()
    local map=TheWorld.Map
    if map.GetTopologyIDAtPoint then
        local id=map:GetTopologyIDAtPoint(pos.x,0,pos.z)
        if id then f.rooms[sh]=f.rooms[sh] or {};f.rooms[sh][id]=1 end
    end
    local sanity=actor.components and actor.components.sanity
    if sanity and sanity.GetPercent then
        local v=sanity:GetPercent()
        if not f.minSanity or v<f.minSanity then f.minSanity=v end
    end
    local w=watch()
    local function sighted(v)
        if v.prefab and w[v.prefab] and v.IsValid and v:IsValid() then
            f.seen[sh]=f.seen[sh] or {}
            if not f.seen[sh][v.prefab] then
                f.seen[sh][v.prefab]=day()
                print("[Wickerbot] MISSION fact seen "..v.prefab.." shard="..sh)
            end
            return true
        end
    end
    for _,v in ipairs(nearby or {}) do sighted(v) end
    -- E11: away from home the house scene shows nothing of where she
    -- stands. Look around her, and remember where each watched thing is.
    local now=GetTime and GetTime() or 0
    if TheSim and actor.Transform and (not Facts.lookedAt or now-Facts.lookedAt>=LOOK_PERIOD or now<Facts.lookedAt) then
        Facts.lookedAt=now
        for _,v in ipairs(TheSim:FindEntities(pos.x,0,pos.z,Facts.SIGHT,nil,NOT_SEEN)) do
            if v~=actor and sighted(v) then
                local x,_,z=v.Transform:GetWorldPosition()
                remember(f,sh,v.prefab,x,z)
            end
        end
    end
end

local function each(prefabs,fn)
    if not Ents then return end
    local want={}
    for _,p in ipairs(prefabs) do want[p]=true end
    for _,v in pairs(Ents) do
        if want[v.prefab] and v:IsValid() and not v:IsInLimbo() then
            if fn(v) then return true end
        end
    end
end

local function stateMatch(v,o)
    if o.tag and not v:HasTag(o.tag) then return false end
    if o.not_tag and v:HasTag(o.not_tag) then return false end
    if o.animation and not (v.AnimState and v.AnimState:IsCurrentAnimation(o.animation)) then return false end
    if o.on_platform then
        local p=v:GetCurrentPlatform()
        if not p then return false end
    end
    if o.near then
        local x,_,z=v.Transform:GetWorldPosition()
        local found=false
        for _,e in ipairs(TheSim:FindEntities(x,0,z,o.radius or 15)) do
            for _,n in ipairs(o.near) do if e.prefab==n then found=true end end
        end
        if not found then return false end
    end
    return true
end

-- The fact reader for robot/mission (Mission.Read / Mission.Rule).
function Facts.Reader(actor)
    if not (TheWorld and TheWorld.HasTag) then return nil end
    local f,map=Facts.Store()
    if not f then return nil end
    local sources=all(f,map)
    local sh=shard()
    local now=GetTime()
    local r={}
    function r.inventory(prefabs,count)
        if not actor then return nil end
        local inv=actor.components.inventory
        local n=0
        for _,p in ipairs(prefabs) do
            local _,held=inv:Has(p,1,true)
            n=n+(held or 0)
        end
        return n>=count
    end
    function r.discovered(prefabs,where)
        for _,src in ipairs(sources) do
            for s,set in pairs(src.seen or {}) do
                if not where or where==s then
                    for _,p in ipairs(prefabs) do if set[p] then return true end end
                end
            end
        end
        -- Not seen yet: false only when the rule's shard is this one or
        -- unnamed; another shard's ground is unknown until she goes there.
        if where and where~=sh then
            for _,src in ipairs(sources) do if src~=f and src.seen and src.seen[where] then return false end end
            return nil
        end
        return false
    end
    function r.state(prefabs,o)
        local key=table.concat(prefabs,",").."|"..tostring(o.tag)..tostring(o.not_tag)..tostring(o.animation)..tostring(o.count)
        local c=f.state[key]
        if c and c.shard==sh and c.at and now-c.at<STATE_TTL then return c.v end
        local any,n=false,0
        each(prefabs,function(v)
            any=true
            if stateMatch(v,o) then n=n+1 end
            return n>=(o.count or 1)
        end)
        if any then
            local v=n>=(o.count or 1)
            f.state[key]={v=v,shard=sh,at=now,day=day()}
            return v
        end
        -- None here: the last result from the shard that has them.
        for _,src in ipairs(sources) do
            local s=src.state and src.state[key]
            if s and s.shard~=sh then return s.v end
        end
        return false
    end
    function r.biome(where,rooms,tasks)
        local found,visited=false,false
        for _,src in ipairs(sources) do
            for s,set in pairs(src.rooms or {}) do
                if not where or where==s then
                    visited=true
                    for id in pairs(set) do
                        for _,room in ipairs(rooms) do
                            if id:find(room,1,true) then found=true end
                        end
                        for _,task in ipairs(tasks) do
                            if id:sub(1,#task)==task then found=true end
                        end
                    end
                end
            end
        end
        if found then return true end
        if where and where~=sh and not visited then return nil end
        return false
    end
    function r.killed(prefab)
        for _,src in ipairs(sources) do if src.killed and src.killed[prefab] then return true end end
        return false
    end
    function r.sanityBelow(x)
        for _,src in ipairs(sources) do if src.minSanity and src.minSanity<x then return true end end
        return false
    end
    function r.recipe(name)
        local b=actor and actor.components.builder
        if not b then return nil end
        return b:KnowsRecipe(name)==true
    end
    function r.event(name,prefab)
        for _,src in ipairs(sources) do if src.events and src.events[name..":"..tostring(prefab)] then return true end end
        return false
    end
    function r.hermit(task,level)
        local crab
        each({"hermitcrab"},function(v) crab=v return true end)
        if crab and crab.components.friendlevels then
            local fl=crab.components.friendlevels
            local tasks={}
            for i,t in pairs(fl.friendlytasks or {}) do tasks[i]=t.complete and true or false end
            f.hermit={level=fl:GetLevel(),tasks=tasks,shard=sh}
        end
        local h
        for _,src in ipairs(sources) do if src.hermit then h=src.hermit break end end
        if not h then return sh=="surface" and false or nil end
        if level then return (h.level or 0)>=level end
        return h.tasks and h.tasks[task]==true
    end
    return r
end

return Facts
