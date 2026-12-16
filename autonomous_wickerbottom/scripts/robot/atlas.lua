-- Shard-local observations travel only in the existing checkpointed player
-- envelope. A saved location is a lead, never a live target or victory flag.
local Atlas={}
local LIMIT=192
local points={pigking="trade",cave_entrance="portal",cave_entrance_open="portal",cave_exit="portal",
    atrium_gate="mission",moonbase="mission",archive_switch="mission",moon_fissure="mission",
    wagstaff_npc="mission",birdcage="kitchen",cookpot="kitchen",icebox="store",treasurechest="store"}
local function day(world) return (world.state.cycles or 0)+(world.state.time or 0) end
local function session(world) return world.meta and world.meta.session_identifier end
local function shard() return TheShard and tostring(TheShard:GetShardId()) or "local" end
local function valid(p)
    return p and type(p.x)=="number" and type(p.z)=="number" and math.abs(p.x)<65536 and math.abs(p.z)<65536
end
local function key(kind,p,name)
    return table.concat({kind,math.floor(p.x/4),math.floor(p.z/4),name or ""},"/")
end
local function add(map,kind,p,name,cost,when)
    if not valid(p) then return end
    local id=key(kind,p,name)
    if not map.cells[id] then
        if #map.keys>=LIMIT then map.cells[table.remove(map.keys,1)]=nil end
        map.keys[#map.keys+1]=id
    end
    map.cells[id]={x=p.x,z=p.z,kind=kind,name=name,cost=cost,day=when}
end
function Atlas.Local(world)
    local owner=world.components.wicker_survivor
    local id=session(world)
    if not owner or not id or not world.state then return end
    local map=owner.atlas
    if type(map)~="table" or map.version~=1 or map.session~=id then
        map={version=1,session=id,shard=shard(),keys={},cells={},peers={}}
        owner.atlas=map
        -- Migrate old leads, with low confidence until she revisits.
        if valid(owner.pigKing) then add(map,"trade",owner.pigKing,"pigking",nil,day(world)-3) end
        for _,p in pairs(owner.bulbPortals or {}) do
            if type(p)=="table" then add(map,"portal",p,"cave",nil,day(world)-3) end
        end
    end
    map.shard=shard()
    return map
end
function Atlas.Query(map,kind,when)
    local result={}
    for _,id in ipairs(map and map.keys or {}) do
        local p=map.cells[id]
        if p.kind==kind and when>=p.day then
            local confidence=.5^((when-p.day)/(kind=="danger" and 1 or 3))
            if confidence>.0625 then
                result[#result+1]={kind=kind,name=p.name,x=p.x,z=p.z,shard=map.shard,cost=p.cost,confidence=confidence}
            end
        end
    end
    return result
end
function Atlas.Observe(brain,s,now)
    local world=TheWorld
    local map=Atlas.Local(world)
    if not map then return end
    local t=day(world)
    if s.danger then add(map,"danger",now,s.danger,16,t); return end
    if s.home then add(map,"home",s.home,"origin",0,t) end
    local owner=world.components.wicker_survivor
    local o=owner.playerOrder
    map.progress=o and {id=o.id,kind=o.kind,remaining=o.remaining,cancel=o.cancel} or nil
    local pos=brain.actor:GetPosition()
    local terrain=world.Map
    if terrain and terrain.GetTileAtPoint then
        local ocean=terrain.IsOceanAtPoint and terrain:IsOceanAtPoint(pos.x,0,pos.z,false)
        local tile=terrain:GetTileAtPoint(pos.x,0,pos.z)
        add(map,ocean and "sailing" or "terrain",pos,tostring(tile),4/math.max(s.speed or 1,1),t)
        if terrain.IsOceanAtPoint and not ocean then
            for _,d in ipairs({{4,0},{-4,0},{0,4},{0,-4}}) do
                if terrain:IsOceanAtPoint(pos.x+d[1],0,pos.z+d[2],false) then add(map,"coast",pos,"shore",nil,t); break end
            end
        end
    end
    local list=brain.house.nearby or {}
    local i=brain.atlasCursor or 0
    for _=1,math.min(16,#list) do
        i=i%#list+1
        local v=list[i]
        if v:IsValid() and v.GetPosition then
            local kind=points[v.prefab] or v.components.worldmigrator and "portal"
                or (v.components.pickable or v.components.workable) and "resource"
            if kind then add(map,kind,v:GetPosition(),v.prefab,nil,t) end
        end
    end
    brain.atlasCursor=i
    s.atlas=map
end
function Atlas.Export(world)
    local m=Atlas.Local(world)
    if m then return {version=1,session=m.session,shard=m.shard,cells=m.cells,keys=m.keys,progress=m.progress} end
end
function Atlas.Receive(world,id,origin,data)
    local m=Atlas.Local(world)
    if not m or type(data)~="table" or data.version~=1 or data.shard~=id or data.session~=origin
        or type(data.cells)~="table" or type(data.keys)~="table" or #data.keys>LIMIT then return end
    m.peers[id]=data
end
return Atlas
