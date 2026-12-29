local Spend=require("robot/resource_spend")
-- Stone fruit has no spoil clock until mined. A native hit on a stack opens
-- only as many units as its work amount (one for a plain pickaxe) and leaves
-- the rest of the stack in place, and the result of each unit is random.
-- She sets down a whole stack once and keeps hitting it where it lies.
local Planner=require("robot/stone")
local Knowledge=require("wicker_knowledge")
local Pantry=require("wicker_stone_pantry")
local Stone={Pantry=Pantry.Inspect,BaitAvailable=Pantry.BaitAvailable}
local shell,ripe,sprout="rock_avocado_fruit","rock_avocado_fruit_ripe","rock_avocado_fruit_sprout"
local outputs={[ripe]=true,[sprout]=true,rocks=true}
local excludes={"INLIMBO","FX","NOCLICK","outofreach","fire"}
local function size(v) return v.components.stackable and v.components.stackable:StackSize() or 1 end
local function loose(v)
    return v:IsValid() and not v:IsInLimbo() and v.components.inventoryitem and not v.components.inventoryitem.owner
end
-- Fruit one native hit opens: DoToolWork's work amount over ROCK_FRUIT_MINES,
-- at most the stack. A character's own work rule cannot be predicted, so it
-- counts as the whole stack.
local function opens(h,v,tool)
    local n=size(v)
    local m=h.actor.components.workmultiplier
    if m and m.specialfn then return n end
    local t=type(tool)=="table" and tool.components and tool.components.tool
    local work=(t and t:GetEffectiveness(ACTIONS.MINE) or 1)*(m and m:GetMultiplier(ACTIONS.MINE) or 1)
    return math.min(n,math.max(1,math.ceil(work/TUNING.ROCK_FRUIT_MINES)))
end
local function swinging(h,v)
    return h.actor.components.inventory:GetEquippedItem(EQUIPSLOTS.HANDS) or Knowledge.FindTool(h,ACTIONS.MINE,v)
end
local function hungering(h)
    local hunger=h.actor.components.hunger
    return hunger and hunger.GetPercent and hunger:GetPercent()<require("robot/homeostasis").Hunger.CRITICAL or false
end
local function safePoint(h,p) return require("wicker_field_safety").SafeAt(h.actor,p,hungering(h)) end
local function safe(h,v) return safePoint(h,v:GetPosition()) end
-- She starved with eight in her pack: a beast stood near and she would
-- neither set them down there nor walk to clear ground (E05).
local function clearGround(h,home)
    local Nav=require("wicker_land_navigation")
    local from=h.actor:GetPosition()
    for r=6,18,4 do
        for i=0,11 do
            local q=from+Vector3(r*math.cos(i*math.pi/6),0,r*math.sin(i*math.pi/6))
            if q:DistSq(home)<=22^2 and safePoint(h,q) and Nav.Clearance(h.actor,q) and Nav.Leg(h.actor,from,q) then return q end
        end
    end
end
local function groundAt(p,r)
    return TheSim:FindEntities(p.x,0,p.z,r,{"_inventoryitem"},excludes)
end

-- on_mine uses SpawnPrefab/LaunchAt directly, without lootdropper events.
-- Snapshot only during this actor's native MINE and resolve it at finishedwork,
-- before a later harvest or a second hit could be mistaken for this one.
local function settled(h,hit)
    if h.stoneHit~=hit then return end
    h.stoneHit,h.stoneTarget=nil,nil
    local left=hit.source:IsValid() and size(hit.source) or 0
    local used=hit.n-left
    if used<=0 then return end
    if hit.pie then require("wicker_pie_batch").Opened(h,hit.pie,used) end
    local gained,total={},0
    local rocks={}
    for _,v in ipairs(groundAt(hit.p,5)) do
        if outputs[v.prefab] and loose(v) then
            local delta=size(v)-(hit.counts[v] or 0)
            if delta>0 then
                total=total+delta
                gained[v.prefab]=(gained[v.prefab] or 0)+delta
                if v.prefab=="rocks" and not hit.counts[v] then rocks[#rocks+1]=v end
            end
        end
    end
    local attributed=total==used
    local job=hit.job
    if job and job.active then
        job.opened=job.opened+used
        if attributed then
            job.produced=job.produced+(gained[ripe] or 0)
            job.rocks=job.rocks+(gained.rocks or 0)
            job.sprouts=job.sprouts+(gained[sprout] or 0)
        end
    end
    -- Several hits may launch separate stones. Keep all of this batch's
    -- actual drops, without sweeping up unrelated rocks around the base.
    if attributed and #rocks>0 then
        h.stoneRocks=h.stoneRocks or setmetatable({},{__mode="k"})
        for _,v in ipairs(rocks) do h.stoneRocks[v]=true end
    end
    local name=attributed and next(gained) or nil
    print(string.format("[Wickerbot] STONE_FRUIT opened=%d result=%s flesh=%d rocks=%d sprouts=%d",
        used,name and (next(gained,name) and "mixed" or name) or "unconfirmed",gained[ripe] or 0,gained.rocks or 0,gained[sprout] or 0))
end

local function watch(h)
    local attached=h.actor._wickerStoneHouse~=nil
    h.actor._wickerStoneHouse=h
    if attached then return end
    h.actor:ListenForEvent("working",function(actor,data)
        local h=actor._wickerStoneHouse
        local v=data and data.target
        h.stoneHit=nil
        if v~=h.stoneTarget or not v or not loose(v) or opens(h,v,swinging(h,v))>(h.stoneLimit or 1) then return end
        local p=v:GetPosition()
        local counts={}
        for _,item in ipairs(groundAt(p,5)) do if outputs[item.prefab] then counts[item]=size(item) end end
        local hit={source=v,p=p,n=size(v),counts=counts,job=h.stoneJob,pie=h.stonePie}
        h.stoneHit=hit
        -- A partial hit does not emit finishedwork. The native BufferedAction
        -- succeeds after on_mine has launched loot and consumed its real stack.
        local action=actor.GetBufferedAction and actor:GetBufferedAction()
        if action and action.target==v and action.action==ACTIONS.MINE then
            action:AddSuccessAction(function() settled(h,hit) end)
        end
    end)
    h.actor:ListenForEvent("finishedwork",function(actor,data)
        local h=actor._wickerStoneHouse
        local hit=h.stoneHit
        if hit and data.target==hit.source and data.action==ACTIONS.MINE then settled(h,hit) end
    end)
end

-- Hunger the safe food at home can still give, and whether none is left.
local function ration() return (TUNING.WILSON_HUNGER_RATE or 75/480)*(TUNING.TOTAL_DAY_TIME or 480) end
local function immediateFood(h,stat,larder)
    if stat~="hunger" and not larder then return false end
    local meals=require("wicker_meals")
    local available,worth={},{}
    h:eachStock(function(v,held)
        local ii=v.components.inventoryitem
        if not ii or ii.islockedinslot or not h:available(v) or not (held or ii.owner and h:available(ii.owner)
            and h.actor.components.inventory:CanAcceptCount(v,1)>0) then return end
        -- Seed is for the beds. With 350 of them in the chests the larder
        -- never looked empty, and she starved beside 465 stone fruit (E05).
        if v.prefab~=shell and v.components.edible and v.components.edible.foodtype~=FOODTYPE.SEEDS
            and meals.SafeFood(h.actor,v) and v.components.edible:GetHunger(h.actor)>0 then
            available[v.prefab]=(available[v.prefab] or 0)+size(v)
            worth[v.prefab]=v.components.edible:GetHunger(h.actor)
        end
    end)
    local left=0
    for name,n in pairs(available) do left=left+math.max(0,n-h:reserved(name))*worth[name] end
    if larder then return left<2*ration() and left end
    if left>0 then return false end
    for _,pot in ipairs(h.nearby or {}) do
        if meals.PendingServings(h,pot)>0 then
            local st=pot.components.stewer
            if st:IsDone() or st:GetTimeToCook()+4<meals.HungerSeconds(h.actor) then return false end
        end
    end
    return true
end

local function shortage(h,s,pantry)
    local have=s.counts[ripe] or 0
    local explicit=math.max(h:target(ripe,0),h:reserved(ripe))-have
    if not pantry.hasSalt and explicit>0 then return explicit,"requested fresh stone fruit" end
    if not pantry.hasSalt and (s.pigStoneBait or 0)>0 then return s.pigStoneBait,"fresh vegetable needed for the current werepig" end
    if immediateFood(h,s.need) then
        -- One at a time never kept up: a third of them hold flesh, 12.5 each.
        local hunger=h.actor.components.hunger
        local n=hunger and hunger.max and math.ceil((hunger.max*.6-hunger.current)/TUNING.CALORIES_SMALL) or 1
        return math.max(1,math.min(12,n)),"stone fruit for immediate hunger",nil,true
    end
    if s.need then
        local n=require("wicker_meals").StoneIngredientGap(h,s.need)
        if n>0 then return n,"missing fresh vegetable for a verified crock-pot meal" end
    end
    -- She only opened them once nothing else was left, mostly after dark, and
    -- went hungry for days beside 233 of them (E05). A day's food is opened
    -- by daylight, before the last of it is eaten.
    if TheWorld.state.isday then
        local left=immediateFood(h,nil,true)
        -- Eight a day was two thirds of what she burns: she stayed at a third
        -- of her hunger with 440 in the chests and went out into the frost
        -- bareheaded for berries (E05). In the icebox the flesh lasts days.
        if left then return math.max(1,math.min(16,math.ceil((2*ration()-left)/TUNING.CALORIES_SMALL))),"open a day's stone fruit before the larder is empty",nil,false,true end
    end
    if pantry.missing>0 then return pantry.missing,"replenish usable stone fruit in the salt box",true end
    return 0
end

local Claims=require("wicker_pig_claims")

-- Ripe home bushes feed the larder or an unfinished salt-box batch. A crumbled bush keeps
-- its pickable flag without a product, so only a real stone-fruit yield counts.
local function ripeBush(h,s,live,add)
    local area=live and TheSim:FindEntities(s.home.x,0,s.home.z,28,{"pickable"},excludes) or h.nearby or {}
    for _,v in ipairs(area) do
        local pick=v.prefab=="rock_avocado_bush" and v:IsValid() and v.components.pickable
        if pick and pick:CanBePicked() and pick.product==shell and v:GetPosition():DistSq(s.home)<=28^2
            and h:available(v) and safe(h,v) then add(v) end
    end
end

-- A whole DROP frees its own ordinary slot before the first mining hit.
-- Splits, the cursor and filtered containers cannot promise that space.
local function freesSlot(h,v)
    local inv=h.actor.components.inventory
    if inv:GetItemSlot(v) then return true end
    local bag=inv:GetOverflowContainer()
    return bag and not bag.readonlycontainer and not bag.itemtestfn and bag:GetItemSlot(v)
end

-- Opening the shell needs a free hand even if the fruit itself is
-- standing in light. Do not recall a food trip for an impossible swap.
local function miningTool(h,target)
    local tool=Knowledge.FindTool(h,ACTIONS.MINE,target)
    local hand=h.actor.components.inventory:GetEquippedItem(EQUIPSLOTS.HANDS)
    if hand and hand~=tool and require("wicker_dark").NeedsEquippedLight(h.actor,hand,tool) then return false end
    if tool or Knowledge.Plan(h,"pickaxe") then return true,tool end
end

local function observe(h,s,live,preview,pieGap,rolls,pot,exact)
    local raw,byproduct,pile,single={},{},nil,nil
    local shells={}
    -- An old pile lay 27 steps off in the dark. She was refused the walk all
    -- night with a full chest beside the fire (E05).
    local function reachable(v)
        if not TheWorld.state or not TheWorld.state.isnight then return true end
        local p=v:GetPosition()
        return TheSim:GetLightAtPoint(p.x,0,p.z)>=.1
    end
    local looseCount,looseFlesh=0,0
    local function nearer(v,previous)
        return not previous or h.actor:GetDistanceSqToInst(v)<h.actor:GetDistanceSqToInst(previous)
    end
    local area=live and groundAt(s.home,28) or h.nearby or {}
    for _,v in ipairs(area) do
        local stone=h.stoneRocks and h.stoneRocks[v]
        if (v.prefab==ripe or v.prefab==shell or v.prefab==sprout or stone) and loose(v)
            and v:GetPosition():DistSq(s.home)<=28^2 and h:available(v) and not Claims.IsFieldStock(v) and safe(h,v) then
            if v.prefab==ripe and (not pieGap or require("wicker_pie_batch").LooseUsable(h,v,pot)) then
                looseFlesh=looseFlesh+size(v)
                raw[#raw+1]={entity=v,units=size(v)}
            elseif v.prefab==shell and reachable(v) then
                looseCount=looseCount+size(v)
                shells[#shells+1]=v
                if size(v)==1 and nearer(v,single) then single=v
                elseif size(v)>1 and nearer(v,pile) then pile=v end
            elseif (v.prefab==sprout or stone) and h:canReceive(v.prefab) then
                byproduct[#byproduct+1]={entity=v,units=size(v)}
            end
        end
    end
    local function plan(stage,v,item,priority,reason)
        return {stage=stage,entity=v,item=item,urgency=priority,reason=reason,
            stockSite=string.format("food/%.1f/%.1f",s.home.x,s.home.z)}
    end
    local plans={}
    local function add(p) plans[#plans+1]=p end
    local function decide() return Planner.Strategy(h,s,plans,exact) end
    if #raw>0 and h:canReceive(ripe) then
        local hungry=not pieGap and immediateFood(h,s.need)
        for _,r in ipairs(raw) do
            local p=plan("pickup",r.entity,ripe,78,"collect opened stone fruit")
            p.starving=hungry or nil
            add(p)
        end
    end
    local pantry
    -- Tidying waits for the meal: one stone left from the last fruit, behind a
    -- blocked path, was tried 136 times before the next fruit was opened (E05).
    local mealPick
    local function tidy()
        if pieGap or mealPick then return end
        for _,r in ipairs(byproduct) do add(plan("pickup",r.entity,r.entity.prefab,68,"store stone byproduct")) end
    end
    if not pieGap then
        pantry=Pantry.Inspect(h,s.home)
        local load=math.min(pantry.stack,pantry.room,math.max(0,pantry.target-pantry.usable))
        if pantry.row and pantry.usable<pantry.target then
            local ready=pantry.fullStack or pantry.carried>=load or not pantry.collect and pantry.outside<=0
            local p=plan("salt",pantry.dest,ripe,ready and 78 or 50,"salt fresh stone fruit")
            p.row=pantry.row
            p.count=math.min(pantry.deposit,pantry.target-pantry.usable)
            if p.count>0 then add(p) end
        end
        if pantry.source and pantry.outside>0 and pantry.carried<load then
            local p=plan("move_raw",pantry.source,ripe,71,"move usable raw fruit to cold storage")
            p.count=math.min(pantry.outside,pantry.sourceCount,load-pantry.carried)
            if p.count>0 then add(p) end
        end
    end
    local stock=s.counts[shell] or 0
    local whole=math.max(0,stock+looseCount-Spend.Hold(h,shell))
    local extra=h:reserved(ripe)+(s.pigStoneBait or 0)
    local replenish=pantry and pantry.active and pantry.missing>0
    if pantry and whole==0 and (replenish or s.need=="hunger" or TheWorld.state.isday) then
        -- Evaluate the pantry once, only after seeing a real harvest.
        local checked,ready,hungry,low
        ripeBush(h,s,live,function(v)
            if not checked then
                checked=true
                if not replenish then
                    hungry=immediateFood(h,s.need)
                    low=not hungry and TheWorld.state.isday and immediateFood(h,nil,true)~=false
                end
                ready=(replenish or (hungry or low) and TUNING.ROCK_FRUIT_LOOT.RIPE_CHANCE>0
                    and miningTool(h)) and h:canReceive(shell)
            end
            if not ready then return end
            local p=plan("pick",v,shell,replenish and 58 or 74,
                replenish and "harvest for the current batch" or "harvest stone fruit for meals")
            p.batch,p.whole,p.extra=replenish or nil,whole,extra
            p.starving,p.larder=hungry,low
            mealPick=hungry or low
            add(p)
        end)
    end
    if stock+looseCount==0 or pieGap and ((rolls or math.huge)<=0 or whole<pieGap-looseFlesh) then tidy();return decide() end
    local gap,reason,batch,starving,larder
    if pieGap then gap,reason=pieGap,"fresh flesh for dragonpie"
    else gap,reason,batch,starving,larder=shortage(h,s,pantry) end
    if not (starving or larder) then tidy() end
    local limit=Planner.Limit(whole,extra,gap,looseFlesh,rolls,pantry,batch)
    local possible,tool
    if limit>0 and TUNING.ROCK_FRUIT_LOOT.RIPE_CHANCE>0 then
        possible,tool=miningTool(h,single or pile)
        if possible==false then return decide() end
    end
    local room=limit>0 and h:canReceive(ripe)
    if possible then
        local function process(stage,v,count,hits,lot)
            local p=plan(stage,v,ripe,batch and 58 or 74,reason)
            p.lot,p.starving,p.larder=lot,starving,larder
            p.batch,p.limit,p.count,p.whole,p.extra,p.hits=batch,limit,count,whole,extra,hits
            add(p)
        end
        for _,v in ipairs(room and shells or {}) do
            local hit=opens(h,v,tool)
            if hit<=limit then process("mine",v,nil,hit)
            elseif h.actor.components.inventory:CanAcceptCount(v,size(v))>=size(v) then process("take",v) end
        end
        if stock>Spend.Hold(h,shell) then
            local inHand=0
            if starving then h:eachStock(function(v,carried)
                if carried and v.prefab==shell and not v.components.inventoryitem.islockedinslot then inHand=inHand+size(v) end
            end) end
            h:eachStock(function(v,carried)
                if v.prefab~=shell or v.components.inventoryitem.islockedinslot or not h:available(v) then return end
                if carried then
                    if not pile then
                        local all=size(v)<=limit or limit>1 and opens(h,v,tool)<=limit
                        if room or all and freesSlot(h,v) then process("drop",v,all and size(v) or 1) end
                    elseif not preview and #plans==0 then h:needRoom(pile) end
                elseif room and inHand==0 then
                    local owner=v.components.inventoryitem.owner
                    local c=owner and h:available(owner) and owner.components.container
                    if not c or c.readonlycontainer or c.canbeopened==false or c:IsOpenedByOthers(h.actor) then return end
                    local n=math.min(limit,size(v),stock-Spend.Hold(h,shell))
                    n=math.min(n,h.actor.components.inventory:CanAcceptCount(v,n))
                    if n>0 then process("fetch",owner,n,nil,v) end
                end
            end)
        end
    elseif not pieGap and h:canReceive(shell) then
        for _,v in ipairs(shells) do add(plan("store",v,shell,49,"store intact stone fruit")) end
    end
    return decide()
end

-- A pack with every slot occupied can still receive additional flesh in a
-- partial stack. Keep the current batch out of housekeeping's generic RUMMAGE.
function Stone.Staging(h,incoming)
    local owner=TheWorld.components.wicker_survivor
    local job=owner and owner.stonePantry
    local home=h.materialHome
    if incoming or not job or not job.active or not home or job.x~=home.x or job.z~=home.z then return false end
    local p=observe(h,{home=home,counts=h:counts()},false,true)
    return p and (p.batch or p.stage=="move_raw" or p.stage=="pickup") or false
end

-- Fruit at home she can open now, for the forager: she searched the woods for
-- an unknown bush while 388 of them lay in the yard, and starved (E05).
function Stone.Openable(h,home)
    if not home or not hungering(h) or (h:counts()[shell] or 0)<=Spend.Hold(h,shell) then return false end
    return miningTool(h)==true
end

-- Fruit fetched to be opened went straight back to its chest, up to twelve
-- times a day, because tidying saw only a loose stack in the pack.
function Stone.Opening(h,home)
    if not home or h.actor:GetPosition():DistSq(home)>28^2 then return 0 end
    local need=require("wicker_meals").NeedsFood(h.actor)=="hunger" and immediateFood(h,"hunger")
        or TheWorld.state.isday and immediateFood(h,nil,true)
    return need and 8 or 0
end

-- The resident opens, collects and salts a batch without leaving for routine
-- chores between fruits. Each confirmed step continues the same resources
-- chore while the fresh observation still offers a step at this stock site.
function Stone.SessionContinues(binding,option)
    local site=binding and binding.site
    return site~=nil and option~=nil and option.subject==site
end

function Stone.ForPie(h,s,gap,live,rolls,pot)
    if gap<=0 then return end
    local p=observe(h,s,live,true,gap,rolls,pot)
    if p then p.forPie=true end
    return p
end

function Stone.Observe(h,s,offer)
    local p=observe(h,s,false)
    if p then offer(p.entity,"stone_fruit",p.item,p.urgency,3,p.reason,p) end
end

function Stone.Work(h,s,plan)
    watch(h)
    local v=plan.entity
    local function needed()
        if not s.home then return false end
        local fresh=setmetatable({home=s.home,counts=h:counts(),kitchen=s.kitchen,
            pigStoneBait=0,need=require("wicker_meals").NeedsFood(h.actor) or false},{__index=s})
        if (s.pigStoneBait or 0)>0 then
            fresh.pigStoneBait=s.refreshStoneBait and s.refreshStoneBait(h,fresh) or 0
        end
        local new
        if plan.forPie then
            local gap,rolls,pot=require("wicker_pie_batch").Missing(h,fresh)
            new=gap>0 and observe(h,fresh,true,true,gap,rolls,pot,plan)
        else new=observe(h,fresh,true,true,nil,nil,nil,plan) end
        if not new or new.stage~=plan.stage or new.entity~=v or new.batch~=plan.batch then return end
        if plan.stage=="salt" then
            if new.row.item~=plan.row.item or new.row.src~=plan.row.src or new.row.slot~=plan.row.slot then return end
        elseif plan.count and new.count<plan.count then return end
        return new
    end
    if not needed() then return false end
    if plan.decision then h.proposal=plan.decision end
    local job
    if plan.batch then
        job=Pantry.Start(h,s.home,Pantry.Inspect(h,s.home),plan.whole,plan.extra)
        if not job then return false end
    end
    if plan.starving or plan.larder then h.coverWaived=GetTime()+8 end
    if plan.stage=="mine" then
        h.stonePile=v
        h.stonePie=plan.forPie and s.home or nil
        h.stoneTarget,h.stoneLimit,h.stoneJob=v,plan.limit,job
        return h:work(v,ACTIONS.MINE,"pickaxe",function()
            return loose(v) and opens(h,v,swinging(h,v))<=plan.limit and needed()
        end)
    elseif plan.stage=="salt" then
        return h:atContainer(v,function()
            local current=needed()
            if not current then return false end
            local r=current.row
            local moved=require("wicker_inventory").Put(h,r.src,r.slot,r.item,v,current.count)
            if moved>0 then print("[Wickerbot] STONE_FRUIT salted="..moved) end
            return moved>0
        end,needed,"SALT_STONE_FRUIT")
    elseif plan.stage=="move_raw" then
        local _,before=h.actor.components.inventory:Has(ripe,1)
        return h:fetch(ripe,before+plan.count,needed,function(item)
            return item.components.inventoryitem.owner==v and size(item)>=plan.count
                and not item.components.inventoryitem.islockedinslot and Pantry.Useful(h,item)
        end)
    elseif plan.stage=="pick" then
        local before
        return h:action(v,ACTIONS.PICK,nil,function()
            local pick=v:IsValid() and v.components.pickable
            if not (pick and pick:CanBePicked() and pick.product==shell and needed()) then return false end
            before=h:counts()[shell] or 0
            return true
        end,function() return before~=nil and (h:counts()[shell] or 0)>before end,"PICK_STONE_FRUIT_BUSH")
    elseif plan.stage=="fetch" then
        return h:fetch(shell,plan.count,needed,function(item)
            return item==plan.lot and item.components.inventoryitem.owner==v and size(item)>=plan.count and not item.components.inventoryitem.islockedinslot
        end)
    elseif plan.stage~="drop" then
        h.stonePile=nil
        return h:pickup(v,needed,nil,plan.stage=="pickup" and "COLLECT_STONE_FRUIT_OUTPUT" or "STORE_WHOLE_STONE_FRUIT")
    end
    local pt=h.actor:GetPosition()
    if pt:DistSq(s.home)>24^2 then return h:homeward(s.home) end
    local function canPlace()
        return needed() and v:IsValid() and v.components.inventoryitem:GetGrandOwner()==h.actor
            and (plan.count==1 or size(v)==plan.count) and not v.components.inventoryitem.islockedinslot
            and TheWorld.Map:IsPassableAtPoint(pt:Get())
            and not require("wicker_land_navigation").NearHole(TheWorld.Map,pt) and safePoint(h,pt)
    end
    if not canPlace() then
        local spot=plan.starving and not safePoint(h,pt) and needed() and clearGround(h,s.home)
        if not spot then return false end
        local walk=BufferedAction(h.actor,nil,ACTIONS.WALKTO,nil,spot)
        walk.wickerStep="CLEAR_GROUND_FOR_STONE_FRUIT"
        walk.validfn=function() return safePoint(h,spot) and needed()~=nil end
        h.submit(walk)
        return true
    end
    local picker=h.actor.components.playeractionpicker
    local action=h.findAction(picker:GetPointActions(pt,v,false),ACTIONS.DROP)
        or h.findAction(picker:GetPointActions(pt,v,true),ACTIONS.DROP)
    if not action then return false end
    local native=action.validfn
    action.options.wholestack=plan.count>1 and size(v)==plan.count
    action.validfn=function(a) return (not native or native(a)) and canPlace() end
    action.wickerStep=plan.count>1 and "SET_DOWN_STONE_FRUIT_BATCH" or "SET_DOWN_ONE_STONE_FRUIT"
    local _,before=h.actor.components.inventory:Has(shell,1)
    action:AddSuccessAction(function()
        local _,after=h.actor.components.inventory:Has(shell,1)
        action.wickerEffect=after==before-plan.count
    end)
    h.submit(action)
    return true
end

return Stone
