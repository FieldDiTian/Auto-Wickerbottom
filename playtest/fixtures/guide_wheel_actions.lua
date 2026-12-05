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
for _,v in ipairs(TheSim:FindEntities(mark.x,0,mark.z,17,nil,{"INLIMBO"},{"CHOP_workable","MINE_workable","DIG_workable"})) do v:Remove() end
hearth:SetHome(place("firepit",-4,2):GetPosition())
for _,name in ipairs({"twigs","cutgrass","rocks","flint","charcoal","poop","lightbulb","pigskin","goldnugget","berries","seeds","log"}) do hearth:SetTarget(name,0) end
local inv=actor.components.inventory
give(inv,"pickaxe");give(inv,"shovel");give(inv,"axe");give(inv,"meat_dried",5);give(inv,"lantern")
actor.components.sanity:SetPercent(1);actor.components.hunger:SetPercent(.95)
local ore=place("rock1",3,1)
local outside=place("rock1",19,0)
local stump=place("evergreen",5,0);stump:OnLoad({stump=true})
local shelf=place("bookstation",-3,-2)
local book=give(shelf.components.container,"book_web")
local uses=book.components.finiteuses:GetUses()
local guide=give(player.components.inventory,"wicker_command_quill")
local cow=place("beefalo",6,1)
place("saltlick",7,1)
local names={"mine","dig","chop","read","beefalo","tend","fertilize"}
local step,accepted=1,false
local tree
local farm=world.components.farming_manager
local tx,tz=world.Map:GetTileCoordsAtPoint(mark.x+3,0,mark.z+3)
local plants={}
local function traceWork(target,kind)
    target:ListenForEvent("worked",function(_,data)
        if data.worker==actor and target.components.workable:GetWorkAction()==ACTIONS[string.upper(kind)] then
            print(string.format("[GuideCadence] %.3f %s worked left=%.1f",GetTime(),kind,data.workleft))
        end
    end)
end
traceWork(ore,"mine")
actor:ListenForEvent("newstate",function(_,data)
    local order=state.playerOrder
    if order and (order.kind=="mine" or order.kind=="chop") then
        print(string.format("[GuideCadence] %.3f %s state=%s",GetTime(),order.kind,data.statename))
    end
end)
actor:ListenForEvent("wicker_order_changed",function()
    local o=state.playerOrder
    if not o then return end
    assert(not accepted and o.kind==names[step] and o.user==player.userid,"wrong command or issuer")
    if o.kind=="beefalo" then assert(o.tendency=="rider","wrong tendency")
    else
        assert(math.abs(o.x-mark.x)<.1 and math.abs(o.z-mark.z)<.1,"wrong destination")
        if o.kind=="read" then assert(o.book==book.prefab,"wrong selected book") end
        if o.kind=="chop" then
            tree=place("evergreen",4,0)
            tree.components.growable:SetStage(2)
            traceWork(tree,"chop")
        elseif o.kind=="tend" then
            world.Map:SetTile(tx,tz,WORLD_TILES.FARMING_SOIL)
            local cx,_,cz=world.Map:GetTileCenterPoint(tx,tz)
            for _,delta in ipairs({-.7,.7}) do
                local plant=place("farm_plant_potato",cx-mark.x+delta,cz-mark.z)
                plant.components.growable:SetStage(2)
                assert(plant:HasTag("tendable_farmplant"))
                table.insert(plants,plant)
            end
        elseif o.kind=="fertilize" then
            farm:SetTileNutrients(tx,tz,80,80,0)
            give(inv,"poop",4)
        end
    end
    accepted=true
    print(string.format("[GuideFlow] RECEIVED %d %s %s %s",o.id,o.kind,o.book or o.tendency or "-",o.x and string.format("%.2f,%.2f",o.x,o.z) or "-"))
end)
local watch
watch=world:DoPeriodicTask(.2,function()
    if not accepted or state.playerOrder then return end
    local kind=names[step]
    local ok,outcome=pcall(function()
        if kind=="mine" then
            local _,n=inv:Has("rocks",1)
            assert(not ore:IsValid() and outside:IsValid() and n>0,"ore or ground loot missing")
            return n.." rocks collected, outside boulder preserved"
        elseif kind=="dig" then
            local _,n=inv:Has("log",1)
            assert(not stump:IsValid() and n>0,"stump and log")
            return n.." logs collected"
        elseif kind=="chop" then
            local _,n=inv:Has("log",1)
            assert(not tree:IsValid() and n>1,"tree was not felled, stump dug, or wood collected")
            return n.." total logs, tree and stump removed"
        elseif kind=="read" then
            local web
            for _,v in ipairs(TheSim:FindEntities(mark.x,0,mark.z,.35,nil,{"INLIMBO"})) do
                if v.prefab=="book_web_ground" then web=v end
            end
            assert(web and book.components.inventoryitem.owner==shelf and book.components.finiteuses:GetUses()<uses,"spell or book return missing")
            return "web at selected position, same book returned to shelf"
        elseif kind=="tend" then
            assert(#plants==2 and not plants[1]:HasTag("tendable_farmplant") and not plants[2]:HasTag("tendable_farmplant"),"selected plants still need tending")
            return "both plants at selected position tended"
        elseif kind=="fertilize" then
            local _,_,manure=farm:GetTileNutrients(tx,tz)
            assert(manure>0,"soil nutrients did not increase")
            return "marked crop tile manure nutrient increased from 0 to "..manure
        end
        assert(cow.components.wicker_beefalo_training.goal=="rider","persisted cow goal mismatch")
        return "resident beefalo has Rider goal"
    end)
    if not ok then print("[GuideFlow] FAIL",kind,outcome);watch:Cancel();return end
    print("[GuideFlow] PASSED "..kind.." "..outcome)
    accepted=false;step=step+1
    if step>#names then watch:Cancel();print("[GuideFlow] DONE") end
end)
print(string.format("[GuideFlow] READY %.3f %.3f",mark.x,mark.z))
