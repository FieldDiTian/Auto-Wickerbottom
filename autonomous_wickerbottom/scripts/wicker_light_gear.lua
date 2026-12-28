-- Light gear, recognised by what it does rather than by a list of names.
--
-- Stock light gear works one way: equipping it attaches a light entity to
-- the wearer (the torch's fire, the lantern's and miner hat's light, the
-- Celestial Crown's glow) or grants night vision. A few stock items seed
-- the catalogue so she can choose them before ever wearing one; anything
-- else (a modded lamp) joins the first time she wears it and it shines.
-- Weapons and tools that happen to glow are not light gear: taking them
-- off to save light would disarm her.
local Gear={}

local seed={torch=true,lighter=true,lantern=true,minerhat=true,molehat=true,alterguardianhat=true}
local learned={}

function Gear.IsPrefab(prefab)
    return prefab~=nil and (seed[prefab] or learned[prefab]) or false
end

function Gear.Is(item)
    return item~=nil and Gear.IsPrefab(item.prefab)
end

local function fuel(item)
    return item and item.components and item.components.fueled
end

-- The crown's light is removed by the native sanity-delta callback.
-- Check the prospective wearer even while it is still in a chest.
function Gear.Working(item,actor)
    if not Gear.Is(item) then return false end
    if item.prefab=="alterguardianhat" then
        local ii=item.components.inventoryitem
        actor=actor or ii and ii.GetGrandOwner and ii:GetGrandOwner()
        local sanity=actor and actor.components and actor.components.sanity
        if sanity then
            local threshold=TUNING.SANITY_BECOME_ENLIGHTENED_THRESH
            return sanity:GetPercent()>threshold and sanity:GetPercentWithPenalty()>threshold
        end
    end
    local f=fuel(item)
    return not f or not f:IsEmpty()
end

-- Seconds of light left at the current burn rate; gear without fuel lasts.
function Gear.Seconds(item,actor)
    if not Gear.Working(item,actor) then return 0 end
    local f=fuel(item)
    if not f then return math.huge end
    local rate=f.rate*(f.rate_modifiers and f.rate_modifiers:Get() or 1)
    return f.currentfuel/math.max(.01,rate)
end

-- Fuel can be added back (lantern, miner hat); a torch only burns down.
function Gear.Refillable(item)
    local f=fuel(item)
    return Gear.Is(item) and f~=nil and f.accepting==true
end

-- Which worn light goes away first when none is needed: gear that only
-- burns down, then refillable gear, then gear that costs nothing to wear.
function Gear.PackRank(item)
    if not Gear.Is(item) then return nil end
    local f=fuel(item)
    if not f then return 3 end
    return Gear.Refillable(item) and 2 or 1
end

-- A useful rechargeable or permanent light wins over a fresh torch.
function Gear.Prefer(v,old)
    local a,b=Gear.Seconds(v),Gear.Seconds(old)
    if a<=0 then return false end
    if b<=0 then return true end
    local ar,br=Gear.PackRank(v),Gear.PackRank(old)
    if (a>=6)~=(b>=6) then return a>=6 end
    return ar>br or ar==br and a>b
end

local function tagged(item,tag) return item.HasTag~=nil and item:HasTag(tag) end
local function equipped(eq)
    if eq.IsEquipped then return eq:IsEquipped() end
    return eq.isequipped~=false
end

-- Gear that lets her see in the dark instead of lighting the ground.
function Gear.NightVision(item) return item~=nil and tagged(item,"nightvision") end

-- Switched on by its own controls: a lantern's switch, a torch's flame.
-- Other gear (a hat, the Celestial Crown) works whenever it is worn.
function Gear.On(item)
    if not Gear.Working(item) then return false end
    local c=item.components
    if c.machine then return c.machine:IsOn() end
    if c.burnable and c.burnable.IsBurning then return c.burnable:IsBurning() end
    return true
end

local function shines(actor,fx)
    return fx and fx.IsValid and fx:IsValid() and fx.entity and fx.entity:GetParent()==actor
        and not fx:IsAsleep() and fx.Light and fx.Light:IsEnabled() and fx.Light:GetRadius()>0
end

-- This worn item is lighting her up (or letting her see) right now.
function Gear.Shining(actor,item)
    local c=item and item.components
    local eq=c and c.equippable
    if not eq or not equipped(eq) then return false end
    local f=c.fueled
    if f and f:IsEmpty() then return false end
    if Gear.NightVision(item) then
        local vision=actor.components.playervision
        return vision~=nil and vision:HasNightVision()
    end
    if shines(actor,item._light) or shines(actor,item) then return true end
    for _,fx in ipairs(item.fires or {}) do
        if fx:IsValid() and (shines(actor,fx._light) or shines(actor,fx)) then return true end
    end
    return false
end

-- Night vision she would lose by taking off her own gear.
function Gear.OwnNightVision(actor)
    for _,v in pairs(actor.components.inventory.equipslots or {}) do
        if Gear.NightVision(v) and Gear.Shining(actor,v) then return true end
    end
    return false
end

-- Record gear that shone when she wore it. Weapons and tools stay out.
function Gear.Learn(actor,item)
    local c=item and item.components
    if not c or Gear.Is(item) or c.weapon or c.tool then return false end
    if Gear.Shining(actor,item) then
        learned[item.prefab]=true
        return true
    end
    return false
end

function Gear.Watch(actor)
    if actor._wickerLightGearWatch then return end
    actor._wickerLightGearWatch=true
    actor:ListenForEvent("equip",function(_,data)
        local item=data and data.item
        -- Stock gear attaches its light in onequip or on the next frame.
        if item then actor:DoTaskInTime(2*FRAMES,function() Gear.Learn(actor,item) end) end
    end)
end

-- Test hook: forget what was learned.
function Gear.Reset() learned={} end

return Gear
