-- Run on a fresh offline test-home server with its normal Wickerbottom brain.
assert(TheWorld.ismastersim and TheNet:IsDedicatedOfflineCluster())
local s=TheWorld.components.wicker_survivor
local a=assert(s.actor)
local inv=a.components.inventory
local pos=a:GetPosition()
local donor=SpawnPrefab("wilson")
donor.entity:SetCanSleep(false)
donor.Physics:Teleport(pos.x+1,0,pos.z)
local spear=SpawnPrefab("spear")
donor.components.inventory:GiveItem(spear)
local floor=SpawnPrefab("tentaclespike")
floor.Transform:SetPosition(pos.x,0,pos.z+2)
local built=0
local function onbuild(_,data)
    if data and data.item and data.item.components.weapon then built=built+1 end
end
a:ListenForEvent("builditem",onbuild)
local give=BufferedAction(donor,a,ACTIONS.GIVETOPLAYER,spear)
local ok=give:Do()
if not ok or spear.components.inventoryitem:GetGrandOwner()~=a then
    print("[GearGift] FAIL native gift",ok,inv:IsOpenedBy(a))
    donor:Remove()
    return
end
print("[GearGift] native GIVETOPLAYER transferred spear",spear.GUID)
donor:Remove()
local hat=SpawnPrefab("footballhat")
inv:Equip(hat)
TheWorld:PushEvent("ms_setclocksegs",{day=16,dusk=0,night=0})
local wave=TheWorld.components.hounded
local old=wave:OnSave()
local warning=wave:OnSave()
warning.warning=true
warning.attackplanned=true
warning.timetoattack=120
warning.warnduration=120
local trap=SpawnPrefab("trap_teeth")
local frame=TheWorld.components.wicker_test_site.frame
trap.Transform:SetPosition(frame.x-22*frame.dx,0,frame.z-22*frame.dz)
wave:OnLoad(warning)
local started=GetTime()
local probe
probe=TheWorld:DoPeriodicTask(.1,function()
    local worn=inv:GetEquippedItem(EQUIPSLOTS.HANDS)
    local confirmed=false
    for _,row in ipairs(s.history) do
        if row.event=="step" and row.action=="EQUIP_COMBAT_GEAR" and row.trace and row.trace.guid==spear.GUID then
            confirmed=true;break
        end
    end
    if (worn~=spear or not confirmed) and GetTime()-started<40 then return end
    probe:Cancel()
    a:RemoveEventCallback("builditem",onbuild)
    wave:OnLoad(old)
    local loose=floor:IsValid() and floor.components.inventoryitem.owner==nil
    if confirmed and worn==spear and loose and built==0 then
        print(string.format("[GearGift] PASS equipped given spear guid=%d; ground spike untouched; new weapons=%d",spear.GUID,built))
    else
        print("[GearGift] FAIL",worn and worn.prefab,loose,built,s.machine.current and s.machine.current.id)
    end
end)
