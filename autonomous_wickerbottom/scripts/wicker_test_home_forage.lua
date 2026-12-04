-- Only the offline home fixture can supply this temporary camp. No chests,
-- plants, cooking jobs or reservations in the team's real home are edited.
local Test={}
local Kit=require("wicker_test_dusk")
local omit={"FX","INLIMBO","NOCLICK","DECOR"}
local function ground(p)
    return TheWorld.Map:IsAboveGroundAtPoint(p:Get()) and not TheWorld.Map:IsPointNearHole(p)
end
local function clear(a,b)
    return TheWorld.Pathfinder:IsClear(a.x,0,a.z,b.x,0,b.z,{ignorewalls=false,allowocean=false})
end
local function open(p)
    if not ground(p) then return false end
    for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,2.5,nil,omit)) do
        if v.Physics or v.components.workable or v.components.pickable then return false end
    end
    return true
end
local function food(actor,item)
    local c=item.components
    return c.edible and actor.components.eater:PrefersToEat(item) and
        (c.cookable or c.edible:GetHunger(actor)>0 and require("wicker_meals").SafeFood(actor,item))
end
local function unoccupied(actor,p)
    for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,40,nil,omit)) do
        if v:HasOneOfTags("structure","hostile","epic","fire","tentacle","spiderden","houndmound","player") then return false end
        local pick=v.components.pickable
        if pick and pick:CanBePicked() and (VEGGIES[pick.product] or v:HasTag("farm_plant")) then return false end
        local c=v.components
        if c.inventoryitem and not c.inventoryitem.owner and food(actor,v) then return false end
    end
    return true
end
local function camp(r)
    for _,distance in ipairs({100,136,172,208}) do
        for i=1,20 do
            local angle=2*math.pi*(i+r.id/7)/20
            local x,z=math.cos(angle),math.sin(angle)
            local p=r.home+Vector3(x*distance,0,z*distance)
            local kitchen=p+Vector3(-3*z,0,3*x)
            if open(p) and open(kitchen) and unoccupied(r.actor,p) then
                for bearing=0,7 do
                    local direction=angle+bearing*math.pi/4
                    local heading=Vector3(math.cos(direction),0,math.sin(direction))
                    local bush,start=p+heading*34,p+heading*5
                    if open(bush) and open(start) and clear(start,bush) then return p,kitchen,start,bush end
                end
            end
        end
    end
end
local function prop(name,point)
    local v=SpawnPrefab(name)
    if v then v.persists=false; v.Transform:SetPosition(point:Get()) end
    return v
end
local function prepare(r,log)
    local a=r.actor
    local p,kitchen,start,bush=camp(r)
    if not p then return false,"no unoccupied clear 34-unit route on this map" end
    local supplies=a.components.inventory:FindItems(function(v) return food(a,v) end)
    if #supplies>6 then return false,"more than six food stacks would need temporary storage" end
    for _,v in ipairs(supplies) do
        if v.components.inventoryitem.islockedinslot or v.components.equippable or v.components.container then
            return false,"carried food is locked, worn or contains other items"
        end
    end
    r.bush=prop("berrybush",bush)
    r.pot=prop("cookpot",kitchen)
    r.scratchPit=prop("firepit",p)
    if not r.bush or not r.pot or not r.scratchPit then return false,"missing stock camp prefab" end
    r.bush.components.pickable:FinishGrowing()
    if not r.bush.components.pickable:CanBePicked() then return false,"native berry bush did not ripen" end
    local pot=r.pot.components.container
    for slot=1,4 do
        local twig=SpawnPrefab("twigs")
        if not twig or not pot:GiveItem(twig,slot,nil,false) then
            if twig then twig:Remove() end
            return false,"scratch cooker rejected a test ingredient"
        end
    end
    r.pot.components.stewer:StartCooking()
    if not r.pot.components.stewer:IsCooking() or r.pot.components.stewer.product~="beefalofeed" then
        return false,"four twigs did not start the native steamed twigs recipe"
    end
    r.kitchenUsed=function()
        r.retainPot=true
        r.pot.persists=true
    end
    r.pot:ListenForEvent("itemget",r.kitchenUsed)
    r.kits,r.kitWatch,r.changedKits,r.kitLabel={},{},{},"Home forage test"
    for _,v in ipairs(supplies) do
        local n=v.components.stackable and v.components.stackable:StackSize() or 1
        if not Kit.Cache(r,v,n) then return false,"an original food stack could not be stored" end
    end
    Kit.WatchKits(r)
    r.origin,r.oldHunger=a:GetPosition(),a.components.hunger.current
    a.Physics:Teleport(start:Get())
    a.components.hunger:SetPercent(.25)
    r.home,r.staged=p,GetTime()
    log(r,"STAGED",string.format("scratch pit=%d occupied pot=%d/%s bush=%d at %.1f units; %d original stacks in marked bags",
        r.scratchPit.GUID,r.pot.GUID,r.pot.components.stewer.product,r.bush.GUID,p:Dist(bush),#supplies))
    return true
end
function Test.Stage(r,listen,log)
    local hearth=TheWorld.components.wicker_hearth
    if (hearth.reserves.berries or 0)>0 then return false,"the team has reserved this scenario's berries" end
    listen(r,"picksomething",function(_,data)
        local task=r.survivor:GetStatus()
        if r.staged and task.task=="forage_supplies" and task.action=="PICK"
            and data and data.object==r.bush and data.loot and data.loot.prefab=="berries" then
            r.berry=data.loot
            log(r,"PICKED","native picksomething bush="..r.bush.GUID.." berry="..r.berry.GUID)
        end
    end)
    listen(r,"hungerdelta",function(_,data)
        if r.berry and data and data.delta and data.delta>0 then r.gain=data.delta; r.gainTick=GetTick() end
    end)
    listen(r,"oneat",function(_,data)
        local task=r.survivor:GetStatus()
        if r.berry and task.task=="self_meal" and task.action and task.action:match("^EAT")
            and data and data.feeder==r.actor and data.food==r.berry and r.gainTick==GetTick() then
            r.ate=true
            log(r,"ATE_PICKED_BERRY",string.format("native oneat berry=%d hunger +%.2f",r.berry.GUID,r.gain))
        end
    end)
    log(r,"WAIT_DAY","waiting for a dry daylight window before staging the scratch camp")
    return true
end
function Test.Observe(r,log,finish)
    local a,w=r.actor,TheWorld
    if a.components.health:IsDead() or a:HasTag("playerghost") then return finish(r,"FAIL","actor died") end
    if not r.staged then
        local clock=w.net.components.clock
        if w.state.isday and not w.state.israining and not w.state.issnowing and clock:GetTimeUntilPhase("dusk")>60
            and not a:GetBufferedAction() and not a.sg:HasStateTag("busy") and not a.components.combat.target then
            local ok,why=prepare(r,log)
            if not ok then return finish(r,"INCOMPLETE",why) end
        elseif GetTime()-r.start>TUNING.TOTAL_DAY_TIME*2 then return finish(r,"INCOMPLETE","no safe daytime staging window") end
    elseif r.ate then
        return finish(r,"PASS","actor picked the marked wild bush and ate its exact berry for positive hunger")
    elseif not r.bush:IsValid() or not r.scratchPit:IsValid() then
        return finish(r,"INCOMPLETE","the test bush or temporary anchor was removed")
    elseif GetTime()-r.staged>55 then
        return finish(r,"FAIL",r.berry and "picked but did not eat her berry" or "no pick from the staged bush")
    end
end
function Test.Restore(r,log)
    if r.origin and not r.actor.components.health:IsDead() then
        r.actor.Physics:Teleport(r.origin:Get())
        r.actor.components.hunger:SetCurrent(r.oldHunger)
    end
    Kit.Restore(r,log)
    if r.bush and r.bush:IsValid() then r.bush:Remove() end
    if r.scratchPit and r.scratchPit:IsValid() then r.scratchPit:Remove() end
    local pot=r.pot
    if pot and pot:IsValid() then
        if r.kitchenUsed then pot:RemoveEventCallback("itemget",r.kitchenUsed) end
        if r.retainPot then log(r,"CONTENTS_RETAINED","a new batch was supplied to pot GUID="..pot.GUID)
        else pot:Remove() end
    end
end
return Test
