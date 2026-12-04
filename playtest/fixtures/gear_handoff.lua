-- A second player hands over a usable weapon while Wickerbottom is going to pick one up.
assert(TheWorld.ismastersim and TheNet:IsDedicatedOfflineCluster())
local s=TheWorld.components.wicker_survivor
local a=assert(s.actor)
local inv=a.components.inventory
TheWorld:PushEvent("ms_setphase","day")
TheWorld:PushEvent("ms_setclocksegs",{day=16,dusk=0,night=0})
local floor
local function setSpare()
    local shelter=s.retreat
    if not shelter or not shelter.shelterX then return end
    local pos=a:GetPosition()
    if pos:DistSq(Vector3(shelter.shelterX,0,shelter.shelterZ))>4 then return end
    local loose=SpawnPrefab("tentaclespike")
    local h={actor=a,available=function()return true end}
    for i=1,16 do
        local theta=i*math.pi/8
        local p=pos+Vector3(4*math.cos(theta),0,4*math.sin(theta))
        loose.Transform:SetPosition(p:Get())
        if TheWorld.Map:IsAboveGroundAtPoint(p:Get()) and not TheWorld.Map:IsGroundTargetBlocked(p)
            and require("wicker_spare_gear").Ground(h,loose) then
            for _,v in ipairs(inv:FindItems(function(item)return item.components.weapon~=nil end)) do v:Remove() end
            for _,v in ipairs(TheSim:FindEntities(pos.x,0,pos.z,16,{"_inventoryitem"},{"INLIMBO"})) do
                if v~=loose and v.prefab=="tentaclespike" then v:Remove() end
            end
            floor=loose
            print("[GearHandoff] loose spike at staging point",floor.GUID)
            return
        end
    end
    loose:Remove()
end
local wave=TheWorld.components.hounded
local old=wave:OnSave()
local warning=wave:OnSave()
warning.warning=true;warning.attackplanned=true;warning.timetoattack=120;warning.warnduration=120
wave:OnLoad(warning)
local start=GetTime()
local given
local built=0
local function onbuild(_,data)
    if data and data.item and data.item.components.weapon then built=built+1 end
end
a:ListenForEvent("builditem",onbuild)
local probe
local function finish(ok,why)
    probe:Cancel()
    wave:OnLoad(old)
    a:RemoveEventCallback("builditem",onbuild)
    print("[GearHandoff] "..(ok and "PASS" or "FAIL").." "..why)
end
probe=TheWorld:DoPeriodicTask(FRAMES,function()
    if GetTime()-start>65 then return finish(false,"timed out; gift="..tostring(given~=nil)) end
    if not floor then setSpare(); return end
    local act=a:GetBufferedAction() or a.components.locomotor.bufferedaction
    if not given and act and act.action==ACTIONS.PICKUP and act.target==floor then
        local at=a:GetPosition()
        local donor=SpawnPrefab("wilson")
        donor.Physics:Teleport(at.x+1,0,at.z)
        given=SpawnPrefab("spear")
        donor.components.inventory:GiveItem(given)
        local ok=BufferedAction(donor,a,ACTIONS.GIVETOPLAYER,given):Do()
        donor:Remove()
        if not ok or given.components.inventoryitem:GetGrandOwner()~=a then return finish(false,"gift was not accepted") end
        print("[GearHandoff] native gift received during pending PICKUP",given.GUID)
    end
    if given and inv:GetEquippedItem(EQUIPSLOTS.HANDS)==given then
        local confirmed=false
        for _,row in ipairs(s.history) do
            if row.event=="step" and row.action=="EQUIP_COMBAT_GEAR" and row.trace and row.trace.guid==given.GUID then
                confirmed=true;break
            end
        end
        if not confirmed then return end
        local kept=floor:IsValid() and not floor.components.inventoryitem.owner and built==0
        return finish(kept,"gift equipped; spare on ground="..tostring(kept).."; new weapons="..built)
    end
end)
