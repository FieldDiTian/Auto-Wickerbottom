-- Camp provisioning and proactive weather preparation. The public survival
-- API passes its native light, shelter and fuel operations explicitly.
local Reasons=require("robot/reasons")
local Summer=require("wicker_summer")
local Supplies={}

-- Resting at the cold pit filled the whole last hour of light. At nightfall
-- the pit went out with two twigs in the pack and a full store twelve steps
-- away (E05). Unless the heat is close to hurting her, the night comes first.
local function comfortable(h)
    local t=h.actor.components.temperature
    return t:GetCurrent()<(t.overheattemp or 70)-10
end

-- All day the heat came first, and the shadows of the second evening found
-- her with a hoe in her hand beside flint, twigs and grass for a spear.
local function sidearm(h,home)
    if comfortable(h) then return require("wicker_raid_response").Sidearm(h,home) end
end

local function coolingNow(survival,h,home)
    local cooling=Summer.CoolingNow(h,home)
    if cooling and not TheWorld.state.isnight and comfortable(h)
        and survival.NeedsNightSupplies(h,home) then return end
    return cooling
end

function Supplies.Reason(survival,h,home)
    -- Beside the kept Brightshade with the ice staff up is no time to pack.
    local dash=h.actor and h.actor._wickerFrostDash
    if dash and GetTime()<dash then return end
    require("wicker_climate").RememberSummerPit(h,home)
    local cooling=coolingNow(survival,h,home)
    if cooling and sidearm(h,home) then return "arm herself before the shadows come",true end
    if cooling then return cooling.reason,true,cooling.preparation end
    if (home or TheWorld.state.isday) and survival.DayTorch(h) then return "save the lit torch for nightfall",nil,"day_torch" end
    if survival.HomeLampDue(h,home) then return "take the lantern or miner hat from home before dark",true end
    if survival.ShadeTorch and survival.ShadeTorch(h,home) then return "make a torch before dark with a Brightshade at home",true end
    if survival.DuskTorch(h,home) then return "make a torch from the pack before dark",true end
    if survival.NeedsNightSupplies(h,home) then return "insufficient light for the return trip",true end
    local fire=survival.NightFireReason and survival.NightFireReason(h,home)
    if fire then return fire,true end
    if require("wicker_climate").SummerCover(h,home) then return "prepare summer shade",true end
    local plan=Summer.Plan(h,home)
    if plan then return plan.reason,true,plan.preparation end
    local recipe=Summer.Recipe(h,home)
    if recipe then return "prepare "..recipe.." for summer heat",true end
    if survival.CampStock(h,home) then return "pack grass for winter field fires",nil,"provision" end
    if require("wicker_rations").HomePack(h,home) then return "pack food for half a day before leaving the pantry",nil,"provision" end
    if require("wicker_climate").CampWood(h,home) then return "pack wood for the next cold or dark spell",nil,"provision" end
    if require("wicker_climate").WinterAxe(h,home) then return "carry an axe for winter firewood",nil,"provision" end
    if survival.FireKit(h,home) then return "prebuild a seasonal fire for the next trip",nil,"provision" end
    if survival.TorchStock(h,home) then
        -- Behind every chore it never came up: with 367 grass and 452 twigs at
        -- home she met each hot night without a torch, and the furnaces that
        -- were her only light cooked her (E05).
        -- Nor in winter: a Deerclops came at dusk to a pack with twigs and no
        -- grass, and without a torch she could not leave its fight to get warm.
        local due=survival.Scorching and survival.Scorching(h) or TheWorld.state.iswinter and TheWorld.state.isdusk or nil
        return "pack grass and twigs for one emergency torch",due,not due and "provision" or nil
    end
    return survival.BaseReason(h,home)
end
local function options(api,h,home,lighting)
    local climate=require("wicker_climate")
    local rows={}
    local function add(kind,plan,verb,name,penalty,entity,amount)
        rows[#rows+1]={kind=kind,plan=plan,verb=verb,name=name,entity=entity,penalty=penalty,amount=amount,
            reason="recheck "..kind.." supplies"}
    end
    local torch,cane
    if home or TheWorld.state.isday then torch,cane=api.DayTorch(h) end
    if torch and (home or TheWorld.state.isday) then add("stow",torch,cane and "EQUIP" or "UNEQUIP",(cane or torch).prefab,0) end
    local lamps={}
    api.HomeLampDue(h,home,lamps)
    for _,v in ipairs(lamps) do
        add("lamp",v,nil,nil,0)
        rows[#rows].id="lamp/"..v.item.GUID
    end
    if api.ShadeTorch and api.ShadeTorch(h,home) then add("shade_torch",nil,"BUILD","torch",0) end
    if api.DuskTorch(h,home) then add("dusk",nil,"BUILD","torch",0) end
    local function stock(kind,query,penalty)
        local material,n=query(h,home)
        if material then
            add(kind,nil,"FETCH",material,penalty,nil,n)
            rows[#rows].stock=query
        end
    end
    stock("stock",api.TorchStock,4)
    if lighting then return rows end
    stock("field_fire",api.CampStock,1)
    local gear,request=climate.SummerCover(h,home)
    if gear then add("cover",gear,nil,nil,1);rows[#rows].request=request end
    local plan=Summer.Plan(h,home)
    if plan then add("summer",plan,nil,nil,1) end
    local recipe=Summer.Recipe(h,home)
    if recipe then add("recipe",nil,"BUILD",recipe,4) end
    local ration=require("wicker_rations").HomePack(h,home)
    if ration then add("ration",ration,"FETCH",ration.prefab,6,ration.source) end
    local wood,fuel=climate.CampWood(h,home)
    if wood then add("wood",nil,"FETCH",fuel,6,nil,wood) end
    local axe=climate.WinterAxe(h,home)
    if axe then add("axe",axe,axe=="craft" and "BUILD" or "FETCH",axe=="craft" and "axe" or axe,8) end
    local kit=api.FireKit(h,home)
    if kit then add("kit",kit,nil,nil,10) end
    return rows
end

local function submit(api,h,home,r)
    local climate=require("wicker_climate")
    if r.run then return r.run() end
    local kind,p,name=r.kind,r.plan,r.name
    if kind=="stow" then return api.StowDayTorch(h) end
    if kind=="lamp" then return api.TakeHomeLamp(h,home,p) end
    if kind=="shade_torch" then return require("wicker_knowledge").Craft(h,name,false,function() return api.ShadeTorch(h,home) end) end
    if kind=="dusk" then return require("wicker_knowledge").Craft(h,name,true,function() return api.DuskTorch(h,home) end) end
    if r.stock then return h:fetch(name,r.amount,function()
        local current,wanted=r.stock(h,home)
        return current==name and wanted>=r.amount
    end) end
    if kind=="cover" then return climate.WearSummerCover(h,home,p,r.request) end
    if kind=="summer" then return Summer.Work(h,home,p) end
    if kind=="recipe" then
        return require("wicker_knowledge").Craft(h,name,false,function() return Summer.Recipe(h,home)==name end)
    end
    if kind=="ration" then return require("wicker_rations").Work(h,p) end
    if kind=="wood" then return h:fetch(name,r.amount,function()
        local _,needed=climate.CampWood(h,home)
        return needed==name
    end) end
    if kind=="axe" then
        local function needed() return climate.WinterAxe(h,home)==p end
        if p=="craft" then return h:craft(name,needed) end
        return h:fetch(name,1,needed)
    end
    if kind=="kit" then return api.PackFireKit(h,home) end
end

function Supplies.Work(api,h,home,requiredLight,requiredClimate)
    local cooling=coolingNow(api,h,home)
    if cooling then
        if require("wicker_flingomatic").Alarm(h,home) then return true end
        local step,run=sidearm(h,home)
        if step and run() then return true end
        return Summer.Work(h,home,cooling)
    end
    local night=api.NeedsNightSupplies(h,home)
    local s=h.context
    local rows=options(api,h,home,requiredLight or night or requiredClimate)
    local needs=api.PrepareOptions(h,home,requiredLight,requiredClimate,rows)
    if night then
        rows[#rows+1]={kind="camp",verb="WALKTO",name="night_fire",penalty=5,reason="sheltered by fire",
            run=function() return require("wicker_climate").CampNightFire(h,home,api) end}
    end
    -- Costs rank comparable alternatives. Never let a cheap torch edge
    -- out a walk to a safe refuge or an available lamp.
    local fallback={}
    for i=#rows,1,-1 do
        local r=rows[i]
        if r.name=="torch" or r.name=="torch_material" or r.kind=="stock" then
            table.insert(fallback,1,table.remove(rows,i))
        end
    end
    -- Where the only refuge is a furnace on a hot night it is no refuge. She
    -- sheltered at one all dusk, 363 grass in the chests, and burned (E05).
    if api.Scorching and api.Scorching(h) then rows,fallback=fallback,rows end
    -- If permission was denied or the physical slot changed, reconsider
    -- remaining methods in this pass. A submitted action always ends it.
    while #rows>0 or #fallback>0 do
        if #rows==0 then rows,fallback=fallback,{} end
        local row,status
        row,status=require("robot/preparation").Select(h,require("robot/proposal").Scene(h,s),rows)
        if status=="budget" then return "continue" end
        if not row then return false,"waiting for preparation options",2,"provision" end
        local acted,reason,delay,signal=submit(api,h,home,row)
        if acted or signal then return acted,reason,delay,signal end
        Reasons.Block("option_declined",row.kind,{said=type(reason)=="string" and reason or nil,
            item=type(row.name)=="string" and row.name or nil})
        for i,v in ipairs(rows) do if v==row then table.remove(rows,i);break end end
        h.proposal=nil
    end
    if home and h.nightHearth and h.nightHearth:IsValid() and h.actor:IsNear(h.nightHearth,5) and h.actor:IsInLight() then
        local meals=require("wicker_meals")
        local hp=h.actor.components.hunger:GetPercent()
        if hp<.26 and meals.CampRation(h) then return true end
        if TheWorld.state.isday and meals.PackCampRation(h) then return true end
    end
    if needs and home and h.canReceive and h.actor:GetPosition():DistSq(home)<=30^2 then
        local held=h:counts()
        if (held.cutgrass or 0)+(held.log or 0)>0 and require("wicker_storage").ShedGear(h,function()
            return not (h:canReceive("cutgrass") and h:canReceive("twigs"))
        end) then return true end
    end
    if needs then
        local held=h.counts and h:counts()
        Reasons.Lead("no_light_supplies","torch",held and {grass=held.cutgrass or 0,twigs=held.twigs or 0,torches=held.torch or 0})
    end
    if needs then
        -- With nothing to be done yet she walked from the field to the hearth
        -- and back every three seconds, 650 times in 23 days (E05). By
        -- daylight the next look can wait.
        local wait=3
        if home and not TheWorld.state.isnight and h.actor:GetPosition():DistSq(home)<=30^2 then
            local dark=api.NightWindow and api.NightWindow(h.actor) or 0
            wait=math.max(3,math.min(25,dark-20))
        end
        return false,"awaiting torch supplies or safe fuel",wait,"dark_light"
    end
    return false
end
return Supplies
