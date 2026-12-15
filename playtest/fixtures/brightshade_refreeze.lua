-- A thawed brightshade next to her with an ice staff in her pack: one shot
-- from freezing (coldness 5 of 6) she freezes it; six shots away she
-- leaves it alone. Cases via DUEL_CONFIG.cases: {"near"} or {"far"}.
local cfg=DUEL_CONFIG or {}
local function out(...) print("[Duel] "..table.concat({...}," ")) end
local a
for _,p in ipairs(AllPlayers) do if p.prefab=="wickerbottom" and (p.userid or "")=="" then a=p end end
assert(a and a._wickerBrain)
local function open(p)
    if not TheWorld.Map:IsAboveGroundAtPoint(p:Get()) or
        #TheSim:FindEntities(p.x,0,p.z,30,nil,{"INLIMBO"},{"hostile","monster","animal","epic","structure","pig","merm"})>0 then return end
    return true
end
local origin
for _,n in ipairs(TheWorld.topology.nodes) do local p=Vector3(n.x,0,n.y) if open(p) then origin=p break end end
TheWorld:PushEvent("ms_setphase","day")
local case=(cfg.cases or {"near"})[1]
a.components.inventory:GiveItem(SpawnPrefab("icestaff"))
a.Physics:Teleport((origin+Vector3(13,0,0)):Get())
local plant=SpawnPrefab("lunarthrall_plant")
plant.entity:SetCanSleep(false)
plant.Transform:SetPosition(origin:Get())
local f=plant.components.freezable
local t0=GetTime()
local froze
plant:ListenForEvent("freeze",function() froze=froze or GetTime()-t0 out("FROZE t="..string.format("%.1f",froze)) end)
plant:DoTaskInTime(2,function()
    if case=="near" then f:AddColdness(5) end
    a.Physics:Teleport((origin+Vector3(9,0,0)):Get())
end)
a:DoTaskInTime(40,function()
    local s=a.components.inventory:FindItems(function(i) return i.prefab=="icestaff" end)[1] or a.components.inventory:GetEquippedItem(EQUIPSLOTS.HANDS)
    out("TRIAL refreeze_"..case,"froze="..tostring(froze and string.format("%.1f",froze) or "no"),
        "staff_uses="..(s and s.components.finiteuses and s.components.finiteuses:GetUses() or -1),
        "hp="..string.format("%.0f",a.components.health.currenthealth),"dist="..string.format("%.1f",math.sqrt(a:GetDistanceSqToInst(plant))))
    plant:Remove()
    out("DONE")
end)
