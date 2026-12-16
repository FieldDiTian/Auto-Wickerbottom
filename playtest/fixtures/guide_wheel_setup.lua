-- Observe native state changes in the disposable Guide client/server fixture.
local world=TheWorld
assert(world.ismastersim and TheNet:IsDedicatedOfflineCluster())
local state,hearth=world.components.wicker_survivor,world.components.wicker_hearth
local actor=assert(state.actor)
local player
for _,p in ipairs(AllPlayers) do if p.prefab=="wilson" and p.userid~="" then player=p end end
assert(player and not hearth:GetHome(),"requires a fresh world with a connected Wilson")
local mark
for _,node in ipairs(world.topology.nodes) do
    local p=Vector3(node.x,0,node.y)
    local clear=true
    for dx=-6,20,2 do
        for dz=-6,6,2 do
            local q=p+Vector3(dx,0,dz)
            if not world.Map:IsAboveGroundAtPoint(q:Get()) or world.Map:IsPointNearHole(q)
                or world.Map:IsGroundTargetBlocked(q) then clear=false;break end
        end
        if not clear then break end
    end
    if clear and #TheSim:FindEntities(p.x,0,p.z,42,nil,{"INLIMBO"},{"hostile","pond","tentacle","spiderden","walrus_camp","beehive"})==0 then mark=p;break end
end
assert(mark,"need an open work site")
local function place(name,x,z)
    local v=assert(SpawnPrefab(name))
    v.Transform:SetPosition(mark.x+x,0,mark.z+z)
    return v
end
local function give(inv,name,n)
    local v=assert(SpawnPrefab(name))
    if n then v.components.stackable:SetStackSize(n) end
    assert(inv:GiveItem(v))
    return v
end
world:PushEvent("ms_setclocksegs",{day=16,dusk=0,night=0})
world:PushEvent("ms_setphase","day")
world:PushEvent("ms_forceprecipitation",false)
actor.Physics:Teleport(mark.x-1,0,mark.z)
player.Physics:Teleport(mark.x,0,mark.z-4)
