-- Dress for the season from what the home already holds, before any trip
-- needs it. The handbook's winter checklist is a warm garment and a heated
-- thermal stone; its spring checklist is waterproof cover. Climate and Rain
-- still react to a projected exposure; this task keeps her ready ahead of it.
-- Sources, cheapest first: her own pack, loose gear inside the home radius,
-- then home containers (a Scaled Furnace keeps its stones warm). She crafts
-- only when the home has none.
local Dark=require("wicker_dark")
local Knowledge=require("wicker_knowledge")
local Spare=require("wicker_spare_gear")
local Storage=require("wicker_inventory")
local Season={}

local covers={eyebrellahat=4,umbrella=3,raincoat=2,grass_umbrella=1}
local warmRecipes={"winterhat","earmuffshat"}
-- A flower parasol sheds half the rain and wilts in two days (user, 2026-12-26).
local coverRecipes={"eyebrellahat","umbrella"}

function Season.Phase()
    local s=TheWorld.state
    if TheWorld:HasTag("cave") then return false,false end
    local left=s.remainingdaysinseason or math.huge
    -- Get ready a day before the season turns.
    return require("wicker_cold_season")() or s.isautumn and left<=1, s.isspring or s.iswinter and left<=2
end

local function warmth(item)
    local ins=item and item.components.insulator
    return ins and ins:IsType(SEASONS.WINTER) and ins:GetInsulation() or 0
end

local function lasting(item)
    local c=item.components
    if require("wicker_worn_out").Is(item) then return false end
    if c.fueled and c.fueled:GetPercent()<.1 then return false end
    if c.perishable and c.perishable:GetPercent()<.1 then return false end
    if c.armor and c.armor:GetPercent()<.1 then return false end
    return true
end

local function wearable(h,item,slot)
    local c=item and item:IsValid() and item.components
    if not c then return false end
    local eq,ii=c.equippable,c.inventoryitem
    local user=c.linkeditem and c.linkeditem:GetOwnerUserID()
    return eq and ii and eq.equipslot==slot and not eq:IsRestricted(h.actor) and not ii.islockedinslot
        and not c.curseditem and (not user or user==h.actor.userid) and lasting(item)
end

local function warmStone(item)
    local c=item and item.components
    return item and item.prefab=="heatrock" and c.temperature and c.inventoryitem and not c.inventoryitem.islockedinslot
        and not require("wicker_worn_out").Is(item)
end

local function free(h,s)
    -- A lean winter kept her half hungry for good, and the thermal stone lay in
    -- its chest while she froze beside it twice (E05). Only hunger that cannot
    -- wait, or a wound, goes before warm clothes.
    local need=s and s.need
    if need=="hunger" and require("wicker_cold_season")() and h.actor.components.hunger
        and h.actor.components.hunger:GetPercent()>=.12 then need=nil end
    if not s or need or s.danger or s.retreat or s.raid or s.hounds or s.thermalDeadline or s.holdShelter
        or s.holdNightLight or s.treatment or h.openGate then return false end
    if not s.home or (s.homeDistance or math.huge)>Storage.RADIUS then return false end
    local actor=h.actor
    local c=actor.components
    if actor:HasTag("playerghost") or c.rider and c.rider:IsRiding() or c.inventory:IsHeavyLifting()
        or c.inventory:GetActiveItem() or Dark.Unsafe(actor) or c.combat and c.combat.target then return false end
    local hounds=TheWorld.components.hounded
    return not (hounds and (hounds:GetWarning() or hounds:GetAttacking()))
end

-- Every candidate the home offers: carried, loose inside the home radius,
-- or in a home container (including a furnace or other container at home).
local function each(h,home,want,visit)
    local actor=h.actor
    h:eachStock(function(item,held)
        if want(item) and h:available(item) then
            if held then visit(item,"equip",nil)
            else
                local box=item.components.inventoryitem.owner
                if box and box.components.container and h:available(box) and Dark.WorkAccess(actor,box) then
                    visit(item,"fetch",box)
                end
            end
        end
    end)
    for _,v in ipairs(TheSim:FindEntities(home.x,0,home.z,Storage.RADIUS,nil,{"INLIMBO","NOCLICK","FX","burnt"})) do
        local ii=v.components.inventoryitem
        if ii and not ii.owner then
            if want(v) and Spare.Unclaimed(h,v) and Spare.Ground(h,v,2*Storage.RADIUS) then visit(v,"pickup",nil) end
        elseif v.components.container and not v.components.container.readonlycontainer and v.components.container.canbeopened~=false
            and not v.components.container:IsOpenedByOthers(actor) and not v.components.inventoryitem
            and h:available(v) and Dark.WorkAccess(actor,v) then
            local isStore=false
            for _,s in ipairs(h.stores or {}) do if s==v then isStore=true break end end
            if not isStore then
                for i=1,v.components.container:GetNumSlots() do
                    local item=v.components.container:GetItemInSlot(i)
                    if item and want(item) and h:available(item) then visit(item,"take",v) end
                end
            end
        end
    end
end

local function choose(h,home,want,value)
    local choices={}
    local best,score
    local cost={equip=0,pickup=1,fetch=2,take=2}
    each(h,home,want,function(item,kind,box)
        if h:reserved(item.prefab)>0 and kind~="equip" then
            local n=h:counts()[item.prefab] or 0
            if n<=h:reserved(item.prefab) then return end
        end
        local v=value(item)-cost[kind]*.01
        if v>0 then choices[#choices+1]={kind=kind,item=item,box=box,value=v} end
        if v>0 and (not score or v>score or v==score and item.GUID<best.item.GUID) then
            best,score={kind=kind,item=item,box=box},v
        end
    end)
    if best then best.choices=choices end
    return best
end

local function plan(kind,goal,item,box,reason,choices)
    local target=box or kind=="pickup" and item or nil
    return {kind=kind,goal=goal,item=item,box=box,entity=target,choices=choices,eta=kind=="equip" and 1 or 4,reason=reason}
end

local function equippedCover(inv)
    for _,item in pairs(inv.equipslots) do if covers[item.prefab] then return item end end
end

local function carriedCover(h)
    local inv=h.actor.components.inventory
    return equippedCover(inv) or inv:FindItem(function(v) return covers[v.prefab] and lasting(v) end)
end

local function craftable(h,names,makesRoom)
    for _,name in ipairs(names) do
        if (makesRoom or h:canReceive(name)) and Knowledge.Plan(h,name,false) then return name end
    end
end

-- Sandstorms and moon storms: goggles (desert goggles, astroggles, a
-- brightshade helmet, a pumpkin lantern hat: anything tagged "goggles")
-- let her see and walk at full speed. Whatever she wears on the head comes
-- off for them, except a light she needs in the dark.
-- Both pairs in the house were worn to seconds, no potato for a new one, and
-- husks and brilliance enough for the helmet, which does not wear out in a
-- storm, lay beside the forge (E05).
local stormRecipes={"deserthat","lunarplanthat","moonstorm_goggleshat"}

function Season.StormCraft(h) return craftable(h,stormRecipes,true) end

function Season.InStorm(actor)
    local w=actor.components.stormwatcher
    return w and w.stormlevel and w.stormlevel>0 and w.currentstorm~=STORM_TYPES.NONE or false
end

-- A moon storm is up somewhere in this world.
function Season.StormAbout()
    local storms=TheWorld.net and TheWorld.net.components and TheWorld.net.components.moonstorms
    return storms~=nil and storms.GetMoonstormNodes~=nil and next(storms:GetMoonstormNodes())~=nil
end

local function goggles(item) return item and item:HasTag("goggles") end

-- Her only goggles wore out at dusk under a moon storm. At two fifths of her
-- speed she met a Deerclops: 16 blows taken for 5 given, dead that night with
-- a helmet's worth of husks and brilliance in the chests (SV1). A pair lasts
-- a day; the next one is at hand before it is half gone.
local FRESH=.5
local function life(item)
    local left=1
    for _,name in ipairs({"fueled","perishable","armor"}) do
        local c=item.components[name]
        if c and c.GetPercent then left=math.min(left,c:GetPercent()) end
    end
    return left
end

local function stormGear(h,s)
    local actor=h.actor
    -- A little hungry, she left her goggles at home and went about the storm
    -- at two fifths of her speed. A giant met her like that (E05).
    local need=s and s.need
    if need=="hunger" and actor.components.hunger and actor.components.hunger:GetPercent()>=.12 then need=nil end
    if not Season.InStorm(actor) or not s or need or s.danger or actor:HasTag("playerghost") then return end
    local c=actor.components
    if c.rider and c.rider:IsRiding() or c.inventory:GetActiveItem() then return end
    local inv=c.inventory
    local head=inv:GetEquippedItem(EQUIPSLOTS.HEAD)
    local worn=goggles(head) and lasting(head)
    if worn and life(head)>=FRESH then return end
    if not worn and head and (head.components.equippable.preventunequipping or Dark.NeedsEquippedLight(actor,head,nil)
        or require("wicker_rain").OwnsHead(actor,head)) then return end
    local function next(v) return v~=head and goggles(v) and wearable(h,v,EQUIPSLOTS.HEAD) and (not worn or life(v)>=FRESH) end
    local carried=inv:FindItem(next)
    if carried and worn then return end
    if carried then return {kind="equip",goal="storm",item=carried,eta=1,storm=true,reason="wear goggles in the storm"} end
    if s.home and (s.homeDistance or math.huge)<=Storage.RADIUS then
        local c2=choose(h,s.home,next,function() return 1 end)
        if c2 then return plan(c2.kind,"storm",c2.item,c2.box,"fetch goggles for the storm",c2.choices) end
        local name=craftable(h,stormRecipes,true)
        if name then return {kind="craft",goal="storm",name=name,eta=4,storm=true,reason="make goggles for the storm"} end
    end
end

-- Goggles for a storm: checked on every pass, a storm can start any time.
function Season.Storm(h,s)
    return stormGear(h,s)
end

function Season.Observe(h,s)
    return stormGear(h,s) or Season.Seasonal(h,s)
end

-- Winter clothes and spring rain cover. The brain refreshes this with the
-- other costly observers (every 10 seconds); it searches her pack, the home
-- chests and the ground for the best garment.
function Season.Seasonal(h,s)
    local winter,spring=Season.Phase()
    -- Strategy S2: the thermal stone is made ahead of winter, once the
    -- agenda's stock targets have brought in its stone and flint.
    if not winter and require("wicker_strategy").WantsCraft(h,"heatrock") and free(h,s)
        and (h:counts().heatrock or 0)==0 then
        local name=craftable(h,{"heatrock"})
        if name then return {kind="craft",goal="stone",name=name,eta=6,reason="make a thermal stone before winter"} end
    end
    if not winter and not spring or not free(h,s) then return end
    local actor,home=h.actor,s.home
    local inv=actor.components.inventory
    local t=actor.components.temperature
    if winter and t and t.overheattemp and t:GetCurrent()<t.overheattemp-10 then
        -- A warm hat, unless the head is lighting the way.
        local head=inv:GetEquippedItem(EQUIPSLOTS.HEAD)
        -- Goggles stay on while the storm lasts.
        if not (head and goggles(head) and Season.InStorm(actor))
            and not (head and Dark.NeedsEquippedLight(actor,head,nil)) and not (head and head.components.equippable.preventunequipping) then
            local worn=warmth(head)
            -- Her mind whole, a plain hat as warm spares the calming one.
            local Sanity=require("wicker_sanity")
            if worn>0 and Sanity.Rested(h,head) then worn=worn-1 end
            local c=choose(h,home,function(v) return wearable(h,v,EQUIPSLOTS.HEAD) and warmth(v)>worn and v~=head
                and not (worn<warmth(head) and Sanity.Rested(h,v)) end,warmth)
            if c then return plan(c.kind,"head",c.item,c.box,"wear a warm hat for winter",c.choices) end
        end
        -- A warm vest only on a free body slot: the backpack keeps its place.
        -- One large garment's worth is enough; more overheats her by the furnace.
        local worn=warmth(inv:GetEquippedItem(EQUIPSLOTS.HEAD))
        if not inv:GetEquippedItem(EQUIPSLOTS.BODY) and worn<(TUNING.INSULATION_LARGE or 240) then
            local c=choose(h,home,function(v) return wearable(h,v,EQUIPSLOTS.BODY) and warmth(v)>0 end,warmth)
            if c then return plan(c.kind,"body",c.item,c.box,"wear a warm vest for winter",c.choices) end
        end
        if not inv:FindItem(warmStone) then
            -- The warmest stone first: one resting in a furnace is already hot.
            local c=choose(h,home,warmStone,function(v) return 1+math.max(0,v.components.temperature:GetCurrent())/100 end)
            if c and c.kind~="equip" then return plan(c.kind,"stone",c.item,c.box,"carry a thermal stone for winter",c.choices) end
            -- None in reach (the only one lay in a furnace a Brightshade
            -- guarded): make one. She lost 60 health to the cold in a
            -- single deerclops fight without it (E05).
            local name=not c and craftable(h,{"heatrock"})
            if name then return {kind="craft",goal="stone",name=name,eta=6,reason="make a thermal stone for winter"} end
        end
        if warmth(inv:GetEquippedItem(EQUIPSLOTS.HEAD))==0 and not inv:FindItem(function(v) return warmth(v)>0 end) then
            local name=craftable(h,warmRecipes)
            if name then return {kind="craft",goal="head",name=name,eta=4,reason="make a warm hat for winter"} end
        end
    end
    -- With her pack nearly full the store task puts the cover straight back:
    -- she fetched and returned one hat all day (E05).
    if spring and (s.packSlots or math.huge)>3 and not carriedCover(h) then
        local c=choose(h,home,function(v) return covers[v.prefab] and lasting(v) and v.components.equippable
            and not v.components.equippable:IsRestricted(actor) end,function(v) return covers[v.prefab] end)
        if c and c.kind~="equip" then return plan(c.kind,"cover",c.item,c.box,"carry rain cover for spring",c.choices) end
        if not c then
            local name=craftable(h,coverRecipes)
            if name then return {kind="craft",goal="cover",name=name,eta=4,reason="make rain cover for spring"} end
        end
    end
end

-- Free slots the step takes: one for a pair, or one for each material not
-- yet in her pack.
-- A free slot for the result is not enough to assemble the bill. Make
-- space for missing materials before asking the crafting planner to
-- withdraw them, and never discard an ingredient already collected.
function Season.RoomForRecipe(h,name,needed,label)
    local keep={}
    local product=GetValidRecipe(name)
    -- Make room for the next native craft, which can be an intermediate
    -- tool. Keep the final ingredients, but do not put away the twigs
    -- just fetched for a pickaxe to make space for the finished pickaxe.
    local step=not label and h.materialHome and require("wicker_knowledge").Plan(h,name)
    local function room(recipe)
        local missing,n={},0
        for _,ing in ipairs(recipe.ingredients) do
            keep[ing.type]=true
            if not missing[ing.type] and not h.actor.components.inventory:Has(ing.type,1) then
                missing[ing.type],n=true,n+1
            end
        end
        return n
    end
    local nextRecipe=step and step.recipe or product
    local n=room(nextRecipe)
    if n==0 then return false end
    -- Fabrication checks the whole bill. Two slots fit twigs and flint
    -- but not the following pickaxe, flint and rocks. Reuse freed slots.
    if nextRecipe~=product then n=math.max(n,room(product)) end
    if not label and h.materialHome and h.deposit and h:freeSlots()<n then
        local inv=h.actor.components.inventory
        -- Armor in a pocket costs a material slot and protects nobody.
        -- Use an empty slot only; never displace shade, a bag or a lamp.
        local function fits(item)
            local c=item.components
            local slot=c.equippable and c.equippable.equipslot
            return c.armor and slot and not inv:GetEquippedItem(slot) and wearable(h,item,slot)
                and require("wicker_combat_gear").PreparationArmor(h,item,75)
        end
        local armor=inv:FindItem(fits)
        if armor and h:inventoryAction(armor,ACTIONS.EQUIP,function()
            return h:freeSlots()<n and fits(armor) and needed()
        end,"EQUIP_SEASON_GEAR") then return true end
        -- A stack dropped one unit at a time may never free a slot.
        -- Stow complete surplus stacks before setting aside spare tools.
        keep.heatrock=true
        local acted=h:deposit({recipeParts=keep,slots=n,needed=needed})
        if acted then return acted end
    end
    return require("wicker_storage").ShedGear(h,needed,label or name,n,nil,keep)
end

function Season.Work(h,s)
    local p=Season.Observe(h,s)
    if not p then return false end
    if s.world and p.choices then
        for _,row in ipairs(p.choices) do row.goal,row.reason=p.goal,p.reason end
        local status
        p,status=require("robot/equipment").Choose(h,s,"season",p.choices)
        if not p then
            if status=="budget" then return "continue" end
            return false
        end
    end
    local function needed()
        local fresh=Season.Observe(h,s)
        if fresh and fresh.goal==p.goal and fresh.choices then
            for _,row in ipairs(fresh.choices) do
                if row.kind==p.kind and row.item==p.item and row.box==p.box then return true end
            end
            return false
        end
        return fresh and fresh.kind==p.kind and fresh.goal==p.goal and fresh.item==p.item and fresh.name==p.name
    end
    -- One free slot for two materials: the helmet was refused every time. With
    -- both in hand the pack was full again, "no room for a helmet", and she put
    -- them back in the chest. Making it empties the slots they lie in.
    if p.goal=="storm" then
        if p.kind=="craft" then
            if Season.RoomForRecipe(h,p.name,needed,"goggles") then return true end
        elseif p.kind~="equip" and require("wicker_storage").ShedGear(h,needed,"goggles",1) then return true end
    end
    if p.kind=="craft" then return Knowledge.Craft(h,p.name,false,needed) end
    if p.kind=="equip" then return h:inventoryAction(p.item,ACTIONS.EQUIP,needed,"EQUIP_SEASON_GEAR") end
    if p.kind=="pickup" then return Spare.Work(h,p.item,needed,"PICK_UP_SEASON_GEAR",2*Storage.RADIUS) end
    if p.kind=="fetch" then
        local _,n=h.actor.components.inventory:Has(p.item.prefab,1)
        return h:fetch(p.item.prefab,n+1,needed,function(v) return v==p.item end)
    end
    local box,item=p.box,p.item
    local c=box.components.container
    local function valid() return box:IsValid() and item:IsValid() and c:GetItemSlot(item)~=nil and needed() end
    return h:atContainer(box,function()
        if not valid() then return false end
        c:MoveItemFromCountOfSlot(c:GetItemSlot(item),h.actor,1,h.actor)
        return item:IsValid() and item.components.inventoryitem:GetGrandOwner()==h.actor
    end,valid,"TAKE_SEASON_GEAR")
end

local labels={EQUIP_SEASON_GEAR=true,PICK_UP_SEASON_GEAR=true,TAKE_SEASON_GEAR=true}
function Season.Achieved(label) return labels[label]==true end
return Season
