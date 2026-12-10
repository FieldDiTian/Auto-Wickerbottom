-- Run in a disposable copy of Love LXX snapshot 601 with native Master/Caves.
-- Fixtures arrange inventory and encounters. The production brain chooses every job.
assert(TheNet:IsDedicatedOfflineCluster() and not TheWorld:HasTag("cave"))
local w=TheWorld
local s=w.components.wicker_survivor
local hearth=w.components.wicker_hearth
local orders=require("wicker_player_orders")
local king,book
for _,v in pairs(Ents) do
    if v.prefab=="pigking" then king=v elseif v.prefab=="wicker_command_quill" then book=v end
end
local travel=w.components.wicker_shard_travel
assert(king and book and (travel:MissingResident() or not travel:HasSummoned()))
local function openPoint(center,angle,radius)
    local offset=FindWalkableOffset(center,angle,radius,48,true,false,function(p)
        return w.Map:IsAboveGroundAtPoint(p:Get()) and not w.Map:IsPointNearHole(p)
            and not w.Map:IsGroundTargetBlocked(p)
    end)
    return center+assert(offset,"could not position test fixture")
end
local function put(name,p)
    local v=assert(SpawnPrefab(name));v.Transform:SetPosition(p:Get());return v
end
local home=openPoint(king:GetPosition(),0,14)
local holder=put("wilson",home)
holder.userid="seq-offline-holder";holder.components.inventory:Open()
holder.components.inventory:GiveItem(book)
if s.playerOrder then assert(orders.Issue(holder,book,"cancel",{})) end
holder.components.inventory:GiveItem(SpawnPrefab("wicker_summoning_papyrus"))
assert(orders.Issue(holder,book,"online",{}))
local a=assert(s.actor)
assert(not a.components.health:IsInvincible())
w:PushEvent("ms_setclocksegs",{day=16,dusk=0,night=0})
w:PushEvent("ms_setphase","day");w.net.components.worldtemperature:SetTemperatureMod(0,24)
local inv=a.components.inventory
-- A working lamp and food separate the scheduler trial from winter provisioning.
inv:GiveItem(SpawnPrefab("lantern"));inv:GiveItem(SpawnPrefab("meatballs"))
local cow=put("beefalo",openPoint(home,1.5,9))
put("saltlick",openPoint(cow:GetPosition(),0,2))
cow.components.domesticatable:DeltaDomestication(.15,a)
cow.components.hunger:SetPercent(.8)
local brush=SpawnPrefab("brush")
local chest=put("treasurechest",openPoint(home,3,7))
assert(chest.components.container:GiveItem(brush))
local cage=put("birdcage",openPoint(home,2,5))
assert(cage.components.occupiable:Occupy(SpawnPrefab("crow")))
local initialUses=brush.components.finiteuses:GetUses()
local brushRun,move,moveDone,danger,escaped,tradeStart
local brushed=0
cow:ListenForEvent("brushed",function(_,data)
    if data and data.doer==a then brushed=brushed+1 end
end)
local mark=openPoint(home,4,8)
local start=GetTime()
local tradeRun,paidMove,paidMoveDone
local stage="brush"
local lastSample=0
local function fail(reason)
    stage="done";print("[SeqQA] FAIL",reason)
end
-- Check the production ledger as well as the physical item and animal effects.
local function verifiedSteps(run,expected)
    local started=false
    local steps={}
    for _,row in ipairs(s.history) do
        if row.run==run then
            if row.event=="selected" then started=true
            elseif row.event=="step" then steps[#steps+1]=row.action
            elseif row.event=="retired" or row.event=="failed" then
                return fail("committed run ended early: "..row.task)
            elseif row.event=="completed" and started then
                if table.concat(steps,",")~=expected then return fail("unexpected steps: "..table.concat(steps,",")) end
                return true
            end
        elseif started and (row.event=="selected" or row.event=="resumed") then
            if row.task~="force_move" and row.task~="survive_pursuit" and row.task~="retreat_recover" then
                return fail("unrelated job interrupted run "..run..": "..row.task)
            end
        end
    end
end
local function sample()
    local m=s.machine
    if not m or stage=="done" then return end
    local c=m.current
    if GetTime()-start>620 then return fail("deadline in "..stage) end
    if a.components.health:IsDead() then return fail("resident died") end
    if GetTime()-lastSample>20 then
        lastSample=GetTime()
        print("[SeqQA] sample",stage,c and c.id or "-",m:Chore() and m:Chore().id or "-",a.components.health.currenthealth,brushed,s.exchange and s.exchange.phase or "-")
    end
    if stage=="brush" then
        if c and c.id=="care_beefalo" and m.pending and not brushRun then
            brushRun=c.run
            local berry=put("berrybush",openPoint(home,2.5,4))
            berry.components.pickable:Regen()
            local at=a:GetPosition()
            assert(orders.Issue(holder,book,"move",{x=mark.x,z=mark.z}))
            move=true
            print("[SeqQA] guide move issued during brushing",brushRun,at:Dist(mark))
        elseif move and not s.moveOrder and not moveDone then
            moveDone=true;print("[SeqQA] guide move settled",a:GetPosition():Dist(mark))
            if a:GetPosition():Dist(mark)>1 then return fail("did not reach guide point") end
        elseif moveDone and not danger and c and c.id=="care_beefalo" and m.pending then
            if c.run~=brushRun then return fail("brush checkpoint changed after Guide") end
            danger=true
            local hound=put("hound",openPoint(a:GetPosition(),0,4))
            hound.components.combat:SetTarget(a)
            hound:DoTaskInTime(4,hound.Remove)
            print("[SeqQA] pursuit staged after resuming same brush job",c.run)
        elseif danger and c and c.id=="survive_pursuit" then escaped=true
        end
        local receipt=s.lastBeefaloCare
        if receipt and receipt.guid==cow.GUID and receipt.kind=="brushing" and brushed>0 and verifiedSteps(brushRun,"WITHDRAW_brush,BRUSH_HOME_BEEFALO") then
            if not (moveDone and escaped and brushed==1) then return fail("missing interrupt or duplicate brush") end
            local remaining=brush.components.finiteuses:GetUses()
            if remaining~=initialUses-1 or receipt.after<=receipt.before then return fail("brush effect missing") end
            print("[SeqQA] native brush",brushed,brushRun,receipt.before,receipt.after,initialUses,remaining)
            hearth:SetTarget("bird_egg",0);hearth:SetReserve("bird_egg",0)
            -- Match the stock the robot can see, including existing team supplies.
            local stock=0
            for _,box in ipairs(TheSim:FindEntities(home.x,0,home.z,require("wicker_storage").RADIUS)) do
                if box.components.container then local _,n=box.components.container:Has("goldnugget",1);stock=stock+n end
            end
            local _,held=inv:Has("goldnugget",1)
            hearth:SetTarget("goldnugget",stock+held+1)
            local meat=SpawnPrefab("monstermeat");meat.components.perishable:SetPercent(.25);inv:GiveItem(meat)
            tradeStart=GetTime();stage="trade";print("[SeqQA] trade inputs",king.GUID,stock,held)
        end
    elseif stage=="trade" then
        if c and c.id=="gold_trade" then
            if not tradeRun then
                tradeRun=c.run
                local berries=put("berrybush",openPoint(home,1,4))
                berries.components.pickable:Regen()
                print("[SeqQA] competing harvest during trade",tradeRun,berries.GUID)
            end
            if c.run~=tradeRun then return fail("trade checkpoint changed") end
        end
        local payment=s.exchange
        if not paidMove and payment and payment.id=="gold_trade" and payment.spent==1 and payment.received==0 then
            assert(orders.Issue(holder,book,"move",{x=home.x,z=home.z}))
            paidMove=true
            print("[SeqQA] Guide interrupted paid trade",tradeRun,payment.spent)
        elseif paidMove and not paidMoveDone and not s.moveOrder then
            paidMoveDone=true
            if a:GetPosition():Dist(home)>1 then return fail("did not reach second Guide point") end
            print("[SeqQA] second Guide point reached",a:GetPosition():Dist(home))
        end
        local r=s.lastExchange
        if r and r.id=="gold_trade" and r.received==1 and r.spent==1 and (r.outcome=="reward brought home" or r.outcome=="reward in inventory") then
            local goldSteps="GIVE_monstermeat,PICKUP,GIVE_bird_egg,PICKUP"
            if r.outcome=="reward brought home" then goldSteps=goldSteps..",RETURN_VILLAGE_ROUTE" end
            if not verifiedSteps(tradeRun,goldSteps) then return end
            local _,gold=inv:Has("goldnugget",1)
            if gold<1 or not paidMoveDone then return fail("missing physical gold or paid-trade resumption") end
            stage="done";print("[SeqQA] PASS",brushed,r.input,r.spent,r.received,gold,GetTime()-tradeStart)
        end
    end
end
w:DoPeriodicTask(.1,sample)
print("[SeqQA] start",w.state.cycles+1,home.x,home.z,king:GetPosition():Dist(home),a.GUID,cow.GUID)
TheSim:SetTimeScale(6)
