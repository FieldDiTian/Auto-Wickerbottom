local w=TheWorld
assert(w.ismastersim and TheNet:IsDedicatedOfflineCluster() and not w:HasTag("cave"))
local owner,hearth=w.components.wicker_survivor,w.components.wicker_hearth
local a=assert(owner.actor)
local p
for _,n in ipairs(w.topology.nodes) do
    local q=Vector3(w.Map:GetTileCenterPoint(n.x,0,n.y))
    local clear=true
    for dx=-5,8,2 do for dz=-5,5,2 do
        if not w.Map:IsPassableAtPoint(q.x+dx,0,q.z+dz) or w.Map:IsGroundTargetBlocked(Vector3(q.x+dx,0,q.z+dz)) then clear=false end
    end end
    if clear and #TheSim:FindEntities(q.x,0,q.z,24,nil,{"INLIMBO"},{"hostile","pond","tentacle","beehive","spiderden"})==0 then p=q;break end
end
assert(p,"no field clearing")
local function place(name,dx,dz)
    local v=assert(SpawnPrefab(name))
    v.Transform:SetPosition(p.x+dx,0,p.z+dz);return v
end
local function give(inv,name,n)
    local v=assert(SpawnPrefab(name));if n then v.components.stackable:SetStackSize(n) end
    inv:GiveItem(v);return v
end
w:PushEvent("ms_setclocksegs",{day=16,dusk=0,night=0})
w:PushEvent("ms_setphase","day")
w:PushEvent("ms_forceprecipitation",false)
a.Physics:Teleport(p.x-5,0,p.z)
local inv=a.components.inventory
give(inv,"hammer");give(inv,"meat_dried",8)
a.components.hunger:SetPercent(.96)
hearth:SetHome(Vector3(p.x+65,0,p.z))
local shelf=place("bookstation",5,2)
local pack=place("backpack",-2,2)
local mark=p+Vector3(-1,0,0)
local tileX,tileZ=w.Map:GetTileCoordsAtPoint(p:Get())
w.Map:SetTile(tileX,tileZ,WORLD_TILES.FARMING_SOIL)
local function crop(dx)
    return place("farm_plant_potato",dx,0)
end
local c1,c2=crop(0),crop(1.3)
local function ripe(v)
    v.force_oversized=true
    for i=1,8 do if v:HasTag("pickable") then break end;v.components.growable:DoGrowth() end
    assert(v.is_oversized and v:HasTag("pickable"))
end
ripe(c1)
local guide=place("wicker_command_quill",-1,-2)
local issuer=place("wilson",-3,-3)
issuer.userid="isolated-guide-order-fixture"
issuer.components.inventory:GiveItem(guide)
local orders=require("wicker_player_orders")
local function issue(kind)
    local ok,msg=orders.Issue(issuer,guide,kind,{x=mark.x,z=mark.z})
    assert(ok,msg);print("[GiantField] issued",kind)
end
local stage,last=0,GetTime()
local first,second,pickups,smashes=nil,nil,0,0
a:ListenForEvent("picksomething",function(_,d)
    if d.object==c1 or d.object==c2 then
        if not first then first=d.object;assert(stage>=3)
        else second=d.object;assert(smashes>=1 and pickups>0,"second giant picked before first cleared") end
        print("[GiantField] picked",d.object.GUID,smashes,pickups)
    end
end)
a:ListenForEvent("finishedwork",function(_,d) if d.target.prefab=="potato_oversized" then smashes=smashes+1;print("[GiantField] hammered",smashes) end end)
a:ListenForEvent("onpickupitem",function(_,d) if d.item.prefab=="potato" or d.item.prefab=="potato_seeds" then pickups=pickups+1;print("[GiantField] collected",pickups) end end)
local function check()
    if stage==0 and guide._wickerGuideActive and owner.machine then
        issue("move");stage=1
    elseif stage==1 and not owner.moveOrder then
        assert(#hearth.areas==1 and require("wicker_book_shelf").IsHome({materialHome=hearth:GetHome()},shelf,hearth:GetHome()))
        local found=false
        for _,v in ipairs(require("wicker_home_range").Entities(hearth:GetHome(),28,{"INLIMBO"})) do if v==shelf then found=true end end
        assert(found)
        issue("harvest");stage,last=2,GetTime()
    elseif stage==2 and GetTime()-last>7 then
        assert(c1:IsValid() and c2:IsValid() and not first and owner.playerOrder)
        assert(a._wickerActivity:value()~="")
        print("[GiantField] waited",a._wickerActivity:value())
        ripe(c2);stage=3
    elseif stage==3 and not owner.playerOrder then
        assert(first and second and smashes==2 and pickups>=4)
        stage=4
    elseif stage==4 and inv:GetEquippedItem(EQUIPSLOTS.BODY)==pack then
        print("[GiantField] PASS two giants, shelf expansion, harvest wait, real Guide, activity and equipped backpack",smashes,pickups)
        return true
    end
end
local timer
timer=w:DoPeriodicTask(.15,function()
    local ok,done=pcall(check)
    if not ok then print("[GiantField] FAIL "..tostring(done)) end
    if not ok or done then timer:Cancel() end
end)
TheSim:SetTimeScale(3)
