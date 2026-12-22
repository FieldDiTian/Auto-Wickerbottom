-- A gate assignment, not proximity, authorizes spending the key and heart.
-- The live commitment owns the ritual, the tracked combatant and its drops.
local Gear=require("wicker_combat_gear")
local Live=require("wicker_commitment_live")
local Stalker=require("wicker_combat_stalker")
local Duel=require("wicker_combat_duel")
local M={}
local runs=setmetatable({},{__mode="k"})
local prizes={"thurible","armorskeleton","skeletonhat"}
local function item(a,k)
    return a.components.inventory:FindItem(function(i) return i.prefab==k end)
end
local function valid(v) return v and v:IsValid() end
local function owned(a,v)
    return valid(v) and v.components.inventoryitem:GetGrandOwner()==a
end
local function wait(s) return false,s,.2,"combat_cooldown" end
local function inRoom(a)
    return TheWorld:HasTag("cave") and a.components.areaaware and a.components.areaaware:CurrentlyInTag("Atrium")
end
local function site(a,gate,piece)
    local here,g=a:GetPosition(),gate:GetPosition()
    local angle=math.atan2(here.z-g.z,here.x-g.x)
    for _,r in ipairs({7,5.5,4}) do
        for _,turn in ipairs({0,.45,-.45,.9,-.9,1.5,-1.5,2,-2,math.pi}) do
            local pt=g+Vector3(math.cos(angle+turn),0,math.sin(angle+turn))*r
            if piece.components.deployable:CanDeploy(pt,nil,a) and Duel.ClearLeg(a,here,pt) then return pt end
        end
    end
end
local function supplies(a)
    local helm,caps=false,0
    local inv=a.components.inventory
    for _,i in ipairs(inv:FindItems(function()return true end)) do
        if i.prefab=="green_cap" and i.components.perishable:IsFresh() then
            caps=caps+i.components.stackable:StackSize()
        elseif Gear.DarkHelm(a,i) then helm=true end
    end
    if not helm and not Gear.DarkHelm(a,inv:GetEquippedItem(EQUIPSLOTS.HEAD)) then return "need dark helmet" end
    if caps<5 then return "need fresh green caps" end
    if not (item(a,"leafymeatsouffle") or item(a,"vegstinger") or item(a,"cactus_meat_cooked")) then return "need sanity food" end
end
function M.Plan(a,gate)
    if not inRoom(a) or not TheWorld.state.isnight then return nil,"need Atrium night" end
    local manager=TheWorld.components.stalkermanager
    if not manager or manager:StalkerExists() then return nil,"another stalker" end
    local p=a:GetPosition()
    local entities=TheSim:FindEntities(p.x,0,p.z,18,nil,{"INLIMBO"})
    if not gate then
        for _,v in ipairs(entities) do
            if v.prefab=="atrium_gate" and a:IsNear(v,12) then gate=v break end
        end
    end
    if not valid(gate) or gate.prefab~="atrium_gate" or not a:IsNear(gate,12) then return nil,"no nearby gate" end
    local key=item(a,"atrium_key")
    if not gate:IsWaitingForStalker() and not (key and gate.components.trader.enabled) then return nil,"inactive gate needs key" end
    local heart=item(a,"shadowheart")
    if not heart then return nil,"need ordinary heart" end
    local mound
    for _,v in ipairs(entities) do
        if v.prefab=="fossil_stalker" and gate:IsNear(v,8.5) then
            if mound or v.form~=1 or not v.moundsize then return nil,"ambiguous or malformed mound" end
            mound=v
        end
    end
    local need=8-(mound and mound.moundsize or 0)
    if need>0 and not a.components.inventory:Has("fossil_piece",need) then return nil,"missing fossils" end
    local why=supplies(a)
    if why then return nil,why end
    local pt=mound and mound:GetPosition() or site(a,gate,item(a,"fossil_piece"))
    if not pt then return nil,"no fossil site by gate" end
    return {key="ancient_fuelweaver",chain={"stalker_atrium"},floor=.3,armor=true,heal=150,phases={night=true},
        atrium={gate=gate,key=key,heart=heart,mound=mound,pt=pt,cave=true,drops={},active=gate:IsWaitingForStalker()}},gate
end
function M.Start(c,f)
    c.atriumStep="assemble"
    runs[c]=f
    Live.Bind(c,f.gate)
end
function M.Died(c,v)
    local f=runs[c]
    if not f or f.boss~=v then return false end
    c.atriumStep="recover"
    f.dead=GetTime()
    Live.Hook(c,v,"loot_prefab_spawned",function(_,d)
        local i=d and d.loot
        if i then f.drops[i.prefab]=i end
    end)
    return true
end
function M.Update(c,a)
    local f=runs[c]
    if not f then return "recheck Atrium" end
    if f.dead then
        if GetTime()-f.dead>65 then return "Atrium rewards missing" end
        for _,name in ipairs(prizes) do
            local i=f.drops[name]
            if not owned(a,i) then
                if i and (not valid(i) or i.components.inventoryitem.owner) then return "Atrium reward taken" end
                if i then Live.Bind(c,i) end
                return
            end
        end
        return "victory"
    end
    if not valid(f.gate) or not inRoom(a) then return "left Atrium" end
    local v=TheWorld.components.stalkermanager:GetStalker()
    if v then
        if not f.given or v.prefab~="stalker_atrium" or f.gate.components.entitytracker:GetEntity("stalker")~=v
            or valid(f.mound) then return "wrong gate summon" end
        f.boss=v
        c.atriumStep=nil
        return nil,v
    end
    if f.given then
        if GetTime()-f.given>3 then return "missing Fuelweaver" end
        return
    end
    if not TheWorld.state.isnight or GetTime()-c.since>60 then return "ritual window closed" end
    if not owned(a,f.heart) then return "lost heart" end
    if not f.gate:IsWaitingForStalker() then
        if f.active or not owned(a,f.key) then return "gate inactive" end
        return
    end
    f.active=true
    if f.mound then
        if not valid(f.mound) or f.mound.form~=1 or not f.gate:IsNear(f.mound,8.5) then return "wrong gate mound" end
    elseif f.placed then
        for _,e in ipairs(TheSim:FindEntities(f.pt.x,0,f.pt.z,.7)) do
            if e.prefab=="fossil_stalker" and e.moundsize==1 then
                if f.mound then return "ambiguous gate mound" end
                f.mound=e
            end
        end
    end
end
function M.Work(h,c)
    local f,a=runs[c],h.actor
    if not f then return wait("checking gate") end
    if f.dead then
        for _,name in ipairs(prizes) do
            local i=f.drops[name]
            if valid(i) and not owned(a,i) and not i.components.inventoryitem.owner and a.components.inventory:CanAcceptCount(i,1)>0 then
                local function ready()
                    return Live.Get(c)~=nil and valid(i) and not i.components.inventoryitem.owner and a.components.inventory:CanAcceptCount(i,1)>0
                end
                if h:action(i,ACTIONS.PICKUP,nil,ready,function()return owned(a,i)end,"ATRIUM_RECOVER") then return true end
            end
        end
        return wait("waiting for Fuelweaver drops")
    end
    if not f.active then
        local function ready()
            return Live.Bound(f.gate) and owned(a,f.key) and Gear.CanSpend(h,f.key) and valid(f.gate)
                and not f.gate:IsWaitingForStalker() and inRoom(a) and TheWorld.state.isnight
                and not TheWorld.components.stalkermanager:StalkerExists()
        end
        if h:action(f.gate,ACTIONS.GIVE,f.key,ready,function()
            return valid(f.gate) and f.gate:IsWaitingForStalker() and not owned(a,f.key)
        end,"ATRIUM_KEY") then return true end
        return wait("checking key socket")
    end
    return Stalker.Assemble(h,c,f)
end
return M
