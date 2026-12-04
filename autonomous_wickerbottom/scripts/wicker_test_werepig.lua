local Pasture=require("wicker_pasture")
local Were={}
local omit={"INLIMBO","FX","playerghost"}
local focus={"log","charcoal","flint","rocks","cutgrass","twigs","lightbulb","fig","glommerfuel",
    "dug_grass","dug_sapling","dug_berrybush","dug_berrybush2","dug_berrybush_juicy","preparedfood","goldnugget"}
local function amount(v) return v.components.stackable and v.components.stackable:StackSize() or 1 end
local function field(r)
    local best,distance
    for radius=54,62,4 do
        for i=1,32 do
            local x,z=math.cos(math.pi*i/16),math.sin(math.pi*i/16)
            local pt=Vector3(r.home.x+radius*x,0,r.home.z+radius*z)
            local approach=Vector3(pt.x-7*x,0,pt.z-7*z)
            if TheWorld.Map:IsPassableAtPoint(approach:Get()) and not TheWorld.Map:IsPointNearHole(approach)
                and TheWorld.Map:IsPassableAtPoint(pt:Get()) and not TheWorld.Map:IsPointNearHole(pt)
                and TheWorld.Pathfinder:IsClear(r.home.x+6*x,0,r.home.z+6*z,pt.x,0,pt.z,{ignorewalls=false})
                and #TheSim:FindEntities(pt.x,0,pt.z,22,nil,omit,{"pig","hostile","structure","beefalo","tentacle","fire"})==0
                and #TheSim:FindEntities(pt.x,0,pt.z,34,nil,omit,{"beehive","beebox","bee","wasphive"})==0 then
                local d=r.actor:GetPosition():DistSq(pt)
                if not distance or d<distance then best,distance={hut=pt,actor=approach},d end
            end
        end
    end
    return best
end
local function stock(r)
    -- Match the normal home storage view, including pinned reserves.
    local House=require("wicker_housework")
    local h=House.new(r.actor,nil,nil)
    h:scan(r.home)
    return h
end
local spare={log=true,rocks=true,flint=true,pinecone=true,charcoal=true,cutreeds=true}
local function freePocket(h)
    local inv=h.actor.components.inventory
    for _,item in ipairs(inv:FindItems(function(v) return spare[v.prefab] and not v.components.inventoryitem.islockedinslot end)) do
        for _,box in ipairs(h.stores) do
            local c=box.components.container
            if not c:IsOpenedByOthers(h.actor) and c:CanTakeItemInSlot(item,nil) and c:CanAcceptCount(item,amount(item))>=amount(item) then
                local moved=item.components.inventoryitem:RemoveFromOwner(true,true)
                if moved then
                    if c:GiveItem(moved,nil,nil,false) then return end
                    inv:GiveItem(moved,nil,h.actor:GetPosition())
                end
            end
        end
    end
end
local function give(r,h,id,n,personal)
    local v=SpawnPrefab(id)
    if n>1 then v.components.stackable:SetStackSize(n) end
    local inv=r.actor.components.inventory
    if personal and inv:CanAcceptCount(v,n)<n then freePocket(h) end
    if inv:CanAcceptCount(v,n)>=n then inv:GiveItem(v,nil,r.actor:GetPosition());return true end
    for _,box in ipairs(not personal and h.stores or {}) do
        local c=box.components.container
        if not c:IsOpenedByOthers(r.actor) and c:CanTakeItemInSlot(v,nil) and c:CanAcceptCount(v,n)>=n and c:GiveItem(v,nil,nil,false) then return true end
    end
    v:Remove()
    return false
end
local function piles(p)
    local out={}
    for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,.75,{"fertilizer"},omit)) do
        if v.prefab=="poop" and v.components.inventoryitem and not v.components.inventoryitem.owner then out[v]=amount(v) end
    end
    return out
end
local function target(r,id,n)
    local h=TheWorld.components.wicker_hearth
    r.goals[id]={old=h.targets[id],value=n}
    h:SetTarget(id,n)
end
local function watchPig(r,pig,log)
    r.pig=pig
    pig.persists=false
    local a=r.actor
    r.pigEvents={}
    local function watch(event,fn) pig:ListenForEvent(event,fn); r.pigEvents[event]=fn end
    watch("trade",function(_,data)
        if data.giver and data.giver~=a then
            r.visitorGift=true
            pig.persists=true
        end
        if data.giver==a and data.item and (data.item.prefab=="monstermeat" or data.item.prefab=="cookedmonstermeat") then
            r.given=r.given+1
            r.lastProgress=GetTime()
            log(r,"PIG_ACCEPTED","from Wickerbottom "..data.item.prefab.." #"..r.given)
        end
    end)
    watch("transformwere",function()
        r.transformed=true
        r.lastProgress=GetTime()
        log(r,"WEREPIG","native transform after "..r.meat.." monster meat meals")
    end)
    watch("transformnormal",function() log(r,"PIG_NORMAL","native transformation expired") end)
    watch("oneat",function(v,data)
        local food=data.food
        if food.prefab=="monstermeat" or food.prefab=="cookedmonstermeat" then
            r.meat=r.meat+1
            r.lastProgress=GetTime()
            log(r,"PIG_ATE_MEAT",food.prefab.." #"..r.meat)
        elseif v:HasTag("werepig") and food.components.edible and food.components.edible.foodtype==FOODTYPE.VEGGIE then
            r.veggie=r.veggie+1
            r.lastProgress=GetTime()
            log(r,"WEREPIG_ATE_VEG",food.prefab.." #"..r.veggie)
            local pos=v:GetPosition()
            local before=piles(pos)
            -- Eater:Eat publishes oneat BEFORE pigman's original OnEat spawns
            -- its manure. Attach a pickup witness only to a new pile at that spot.
            TheWorld:DoTaskInTime(0,function()
                if not r.active then return end
                for pile,n in pairs(piles(pos)) do
                    if not before[pile] and not r.droppings[pile] then
                        local row={n=n}
                        r.droppings[pile]=row
                        row.pick=function(_,event)
                            if event and event.owner==a and row.input then
                                local _,count=a.components.inventory:Has("poop",1)
                                row.before=count
                            end
                        end
                        pile:ListenForEvent("onpickup",row.pick)
                        log(r,"MANURE_ON_GROUND","new GUID="..pile.GUID.." amount="..n)
                    elseif before[pile] and n>before[pile] then
                        log(r,"MANURE_MERGED","existing GUID="..pile.GUID.." added="..(n-before[pile]))
                    end
                end
            end)
        end
    end)
    log(r,"NATIVE_RESIDENT","pig="..pig.GUID.." home="..r.hut.GUID)
end
function Were.Stage(r,listen,log)
    local a=r.actor
    local pt=field(r)
    if not pt then return false,"no clear, isolated pig site within the home work radius" end
    if a.components.health:GetMaxWithPenalty()<a.components.health.maxhealth*.75 then return false,"maximum health penalty makes pig work unsafe" end
    if a.components.health:GetPercent()<.9 then a.components.health:SetPercent(1,false,"pig_scenario_setup") end
    if a.components.sanity:GetPercentWithPenalty()<.9 then a.components.sanity:SetPercent(1) end
    if a.components.hunger:GetPercent()<.9 then a.components.hunger:SetPercent(.95) end
    TheWorld:PushEvent("ms_setphase","day")
    local h=stock(r)
    local counts=h:counts()
    local lamp=false
    for _,v in ipairs(a.components.inventory:FindItems(function(item) return item.prefab=="minerhat" or item.prefab=="lantern" end)) do
        local f=v.components.fueled
        if f and f.currentfuel/math.max(.01,f.rate*f.rate_modifiers:Get())>=90 then lamp=true end
    end
    local _,rations=a.components.inventory:Has("meatballs",2)
    for _,supply in ipairs({{"meatballs",math.max(0,2-rations),true},{"minerhat",lamp and 0 or 1,true},
            {"monstermeat",4,true},{"foliage",8,true},{"petals",4}}) do
        if supply[2]>0 and not give(r,h,supply[1],supply[2],supply[3]) then return false,"no room for "..supply[1] end
    end
    r.goals,r.droppings={},{}
    for _,id in ipairs(focus) do target(r,id,0) end
    local loose=0
    for _,v in ipairs(TheSim:FindEntities(r.home.x,0,r.home.z,72,{"fertilizer"},omit)) do
        if v.prefab=="poop" then loose=loose+amount(v) end
    end
    target(r,"poop",(counts.poop or 0)+loose+4)
    r.meat,r.given,r.veggie=0,0,0
    listen(r,"performaction",function(_,data)
        local act=data and data.action
        local row=act and act.target and r.droppings[act.target]
        if row and act.action==ACTIONS.PICKUP then
            local safe=Pasture.SafePickup({actor=a},act.target)
            row.input=safe==true
            log(r,"MANURE_PICK_INPUT","GUID="..act.target.GUID.." safe="..tostring(safe))
        end
    end)
    r.hut=SpawnPrefab("pighouse")
    r.hut.persists=false
    r.hut.Transform:SetPosition(pt.hut:Get())
    a.Physics:Teleport(pt.actor:Get())
    log(r,"PIG_STAGED",string.format("hut=%d field=%.1f,%.1f target=%d hunger=%.1f sanity=%.1f; waiting for native resident",
        r.hut.GUID,pt.hut.x,pt.hut.z,h:target("poop"),a.components.hunger.current,a.components.sanity.current))
    return true
end
function Were.Observe(r,log,finish)
    local a=r.actor
    if a.components.health:IsDead() then return finish(r,"FAIL","bot died during pig work") end
    if not r.pig then
        local pig=r.hut:IsValid() and r.hut.components.spawner.child
        if pig and pig:IsValid() then watchPig(r,pig,log)
        elseif GetTime()-r.start>15 then return finish(r,"INCOMPLETE","pig house has no native resident") end
        return
    end
    for pile,row in pairs(r.droppings) do
        if row.before then
            local _,after=a.components.inventory:Has("poop",1)
            if after>row.before and (not pile:IsValid() or pile.components.inventoryitem:IsHeldBy(a)) then
                log(r,"MANURE_COLLECTED","native pickup GUID="..pile.GUID.." carried gain="..(after-row.before))
                if r.given>=4 and r.meat>=4 and r.transformed and r.veggie>0 then
                    return finish(r,"PASS","four native feeds, transformation, vegetables eaten, manure produced and safely collected")
                end
            end
            row.before=nil
        elseif pile:IsValid() and not pile.components.inventoryitem.owner and r.pig:IsValid() and r.pig:HasTag("werepig")
            and pile:IsNear(r.pig,9) and not r.waited then
            r.waited=true; log(r,"WAIT","tracked manure remains on ground inside the werepig's threat radius")
        end
    end
    if GetTime()-(r.lastProgress or r.start)>240 or GetTime()-r.start>2*TUNING.TOTAL_DAY_TIME then
        local detail=string.format("accepted=%d meat=%d transformed=%s veg=%d tracked_ground=%s safe_pickup_unconfirmed",
            r.given,r.meat,tostring(r.transformed),r.veggie,tostring(next(r.droppings)~=nil))
        return finish(r,"INCOMPLETE",detail)
    end
end
function Were.Restore(r)
    local h=TheWorld.components.wicker_hearth
    for id,entry in pairs(r.goals or {}) do if h.targets[id]==entry.value then h.targets[id]=entry.old end end
    for pile,row in pairs(r.droppings or {}) do if pile:IsValid() then pile:RemoveEventCallback("onpickup",row.pick) end end
    if r.pig and r.pig:IsValid() then
        for name,fn in pairs(r.pigEvents) do r.pig:RemoveEventCallback(name,fn) end
    end
    if r.visitorGift then
        if r.hut and r.hut:IsValid() then r.hut.persists=true end
    else
        if r.hut and r.hut:IsValid() then r.hut:Remove() end
        if r.pig and r.pig:IsValid() then r.pig:Remove() end
    end
end
return Were
