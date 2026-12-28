-- Her own ledger of the tools and gear she actually uses.
--
-- Each completed native step marks the item it used (the object in the
-- action, or the hand tool doing the work) as in use. One mark per chore
-- run adds to a score that halves every two game days. An item marked in the
-- last IN_USE_SECONDS belongs to the job at hand; one whose score reaches
-- REGULAR is a regular and stays in her pack. Every other tool or piece of
-- gear goes back home when she tidies, instead of riding along because she
-- once picked it up.
local Use={}
Use.IN_USE_SECONDS=90
Use.REGULAR=2.5
Use.HALF_LIFE_DAYS=2

local WORK={CHOP=true,MINE=true,DIG=true,HAMMER=true,TILL=true,NET=true,ROW=true,FISH=true,OCEAN_FISHING_CAST=true,
    ATTACK=true,TERRAFORM=true,SHAVE=true,BRUSH=true,POUR_WATER=true,POUR_WATER_GROUNDTILE=true}

local function day() return TUNING.TOTAL_DAY_TIME or 480 end

local function ledger(h)
    h.itemUse=h.itemUse or {}
    return h.itemUse
end

local function score(row,now)
    if not row then return 0 end
    return row.score*0.5^(math.max(0,now-row.at)/(day()*Use.HALF_LIFE_DAYS))
end

function Use.Mark(h,item,run)
    if not item or not item.prefab then return end
    local now=GetTime()
    local book=ledger(h)
    local row=book[item.prefab]
    if not row then row={score=0,at=now,last=now} book[item.prefab]=row end
    if row.run~=run or run==nil then
        row.score=score(row,now)+1
        row.at=now
        row.run=run
    end
    row.last=now
end

-- Called when a native step she submitted completes.
function Use.Note(h,action,run)
    if not h or not action or not action.action then return end
    local actor=h.actor
    local item=action.invobject
    local owner=item and item.components and item.components.inventoryitem
    owner=owner and owner:GetGrandOwner()
    local id=action.action.id
    if item and owner==actor and id~="EQUIP" and id~="UNEQUIP" and id~="DROP" and id~="STORE" and id~="GIVE" then
        Use.Mark(h,item,run)
    end
    if WORK[id] then
        local inv=actor.components.inventory
        local hand=inv and inv:GetEquippedItem(EQUIPSLOTS.HANDS)
        if hand and hand~=item then Use.Mark(h,hand,run) end
    end
end

function Use.InUse(h,prefab)
    local row=h.itemUse and h.itemUse[prefab]
    return row~=nil and GetTime()-row.last<=Use.IN_USE_SECONDS
end

function Use.Regular(h,prefab)
    local row=h.itemUse and h.itemUse[prefab]
    return score(row,GetTime())>=Use.REGULAR
end

-- Keep one of this tool or piece of gear in her pack?
function Use.Keep(h,item)
    local c=item.components
    -- Away from home there is no chest to fall back on; nor at a new home
    -- before its first chest (wicker_settle): a tool dropped on the ground
    -- there was crafted again and again (fresh trial 2026-12-17).
    if not h.materialHome or #(h.stores or {})==0 then return true end
    if Use.InUse(h,item.prefab) or Use.Regular(h,item.prefab) then return true end
    if h.reserved and h:reserved(item.prefab)>0 then return true end
    -- Something to defend herself with, and armor against everything.
    if item.prefab=="yellowstaff" and c.finiteuses and c.finiteuses:GetUses()>0 then
        return require("wicker_raid_response").Packing(h)
    end
    if c.weapon and not c.tool then return true end
    if c.armor and not c.armor.tags and not c.fueled then return true end
    return false
end

return Use
