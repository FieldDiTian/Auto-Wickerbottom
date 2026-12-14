assert(TheNet:IsDedicatedOfflineCluster())
local world=TheWorld
local actor=assert(world.components.wicker_survivor.actor)
local player
for _,p in ipairs(AllPlayers) do if p.prefab=="wilson" and p.userid~="" then player=p end end
assert(player)
local home
for _,node in ipairs(world.topology.nodes) do
    local p=Vector3(node.x,0,node.y)
    local clear=true
    for dx=-5,5,2 do
        for dz=-5,5,2 do
            local q=p+Vector3(dx,0,dz)
            if not world.Map:IsAboveGroundAtPoint(q:Get()) or world.Map:IsPointNearHole(q)
                or world.Map:IsGroundTargetBlocked(q) then clear=false;break end
        end
        if not clear then break end
    end
    if clear and #TheSim:FindEntities(p.x,0,p.z,32,nil,{"INLIMBO"},{"hostile","pond","tentacle","spiderden","walrus_camp","beehive"})==0 then home=p;break end
end
assert(home)
world:PushEvent("ms_setphase","day")
actor.Physics:Teleport(home:Get())
player.Physics:Teleport(home.x,0,home.z-3)
local fire=SpawnPrefab("firepit")
fire.Transform:SetPosition(home.x-3,0,home.z-1)
world.components.wicker_hearth:SetHome(fire:GetPosition())
local shelf=SpawnPrefab("bookstation")
shelf.Transform:SetPosition(home.x-3,0,home.z+2)
assert(shelf.components.container:GiveItem(SpawnPrefab("book_gardening")))
local guide=SpawnPrefab("wicker_command_quill")
assert(player.components.inventory:GiveItem(guide))
-- The Guide registers with the world on the next simulation frame.
world:DoTaskInTime(.5,function()
    assert(guide._wickerGuideActive)
    actor.components.sanity:SetPercent(.27)
    actor.components.hunger:SetPercent(.95)
    assert(require("wicker_player_orders").Issue(player,guide,"read",{x=home.x,z=home.z,book="book_gardening"}))
end)
