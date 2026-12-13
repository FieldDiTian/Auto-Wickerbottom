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
local function lootUnits(t,item)
    local mark=t.huntKilled and owner().fauna and owner().fauna[item]
    if type(mark)=="string" then
        local id,n=mark:match("^werepig_loot/(%d+)/(%d+)$")
        if tonumber(id)==t.huntKilled then return tonumber(n) end
    end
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

local function credit(kind)
    if type(kind)~="string" then return end
    local id,n=kind:match("^werepig_loot/(%d+)/(%d+)$")
    return tonumber(id),tonumber(n)
end
local function label(id,n) return "werepig_loot/"..id.."/"..n end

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
