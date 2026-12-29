local Autonomy=require("wicker_autonomy")
-- Stock counts, item access, reserves and capacity share the house lifetime.
local Storage=require("wicker_inventory")
local Meals=require("wicker_food_policy")
local Hazard=require("wicker_route_hazards")
local Stock={}

-- Home stock as per-container tallies (the way the Show Me mod tracks chest
-- contents). Each container's rows (items, units per prefab, ready meals) are
-- rebuilt only after that container reports a change. The game pushes these
-- events on the container itself whoever causes the change (another player,
-- her, a mod, food spoiling): itemget and itemlose for a slot, stacksizechange
-- for a partial stack (forwarded by the item to its owner), onopen/onclose.
-- Decisions read the tallies; freshness, the exact stack and current access
-- are read at the chest when she opens it. Safety nets: a container without
-- events is re-read on every use, a failed transfer at a chest re-reads that
-- chest, and every tally is re-read at least every SAFETY_SECONDS.
local SAFETY_SECONDS=10
local TALLY_EVENTS={"itemget","itemlose","stacksizechange","onopen","onclose","onremove","equip","unequip"}
local tallies=setmetatable({},{__mode="k"})
local tallyVersion=0

local function tallyFor(ent)
    local t=tallies[ent]
    if t then return t end
    t={dirty=true}
    tallies[ent]=t
    -- Only a real game entity (engine userdata behind it) is trusted to push
    -- container events; anything else is re-read on every use.
    if ent.ListenForEvent and type(ent.entity)=="userdata" then
        t.evented=true
        local function changed() t.dirty=true; tallyVersion=tallyVersion+1 end
        for _,e in ipairs(TALLY_EVENTS) do ent:ListenForEvent(e,changed) end
    end
    return t
end

-- Mark one container's tally stale (a transfer at the chest did not match).
function Stock.StockChanged(ent)
    local t=ent and tallies[ent]
    if t then t.dirty=true end
    tallyVersion=tallyVersion+1
end

local function readTally(t,owner,held,actor,now)
    if not t.dirty and t.evented and now>=t.at and now-t.at<SAFETY_SECONDS then return t end
    local list,byPrefab,counts,ready={},{},{},0
    for i=1,owner:GetNumSlots() do
        local item=owner:GetItemInSlot(i)
        if item and not Storage.IsPlayerSupply(item.prefab)
            and not (item.components.inventoryitem and item.components.inventoryitem.islockedinslot) then
            local name=item.prefab
            list[#list+1]=item;list[#list+1]=held
            local rows=byPrefab[name]
            if not rows then rows={};byPrefab[name]=rows end
            rows[#rows+1]=item;rows[#rows+1]=held
            local units=item.components.stackable and item.components.stackable:StackSize() or 1
            counts[name]=(counts[name] or 0)+units
            if Meals.IsReady(actor,item) then ready=ready+units end
        end
    end
    t.list,t.byPrefab,t.counts,t.ready,t.at,t.dirty=list,byPrefab,counts,ready,now,false
    return t
end

-- The containers that make up the stock this moment: her pockets, her
-- backpack, and every home store inside the home radius that no one else
-- holds open. Kept until a watched container changes, and at most one second.
local function stockIndex(self)
    local now=GetTime()
    local memo=self._stockMemo
    if memo and memo.version==tallyVersion and memo.stores==self.stores and memo.home==self.materialHome
        and now>=memo.at and now-memo.at<1 and memo.allEvented then return memo end
    local actor=self.actor
    local inv=actor.components.inventory
    local sources,holders,allEvented,seen={},{},true,{}
    local function add(ent,owner,held)
        if seen[owner] then return end
        seen[owner]=true
        local t=readTally(tallyFor(ent),owner,held,actor,now)
        allEvented=allEvented and t.evented
        if not held then holders[t]=ent end
        sources[#sources+1]=t
    end
    add(actor,inv,true)
    local pack=inv:GetOverflowContainer()
    if pack and not pack.readonlycontainer then add(pack.inst or pack,pack,true) end
    for _,store in ipairs(self.stores or {}) do
        local c=Storage.AtHome(self,store,self.materialHome) and store.components.container
        if c and c.canbeopened~=false and not c.readonlycontainer and not c:IsOpenedByOthers(actor) then add(store,c,false) end
    end
    local counts={preparedfood=0}
    for _,t in ipairs(sources) do
        for name,n in pairs(t.counts) do counts[name]=(counts[name] or 0)+n end
        counts.preparedfood=counts.preparedfood+t.ready
    end
    memo={version=tallyVersion,at=now,stores=self.stores,home=self.materialHome,sources=sources,holders=holders,counts=counts,allEvented=allEvented}
    self._stockMemo=memo
    return memo
end

function Stock:eachStock(visit,accessibleOnly)
    local index=stockIndex(self)
    for _,t in ipairs(index.sources) do
        local holder=index.holders[t]
        if not accessibleOnly or not holder or Storage.Usable(self,holder) then
            local list=t.list
            for i=1,#list,2 do
                local item=list[i]
                if item:IsValid() then visit(item,list[i+1]) end
            end
        end
    end
end

-- The same stock, one prefab only, without walking every chest slot.
function Stock:eachStockOf(prefab,visit,accessibleOnly)
    local index=stockIndex(self)
    for _,t in ipairs(index.sources) do
        local rows=t.byPrefab[prefab]
        local holder=index.holders[t]
        if rows and (not accessibleOnly or not holder or Storage.Usable(self,holder)) then
            for i=1,#rows,2 do
                local item=rows[i]
                if item:IsValid() and item.prefab==prefab then visit(item,rows[i+1]) end
            end
        end
    end
end

-- Units of each prefab across the stock, read from the tallies. Callers may
-- change the table they get, so each gets its own copy.
function Stock:counts()
    local b={}
    for k,v in pairs(stockIndex(self).counts) do b[k]=v end
    return b
end

function Stock:held(name)
    local inv = self.actor.components.inventory
    for _, item in pairs(inv.equipslots) do
        if item.prefab == name then return item end
    end
    return inv:FindItem(function(item) return item.prefab == name end)
end

function Stock:reserved(prefab)
    local hearth = TheWorld.components.wicker_hearth
    return hearth and hearth.reserves[prefab] or 0
end

function Stock:target(prefab, default)
    local hearth = TheWorld.components.wicker_hearth
    local target = hearth and hearth.targets[prefab] or default
    -- The current mission stage's own count (E02) also sets the target.
    -- So do a wanted farm tile's plow and a night fire's fuel (E05).
    local function raise(extra)
        if extra and extra > (target or 0) then target = extra end
    end
    raise(Autonomy.Target(prefab))
    raise(require("wicker_field_expand").Target(prefab))
    raise(require("wicker_night_fuel").Target(prefab))
    raise(require("wicker_settle").Target(prefab))
    -- The strategy agenda's materials (S2): winter fuel, a thermal stone.
    raise(require("wicker_strategy").Target(prefab))
    -- The rolling bill already adds all active consumers. A stock floor
    -- may overlap that bill and must not be charged a second time.
    if self.resourcePlanFacts then
        local due=self.resourcePlanFacts.due[prefab]
        if due then raise(due+self:reserved(prefab)) end
    else
        local goal=require("robot/craft_goal").Target(TheWorld.components.wicker_survivor,prefab)
        if goal and goal>0 then target=(target or 0)+goal end
    end
    return target
end

-- A successful waypoint does not make the last step safe. Remember the
-- source across jobs, but reopen a route when its hazard disappears.
function Stock.Guard(h,target,mode)
    local guarded=h.guardedApproaches or setmetatable({},{__mode="k"})
    h.guardedApproaches=guarded
    local now=GetTime()
    local repeated=guarded[target] and now-guarded[target].at<60
    local row={at=now}
    guarded[target]=row
    if mode=="route" then
        row.wait=now+(repeated and 45 or 12)
        row.revision=Hazard.Revision()
    elseif repeated or mode=="drop" then
        h:failed(target,repeated and 45 or nil)
    end
end

-- A trip to the fire or an equipment change can take over between a
-- withdrawal and its use. Only routine storage needs this receipt. Keep
-- it with the live job, not with the chest or the whole prefab forever.
function Stock.Fetched(h,name,before,taken)
    local owner=TheWorld.components and TheWorld.components.wicker_survivor
    local task=owner and owner.machine and owner.machine.current
    local home=h.materialHome
    if not task or not home or taken<=0 then return end
    h.fetched=h.fetched or {}
    local old=h.fetched[name]
    local kept=old and old.task==task and old.expires>GetTime() and math.min(old.count,before) or 0
    h.fetched[name]={task=task,count=kept+taken,x=home.x,z=home.z,
        expires=GetTime()+require("wicker_task_state").PATIENCE}
end

function Stock.ForUnfinishedWork(h,keep,full)
    local owner=TheWorld.components.wicker_survivor
    local machine=owner and owner.machine
    local home=h.materialHome
    for name,row in pairs(h.fetched) do
        if machine and machine:Record(row.task.id)==row.task and home and home.x==row.x and home.z==row.z
            and GetTime()<row.expires then
            local _,held=h.actor.components.inventory:Has(name,1)
            row.count=math.min(held,row.count)
            -- A withdrawal can fill the final slot. Its own next step
            -- (planting, feeding, refuelling) can free that slot again.
            local last=row.task.last
            if not full or last and last.action=="WITHDRAW_"..name then
                keep[name]=math.max(keep[name] or 0,row.count)
            end
        else
            h.fetched[name]=nil
        end
    end
end

function Stock:available(target,step)
    if Storage.IsPlayerSupply(target.prefab) or (self.retry[target] or 0)>GetTime() then return false end
    local guard=self.guardedApproaches and self.guardedApproaches[target]
    if guard and guard.wait and guard.wait>GetTime() and guard.revision==Hazard.Revision() then return false end
    -- A dangerous chest still owns its stock. Skip the visit without making
    -- the planner think supplies have vanished and must be crafted again.
    local c=target.components
    if c and (c.container or c.watersource or c.pickable or c.farmplanttendable or c.inventoryitem or target.prefab=="firesuppressor")
        and not (c.inventoryitem and c.inventoryitem.owner) and target.GetPosition then
        local p=target:GetPosition()
        -- The planner can see a task without knowing which chest supplies
        -- it. Recheck the real source before choosing it and at the lid.
        if c.container and self.stormGuard and not require("wicker_lightning").Allows(self,p) then return false end
        -- A solid spring is used from its rim. The water worker checks
        -- the actual bank and the last approach before accepting it.
        -- A chest is opened from its safe side too. The running margin around
        -- a Brightshade does not close one its vines cannot reach: she froze
        -- with two stacks of grass a step inside that margin (E05).
        if target.prefab~="hermithotspring" and target.prefab~="hotspring"
            and Hazard.At(p.x,p.z,((c.container or c.harvestable or target.prefab=="firesuppressor"
                or step=="DOUSE_FIRE" or step=="SMOTHER_SMOKE") and "box") or c.inventoryitem and true or nil)
            and not (c.pickable and target:HasTag("pickable") and require("wicker_frost_harvest").Offers(self,target)) then return false end
    end
    return true
end

-- The job was called off, not refused: the fire had enough for a moment. Three
-- of those held the pit for 45 seconds; it burned out ten steps from her with
-- eleven twigs in her pack, and she stood 20 seconds in the dark (E05).
function Stock:calledOff(target)
    self.withdrawn=self.withdrawn or setmetatable({},{__mode="k"})
    self.withdrawn[target]=GetTime()
end

function Stock:wasCalledOff(target)
    local at=target and self.withdrawn and self.withdrawn[target]
    return at~=nil and GetTime()-at<=.2
end

function Stock:failed(target,delay)
    if self:wasCalledOff(target) then return end
    self.retry[target] = GetTime() + (delay or 12)
end

function Stock:freeSlots()
    return Storage.FreeSlots(self.actor)
end

function Stock:canReceive(prefab)
    return Storage.CanReceive(self,prefab)
end

function Stock:needRoom(item)
    if item and item:IsValid() and self.actor.components.inventory:CanAcceptCount(item,1)==0 then
        self.spaceFor,self.spaceOwner=item,item.components.inventoryitem and item.components.inventoryitem.owner
        return true
    end
    return false
end

return Stock
