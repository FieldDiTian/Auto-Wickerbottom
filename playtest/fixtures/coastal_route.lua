-- Loading the fixture only inspects native terrain. Call WICKER_COAST_QA.Run()
-- explicitly to exercise the real resident and Wilson's normal Guide order.
assert(TheWorld.ismastersim and TheNet:IsDedicatedOfflineCluster(),"isolated dedicated world required")
local world,map=TheWorld,TheWorld.Map
local observer
for _,v in ipairs(AllPlayers) do
    if v.prefab=="wilson" and v.userid and v.userid~="" then observer=v;break end
end
assert(observer,"registered Wilson must be in the world")
local previous=rawget(_G,"WICKER_COAST_QA")
assert(not previous or not previous.running,"another coast run is active")
local qa={}
rawset(_G,"WICKER_COAST_QA",qa)
local caps={ignorewalls=false,allowocean=false}
local function dry(x,z)
    return map:IsAboveGroundAtPoint(x,0,z) and not map:IsOceanAtPoint(x,0,z)
        and map:IsPassableAtPoint(x,0,z)
end
local function open(p)
    return dry(p.x,p.z) and not map:GetPlatformAtPoint(p.x,p.z) and not map:IsGroundTargetBlocked(p)
        and not map:IsPointNearHole(p)
end
local function clearLeg(a,b)
    if not world.Pathfinder:IsClear(a.x,0,a.z,b.x,0,b.z,caps) then return false end
    local n=math.ceil(math.sqrt(a:DistSq(b)))
    local dx,dz=(b.x-a.x)/n,(b.z-a.z)/n
    for i=0,n do
        local x,z=a.x+i*dx,a.z+i*dz
        if not dry(x+.6,z) or not dry(x-.6,z) or not dry(x,z+.6) or not dry(x,z-.6) then return false end
    end
    return true
end
local function waterInChord(a,b)
    local n=math.ceil(math.sqrt(a:DistSq(b)))
    local width,wet=0,0
    for i=1,n-1 do
        local x,z=a.x+(b.x-a.x)*i/n,a.z+(b.z-a.z)*i/n
        if map:IsOceanAtPoint(x,0,z) then
            width=width+1
            wet=math.max(wet,width)
        else width=0 end
    end
    return wet
end
local function offshore(p)
    for r=8,40,4 do
        for i=1,16 do
            local theta=i*math.pi/8
            local q=p+Vector3(r*math.cos(theta),0,r*math.sin(theta))
            local safe=map:IsOceanAtPoint(q:Get()) and not map:GetPlatformAtPoint(q.x,q.z)
            for j=1,8 do
                if not safe then break end
                local a=j*math.pi/4
                safe=map:IsOceanAtPoint(q.x+3.5*math.cos(a),0,q.z+3.5*math.sin(a))
            end
            if safe then return q end
        end
    end
end
local function look(p)
    if not open(p) then return end
    local ocean=false
    for _,d in ipairs({12,24}) do
        for i=1,8 do
            local a=i*math.pi/4
            if map:IsOceanAtPoint(p.x+d*math.cos(a),0,p.z+d*math.sin(a)) then ocean=true;break end
        end
        if ocean then break end
    end
    if not ocean then return end
    for _,r in ipairs({16,24,32,12,20,28}) do
        for _,sx in ipairs({1,-1}) do
            local a=p+Vector3(r*sx,0,0)
            if open(a) and clearLeg(a,p) then
                for _,sz in ipairs({1,-1}) do
                    local b=p+Vector3(0,0,r*sz)
                    if open(b) and clearLeg(p,b) then
                        local wet=waterInChord(a,b)
                        if wet>=6 and #TheSim:FindEntities(b.x,0,b.z,18,nil,{"INLIMBO"},{"hostile","frog","mosquito","tentacle"})==0
                            and #TheSim:FindEntities(a.x,0,a.z,16,nil,{"INLIMBO"},{"hostile","frog","mosquito","tentacle"})==0 then
                            local unreachable=offshore(b)
                            if unreachable then return {a=a,b=b,pivot=p,water=unreachable,chordWet=wet} end
                        end
                    end
                end
            end
        end
    end
end
local origin=observer:GetPosition()
local tx,tz=map:GetTileCoordsAtPoint(origin:Get())
local center=Vector3(map:GetTileCenterPoint(tx,tz))
local function scan()
    for r=0,80 do
        for dx=-r,r do
            for _,dz in ipairs(r==0 and {0} or {-r,r}) do
                local found=look(center+Vector3(dx*8,0,dz*8))
                if found then return found end
                coroutine.yield()
            end
        end
        for dz=-r+1,r-1 do
            for _,dx in ipairs({-r,r}) do
                local found=look(center+Vector3(dx*8,0,dz*8))
                if found then return found end
                coroutine.yield()
            end
        end
    end
end
local search=coroutine.create(scan)
local timer
timer=world:DoPeriodicTask(.08,function()
    for i=1,18 do
        local ok,result=coroutine.resume(search)
        if not ok or coroutine.status(search)=="dead" then
            timer:Cancel()
            qa.site=ok and result or nil
            if not qa.site then print("[CoastQA] NO_SITE",result);return end
            local s=qa.site
            print(string.format("[CoastQA] SITE start=(%.1f,%.1f) target=(%.1f,%.1f) dry_bend=(%.1f,%.1f) offshore=(%.1f,%.1f) direct_ocean_samples=%d",
                s.a.x,s.a.z,s.b.x,s.b.z,s.pivot.x,s.pivot.z,s.water.x,s.water.z,s.chordWet))
            return
        end
    end
end)

function qa.Run()
    assert(qa.site and not qa.running,"wait for SITE before starting the exercise")
    local state=world.components.wicker_survivor
    local actor=assert(state.actor,"summon the single resident before running shoreline QA")
    assert(actor:IsValid() and not actor:HasTag("playerghost") and not actor.components.health:IsDead())
    assert(not state.playerOrder,"wait for the player's existing order to finish")
    local inv=observer.components.inventory
    local guide=inv:FindItem(function(v) return v.prefab=="wicker_command_quill" end)
        or inv:GetEquippedItem(EQUIPSLOTS.HANDS)
    assert(guide and guide.prefab=="wicker_command_quill","Wilson must have his Wickerbottom Guide")
    local Nav=require("wicker_land_navigation")
    local orders=require("wicker_player_orders")
    local site=qa.site
    assert(open(site.a) and open(site.b),"chosen shoreline changed before testing")
    -- Fixture setup ends with one teleport to the first dry bank. The
    -- locomotor and the decision machine handle the entire subsequent route.
    local returnTo=actor:GetPosition()
    assert(dry(returnTo.x,returnTo.z) and not actor:GetCurrentPlatform(),"wait until the resident is standing on dry ground")
    actor.Physics:Teleport(site.a:Get())
    local crop=assert(SpawnPrefab("farm_plant_carrot"))
    crop.Transform:SetPosition(site.b:Get())
    crop.persists=false
    local grow=crop.components.growable
    if grow.stage<2 then grow:SetStage(2) end
    crop.components.farmplanttendable:SetTendable(true)
    local tended,distAtTend=false
    local tend=crop.components.farmplanttendable.TendTo
    crop.components.farmplanttendable.TendTo=function(component,who)
        local result=tend(component,who)
        if result and who==actor then
            tended=true
            distAtTend=math.sqrt(actor:GetDistanceSqToInst(crop))
        end
        return result
    end
    local ok,note=orders.Issue(observer,guide,"tend",{x=site.b.x,z=site.b.z})
    if not ok then
        crop:Remove()
        actor.Physics:Teleport(returnTo:Get())
        error(note)
    end
    local order=state.playerOrder
    qa.running=true
    local began=GetTime()
    local dryOnly,sampled,walked,bend=true,0,0,0
    local sawCoastStep=false
    local prev=site.a
    local dx,dz=site.b.x-site.a.x,site.b.z-site.a.z
    local straight=math.sqrt(dx*dx+dz*dz)
    local function finish(ok,message)
        qa.watch:Cancel()
        qa.running=false
        if crop:IsValid() then crop:Remove() end
        if state.playerOrder==order then orders.Issue(observer,guide,"cancel",{}) end
        if (not state.playerOrder or state.playerOrder==order) and actor:IsValid() and not actor.components.health:IsDead()
            and dry(returnTo.x,returnTo.z) then
            actor.Physics:Teleport(returnTo:Get())
            print(string.format("[CoastQA] RETURNED_TO_START %.1f %.1f",returnTo.x,returnTo.z))
        end
        print(string.format("[CoastQA] %s %s dry=%s samples=%d walked=%.1f bend=%.1f tender_distance=%.1f elapsed=%.1f",
            ok and "PASS" or "FAIL",message,tostring(dryOnly),sampled,walked,bend,distAtTend or -1,GetTime()-began))
    end
    qa.watch=world:DoPeriodicTask(2*FRAMES,function()
        if not actor:IsValid() or actor.components.health:IsDead() then finish(false,"actor unavailable");return end
        if state.playerOrder and state.playerOrder~=order then finish(false,"player issued another order");return end
        local p=actor:GetPosition()
        -- Also sample between frames. A wet shortcut or a relocation cannot
        -- pass by coincidentally landing on a second dry sample.
        local moved=math.sqrt(prev:DistSq(p))
        if moved>3 then finish(false,"unobserved relocation");return end
        local x,z=p.x-prev.x,p.z-prev.z
        local steps=math.max(1,math.ceil(moved/.35))
        for i=1,steps do
            dryOnly=dryOnly and dry(prev.x+x*i/steps,prev.z+z*i/steps)
            sampled=sampled+1
        end
        walked=walked+moved
        bend=math.max(bend,math.abs((p.x-site.a.x)*dz-(p.z-site.a.z)*dx)/straight)
        prev=p
        local pending=state.machine and state.machine.pending
        if pending and pending.name=="FOLLOW_COAST" then sawCoastStep=true end
        if not dryOnly then finish(false,"actor crossed into water");return end
        if GetTime()-began>100 then
            finish(false,"unconfirmed native crop interaction: "..tostring(order.message));return
        end
        if not tended or state.playerOrder==order then return end
        if distAtTend>3 or bend<2 or straight>walked+3 or not sawCoastStep then
            finish(false,"insufficient confirmed FOLLOW_COAST detour");return
        end
        local cache={}
        local why,failure
        for i=1,3 do
            local attempt=BufferedAction(actor,nil,ACTIONS.WALKTO,nil,site.water)
            local waypoint,reason=Nav.Plan(actor,attempt,cache)
            if waypoint or reason~=Nav.NoRoute then finish(false,"offshore target accepted by route planner");return end
            if not cache.failure or cache.failure.expires<=GetTime() or failure and cache.failure~=failure then
                finish(false,"offshore failure was not suppressed");return
            end
            why,failure=reason,cache.failure
        end
        local accepted,reason=orders.Issue(observer,guide,"tend",{x=site.water.x,z=site.water.z})
        if accepted then
            orders.Issue(observer,guide,"cancel",{})
            finish(false,"offshore order accepted");return
        end
        print("[CoastQA] OFFSHORE planner refused 3 requests",why,"guide refused",reason)
        finish(true,"native Guide order and crop interaction completed around the inlet")
    end)
    print("[CoastQA] START player order="..order.id.." source_to_target="..straight.." direct_ocean_samples="..site.chordWet)
end
