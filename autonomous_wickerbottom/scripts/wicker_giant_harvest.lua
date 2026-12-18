-- Ownership follows observed native entities. Matching a prefab or a plant at
-- its old coordinates cannot establish who grew, picked or opened that crop.
local Hunger=require("robot/homeostasis").Hunger
local Giants={}
local trackedStacks=setmetatable({},{__mode="k"})
local watchedClasses=setmetatable({},{__mode="k"})
local function ledger(hearth)
    hearth._giantCrops=hearth._giantCrops or {}
    return hearth._giantCrops
end

local function belongs(house,v)
    local ii=v.components.inventoryitem
    return ii and (ii.owner==house.actor or ii:GetGrandOwner()==house.actor)
end

local function inField(house,v,home,processing)
    if not v:IsValid() or not house:available(v) then return false end
    local ii=v.components.inventoryitem
    if ii and ii.owner then return belongs(house,v) end
    return not v:IsInLimbo() and (processing or require("wicker_home_range").Contains(home,v:GetPosition(),36))
end

local function attach(hearth,v,row)
    local records=ledger(hearth)
    if records[v] then return end
    records[v]=row
    local function forget()
        records[v],trackedStacks[v]=nil,nil
    end
    v:ListenForEvent("onremove",forget)
    if row.kind=="plant" then return end
    local function custody(owner)
        local house=hearth._giantHouse
        if owner and (row.kind~="whole" or not house or owner~=house.actor) then forget() end
    end
    v:ListenForEvent("onpickup",function(_,data) custody(data and data.owner) end)
    v:ListenForEvent("onputininventory",function(_,owner) custody(owner) end)
    if row.kind=="loose" or row.kind=="mixed" then
        trackedStacks[v]=hearth
        v:ListenForEvent("stacksizechange",function(_,data)
            if records[v]~=row then return end
            -- This is the safe state even for mods that change a stack size
            -- directly. A verified Put between two owned stacks can restore it.
            if data.stacksize>row.count then row.kind="mixed" end
            row.count=data.stacksize
        end)
        return
    end
    v:ListenForEvent("worked",function(_,data)
        if records[v]~=row then return end
        local house=hearth._giantHouse
        if not house or data.worker~=house.actor then forget(); return end
        row.opening=data.workleft<=0 and GetTime() or nil
    end)
    v:ListenForEvent("loot_prefab_spawned",function(_,data)
        local item=data and data.loot
        if records[v]~=row or row.opening~=GetTime() or not item or not item:IsValid()
            or (not row.processing and item.prefab~=row.product and item.prefab~=row.seed) or not item.components.inventoryitem
            or item.components.inventoryitem.owner then return end
        local count=item.components.stackable and item.components.stackable:StackSize() or 1
        -- Vanilla spawns each food/seed individually. If it already absorbed an
        -- unobserved neighbour, leave that stack alone.
        attach(hearth,item,{kind=count==1 and "loose" or "mixed",product=row.product,seed=row.seed,count=count,plot=row.plot,processing=row.processing,order=row.order})
    end)
end

-- The native receiver may be an untracked player's stack. Observe both
-- operands at the shared entry point and attribute only a measured transfer.
-- Keep the game's arguments, errors and return values intact.
function Giants.WatchStackable(class)
    if watchedClasses[class] then return end
    watchedClasses[class]=true
    local native=class.Put
    class.Put=function(component,donor,...)
        local receiver=component.inst
        local srcHome,dstHome=trackedStacks[donor],trackedStacks[receiver]
        if not srcHome and not dstHome then return native(component,donor,...) end
        local source=srcHome and ledger(srcHome)[donor]
        local dest=dstHome and ledger(dstHome)[receiver]
        local donorStack=donor and donor.components.stackable
        if not donorStack or not receiver or donor.prefab~=receiver.prefab then return native(component,donor,...) end
        local from,to=donorStack:StackSize(),component:StackSize()
        local bothKnown=srcHome==dstHome and source and dest and source.kind=="loose" and dest.kind=="loose"
            and source.count==from and dest.count==to
        local function finish(...)
            if not receiver:IsValid() then return ... end
            local after=component:StackSize()
            local gained=after-to
            local remainder=donor:IsValid() and donorStack:StackSize() or 0
            if gained<=0 or from<=remainder then return ... end
            if not receiver.components.inventoryitem or receiver.components.inventoryitem.owner or receiver:IsInLimbo() then return ... end
            if dest and ledger(dstHome)[receiver]==dest then
                dest.kind=bothKnown and gained==from-remainder and "loose" or "mixed"
                if bothKnown and source.processing then
                    dest.processing=true
                    dest.order=source.order or dest.order
                end
                dest.count=after
            elseif source and not dest and gained==from-remainder then
                attach(srcHome,receiver,{kind="mixed",product=source.product,seed=source.seed,count=after,plot=source.plot})
            end
            return ...
        end
        return finish(native(component,donor,...))
    end
end

local function homeState(house)
    local hearth=TheWorld.components.wicker_hearth
    hearth._giantHouse=house
    return hearth
end

function Giants.LeaveMixed(hearth,item)
    local row=hearth and hearth._giantCrops and hearth._giantCrops[item]
    return row and row.kind=="mixed" or false
end

function Giants.Planted(house,plant,def)
    if def and def.product_oversized and not def.is_randomseed then
        attach(homeState(house),plant,{kind="plant",product=def.product,seed=def.seed,giant=def.product_oversized})
    end
end

function Giants.Picked(house,plant,data)
    local hearth=homeState(house)
    local records=ledger(hearth)
    local row=records[plant]
    if not row or row.kind~="plant" then return end
    records[plant]=nil
    if not data or data.picker~=house.actor or data.plant and data.plant~=plant or not plant.is_oversized then return end
    local loot=data.loot
    if type(loot)~="table" then return end
    for _,v in ipairs(loot.prefab and {loot} or loot) do
        if v.prefab==row.giant and v:IsValid() and v.components.inventoryitem
            and (not v.components.inventoryitem.owner or belongs(house,v)) then
            attach(hearth,v,{kind="whole",product=row.product,seed=row.seed,giant=row.giant})
        end
    end
end

-- A player can explicitly designate a standing giant that someone else
-- planted. Only the actual fruit spawned by the bot's confirmed PICK enters
-- the existing whole-produce, reservation and opening workflow.
function Giants.CommandPicked(house,def,item,order)
    if def and item and item:IsValid() and item.prefab==def.product_oversized and item.components.inventoryitem
        and (not item.components.inventoryitem.owner or belongs(house,item)) then
        local hearth=homeState(house)
        attach(hearth,item,{kind="whole",product=def.product,seed=def.seed,giant=def.product_oversized})
        local row=ledger(hearth)[item]
        row.processing=true
        row.order=order or row.order
    end
end

-- Ordinary crops normally go straight into the picker's inventory. If DST
-- actually flung a seed, vegetable or heavy crop, remember the original plot
-- so this field visit can collect the attributable output after a restart.
function Giants.FieldPicked(house,def,item,plot)
    if not item or not item:IsValid() or not item.components.inventoryitem then return end
    local hearth=homeState(house)
    if item.prefab==def.product_oversized then
        Giants.CommandPicked(house,def,item)
    elseif (item.prefab==def.product or item.prefab==def.seed or item.prefab=="seeds") and not item.components.inventoryitem.owner then
        local count=item.components.stackable and item.components.stackable:StackSize() or 1
        attach(hearth,item,{kind=count==1 and "loose" or "mixed",product=def.product,seed=def.seed,count=count})
    end
    local row=ledger(hearth)[item]
    if row then row.plot=plot end
end

local function demand(house,row,stock)
    local product=row.product
    if (stock[product] or 0)<math.max(house:target(product,0),house:reserved(product)) then return true end
    local meals=require("wicker_meals")
    local hungry=house.actor.components.hunger:GetPercent()<Hunger.TOPUP
    for _,p in ipairs(AllPlayers or {}) do
        if p.components.hunger and not p:HasTag("playerghost") and p.components.hunger:GetPercent()<.3 then hungry=true end
    end
    local ready=stock.preparedfood or 0
    local wanted=house:target("preparedfood",2)
    local pot=false
    for _,v in ipairs(house.nearby or {}) do
        if v.components.stewer and meals.IsCooker(house.actor,v) then
            pot=true
            ready=ready+meals.PendingServings(house,v)
        end
    end
    if ready>=wanted and (not hungry or ready>house:reserved("preparedfood")) then return false end
    local cooking=require("cooking")
    local edible,pantry,byType=0,0,{}
    house:eachStock(function(v)
        if v.components.inventoryitem and not v.components.inventoryitem.islockedinslot then
            local n=v.components.stackable and v.components.stackable:StackSize() or 1
            byType[v.prefab]=(byType[v.prefab] or 0)+n
            if (stock[v.prefab] or 0)>house:reserved(v.prefab) and meals.SafeFood(house.actor,v)
                and v.components.edible:GetHunger(house.actor)>0 then edible=edible+1 end
        end
    end)
    for name,n in pairs(byType) do
        if cooking.IsCookingIngredient(name) then pantry=pantry+math.max(0,n-house:reserved(name)) end
    end
    local veg=VEGGIES and VEGGIES[product]
    return hungry and ready==0 and edible==0 and veg and veg.hunger>0 and veg.health>=0 and (veg.sanity or 0)>=0
        or pot and ready<wanted and pantry<4*(wanted-ready) and cooking.IsCookingIngredient(product)
end

local function opening(house,v,row,records,home,stock,cache)
    local work=v.components.workable
    if not inField(house,v,home,row.processing) or not work or not work:CanBeWorked() or work:GetWorkAction()~=ACTIONS.HAMMER then return false end
    if row.processing then return true end
    local keep=math.max(house:reserved(row.giant),house:target(row.giant,0))
    if keep>0 then
        local n=0
        -- A teammate's displays never count as permission to open the last
        -- reserved fruit in the bot's own harvest.
        for fruit,entry in pairs(records) do
            if entry.kind=="whole" and entry.giant==row.giant and inField(house,fruit,home) then n=n+1 end
        end
        if n<=keep then return false end
    end
    if not cache then return demand(house,row,stock) end
    if cache[row.product]==nil then cache[row.product]=demand(house,row,stock)==true end
    return cache[row.product]
end

local function collectable(house,v,row,home)
    if not inField(house,v,home,row.processing) or v.components.inventoryitem.owner then return false end
    local n=v.components.stackable and v.components.stackable:StackSize() or 1
    return n==row.count and house.actor.components.inventory:CanAcceptCount(v,n)>=n
end

-- A partially processed fruit keeps its place even while a hammer or pack
-- slot is missing. Records disappear on real pickup, removal or loss of custody.
function Giants.Pending(hearth,order)
    for v,row in pairs(hearth and hearth._giantCrops or {}) do
        if row.processing and (not order or row.order==order) and (row.kind=="whole" or row.kind=="loose") and v:IsValid() then
            return true
        end
    end
    return false
end

-- Replacement Guide orders may finish a prior harvest left inside their
-- circle. Keep other fields' outstanding produce with its original job.
function Giants.ClaimMarked(hearth,order,center,radius)
    for item,row in pairs(hearth and hearth._giantCrops or {}) do
        if row.processing and (row.kind=="whole" or row.kind=="loose") and item:IsValid()
            and row.order~=order and center:DistSq(item:GetPosition())<=radius^2 then
            row.order=order
        end
    end
end

function Giants.Observe(house,home,stock,current,full,access,blocked,order,options)
    if not home then return end
    local records=ledger(homeState(house))
    local best,bestWeight
    local requested={}
    local pending=Giants.Pending(homeState(house),order)
    for v,row in pairs(records) do
        if (not order or row.order==order) and (not pending or row.processing) then
            local loose=row.kind=="loose"
            local localPlot=current and current[row.plot] or false
            if (localPlot or row.processing) and loose and v:IsValid() and not v.components.inventoryitem.owner and not v:IsInLimbo() then
                if not house:available(v) then
                    if blocked then blocked(row.plot) end
                elseif inField(house,v,home,row.processing) and not collectable(house,v,row,home) and full then
                    full(row.plot,v)
                end
            end
            if loose and collectable(house,v,row,home) or row.kind=="whole" and opening(house,v,row,records,home,stock,requested) then
                local pos=belongs(house,v) and house.actor:GetPosition() or v:GetPosition()
                local d=house.actor:GetPosition():Dist(pos)
                local weight=(loose and 500 or 0)+(loose and v.prefab==row.product and 50 or 0)-d
                local reachable,lamp=true,nil
                if access then reachable,lamp=access(v,loose) end
                if not reachable and not lamp then
                    if blocked then blocked(row.plot) end
                else
                    local pick={processing=row.processing,plot=row.plot,continuing=localPlot,lamp=lamp,
                        action=loose and "collect_giant" or "open_giant",entity=v,tile=pos,distance=d,urgent=true,
                        carried=not loose and belongs(house,v),urgency=loose and 95 or 89,eta=loose and 2 or 5,
                        reason=loose and "collect the opened harvest" or "open the bot's giant crop for food"}
                    if options then options[#options+1]=pick end
                    if not best or localPlot and not best.continuing or localPlot==best.continuing and
                        (weight>bestWeight or weight==bestWeight and v.GUID<best.entity.GUID) then
                        best,bestWeight=pick,weight
                    end
                end
            end
        end
    end
    return best
end

function Giants.Work(house,home,plan,access)
    local records=ledger(homeState(house))
    local v=plan.entity
    local row=records[v]
    if not row then return false end
    if plan.action=="collect_giant" then
        local function ours()
            return records[v]==row and row.kind=="loose" and collectable(house,v,row,home) and (not access or access(v))
        end
        return ours() and house:pickup(v,ours)
    end
    local function needed()
        return records[v]==row and row.kind=="whole" and opening(house,v,row,records,home,house:counts()) and (not access or access(v))
    end
    if not needed() then return false end
    if belongs(house,v) then
        return house:point(house.actor:GetPosition(),v,ACTIONS.DROP,function() return needed() and belongs(house,v) end,
            function() return v:IsValid() and v.components.inventoryitem.owner==nil end,"SET_DOWN_GIANT")
    end
    return house:work(v,ACTIONS.HAMMER,"hammer",needed)
end

function Giants.Save(hearth)
    local rows,refs={},{}
    for v,row in pairs(ledger(hearth)) do
        if v:IsValid() and v.persists~=false then
            rows[#rows+1]={guid=v.GUID,prefab=v.prefab,kind=row.kind,seed=row.seed,
                product=row.product,giant=row.giant,count=row.count,plot=row.plot,processing=row.processing,order=row.order}
            refs[#refs+1]=v.GUID
        end
    end
    return rows,refs
end

function Giants.Restore(hearth,rows,newents)
    for _,row in ipairs(rows or {}) do
        local v=newents[row.guid] and newents[row.guid].entity
        if v and v:IsValid() and v.prefab==row.prefab and (row.kind=="plant" or row.kind=="whole" or row.kind=="loose" or row.kind=="mixed") then
            if row.kind=="loose" and v.components.stackable and v.components.stackable:StackSize()~=row.count then row.kind="mixed" end
            attach(hearth,v,row)
        end
    end
end

return Giants
