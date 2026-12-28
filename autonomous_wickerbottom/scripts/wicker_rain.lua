local Knowledge=require("wicker_knowledge")
local Dark=require("wicker_dark")
local Equipped=require("wicker_equipped_light")
local Spare=require("wicker_spare_gear")
local Rain={}

local function proof(item)
    local c=item and item.prefab~="torch" and item.components.waterproofer
    -- The bone helm sheds a little rain and took her from 233 sanity to
    -- nothing in a day and a half (E05).
    local eq=c and item.components.equippable
    if eq and (eq.dapperness or 0)<=(TUNING.CRAZINESS_SMALL or -.2) then return 0 end
    return c and c:GetEffectiveness() or 0
end

local function exposed(actor)
    local c=actor.components
    return TheWorld.state.israining and not c.rainimmunity
end

-- Without goggles a storm leaves her two fifths of her speed. Only real cold
-- is worth that (E05).
local function severe(actor)
    local cold=require("wicker_season_gear").InStorm(actor) and 5 or 12
    return actor.components.moisture:GetMoisturePercent()>.42 or actor.components.temperature:GetCurrent()<cold
end

-- Rain in a lunar storm: the rain hat and the goggles took turns on her head
-- ten thousand times in one afternoon and the server crawled (E05). One rule
-- for both: goggles, until she is soaked or cold, then the hat that sheds it.
function Rain.OwnsHead(actor,item)
    return exposed(actor) and severe(actor) and proof(item)>0
end

local function stormHead(actor,slot,item)
    if slot~=EQUIPSLOTS.HEAD or severe(actor) or item:HasTag("goggles") then return false end
    local worn=actor.components.inventory:GetEquippedItem(slot)
    return worn~=nil and worn~=item and worn:HasTag("goggles") and require("wicker_season_gear").InStorm(actor)
end
Rain.StormHead=stormHead

-- The umbrella and Eyebrella also have native summer insulation. Temperature
-- delta includes local heat, shade, carried stones and other cooling effects.
function Rain.NeedsWornCover(actor,item)
    if exposed(actor) or TheWorld.state.isacidraining then return true end
    local t=actor.components.temperature
    local ins=item.components.insulator
    return ins and ins:IsType(SEASONS.SUMMER) and t.overheattemp
        and (t:GetCurrent()>=t.overheattemp or t:GetCurrent()+(t.delta or 0)>=t.overheattemp)
end

function Rain.HoldShelter(actor)
    local under=actor.components.sheltered
    return under and (under.sheltered or under.presheltered) and exposed(actor)
        and actor.components.moisture:GetWaterproofness()<1 and severe(actor) and actor.components.hunger:GetPercent()>.35
end

-- A routine tool may borrow the umbrella hand during light rain. Once soaking
-- or cold, keep its cover and let work that does not need that slot continue.
function Rain.KeepCover(actor,worn,tool)
    if not worn or not (tool.components.tool or tool.components.farmtiller) or proof(worn)<=proof(tool) or not exposed(actor) or not severe(actor) then return false end
    local remaining=proof(tool)
    for _,v in pairs(actor.components.inventory.equipslots) do
        if v~=worn then remaining=remaining+proof(v) end
    end
    return remaining<1
end

local function workTool(h)
    local work=h.workTool
    if not work or not work.item:IsValid() or work.target and (not work.target:IsValid() or not h:available(work.target)) then return end
    local survivor=TheWorld.components.wicker_survivor
    local machine=survivor and survivor.machine
    if not machine or not machine:OwnsTool(work.task,"prepare_survival") then return end
    local w=work.target and work.target.components.workable
    local c=work.item.components
    local usable=work.action==ACTIONS.TILL and work.point and c.farmtiller
        or w and w:CanBeWorked() and w:GetWorkAction()==work.action and c.tool and c.tool:CanDoAction(work.action)
    if usable
        and c.inventoryitem:GetGrandOwner()==h.actor and not c.inventoryitem.islockedinslot
        and not c.equippable:IsRestricted(h.actor) and (not work.valid or work.valid()) then return work.item end
end

local function slotOpen(actor,slot,item)
    local worn=actor.components.inventory:GetEquippedItem(slot)
    if not worn or worn==item then return true end
    local c=worn.components
    return not c.container and not c.equippable.preventunequipping and not c.inventoryitem.islockedinslot
end

local function freeForTeam(h,item,outside)
    local keep=h:reserved(item.prefab)
    return keep==0 or (h:counts()[item.prefab] or 0)+(outside and 1 or 0)>keep
end

local function accessibleStock(h,item)
    if not freeForTeam(h,item) then return false end
    local owner=item.components.inventoryitem.owner
    return owner and h:available(owner) and (not Dark.RequiresLight(h.actor) or Dark.CanReachWithLight(h.actor,owner:GetPosition()))
end

local function fuel(item)
    local f=item.components.fueled
    if not f then return math.huge end
    return not f:IsEmpty() and f.currentfuel/math.max(.01,f.rate*f.rate_modifiers:Get()) or 0
end

local function wardrobe(h,home,lights)
    local actor,items=h.actor,{}
    local inv=actor.components.inventory
    local function add(v,held,loose)
        local eq=v.components.equippable
        if not eq or not (lights[v.prefab] or proof(v)>0) or eq:IsRestricted(actor)
            or not h:available(v) or not slotOpen(actor,eq.equipslot,v) or not lights[v.prefab] and stormHead(actor,eq.equipslot,v) then return end
        local on=inv:GetEquippedItem(eq.equipslot)
        local worn=on==v
        if not worn and not lights[v.prefab] and require("wicker_wetcold").WarmerThan(actor,on,v) then return end
        if not worn and v.components.inventoryitem.islockedinslot then return end
        if not worn and not freeForTeam(h,v,loose) then return end
        if not held and not loose and (inv:CanAcceptCount(v,1)<1 or not accessibleStock(h,v)) then return end
        local lamp=lights[v.prefab] and fuel(v)>0
        if lamp or proof(v)>0 then
            items[#items+1]={v=v,slot=eq.equipslot,worn=worn,held=held,source=held and 1 or loose and 2 or 3,lamp=lamp,
                active=worn and lamp and Equipped.Active(actor,v)}
        end
    end
    for _,v in ipairs(inv:FindItems(function(v) return v.components.equippable~=nil end)) do add(v,true) end
    if home then h:eachStock(function(v,held) if not held then add(v,false) end end) end
    Spare.Each(h,function(v) return (lights[v.prefab] and fuel(v)>0 or proof(v)>0) and 1 end,function(v) add(v,false,true) end)
    return items
end

function Rain.HoldAtLight(actor)
    if not exposed(actor) or Dark.AmbientLit(actor) or Equipped.Active(actor) then return false end
    return Dark.AtRainRefuge(actor)
end

local function preference(row)
    local name=row.v.prefab
    if name=="umbrella" then return 3 end
    if name=="eyebrellahat" then return 2 end
    return 1
end

local function preferCover(row,other,light,otherLight)
    if not other then return true end
    local rank,otherRank=preference(row),preference(other)
    local strong=rank>1 or proof(row.v)>=TUNING.WATERPROOFNESS_HUGE
    local otherStrong=otherRank>1 or proof(other.v)>=TUNING.WATERPROOFNESS_HUGE
    if strong~=otherStrong then return strong end
    local source=math.max(row.source,light and light.source or 1)
    local otherSource=math.max(other.source,otherLight and otherLight.source or 1)
    if source~=otherSource then return source<otherSource end
    if rank~=otherRank then return rank>otherRank end
    local level=proof(row.v)+(row.worn and .004 or row.held and .002 or 0)
    local otherLevel=proof(other.v)+(other.worn and .004 or other.held and .002 or 0)
    if level~=otherLevel then return level>otherLevel end
    return row.v.GUID<other.v.GUID
end

local function partner(items,cover,keepHand)
    local best,score
    for _,r in ipairs(items) do
        if r.lamp and r.slot~=cover.slot and (not keepHand or r.slot~=EQUIPSLOTS.HANDS) then
            local value=-16*r.source+(r.v.prefab~="torch" and 8 or 0)+(r.worn and 2 or 0)
                +math.min(fuel(r.v),240)/241
            if not best or value>score or value==score and r.v.GUID<best.v.GUID then best,score=r,value end
        end
    end
    return best
end

local function coveredAtWork(inv,tool,cover,lamp)
    local total=proof(tool)+proof(cover.v)+(lamp and proof(lamp.v) or 0)
    for slot,v in pairs(inv.equipslots) do
        if slot~=EQUIPSLOTS.HANDS and slot~=cover.slot and (not lamp or slot~=lamp.slot) then total=total+proof(v) end
    end
    return total>=1
end

local function change(row)
    return row.held and "equip" or row.source==2 and "pickup" or "fetch",row.v
end

local function leavesTorchMaterials(actor,recipe,hasPortable)
    if hasPortable(actor) then return true end
    local torch=GetValidRecipe("torch")
    local mod=actor.components.builder.ingredientmod
    local keep={}
    for _,ing in ipairs(torch and torch.ingredients or {}) do
        keep[ing.type]=math.max(1,RoundBiasedUp(ing.amount*mod))
    end
    for _,ing in ipairs(recipe.ingredients) do
        if keep[ing.type] and not actor.components.inventory:Has(ing.type,keep[ing.type]+math.max(1,RoundBiasedUp(ing.amount*mod))) then
            return false
        end
    end
    return true
end

-- In a drizzle, 1 wet of 100, a Brightshade helm took the winter hat's place.
-- She lost a degree a second against a fifth of one, and turned back at 8
-- degrees with the Deerclops behind her (SV1). Wet through is another matter.
Rain.HAT_OFF=.35
local function chills(a,r)
    if r.slot~=EQUIPSLOTS.HEAD or not require("wicker_cold_season")() then return false end
    local seasonal=require("wicker_combat_gear").Seasonal
    local worn=a.components.inventory:GetEquippedItem(EQUIPSLOTS.HEAD)
    return worn~=nil and worn~=r.v and seasonal(worn) and not seasonal(r.v)
        and a.components.moisture:GetMoisturePercent()<Rain.HAT_OFF
end

function Rain.Plan(h,home,lights,hasPortable)
    local a=h.actor
    if not exposed(a) then return end
    h.rainObservation={home=home,portable=hasPortable}
    local inv=a.components.inventory
    local items=wardrobe(h,home,lights)
    local night=not Dark.AmbientLit(a)
    local cover,lamp,stationaryCover,refuge
    local tool=workTool(h)
    local workCover,workLamp
    local pairsToWear={}
    local function pair(r,light)
        if tool and r.slot==EQUIPSLOTS.HANDS and (not severe(a) or not Rain.KeepCover(a,r.v,tool)) then return end
        local work=tool and r.slot~=EQUIPSLOTS.HANDS and (not light or light.slot~=EQUIPSLOTS.HANDS)
            and (not severe(a) or coveredAtWork(inv,tool,r,light))
        local steps={}
        local function dress(x)
            if x and not x.worn then
                if not x.held then
                    steps[#steps+1]={action=x.source==2 and "PICKUP" or "FETCH",name=x.v.prefab,
                        entity=x.source==2 and x.v or x.v.components.inventoryitem.owner}
                end
                steps[#steps+1]={action="EQUIP",name=x.v.prefab}
            end
        end
        if not Equipped.Active(a) then dress(light);dress(r) else dress(r);dress(light) end
        if #steps==0 then steps[1]={action="WAIT",name="covered",seconds=0} end
        pairsToWear[#pairsToWear+1]={id=r.v.GUID.."/"..(light and light.v.GUID or "-"),kind="rain",
            cover=r,lamp=light,steps=steps,penalty=(tool and not work and 30 or 0)+
                math.max(0,1-proof(r.v))*60+(light and light.v.prefab=="torch" and 3 or 0)}
    end
    -- A helm that sheds a fifth of the rain was worth 16 seconds' walk to
    -- replace; she stood soaked and freezing by a chest with an eyebrella (E05).
    for _,r in ipairs(items) do
        local p=proof(r.v)
        -- A lamp may contribute its native waterproofness while lighting the
        -- pair. Never put it on to solve a rain task by itself.
        if p>0 and not lights[r.v.prefab] and not chills(a,r) then
            if h.context and h.context.world then
                if night then
                    for _,l in ipairs(items) do if l.lamp and l.slot~=r.slot then pair(r,l) end end
                else pair(r) end
            end
            if tool and r.slot~=EQUIPSLOTS.HANDS then
                local light=night and partner(items,r,true) or nil
                if (not night or light) and (not severe(a) or coveredAtWork(inv,tool,r,light)) and preferCover(r,workCover,light,workLamp) then
                    workCover,workLamp=r,light
                end
            end
            if not (tool and r.slot==EQUIPSLOTS.HANDS and (not severe(a) or not Rain.KeepCover(a,r.v,tool))) then
                local source=night and partner(items,r) or nil
                if not night or source then
                    if preferCover(r,cover,source,lamp) then cover,lamp=r,source end
                elseif preferCover(r,stationaryCover) then
                    stationaryCover=r
                end
            end
        end
    end
    if #pairsToWear>0 then
        local choice=require("robot/methods").Select(h,h.context,"rain_loadout",pairsToWear,nil,false)
        if not choice then return end
        cover,lamp=choice.cover,choice.lamp
    elseif workCover then cover,lamp=workCover,workLamp end
    -- Seek fixed light only if no combination leaves the actor free to work.
    if not cover and stationaryCover then
        refuge=Dark.RainRefuge(h)
        if refuge then cover=stationaryCover end
    end
    if cover then
        if night and not lamp and not refuge.here then return "refuge",refuge end
        if lamp and not lamp.active then
            if lamp.worn then return end
            local old=inv:GetEquippedItem(cover.slot)
            if not cover.worn and not (old and lights[old.prefab]) and Equipped.Active(a) then return change(cover) end
            return change(lamp)
        end
        if not cover.worn then return change(cover) end
        if night and not lamp then return "hold_light",refuge end
        return
    end
    if not night and slotOpen(a,EQUIPSLOTS.HANDS) and a.components.moisture:GetWaterproofness()<1 then
        local current=proof(inv:GetEquippedItem(EQUIPSLOTS.HANDS))
        for _,name in ipairs({"umbrella"}) do
            local level=TUNING.WATERPROOFNESS_HUGE
            local recipe=GetValidRecipe(name)
            if recipe and level>current and not h:held(name) and a.components.builder:HasIngredients(recipe)
                and leavesTorchMaterials(a,recipe,hasPortable) and Knowledge.Plan(h,name,true) then return "craft",name end
        end
    end
    if severe(a) then return Rain.HoldShelter(a) and "hold" or "shelter" end
end

function Rain.Work(h,kind,item,lights)
    local seen=h.rainObservation
    local function same()
        if not seen then return false end
        local home=seen.home
        if home and h.currentHome then home=h.currentHome() end
        local action,nextItem=Rain.Plan(h,home,lights,seen.portable)
        return action==kind and nextItem==item
    end
    if kind=="equip" then
        local function valid()
            if not exposed(h.actor) or not item:IsValid() or seen and not same() then return false end
            local eq=item.components.equippable
            if not slotOpen(h.actor,eq.equipslot,item) or eq:IsRestricted(h.actor) then return false end
            local worn=h.actor.components.inventory:GetEquippedItem(eq.equipslot)
            if not lights[item.prefab] and Dark.NeedsEquippedLight(h.actor,worn,item) then
                return Dark.AtRainRefuge(h.actor)==true
            end
            return not lights[item.prefab] or Dark.RequiresLight(h.actor) and fuel(item)>0
        end
        return h:inventoryAction(item,ACTIONS.EQUIP,valid,lights[item.prefab] and "EQUIP_RAIN_LIGHT" or "EQUIP_RAIN_GEAR")
    elseif kind=="pickup" then
        return Spare.Work(h,item,same,"PICK_UP_RAIN_GEAR")
    elseif kind=="fetch" then
        local inv=h.actor.components.inventory
        local _,carried=inv:Has(item.prefab,1)
        local function valid()
            if not exposed(h.actor) or not item:IsValid() or not accessibleStock(h,item) then return false end
            return same() and not inv:FindItem(function(v)
                return v.prefab==item.prefab and h:available(v) and not v.components.inventoryitem.islockedinslot
                    and (not lights[v.prefab] or fuel(v)>0)
            end)
        end
        return h:fetch(item.prefab,carried+1,valid,function(v) return v==item end)
    elseif kind=="craft" then
        return Knowledge.Craft(h,item,true,same)
    elseif kind=="refuge" then
        return Dark.WorkRainRefuge(h,item)
    elseif kind=="hold_light" then
        return false,"staying in fixed light during rain",2,"dark_light"
    elseif kind=="hold" then
        return false,"waiting under rain cover",3,"rain_shelter"
    end
end

return Rain
