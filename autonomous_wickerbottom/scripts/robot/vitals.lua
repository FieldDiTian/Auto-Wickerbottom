-- Proprioception: the resident's own state, read from native components.
--
-- Read() is called once per brain tick and costs a handful of component reads.
-- Rates are smoothed derivatives of successive samples. The gear ledger walks
-- the inventory only when an inventory or equipment event marks it dirty.
-- Naughtiness is private to the native kramped component. Its debug line is
-- parsed at most every 30 seconds.
local Vitals={}

local RATE_SMOOTHING=.35
local NAUGHTY_PERIOD=30
local GEAR_PERIOD=20

local function clamp(v,lo,hi) return v<lo and lo or v>hi and hi or v end

local function rate(prev,value,dt,key)
    local old=prev and prev[key]
    if not old or not dt or dt<=0 then return old and old.rate or 0 end
    local raw=(value-old.value)/dt
    -- A meal, a heal or a ritual is a step change, not a trend. Keep the
    -- previous slope so time-to-critical reflects the underlying drain.
    if math.abs(raw)*dt>math.max(8,.15*(old.max or 100)) then return old.rate or 0 end
    return (old.rate or 0)+RATE_SMOOTHING*(raw-(old.rate or 0))
end

local function meter(prev,dt,key,value,max)
    max=math.max(max or 1,1e-3)
    return {value=value,max=max,pct=clamp(value/max,0,1),rate=rate(prev,value,dt,key)}
end

-- Seconds until value reaches floor at the current rate, or math.huge.
function Vitals.TimeTo(m,floor)
    if not m or not m.rate or m.rate>=-1e-4 then return math.huge end
    return math.max(0,(m.value-floor)/-m.rate)
end
function Vitals.TimeToRise(m,ceiling)
    if not m or not m.rate or m.rate<=1e-4 then return math.huge end
    return math.max(0,(ceiling-m.value)/m.rate)
end

local function itemPercent(item)
    local c=item.components
    if c.finiteuses then return c.finiteuses:GetPercent() end
    if c.armor then return c.armor:GetPercent() end
    if c.fueled then return c.fueled:GetPercent() end
    if c.perishable then return c.perishable:GetPercent() end
end

local function insulation(item)
    local ins=item.components.insulator
    if not ins then return 0,nil end
    local value,kind=ins:GetInsulation()
    return value or 0,kind
end

-- One row per item that changes a survival variable. Durability is a fraction.
local function gearRow(item,where)
    local c=item.components
    local row={item=item,prefab=item.prefab,where=where,durability=itemPercent(item)}
    local relevant=false
    if c.weapon then row.damage=type(c.weapon.damage)=="number" and c.weapon.damage or 0; relevant=true end
    if c.armor then row.absorb=c.armor.absorb_percent; relevant=true end
    local value,kind=insulation(item)
    if value>0 then
        if kind==SEASONS.SUMMER then row.summer=value else row.winter=value end
        relevant=true
    end
    if c.waterproofer then row.waterproof=c.waterproofer.effectiveness or 0; relevant=true end
    local eq=c.equippable
    if eq then
        row.slot=eq.equipslot
        if eq.walkspeedmult and eq.walkspeedmult~=1 then row.speed=eq.walkspeedmult; relevant=true end
        if eq.dapperness and eq.dapperness~=0 then row.dapper=eq.dapperness; relevant=true end
        if c.tool or c.lighter or item:HasTag("light") or c.fueled then relevant=true end
    end
    if c.heater then row.heater=true; relevant=true end
    if c.temperature and item.prefab=="heatrock" then row.stoneTemp=c.temperature:GetCurrent(); relevant=true end
    return relevant and row or nil
end

-- Equipped items, the main inventory and an equipped backpack.
function Vitals.Gear(actor)
    local inv=actor.components.inventory
    local rows={}
    for _,item in pairs(inv.equipslots) do
        local r=gearRow(item,"equipped")
        if r then rows[#rows+1]=r end
    end
    local equipped={}
    for _,item in pairs(inv.equipslots) do equipped[item]=true end
    inv:ForEachItem(function(item)
        if item and item:IsValid() and not equipped[item] then
            local owner=item.components.inventoryitem and item.components.inventoryitem.owner
            local r=gearRow(item,owner==actor and "pack" or "backpack")
            if r then rows[#rows+1]=r end
        end
    end)
    return rows
end

local function watchGear(actor,state)
    if state.watching or not actor.ListenForEvent then return end
    state.watching=true
    local function dirty() state.gearDirty=true end
    for _,event in ipairs({"equip","unequip","itemget","itemlose","dropitem","percentusedchange"}) do
        actor:ListenForEvent(event,dirty)
    end
end

local function naughtiness(actor,state,now)
    if state.naughtyAt and now-state.naughtyAt<NAUGHTY_PERIOD then return state.naughty end
    state.naughtyAt=now
    local kramped=TheWorld and TheWorld.components and TheWorld.components.kramped
    if not kramped or not kramped.GetDebugString then return nil end
    local ok,text=pcall(kramped.GetDebugString,kramped)
    if not ok or type(text)~="string" then return state.naughty end
    local me=tostring(actor)
    for line in text:gmatch("[^\n]+") do
        if line:find(me,1,true) then
            local actions,threshold=line:match("Actions: (%d+) / (%d+)")
            state.naughty={actions=tonumber(actions or line:match("Actions: (%d+)")) or 0,threshold=tonumber(threshold)}
            return state.naughty
        end
    end
    state.naughty={actions=0}
    return state.naughty
end

local function weaponDamage(actor)
    local inv,combat=actor.components.inventory,actor.components.combat
    local hand=inv:GetEquippedItem(EQUIPSLOTS.HANDS)
    local base=hand and hand.components.weapon and hand.components.weapon.damage
    if type(base)~="number" then base=combat.defaultdamage or 0 end
    local mult=(combat.damagemultiplier or 1)*(combat.externaldamagemultipliers and combat.externaldamagemultipliers:Get() or 1)
    return base*mult,hand
end

-- Returns a table that is cheap to keep and compare. The caller owns `state`
-- (one per actor) so rates and caches survive between ticks.
-- Call obj:name(...) when the component and method exist, else `default`.
-- The resident is a stock player, but offline regressions use partial mocks.
local function call(obj,name,default,...)
    local fn=obj and obj[name]
    if type(fn)~="function" then return default end
    local value=fn(obj,...)
    if value==nil then return default end
    return value
end

local function clock() return GetTime and GetTime() or 0 end

function Vitals.Read(actor,state)
    local now=clock()
    local prev=state.last
    local dt=prev and now-prev.t or nil
    local c=actor.components or {}
    local v={t=now}
    v.ghost=call(actor,"HasTag",false,"playerghost")
    local h=c.health
    v.health=meter(prev,dt,"health",h and h.currenthealth or 100,call(h,"GetMaxWithPenalty",h and h.maxhealth or 100))
    v.health.penalty=call(h,"GetPenaltyPercent",0)
    v.hunger=meter(prev,dt,"hunger",c.hunger and c.hunger.current or 100,c.hunger and c.hunger.max or 100)
    v.sanity=meter(prev,dt,"sanity",c.sanity and c.sanity.current or 100,c.sanity and c.sanity.max or 100)
    v.sanity.lunacy=call(c.sanity,"IsLunacyMode",false)
    local m=c.moisture
    v.wetness=meter(prev,dt,"wetness",call(m,"GetMoisture",0),call(m,"GetMaxMoisture",100))
    v.wetness.waterproof=call(m,"GetWaterproofness",0)
    v.wetness.wet=call(m,"IsWet",false)
    local t=c.temperature
    v.temperature=meter(prev,dt,"temperature",call(t,"GetCurrent",30),call(t,"GetMax",90))
    v.temperature.freeze=0
    v.temperature.overheat=t and t.overheattemp or 70
    v.temperature.freezing=call(t,"IsFreezing",false)
    v.temperature.overheating=call(t,"IsOverheating",false)
    if t and type(t.GetInsulation)=="function" then v.temperature.winterInsulation,v.temperature.summerInsulation=t:GetInsulation() end
    local world=TheWorld and TheWorld.state or {}
    v.ambient=GetLocalTemperature and actor.Transform and GetLocalTemperature(actor) or world.temperature
    local loco=c.locomotor
    local run=call(loco,"GetRunSpeed",6)
    v.speed={run=run,mult=run/math.max(.1,loco and loco.runspeed or 6)}
    if c.combat and c.inventory and c.inventory.GetEquippedItem then v.damage,v.weapon=weaponDamage(actor) else v.damage=0 end
    v.naughty=naughtiness(actor,state,now)
    v.light=call(actor.LightWatcher,"GetLightValue",1)
    v.inDark=actor.LightWatcher~=nil and not call(actor.LightWatcher,"IsInLight",true)
    v.phase,v.season,v.raining=world.phase,world.season,world.israining
    v.mounted=call(c.rider,"IsRiding",false)
    if c.inventory and c.inventory.equipslots and c.inventory.ForEachItem then
        watchGear(actor,state)
        if state.gearDirty~=false or not state.gearAt or now-state.gearAt>GEAR_PERIOD then
            state.gear,state.gearAt,state.gearDirty=Vitals.Gear(actor),now,false
        end
    end
    v.gear=state.gear or {}
    state.last=v
    return v
end

-- Durability-weighted summary used by the controller and the Guide status.
function Vitals.GearSummary(gear)
    local s={worn={},spare={},lowest=nil}
    for _,r in ipairs(gear or {}) do
        local bucket=r.where=="equipped" and s.worn or s.spare
        bucket[#bucket+1]=r
        if r.where=="equipped" and r.durability and (not s.lowest or r.durability<s.lowest.durability) then s.lowest=r end
    end
    return s
end

function Vitals.Describe(v)
    if not v then return "" end
    local function pct(m) return math.floor(m.pct*100+.5) end
    return string.format("HP %d%% · 饱 %d%% · 智 %d%% · %.0f°C · 湿 %d%%",
        pct(v.health),pct(v.hunger),pct(v.sanity),v.temperature.value,pct(v.wetness))
end

return Vitals
