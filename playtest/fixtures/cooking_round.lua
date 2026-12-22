assert(TheNet:IsDedicatedOfflineCluster())
local s=TheWorld.components.wicker_survivor
local a=assert(s.actor)
local b=a._wickerBrain
local f=TheWorld.components.wicker_test_site.frame
local function pt(x,z)
    return Vector3(f.x+x*f.dx-z*f.dz,0,f.z+x*f.dz+z*f.dx)
end
local function place(name,x,z)
    local v=assert(SpawnPrefab(name))
    v.Transform:SetPosition(pt(x,z):Get())
    return v
end
for _,v in ipairs(TheSim:FindEntities(f.x,0,f.z,22,nil,{"INLIMBO"})) do
    if v.prefab=="cookpot" or v.prefab=="icebox" or v.prefab=="saltbox" then v:Remove() end
end
local pots={}
for i=1,8 do
    local t=i*math.pi/4
    pots[i]=place("cookpot",8+4*math.cos(t),4*math.sin(t))
end
local salt,fridge=place("saltbox",7,0),place("icebox",9,0)
local function put(box,id,n)
    local item=assert(SpawnPrefab(id))
    item.components.stackable:SetStackSize(n)
    local _,before=box.components.container:Has(id,1)
    box.components.container:GiveItem(item)
    assert(box.components.container:Has(id,n+before),id)
end
local flesh="rock_avocado_fruit_ripe"
put(salt,"dragonfruit",8)
put(fridge,flesh,20)
put(fridge,flesh,4)
for _=1,2 do a.components.inventory:GiveItem(SpawnPrefab("torch")) end
s.preferredDishes={"baconeggs"}
b.house:RefreshScene()
local orders=require("wicker_player_orders")
assert(orders.Scripted("kitchen-check","cook",{dishes={"dragonpie"},pins={dragonpie={"dragonfruit",flesh,flesh,flesh}}}))
local o=assert(s.playerOrder)
-- Connect each actual cook to a pot allocated by this order's planner.
local rec=require("wicker_recorder")
local note=rec.Note
local assigned,confirmed,width,receipts={},{},0,0
rec.Note=function(kind,r)
    note(kind,r)
    if r.order~=o.id then return end
    if kind=="search" and r.status=="found" and r.method:match("^menu/cook/") then
        for id in r.path:gmatch("batch/(%d+)/") do assigned[id]=true end
        width=math.max(width,r.methods)
        print("[MenuTrace]",r.method,r.methods,r.path)
    elseif kind=="outcome" and r.method=="kitchen" and r.status=="confirmed" and r.action=="COOK" then
        local id=r.first:match("^cook/(%d+)/")
        if id and assigned[id] and not confirmed[id] then
            confirmed[id]=true
            receipts=receipts+1
        end
    end
end
local function checkTending()
    local center=pt(8,8)
    local crops={}
    local failed,skipped,own=0,0,0
    local peer
    local tag="tendable_farmplant"
    for _,v in ipairs(TheSim:FindEntities(center.x,0,center.z,8,{"farm_plant"},{"INLIMBO"})) do
        if v.prefab=="farm_plant_carrot" then
            if not v:HasTag(tag) then v.components.growable:DoGrowth() end
            if v:HasTag(tag) then crops[#crops+1]=v end
        end
    end
    assert(#crops>=2)
    local at=#s.history
    local begun=GetTime()
    local order=assert(orders.Scripted("kitchen-check","tend",{x=center.x,z=center.z}))
    local current=assert(s.playerOrder)
    a:ListenForEvent("actionfailed",function(_,data)
        if data and data.action and data.action.action==ACTIONS.INTERACT_WITH then failed=failed+1 end
    end)
    local timer
    timer=TheWorld:DoPeriodicTask(FRAMES,function()
        local v=a.bufferedaction
        if not peer and v and v.action==ACTIONS.INTERACT_WITH and a.sg.currentstate.name=="dolongaction" then
            peer=v.target
            -- Native care by another source during the one-second animation.
            assert(peer.components.farmplanttendable:TendTo())
        end
        while at<#s.history do
            at=at+1
            local r=s.history[at]
            if r.action=="TEND_MARKED_CROP" then
                if r.event=="step" then
                    assert(r.trace.guid~=peer.GUID)
                    own=own+1
                elseif r.reason=="crop no longer needs tending" then skipped=skipped+1
                elseif r.event=="failed" then failed=failed+1 end
            end
        end
        if s.playerOrder~=current or GetTime()-begun>60 then
            timer:Cancel()
            local ok=peer and skipped==1 and failed==0 and own>0 and not b.house.retry[peer] and s.playerOrder~=current
            print("[TendCase]","skipped",skipped,"confirmed",own,"failures",failed)
            print("[KitchenCase] "..(ok and "PASS" or "FAIL"),"cooking and shared crop care")
        end
    end)
end
local started=GetTime()
local asked=s.craftSerial or 0
local n,visits,delivered,peak=0,0,0,0
local early,all,first
local timer
local function status(msg)
    print("[KitchenCase] "..msg,"made",o.made,"peak",peak,"first",first,"all",all,"pantry",visits,
        "chill",delivered,"early",early,"asked",(s.craftSerial or 0)-asked,"duration",GetTime()-started)
end
timer=TheWorld:DoPeriodicTask(FRAMES,function()
    local active=0
    for _,pot in ipairs(pots) do
        local st=pot.components.stewer
        if st:IsCooking() then active=active+1 end
    end
    peak=math.max(peak,active)
    if o.made and not first then first=GetTime()-started end
    if o.made==8 and not all then all=GetTime()-started;status("started") end
    while n<#s.history do
        n=n+1
        local r=s.history[n]
        if r.event=="step" and r.task=="player_order" then
            if r.action=="HARVEST_ORDERED_DISH" and not all then early=true end
            if r.action=="CHILL_ORDERED_DISH" then delivered=delivered+1 end
            if r.action and r.action:find("^WITHDRAW_") then visits=visits+1 end
        end
    end
    if s.playerOrder~=o or GetTime()-started>125 or (s.craftSerial or 0)~=asked then
        timer:Cancel()
        rec.Note=note
        print("[MenuTrace] width",width,"matched",receipts)
        local ok=width==8 and receipts==8 and all and peak==8 and not early and visits==2 and delivered==1 and (s.craftSerial or 0)==asked
            and fridge.components.container:Has("dragonpie",8) and s.playerOrder~=o
        status(ok and "stored" or "FAIL")
        if ok then checkTending() end
    end
end)
TheSim:SetTimeScale(2)
