-- Shard-local observations travel only in the existing checkpointed player
-- envelope. A saved location is a lead, never a live target or victory flag.
local Atlas={}
-- E06: 512 remembered points (was 192); what she has seen is kept apart,
-- as a coarse grid (robot/explored) in map.explored.
local LIMIT=512
local Explored=require("robot/explored")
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
-- Walked ground and passing resources are cheap to see again; a boss
-- altar, the Pig King or a cave entrance may be a day's walk away. A full
-- map gives up its oldest cheap point first, then its oldest danger mark
-- (those fade within days anyway), so a long walk cannot push out the
-- places a later plan depends on.
local CHEAP={terrain=true,sailing=true,coast=true,resource=true}
local function evict(map)
    for _,spare in ipairs({CHEAP,{danger=true}}) do
        for i,id in ipairs(map.keys) do
            local p=map.cells[id]
            if not p or spare[p.kind] then
                table.remove(map.keys,i)
                map.cells[id]=nil
                return
            end
        end
    end
    map.cells[table.remove(map.keys,1)]=nil
end
local function add(map,kind,p,name,cost,when)
    if not valid(p) then return end
    local id=key(kind,p,name)
    if not map.cells[id] then
        if #map.keys>=LIMIT then evict(map) end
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
        local legacy=type(map)~="table" or not map.session
        map={version=1,session=id,shard=shard(),keys={},cells={},peers={}}
        owner.atlas=map
        if not legacy then return map end
        -- Migrate old leads, with low confidence until she revisits.
        if valid(owner.pigKing) then add(map,"trade",owner.pigKing,"pigking",nil,day(world)-3) end
        for _,p in pairs(owner.bulbPortals or {}) do
            if type(p)=="table" then add(map,"portal",p,"cave",nil,day(world)-3) end
        end
    end
    map.shard=shard()
    return map
end
-- The seen-cell grid of this map, created or upgraded on first use.
function Atlas.Explored(map)
    if type(map.explored)~="table" or map.explored.version~=Explored.VERSION or not map.explored.count then
        map.explored=Explored.Load(map.explored)
    end
    return map.explored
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
-- Only remembered cells on this shard influence the cost of a leg.
-- Never turn a remembered point into a route permission or a live entity.
function Atlas.RouteMap(world,map)
    map=map or Atlas.Local(world)
    if not map or map.session~=session(world) or map.shard~=shard() then return end
    local when=day(world)
    return {danger=Atlas.Query(map,"danger",when),terrain=Atlas.Query(map,"terrain",when),
        portal=Atlas.Query(map,"portal",when)}
end

local function segment(p,a,dx,dz,length)
    local t=math.max(0,math.min(1,((p.x-a.x)*dx+(p.z-a.z)*dz)/length))
    return (p.x-a.x-dx*t)^2+(p.z-a.z-dz*t)^2
end

function Atlas.Cost(view,a,b,speed)
    if not view or not valid(a) or not valid(b) then return 0 end
    local dx,dz=b.x-a.x,b.z-a.z
    local length=dx*dx+dz*dz
    if length<1 then return 0 end
    local danger,slow=0,0
    for _,p in ipairs(view.danger) do
        local d=segment(p,a,dx,dz,length)
        if d<100 then danger=math.max(danger,(p.cost or 0)*p.confidence*(1-d/100)) end
    end
    local baseline=4/math.max(1,speed or 1)
    for _,p in ipairs(view.terrain) do
        if p.cost and p.cost>baseline and segment(p,a,dx,dz,length)<=8 then
            slow=slow+(p.cost-baseline)*p.confidence
        end
    end
    return math.floor((danger+math.min(20,slow))*10+.5)/10
end

function Atlas.Forget(map,kind,point)
    if not map then return end
    for i=#map.keys,1,-1 do
        local id=map.keys[i]
        local p=map.cells[id]
        if p.kind==kind and (point.x-p.x)^2+(point.z-p.z)^2<4 then
            map.cells[id]=nil
            table.remove(map.keys,i)
        end
    end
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
    Explored.See(Atlas.Explored(map),pos.x,pos.z,t)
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
-- E11: remembered points whose name is one of `names` (the prefabs the
-- atlas keeps: the Pig King, portals, mission structures). Leads to walk
-- to, never live targets.
function Atlas.Named(map,names)
    local want,out={},{}
    for _,name in ipairs(names or {}) do want[name]=true end
    for _,id in ipairs(map and map.keys or {}) do
        local p=map.cells[id]
        if p and want[p.name] then out[#out+1]={x=p.x,z=p.z,name=p.name,kind=p.kind,day=p.day} end
    end
    return out
end
function Atlas.Export(world)
    local m=Atlas.Local(world)
    if m then return {version=1,session=m.session,shard=m.shard,cells=m.cells,keys=m.keys,progress=m.progress,facts=m.facts} end
end
-- The native transaction serializes one string for both sends. A full
-- indexed map can exceed the transport size before adding the player.
-- Only send observations, in order. Keys are derived locally by add().
local function header(map)
    return {version=map.version,session=map.session,shard=map.shard,progress=map.progress,facts=map.facts}
end
-- Only what a plan on the other side can use: named places, not the ground
-- walked here. A full map made the envelope 50 KB; the answer to it never came
-- back from the caves, everything sent after it was stuck behind it, and she
-- was in neither world for good (plant-demon, day 176).
function Atlas.Pack(map)
    if not map then return map end
    if map.rows then
        for i=#map.rows,1,-1 do
            local kind=map.rows[i][3]
            if CHEAP[kind] or kind=="danger" then table.remove(map.rows,i) end
        end
        return map
    end
    local packet=header(map)
    packet.rows={}
    for _,id in ipairs(map.keys) do
        local p=map.cells[id]
        if p and not CHEAP[p.kind] and p.kind~="danger" then
            packet.rows[#packet.rows+1]={p.x,p.z,p.kind,p.name or false,p.cost or false,p.day}
        end
    end
    return packet
end

function Atlas.Receive(world,id,origin,data)
    local m=Atlas.Local(world)
    if not m or type(data)~="table" or data.version~=1 or data.shard~=id or data.session~=origin then return end
    if data.rows then
        if type(data.rows)~="table" or #data.rows>LIMIT then return end
        local map=header(data)
        map.keys,map.cells={},{}
        for _,r in ipairs(data.rows) do
            if type(r)~="table" or type(r[3])~="string" or r[4] and type(r[4])~="string" then return end
            add(map,r[3],{x=r[1],z=r[2]},r[4] or nil,r[5] or nil,r[6])
        end
        data=map
    elseif type(data.cells)~="table" or type(data.keys)~="table" or #data.keys>LIMIT then return end
    m.peers[id]=data
end
return Atlas
