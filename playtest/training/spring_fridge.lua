-- Sent before summoning the resident, with lots extracted from the pinned save.
assert(TheNet:IsDedicatedOfflineCluster() and #GetPlayerClientTable()==0)
assert(Shard_IsMaster() and TheWorld.state.cycles==176 and not TheWorld.components.wicker_survivor.actor)
local x,z=-410,-417.5
local old
for _,v in pairs(Ents) do
    if v.prefab=="icebox" or v.prefab=="storeroom" then
        local p=v:GetPosition()
        assert(v.prefab~="storeroom" and not old,"spring storage already present")
        if p.x==-394.5 and p.z==-432 then old=v end
    end
end
assert(old and old.components.container:IsEmpty() and TheWorld.Map:IsPassableAtPoint(x,0,z))
local fridge=assert(SpawnPrefab("icebox"))
fridge.Transform:SetPosition(x,0,z)
local main,overflow=fridge.components.container,old.components.container
assert(main:GetNumSlots()==9 and #lots==10)
local total=0
for i,row in ipairs(lots) do
    local name,n,time=unpack(row)
    local box,slot=main,i
    if i>9 then box,slot=overflow,i-9 end
    local item=assert(SpawnSaveRecord({prefab=name,x=x,z=z,data={
        stackable={stack=n},perishable={time=time}}},{}))
    local stack=item.components.stackable
    assert(n<=stack.maxsize and stack:StackSize()==n and box:CanTakeItemInSlot(item,slot),name)
    assert(box:GiveItem(item,slot,nil,false) and box:GetItemInSlot(slot)==item,name)
    assert(item.components.perishable.perishremainingtime==time and stack:StackSize()==n,name)
    total=total+n
    print(string.format("[Training] SPRING_LOT %d %s %d %.8f",i,name,n,time))
end
assert(total==125)
print("[Training] SPRING_FRIDGE lots=10 units=125 new=9 existing=1")
