-- Camp provisioning and proactive weather preparation. The public survival
-- API passes its native light, shelter and fuel operations explicitly.
local Reasons=require("robot/reasons")
local Summer=require("wicker_summer")
local Supplies={}

function Supplies.Reason(survival,h,home)
    require("wicker_climate").RememberSummerPit(h,home)
    local cooling=Summer.CoolingNow(h,home)
    if cooling then return cooling.reason,true,cooling.preparation end
    if (home or TheWorld.state.isday) and survival.DayTorch(h) then return "save the lit torch for nightfall",nil,"day_torch" end
    if survival.HomeLampDue(h,home) then return "take the lantern or miner hat from home before dark",true end
    if survival.DuskTorch(h) then return "make a torch from the pack before dark",true end
    if survival.TorchStock(h,home) then return "pack grass and twigs for two emergency torches",nil,"provision" end
    if survival.NeedsNightSupplies(h,home) then return "insufficient light for the return trip",true end
    if require("wicker_climate").SummerCover(h,home) then return "prepare summer shade",true end
    local plan=Summer.Plan(h,home)
    if plan then return plan.reason,true,plan.preparation end
    local recipe=Summer.Recipe(h,home)
    if recipe then return "prepare "..recipe.." for summer heat",true end
    if require("wicker_rations").HomePack(h,home) then return "pack food for half a day before leaving the pantry",nil,"provision" end
    if require("wicker_climate").CampWood(h,home) then return "pack wood for the next cold or dark spell",nil,"provision" end
    if require("wicker_climate").WinterAxe(h,home) then return "carry an axe for winter firewood",nil,"provision" end
    if survival.BackupLamp(h,home) then return "make a spare torch while daylight and supplies are available",nil,"provision" end
    if survival.FireKit(h,home) then return "prebuild a seasonal fire for the next trip",nil,"provision" end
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
    local lamp=api.HomeLampDue(h,home,lamps)
    for _,v in ipairs(lamps) do
        add("lamp",v,nil,nil,0)
        rows[#rows].id="lamp/"..v.item.GUID
    end
    if api.DuskTorch(h) then add("dusk",nil,"BUILD","torch",lamp and 5 or 0) end
    local material,n=api.TorchStock(h,home)
    if material then add("stock",nil,"FETCH",material,4,nil,n) end
    if lighting then return rows end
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
    local backup=api.BackupLamp(h,home)
    if backup then add("backup",backup,"BUILD","torch",6) end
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
    if kind=="dusk" then return require("wicker_knowledge").Craft(h,name,true) end
    if kind=="stock" then return h:fetch(name,r.amount,function() return api.TorchStock(h,home)==name end) end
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
    if kind=="backup" then return api.MakeBackupLamp(h,home) end
    if kind=="kit" then return api.PackFireKit(h,home) end
end

function Supplies.Work(api,h,home,requiredLight,requiredClimate)
    local cooling=Summer.CoolingNow(h,home)
    if cooling then return Summer.Work(h,home,cooling) end
    local night=api.NeedsNightSupplies(h,home)
    local s=h.context
    local rows=options(api,h,home,requiredLight or night or requiredClimate)
    local needs=api.PrepareOptions(h,home,requiredLight,requiredClimate,rows)
    if night then
        rows[#rows+1]={kind="camp",verb="WALKTO",name="night_fire",penalty=5,reason="sheltered by fire",
            run=function() return require("wicker_climate").CampNightFire(h,home,api) end}
    end
    -- If permission was denied or the physical slot changed, reconsider
    -- remaining methods in this pass. A submitted action always ends it.
    while #rows>0 do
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
    if needs then
        local held=h.counts and h:counts()
        Reasons.Lead("no_light_supplies","torch",held and {grass=held.cutgrass or 0,twigs=held.twigs or 0,torches=held.torch or 0})
    end
    if needs then return false,"awaiting torch supplies or safe fuel",3,"dark_light" end
    return false
end
return Supplies
