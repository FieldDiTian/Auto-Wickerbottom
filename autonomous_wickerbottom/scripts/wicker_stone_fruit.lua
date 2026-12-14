-- Stone fruit has no spoil clock until mined. A native hit on a stack opens
-- only as many units as its work amount (one for a plain pickaxe) and leaves
-- the rest of the stack in place, and the result of each unit is random.
-- She sets down a whole stack once and keeps hitting it where it lies.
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
local function safe(h,v) return require("wicker_field_safety").SafeAt(h.actor,v:GetPosition()) end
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

local function immediateFood(h,stat)
    if stat~="hunger" then return false end
    local meals=require("wicker_meals")
    local available={}
    h:eachStock(function(v,held)
        local ii=v.components.inventoryitem
        if not ii or ii.islockedinslot or not h:available(v) or not (held or ii.owner and h:available(ii.owner)
            and h.actor.components.inventory:CanAcceptCount(v,1)>0) then return end
        if v.prefab~=shell and meals.SafeFood(h.actor,v) and v.components.edible:GetHunger(h.actor)>0 then
            available[v.prefab]=(available[v.prefab] or 0)+size(v)
        end
    end)
    for name,n in pairs(available) do if n>h:reserved(name) then return false end end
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
    if immediateFood(h,s.need) then return 1,"stone fruit for immediate hunger" end
    if s.need then
        local n=require("wicker_meals").StoneIngredientGap(h,s.need)
        if n>0 then return n,"missing fresh vegetable for a verified crock-pot meal" end
    end
    if pantry.missing>0 then return pantry.missing,"replenish usable stone fruit in the salt box",true end
    return 0
end

local Claims=require("wicker_pig_claims")

-- Ripe home bushes feed an unfinished salt-box batch. A crumbled bush keeps
-- its pickable flag without a product, so only a real stone-fruit yield counts.
local function ripeBush(h,s,live,nearer)
    local area=live and TheSim:FindEntities(s.home.x,0,s.home.z,28,{"pickable"},excludes) or h.nearby or {}
    local best
    for _,v in ipairs(area) do
        local pick=v.prefab=="rock_avocado_bush" and v:IsValid() and v.components.pickable
        if pick and pick:CanBePicked() and pick.product==shell and v:GetPosition():DistSq(s.home)<=28^2
            and h:available(v) and safe(h,v) and nearer(v,best) then best=v end
    end
    return best
end

local function observe(h,s,live,preview,pieGap,rolls,pot)
    local candidate,raw,pile,single
    local shells={}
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
                if nearer(v,raw) then raw=v end
            elseif v.prefab==shell then
                looseCount=looseCount+size(v)
                shells[#shells+1]=v
                if size(v)==1 and nearer(v,single) then single=v
                elseif size(v)>1 and nearer(v,pile) then pile=v end
            elseif (v.prefab==sprout or stone) and nearer(v,candidate) then candidate=v end
        end
    end
    local function plan(stage,v,item,priority,reason)
        return {stage=stage,entity=v,item=item,urgency=priority,reason=reason,
            stockSite=string.format("food/%.1f/%.1f",s.home.x,s.home.z)}
    end
    local collect
    if raw and h:canReceive(ripe) then collect=plan("pickup",raw,ripe,78,"collect already opened stone fruit")
    elseif not pieGap and candidate and h:canReceive(candidate.prefab) then
        collect=plan("pickup",candidate,candidate.prefab,68,"store the stone-fruit byproduct")
    end
    local toSalt,pantry
    if not pieGap then
        pantry=Pantry.Inspect(h,s.home)
        if collect and not pantry.active and not h.stonePile then return collect end
        local load=math.min(pantry.stack,pantry.room,math.max(0,pantry.target-pantry.usable))
        if pantry.row and pantry.usable<pantry.target then
            local p=plan("salt",pantry.dest,ripe,71,"put fresh stone fruit in the salt box")
            p.row=pantry.row
            p.count=math.min(pantry.deposit,pantry.target-pantry.usable)
            -- Finish a load across successive ground piles or source chests.
            -- The deposit remains available if a safe next action cannot be found.
            local moreStored=pantry.source and pantry.outside>0
            if not pantry.collect and not moreStored or pantry.fullStack or pantry.carried>=load then return collect or p end
            toSalt=p
        end
        if not collect and pantry.source and pantry.outside>0 and pantry.carried<load then
            local p=plan("move_raw",pantry.source,ripe,61,"preserve existing fruit before opening more shells")
            p.count=math.min(pantry.outside,pantry.sourceCount,load-pantry.carried)
            return p
        end
    end
    local stock=s.counts[shell] or 0
    -- Flesh already claimed by cooking or a werepig trade raises the batch cap.
    local extra=h:reserved(ripe)+(s.pigStoneBait or 0)
    if not collect and not pieGap and pantry and pantry.active and pantry.missing>0 and stock+looseCount<=h:reserved(shell)
        and h:canReceive(shell) then
        local bush=ripeBush(h,s,live,nearer)
        if bush then
            local p=plan("pick",bush,shell,58,"pick ripe stone fruit to finish the salt-box batch")
            p.batch,p.whole,p.extra=true,math.max(0,stock+looseCount-h:reserved(shell)),extra
            return p
        end
    end
    if stock+looseCount==0 then return collect or toSalt end
    if pieGap and ((rolls or math.huge)<=0 or stock+looseCount-h:reserved(shell)<pieGap-looseFlesh) then return collect end
    local gap,reason,batch
    if pieGap then gap,reason=pieGap,"stone-fruit flesh for the next dragonpie"
    else
        gap,reason,batch=shortage(h,s,pantry)
        -- A new batch opens half of the whole fruit; plan its first hit to fit.
        if batch and not pantry.active then gap=math.min(gap,Pantry.Budget(stock+looseCount-h:reserved(shell),extra)) end
    end
    -- A pantry batch counts shells already opened. A recipe or direct
    -- request counts usable flesh, including output still on the ground.
    if not batch then gap=gap-looseFlesh end
    local limit=math.min(pieGap and rolls or (batch and pantry.stack or gap),gap,stock+looseCount-h:reserved(shell))
    local tool=limit>0 and Knowledge.FindTool(h,ACTIONS.MINE,single or pile)
    if limit>0 and h:canReceive(ripe) and TUNING.ROCK_FRUIT_LOOT.RIPE_CHANCE>0 and
        (tool or Knowledge.Plan(h,"pickaxe")) then
        local function process(stage,v,count)
            local p=plan(stage,v,ripe,batch and 58 or 74,reason)
            p.batch,p.limit,p.count,p.whole,p.extra=batch,limit,count,math.max(0,stock+looseCount-h:reserved(shell)),extra
            return p
        end
        local target
        for _,v in ipairs(shells) do
            if opens(h,v,tool)<=limit then
                if v==h.stonePile then target=v;break end
                if nearer(v,target) then target=v end
            end
        end
        if collect and not (target and (target==h.stonePile or batch and pantry.active)) then return collect end
        if target then return process("mine",target) end
        if pile and h.actor.components.inventory:CanAcceptCount(pile,size(pile))>=size(pile) then
            return process("take",pile)
        end
        local held,source
        local takeCount=0
        h:eachStock(function(v,carried)
            if v.prefab~=shell or v.components.inventoryitem.islockedinslot or not h:available(v) then return end
            if carried then
                if not held or size(v)<=limit and (size(held)>limit or size(v)>size(held)) then held=v end
            else
                local owner=v.components.inventoryitem.owner
                local c=owner and h:available(owner) and owner.components.container
                if not c or c.readonlycontainer or c.canbeopened==false or c:IsOpenedByOthers(h.actor) then return end
                local n=math.min(limit,size(v))
                n=math.min(n,h.actor.components.inventory:CanAcceptCount(v,n))
                if n>takeCount then source,takeCount=owner,n end
            end
        end)
        if stock>h:reserved(shell) then
            if held then
                if pile then
                    if not preview then h:needRoom(pile) end
                    return toSalt
                end
                -- One drop of the whole stack, then hit after hit in place.
                -- What is left over goes back to storage in one pickup.
                local whole=size(held)<=limit or limit>1 and opens(h,held,tool)<=limit
                return process("drop",held,whole and size(held) or 1)
            end
            if source then return process("fetch",source,takeCount) end
        end
    end
    if collect then return collect end
    if pieGap then return end
    if toSalt then return toSalt end
    local whole=single or pile
    if whole and h:canReceive(shell) then return plan("store",whole,shell,49,"store intact stone fruit for later use") end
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
            new=Stone.ForPie(h,fresh,gap,true,rolls,pot)
        else new=observe(h,fresh,true) end
        if not new or new.stage~=plan.stage or new.entity~=v or new.batch~=plan.batch then return end
        if plan.stage=="salt" then
            if new.row.item~=plan.row.item or new.row.src~=plan.row.src or new.row.slot~=plan.row.slot then return end
        elseif plan.count and new.count<plan.count then return end
        return new
    end
    if not needed() then return false end
    local job
    if plan.batch then
        job=Pantry.Start(h,s.home,Pantry.Inspect(h,s.home),plan.whole,plan.extra)
        if not job then return false end
    end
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
            return item.components.inventoryitem.owner==v and size(item)>=plan.count and not item.components.inventoryitem.islockedinslot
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
            and not require("wicker_land_navigation").NearHole(TheWorld.Map,pt) and require("wicker_field_safety").SafeAt(h.actor,pt)
    end
    if not canPlace() then return false end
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
