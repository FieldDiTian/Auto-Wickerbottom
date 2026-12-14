-- Run in a fresh offline forage fixture, through Guide admission and the live player controller.
local world=TheWorld
assert(world.ismastersim and TheNet:IsDedicatedOfflineCluster())
local owner=world.components.wicker_survivor
local actor=assert(owner.actor)
local map=world.Map
local mark
for _,node in ipairs(world.topology.nodes) do
    local p=Vector3(map:GetTileCenterPoint(node.x,0,node.y))
    local ok=true
    for x=-8,20,2 do for z=-4,4,2 do
        if not map:IsAboveGroundAtPoint(p.x+x,0,p.z+z)
            or map:IsGroundTargetBlocked(Vector3(p.x+x,0,p.z+z)) then ok=false end
    end end
    if ok and #TheSim:FindEntities(p.x,0,p.z,30,nil,{"INLIMBO"},{"hostile","pond","tentacle","spiderden","beehive"})==0 then
        mark=p
        break
    end
end
assert(mark,"no clearing for the test field")
world:PushEvent("ms_setclocksegs",{day=16,dusk=0,night=0})
world:PushEvent("ms_setphase","day")
world:PushEvent("ms_forceprecipitation",false)
for _,v in ipairs(TheSim:FindEntities(mark.x,0,mark.z,9,nil,{"INLIMBO","player","FX","CLASSIFIED"})) do
    if v.Transform and v.persists then v:Remove() end
end
local function place(name,x,z)
    local v=assert(SpawnPrefab(name))
    v.Transform:SetPosition(mark.x+x,0,mark.z+z)
    return v
end
local function soil(dx)
    local x,z=map:GetTileCoordsAtPoint(mark.x+dx,0,mark.z)
    map:SetTile(x,z,WORLD_TILES.FARMING_SOIL)
end
soil(0)
soil(4)
soil(20)
actor.Physics:Teleport(mark.x-3,0,mark.z)
world.components.wicker_hearth:SetHome(mark+Vector3(-7,0,0))
actor.components.hunger:SetPercent(.95)
actor.components.sanity:SetPercent(.95)
local issuer=place("wilson",-6,-3)
issuer.userid="offline-guide-till-test"
local guide=assert(SpawnPrefab("wicker_command_quill"))
issuer.components.inventory:GiveItem(guide)
local hoe=SpawnPrefab("farm_hoe")
actor.components.inventory:GiveItem(hoe)
-- Leave two accessible points on the west side, then uncover the rest of the
-- same order. Check native placement up front so a changed fixture fails fast.
local blockers={}
local initial=0
for _,dx in ipairs({0,4}) do
    for x=-1,1 do for z=-1,1 do
        if dx~=0 or z~=0 or x==1 then
            -- Keep these sites unavailable during the interrupt test. Then
            -- leave one ordinary grass drop for the Guide worker to clear.
            local v=place(#blockers==0 and "cutgrass" or "rocks",dx+x*TILE_SCALE/3,z*TILE_SCALE/3)
            v:AddTag("irreplaceable")
            blockers[#blockers+1]=v
        end
    end end
end
for _,dx in ipairs({0,4}) do
    for x=-1,1 do for z=-1,1 do
        if map:CanTillSoilAtPoint(mark.x+dx+x*TILE_SCALE/3,0,mark.z+z*TILE_SCALE/3) then initial=initial+1 end
    end end
end
assert(initial==2,"fixture needs exactly two initially tillable sites, got "..initial)
local orders=require("wicker_player_orders")
local function mounds(dx)
    local rows=map:GetEntitiesOnTileAtPoint(mark.x+dx,0,mark.z)
    local n=0
    for _,v in ipairs(rows) do if v:HasTag("soil") then n=n+1 end end
    return n
end
local order,moveIssued,lifted,waitingSince,run
local fault,failedStep,building,crops,outside,picked
local swings=0
actor:ListenForEvent("tilling",function() swings=swings+1 end)
local function check()
    if crops then
        if owner.playerOrder then return end
        assert(outside:IsValid() and outside:HasTag("tendable_farmplant"),"worked outside the marker")
        if picked then
            for _,v in ipairs(crops) do assert(picked[v],"missing harvest receipt") end
            assert(not picked[outside])
            print("[GuideTill] PASS 18 tills, resumed after move and native failure, skipped fixed building, tended and harvested 3 marked crops")
            return true
        end
        for _,v in ipairs(crops) do
            assert(not v:HasTag("tendable_farmplant"),"unfinished marked crop")
            for i=1,8 do
                if v:HasTag("pickable") then break end
                v.components.growable:DoGrowth()
            end
            assert(v:HasTag("pickable"))
        end
        picked={}
        actor:ListenForEvent("picksomething",function(_,event) picked[event.object]=true end)
        assert(orders.Issue(issuer,guide,"harvest",{x=mark.x,z=mark.z}))
    elseif not order then
        if not guide._wickerGuideActive or not owner.machine then return end
        local ok,why=orders.Issue(issuer,guide,"till",{x=mark.x,z=mark.z})
        assert(ok,why)
        order=owner.playerOrder
    elseif owner.playerOrder~=order then
        if not building then
            assert(lifted and moveIssued and mounds(0)==9 and mounds(4)==9 and mounds(20)==0,
                "premature completion after "..swings.." swings, mounds "..mounds(0).." + "..mounds(4))
            assert(failedStep,"did not exercise the failed native step")
            assert(actor.components.inventory:Has("cutgrass",1),"the last loose blocker was not collected")
            -- A permanent structure takes its spot out of the usable layout.
            local hole=assert(TheSim:FindEntities(mark.x,0,mark.z,.1,{"soil"})[1])
            hole:Remove()
            building=place("treasurechest",0,0)
            assert(orders.Issue(issuer,guide,"till",{x=mark.x-2,z=mark.z}))
            order=owner.playerOrder
            return
        end
        assert(building:IsValid() and swings==18,"unexpected work on an occupied plot")
        building:Remove()
        crops={}
        soil(16)
        for _,dx in ipairs({0,4,15,17}) do
            local v=place("farm_plant_potato",dx,0)
            v.components.growable:SetStage(2)
            if dx>16 then outside=v else crops[#crops+1]=v end
        end
        for _,v in ipairs(crops) do assert(v:HasTag("tendable_farmplant")) end
        assert(orders.Issue(issuer,guide,"tend",{x=mark.x,z=mark.z}))
    elseif swings>=2 and not moveIssued then
        run=owner.machine.current.run
        assert(orders.Issue(issuer,guide,"move",{x=mark.x-5,z=mark.z-3}))
        moveIssued=true
    elseif lifted and not failedStep then
        local m=owner.machine
        if fault then
            local parked=m.paused.player_order
            if parked and parked.wait and parked.wait.signal=="player_order" then
                assert(parked.run==run and parked.wait.reason:find("Rechecking",1,true))
                print("[GuideTill] interrupted native till",parked.run)
                fault:Remove()
                failedStep=true
            end
        elseif m.pending and m.pending.name=="TILL_MARKED_PLOT" and m.pending.ok==nil then
            local pt=m.current.inProgress.trace
            fault=place("rocks",pt.x-mark.x,pt.z-mark.z)
        end
    elseif waitingSince then
        local m=owner.machine
        assert(not m.pending or m.current.id=="player_order","unrelated action during till wait: "..tostring(m.current and m.current.id))
        if GetTime()-waitingSince>=5 then
            blockers[1]:RemoveTag("irreplaceable")
            for i=2,#blockers do blockers[i]:Remove() end
            waitingSince=nil
            lifted=true
        end
    elseif not lifted and not owner.moveOrder and order.message and swings==2 then
        assert(owner.machine.paused.player_order and owner.machine.paused.player_order.run==run,"lost the interrupted job")
        print("[GuideTill] waiting",order.message,swings)
        waitingSince=GetTime()
    end
end
local timer
timer=world:DoPeriodicTask(.1,function()
    local ok,done=pcall(check)
    if not ok then print("[GuideTill] FAIL "..tostring(done)) end
    if not ok or done then timer:Cancel() end
end)
TheSim:SetTimeScale(3)
