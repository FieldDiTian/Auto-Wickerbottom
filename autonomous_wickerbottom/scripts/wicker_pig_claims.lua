local V={}
local function owner() return TheWorld.components.wicker_survivor end
local function size(item) return item.components.stackable and item.components.stackable:StackSize() or 1 end

function V.Trip()
    local o=TheWorld and TheWorld.components and TheWorld.components.wicker_survivor
    local b=o and o.pigVillage
    return b and b.trip
end
-- Called by the custody tracker on native leader changes. A different
-- player's recruitment, including one before this outing, stays protected.
function V.OwnRecruit(pig,leader)
    local t=V.Trip()
    return t~=nil and t.pig==pig and t.selectedWild==true and leader==owner().actor
        and pig._wickerPigCustody~="protected"
end
function V.Killed(pig,id)
    local t=V.Trip()
    if t and t.pig==pig and t.ownedWere and id then
        t.huntKilled=id
        local r=owner().huntResult
        if r and r.id==id then t.huntLoot=r.produced end
    end
end
-- Ordinary storage may take over between two unloads. Only count a
-- verified home transfer, capped by this trip's checked-in cargo.
function V.Stored(h,id,moved)
    local t=V.Trip()
    local due=t and t.arrived and t.unload and t.unload[id]
    if not due or due<=0 or moved<=0 or owner().actor~=h.actor then return end
    local n=math.min(moved,due)
    t.unload[id]=due>n and due-n or nil
    t.stored=t.stored or {}
    t.stored[id]=(t.stored[id] or 0)+n
    local book=owner().pigVillage
    if t.parked and book.last then book.last.stored=t.stored end
end

local function credit(kind)
    if type(kind)~="string" then return end
    local id,n=kind:match("^werepig_loot/(%d+)/(%d+)$")
    return tonumber(id),tonumber(n)
end
local function label(id,n) return "werepig_loot/"..id.."/"..n end

local function lootUnits(t,item)
    local mark=t.huntKilled and owner().fauna and owner().fauna[item]
    local id,n=credit(mark)
    if id and id==t.huntKilled then return n end
end
function V.IsFieldStock(item)
    local t=V.Trip()
    return t and (t.bait[item] or t.poop[item] or lootUnits(t,item)) and not item.components.inventoryitem.owner or false
end
function V.Protected(pig)
    local c=pig.components
    local home=c.homeseeker and c.homeseeker.home
    local f=c.follower
    return pig._wickerPigCustody=="protected" or f and (f:GetLeader() or f.cached_player_leader_userid)
        or home and home._wickerPigHut~="wild" or pig.franken or pig:HasAnyTag("guard","shadowthrall_parasite_hosted")
end

function V.Mark(t,kind,item,n)
    t[kind][item]=n
    if not item.ListenForEvent or item._wickerVillageClaim then return end
    item._wickerVillageClaim=true
    item:ListenForEvent("onputininventory",function(v)
        local trip=V.Trip()
        if trip then trip.bait[v],trip.poop[v]=nil,nil end
    end)
end
-- Observe only actual native changes involving our already marked ground
-- stacks. Never claim a teammate's stack if auto-stacking mixes ownership.
function V.WatchStackable(class)
    if class._wickerVillageStacks then return end
    class._wickerVillageStacks=true
    local put=class.Put
    class.Put=function(self,donor,...)
        local t=V.Trip()
        local receiver=self.inst
        local kind=receiver.prefab=="poop" and "poop" or "bait"
        local ledger=t and t[kind]
        if not ledger or not ledger[receiver] and not ledger[donor] then return put(self,donor,...) end
        local old,amount=self:StackSize(),size(donor)
        local ours,source=ledger[receiver]==old,ledger[donor]==amount
        local function reconcile(...)
            local moved=self:StackSize()-old
            if moved>0 then
                ledger[receiver]=ours and source and old+moved or nil
                ledger[donor]=source and donor:IsValid() and amount>moved and amount-moved or nil
            end
            return ...
        end
        return reconcile(put(self,donor,...))
    end
end
function V.RestoreField(trip,entities)
    for _,kind in ipairs({"bait","poop"}) do
        local saved=trip[kind]
        trip[kind]={}
        for _,entry in ipairs(saved or {}) do
            local rec=entities[entry[1]]
            local v=rec and rec.entity
            if v and v:IsValid() and v.components.inventoryitem and not v.components.inventoryitem.owner
                and size(v)==entry[2] then V.Mark(trip,kind,v,entry[2]) end
        end
    end
end

-- An automatic stack merge is attributable only if both operands belong to
-- the same confirmed kill. A mixed pile stays where it is.
function V.RestoreClaim(state,item,kind)
    local id,n=credit(kind)
    local rows=state.fauna
    if not id or item.components.inventoryitem.owner or size(item)~=n then rows[item]=nil;return end
    local st=item.components.stackable
    if st and not st._wickerHuntReceiver then
        st._wickerHuntReceiver=true
        local put=st.Put
        st.Put=function(self,donor,...)
            local source,from=credit(rows[donor])
            local dest,before=credit(rows[item])
            local old=self:StackSize()
            local known=dest and dest==source and old==before and donor:IsValid() and size(donor)==from
            local function settle(...)
                if item:IsValid() and self:StackSize()>old then
                    local left=donor:IsValid() and size(donor) or 0
                    rows[item]=known and from-left==self:StackSize()-old and label(dest,self:StackSize()) or nil
                    if source and donor:IsValid() then rows[donor]=label(source,left) end
                end
                return ...
            end
            return settle(put(self,donor,...))
        end
    end
    item:ListenForEvent("onputininventory",function() rows[item]=nil end)
end
V.LootUnits,V.Credit,V.Label=lootUnits,credit,label
return V
