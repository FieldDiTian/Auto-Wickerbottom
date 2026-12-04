-- Stage stock equipment and weather. After setup the observer changes the
-- clock once; only the regular brain can choose or equip the tested pair.
local RainTest={}
local Kit=require("wicker_test_dusk")
local Equipped=require("wicker_equipped_light")
local lights={minerhat=true,molehat=true,yellowamulet=true,torch=true,lantern=true}
local function size(v) return v.components.stackable and v.components.stackable:StackSize() or 1 end
local function usable(v)
    local f=v.components.fueled
    return not v.components.inventoryitem.islockedinslot and (not f or f:GetPercent()>.3)
end

local function reserveUmbrellas(r,log)
    local hearth=TheWorld.components.wicker_hearth
    local count=0
    for _,v in ipairs(TheSim:FindEntities(r.home.x,0,r.home.z,30,{"structure"},{"INLIMBO"})) do
        local c=v.components.container
        if c then
            for _,item in pairs(c.slots) do if item.prefab=="umbrella" then count=count+size(item) end end
        end
    end
    r.previousUmbrellaReserve=hearth.reserves.umbrella
    if count>(r.previousUmbrellaReserve or 0) then
        r.testUmbrellaReserve=count
        hearth:SetReserve("umbrella",count)
        log(r,"TEAM_UMBRELLAS",count.." stored ordinary umbrellas temporarily reserved for teammates")
    end
end

function RainTest.Stage(r,listen,log)
    local w,a=TheWorld,r.actor
    local inv=a.components.inventory
    r.kits,r.kitWatch,r.changedKits,r.kitLabel={},{},{},"Rain gear test"
    r.samples={}
    if r.name=="rain_eyebrella" then r.cover,r.lamp="eyebrellahat","lantern"
    else r.cover,r.lamp="umbrella","minerhat" end
    local want={[r.cover]=true,[r.lamp]=true,torch=true}
    local held=inv:FindItems(function(v) return v.components.inventoryitem~=nil end)
    for _,v in ipairs(held) do
        if want[v.prefab] and usable(v) and not r.samples[v.prefab] then r.samples[v.prefab]=v end
    end
    local function cache(v)
        return not v.components.inventoryitem.islockedinslot and Kit.Cache(r,v,size(v))
    end
    for _,v in ipairs(held) do
        local eq=v.components.equippable
        if v~=r.samples[v.prefab] and eq and (lights[v.prefab] or v.components.waterproofer
            or eq:IsEquipped() and (eq.equipslot==EQUIPSLOTS.HEAD or eq.equipslot==EQUIPSLOTS.HANDS))
            and not v.components.container then
            if not cache(v) then return false,"cannot stage original "..v.prefab end
        end
    end
    local function pocket(v)
        local ii,eq=v.components.inventoryitem,v.components.equippable
        if ii:GetGrandOwner()==a and not eq:IsEquipped() then return true end
        if inv:CanAcceptCount(v,1)<1 then
            local other=inv:FindItem(function(x)
                return x~=r.samples[x.prefab] and not x.components.container and not x.components.equippable
                    and not x.components.inventoryitem.islockedinslot
            end)
            if not other or not cache(other) then return false end
        end
        inv:GiveItem(v,nil,a:GetPosition())
        return ii:GetGrandOwner()==a and not eq:IsEquipped()
    end
    for _,name in ipairs({r.cover,r.lamp,"torch"}) do
        if not r.samples[name] then r.samples[name]=SpawnPrefab(name) end
        local v=r.samples[name]
        if not v then return false,"missing stock prefab "..name end
        if name=="torch" then
            if not v.components.equippable:IsEquipped() then inv:Equip(v) end
            if inv:GetEquippedItem(EQUIPSLOTS.HANDS)~=v then return false,"initial stock torch could not be equipped" end
        elseif not pocket(v) then
            if not v.components.inventoryitem.owner then v.Transform:SetPosition(a.Transform:GetWorldPosition()) end
            return false,"no pack space for "..name
        end
    end
    Kit.WatchKits(r)
    if r.name=="rain_eyebrella" then reserveUmbrellas(r,log) end
    r.wasRaining=w.state.israining
    w:PushEvent("ms_setphase","day")
    w:PushEvent("ms_forceprecipitation",true)
    a.components.temperature:SetTemperature(22)
    a.components.moisture:SetPercent(.60)
    listen(r,"equip",function(_,data)
        if not data or not data.item then return end
        local item=data.item
        if item==r.samples[r.cover] then r.choseCover=true end
        if item==r.samples[r.lamp] then r.choseLamp=true end
        if item.prefab=="torch" and w.state.israining then r.torchChoices=(r.torchChoices or 0)+1 end
        log(r,"EQUIP",string.format("%s guid=%d phase=%s raining=%s",item.prefab,item.GUID,w.state.phase,tostring(w.state.israining)))
    end)
    log(r,"STAGED",string.format("torch=%d equipped; %s=%d and %s=%d unequipped",r.samples.torch.GUID,
        r.cover,r.samples[r.cover].GUID,r.lamp,r.samples[r.lamp].GUID))
    return true
end

function RainTest.Observe(r,log,finish)
    local a,w=r.actor,TheWorld
    if a.components.health:IsDead() or a:HasTag("playerghost") then return finish(r,"FAIL","died before completing rain gear selection") end
    if w.state.issnowing then return finish(r,"INCOMPLETE","native precipitation is snow") end
    if GetTime()-r.start>45 then
        if not r.rainSeen or not w.state.israining then return finish(r,"INCOMPLETE","native rain was not sustained") end
        return finish(r,"FAIL","loadout did not remain active")
    end
    if not w.state.israining then r.litSince=nil; return end
    r.rainSeen=true
    local inv=a.components.inventory
    local cover,lamp=r.samples[r.cover],r.samples[r.lamp]
    if not cover:IsValid() or not lamp:IsValid() then return finish(r,"INCOMPLETE","staged equipment was removed") end
    local wearing=inv:GetEquippedItem(cover.components.equippable.equipslot)==cover
    if not r.night and w.state.isday and r.choseCover and wearing then
        log(r,"DAY_COVER",string.format("GUID=%d waterproofness=%.2f",cover.GUID,a.components.moisture:GetWaterproofness()))
        r.night=true
        w:PushEvent("ms_setphase","night")
        return
    end
    if not r.night or not w.state.isnight then return end
    if (r.torchChoices or 0)>0 then return finish(r,"FAIL","selected a hand torch again during rain") end
    if not (wearing and r.choseLamp and inv:GetEquippedItem(lamp.components.equippable.equipslot)==lamp
        and Equipped.Active(a,lamp) and a:IsInLight() and a.LightWatcher:GetLightValue()>.075
        and a.components.moisture:GetWaterproofness()>=cover.components.waterproofer:GetEffectiveness()) then
        r.litSince=nil
        return
    end
    if not r.litSince then
        r.litSince=GetTime()
        log(r,"RAIN_LIT",string.format("%s=%d %s=%d native light=%.3f waterproofness=%.2f",
            r.cover,cover.GUID,r.lamp,lamp.GUID,a.LightWatcher:GetLightValue(),a.components.moisture:GetWaterproofness()))
    elseif GetTime()-r.litSince>=3 then return finish(r,"PASS","chose rain protection and sustained native lamp light for three seconds") end
end

function RainTest.Restore(r,log)
    if r.wasRaining==false then TheWorld:PushEvent("ms_forceprecipitation",false) end
    local hearth=TheWorld.components.wicker_hearth
    if r.testUmbrellaReserve and hearth.reserves.umbrella==r.testUmbrellaReserve then hearth.reserves.umbrella=r.previousUmbrellaReserve end
    Kit.Restore(r,log)
end
return RainTest
