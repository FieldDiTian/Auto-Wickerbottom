assert(TheNet:IsDedicatedOfflineCluster())
local w=TheWorld
local f=w.components.wicker_test_site.frame
local owner=w.components.wicker_survivor
local a=assert(owner.actor)
local function pt(x,z)
    return Vector3(f.x+x*f.dx-z*f.dz,0,f.z+x*f.dz+z*f.dx)
end
local function place(name,x,z)
    local obj=assert(SpawnPrefab(name))
    obj.Transform:SetPosition(pt(x,z):Get())
    return obj
end
local function stock(dest,name,n)
    local obj=assert(SpawnPrefab(name))
    if n then obj.components.stackable:SetStackSize(n) end
    assert(dest.components.container:GiveItem(obj))
    return obj
end
w:PushEvent("ms_setclocksegs",{day=16,dusk=0,night=0})
w:PushEvent("ms_setphase","day")
for _,v in ipairs(TheSim:FindEntities(f.x,0,f.z,54,nil,{"INLIMBO"})) do
    if v.components.container or v.prefab=="beefalo" or v.prefab=="birdcage" then v:Remove() end
end
local fridge=place("icebox",-5,2)
local salt=place("saltbox",-3,-2)
local shelf=place("bookstation",-9,4)
local book=stock(shelf,"book_gardening")
local other=stock(shelf,"book_horticulture")
local pies=stock(fridge,"dragonpie",8)
stock(salt,"meat",5)
local mark=pt(4,4)
local stage,order,started,uses,timer
local n=#owner.history
local opens,eats,takes,returns,errors=0,0,0,0,0
local function opened(_,data)
    if data.doer==a then opens=opens+1 end
end
fridge:ListenForEvent("onopen",opened)
salt:ListenForEvent("onopen",opened)
local feedback=require("wicker_feedback")
local send=feedback.Send
local reports,correct=0,false
feedback.Send=function(user,event,kind,id,title,reason,...)
    if user=="read-check" then
        reports=reports+1
        correct=event=="failed" and kind=="read" and title==book.prefab and reason:find("Not enough sanity",1,true)
            and reason:find(string.format("%.2f",a.components.sanity.current),1,true) and reason:find("76.75",1,true)
    end
    send(user,event,kind,id,title,reason,...)
end
local function request(i)
    stage,started=i,GetTime()
    a.components.hunger:SetPercent(.95)
    a.components.sanity:SetPercent(i==1 and .27 or .60)
    uses=book.components.finiteuses:GetUses()
    assert(require("wicker_player_orders").Scripted("read-check","read",{x=mark.x,z=mark.z,book=book.prefab}))
    order=assert(owner.playerOrder)
end
request(1)
timer=w:DoPeriodicTask(.1,function()
    if stage==0 then
        if not owner.reading then
            timer:Cancel()
            print("[ReadCase] PASS low sanity declined once, no food detour, exact book read at mark and returned, growth logged")
        elseif GetTime()-started>48 then
            timer:Cancel()
            print("[ReadCase] FAIL missing background receipt")
        end
        return
    end
    while n<#owner.history do
        n=n+1
        local r=owner.history[n]
        if r.task=="player_order" then
            if r.event=="step" then
                if r.action=="WITHDRAW_book_gardening" then takes=takes+1 end
                if r.action=="SHELVE_BOOK" then returns=returns+1 end
                if r.action=="EAT_SANITY_FOOD" then eats=eats+1 end
            elseif r.event=="failed" or r.event=="waiting" and (r.reason or ""):find("target changed",1,true) then
                errors=errors+1
            end
        end
    end
    local elapsed=GetTime()-started
    if owner.playerOrder and elapsed<48 then return end
    local cast=order.cast
    local ok=not owner.playerOrder and reports==1 and correct and errors==1 and opens==0 and eats==0
        and shelf.components.container:GetItemSlot(book) and shelf.components.container:GetItemSlot(other)
        and pies.components.stackable:StackSize()==8
    print("[ReadCase] stage",stage,elapsed,"opens",opens,"eats",eats,"takes",takes,"returns",returns,"failures",errors,"reports",reports)
    if ok and stage==1 and not cast and takes==0 and elapsed<4 and book.components.finiteuses:GetUses()==uses then
        request(2)
        return
    end
    if ok and stage==2 and cast and (cast.x-mark.x)^2+(cast.z-mark.z)^2<.04 and takes==1 and returns==1
        and cast.usesBefore-cast.usesAfter==1 and book.components.finiteuses:GetUses()<uses-.5 then
        assert(owner.reading and owner.reading.released)
        a.components.sanity:SetPercent(1)
        stage=0
        return
    end
    timer:Cancel()
    print("[ReadCase] FAIL",stage,owner.lastPlayerOrder)
end)
TheSim:SetTimeScale(2)
