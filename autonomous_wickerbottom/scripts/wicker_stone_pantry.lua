-- A salt-box batch remains useful through interruptions. Counts and acceptability
-- come from the live containers; only the batch budget and actual results are saved.
local Storage=require("wicker_storage")
local P={}
local RAW="rock_avocado_fruit_ripe"
local function count(v) return v.components.stackable and v.components.stackable:StackSize() or 1 end
local function age(v)
    local p=v.components.perishable
    if not p or p:GetPercent()<=0 then return 0 end
    if p:GetPercent()<=TUNING.PERISH_STALE then return 1 end
    return p:GetPercent()>=TUNING.PERISH_FRESH and 3 or 2
end
function P.StackLimit(v)
    local stack=v and v.components.stackable
    return math.max(1,stack and (stack.originalmaxsize or stack.maxsize) or TUNING.STACK_SIZE_SMALLITEM or 40)
end
function P.BaitAvailable(v)
    if not v or v.prefab~=RAW then return false end
    local p=v.components.perishable
    return p and p:GetPercent()>0 and (p.IsSpoiled and p:IsSpoiled() or not p.IsSpoiled and age(v)==1) or false
end

-- Select a native slot explicitly: Container:GiveItem without a slot would
-- blend newly mined fruit into a nearly spoiled pile before using an empty slot.
function P.Slot(c,sample)
    local config=package.loaded.containers
    local stock=config and config.params and config.params.saltbox
    local first,emptySpace,matching,stackSpace
    local total=0
    local mixed=false
    for i=1,c:GetNumSlots() do
        local old=c:GetItemInSlot(i)
        local allowed=sample and c:CanTakeItemInSlot(sample,i) or
            not sample and (not c.itemtestfn or stock and c.itemtestfn==stock.itemtestfn)
        if allowed then
            if old and sample and old.prefab==RAW and age(old)~=age(sample) then mixed=true end
            if not old then
                local room=c.acceptsstacks==false and 1 or P.StackLimit(sample)
                total=total+room
                if not first then first,emptySpace=i,room end
            elseif old.prefab==RAW and age(old)==(sample and age(sample) or 3) and old.components.stackable
                and (sample and old.components.stackable:CanStackWith(sample) or not sample and not old.skinname) then
                local room=old.components.stackable:RoomLeft()
                total=total+room
                if room>0 and not matching then matching,stackSpace=i,room end
            end
        end
    end
    return matching or first,stackSpace or emptySpace or 0,total,mixed
end

local function useful(h,v,owner)
    local a=age(v)
    if a<2 then return false end
    local p=v.components.perishable
    if p.perishtime and p.perishremainingtime then
        local rate=require("wicker_rations").PerishRate(h.actor,v,owner or h.actor)
        return p.perishremainingtime-rate*(TUNING.SEG_TIME or 30)>p.perishtime*TUNING.PERISH_STALE
    end
    return true
end

local function clock()
    local s=TheWorld.state
    return s and (s.cycles+s.time)*TUNING.TOTAL_DAY_TIME or GetTime()
end
function P.Inspect(h,home)
    home=home or h.materialHome
    local target=math.max(0,math.floor(h:target(RAW,40)),h:reserved(RAW))
    local r={target=target,stack=P.StackLimit(),fresh=0,usable=0,room=0,carried=0,outside=0,missing=0,hasSalt=false}
    if not home then return r end
    for _,v in ipairs(h.stores or {}) do
        if Storage.IsSalt(v) and Storage.AtHome(h,v,home) then
            r.hasSalt=true
            local c=Storage.Usable(h,v)
            if c then
                for i=1,c:GetNumSlots() do
                    local item=c:GetItemInSlot(i)
                    if item and item.prefab==RAW then
                        r.stack=P.StackLimit(item)
                        if age(item)==3 then r.fresh=r.fresh+count(item) end
                        if useful(h,item,v) then r.usable=r.usable+count(item) end
                    end
                end
                local _,_,room=P.Slot(c)
                r.room=r.room+room
            else
                -- A teammate accessing a salt box hides its current slots.
                -- Defer mining until those stores can all be counted again.
                r.busy=true
            end
        end
    end
    if not r.hasSalt or r.busy or target==0 then return r end
    local outside,held=0,0
    h:eachStock(function(v,own)
        if v.prefab~=RAW or v.components.inventoryitem.islockedinslot then return end
        local owner=v.components.inventoryitem.owner
        if own and useful(h,v) then held=held+count(v)
        elseif owner and not Storage.IsSalt(owner) and Storage.Usable(h,owner) and useful(h,v) then
            outside=outside+count(v)
            local available=math.min(count(v),h.actor.components.inventory:CanAcceptCount(v,count(v)))
            if available>(r.sourceCount or 0) then r.source,r.sourceCount=owner,available end
        end
    end)
    if held>0 then
        local _,rows=Storage.PackSurplus(h,RAW)
        for _,row in ipairs(rows) do
            if row.id==RAW and row.n>row.keep and useful(h,row.item) then
                r.stack=P.StackLimit(row.item)
                r.carried=r.carried+row.n-row.keep
                if row.n>=r.stack then r.fullStack=true end
                if not r.row then
                    local dest,n=Storage.Destination(h,row.item,row.n-row.keep,"salt")
                    if dest then r.row,r.dest,r.deposit=row,dest,n end
                end
            end
        end
    end
    r.outside=math.max(0,outside-h:reserved(RAW))
    local state=TheWorld.components and TheWorld.components.wicker_survivor
    local job=state and state.stonePantry
    if job and (job.x~=home.x or job.z~=home.z) then state.stonePantry=nil;job=nil end
    local want=math.max(0,math.min(r.room,target-r.usable)-r.carried-r.outside)
    if job and job.active and job.target~=target then
        -- Saved batches from earlier versions did not store their target.
        -- Preserve their real yield and set the remaining budget from present stock.
        job.target=target
        job.allowance=job.produced+want+2
        job.maxShells=job.opened+math.ceil(2*(want+2)/TUNING.ROCK_FRUIT_LOOT.RIPE_CHANCE)
    end
    if job and job.active and (r.usable>=target or job.produced>=job.allowance or job.opened>=job.maxShells) then
        job.active=false;job.retry=clock()+(TUNING.SEG_TIME or 30)
        print(string.format("[Wickerbot] STONE_BATCH closed shells=%d flesh=%d rocks=%d sprouts=%d salted=%d",job.opened,job.produced,job.rocks,job.sprouts,r.usable))
    end
    local ongoing=job and job.active
    r.active=ongoing or false
    r.collect=ongoing or (not job or not job.retry or clock()>=job.retry) and r.usable<=math.floor(target/2)
    if ongoing then r.missing=math.min(want,job.allowance-job.produced)
    elseif r.collect then r.missing=want end
    return r
end
function P.Start(h,home,info)
    local owner=TheWorld.components.wicker_survivor
    if not owner or info.missing<=0 then return end
    local job=owner.stonePantry
    if job and job.active then return job end
    local n=info.missing+2 -- the normal pack policy can retain two emergency servings.
    job={active=true,target=info.target,x=home.x,z=home.z,allowance=n,opened=0,produced=0,rocks=0,sprouts=0,
        maxShells=math.ceil(2*n/TUNING.ROCK_FRUIT_LOOT.RIPE_CHANCE)}
    owner.stonePantry=job
    return job
end
P.Useful=useful
return P
