-- Six perimeter drones trigger the Revenant. Only its new level-three
-- cage may finish this job. Entity references never cross a save.
local Live=require("wicker_commitment_live")
local W=require("wicker_combat_wag")
local Gear=require("wicker_combat_gear")
local R={}
local fights=setmetatable({},{__mode="k"})
local function valid(v) return v and v:IsValid() end
local function wait(s) return false,s,.1,"combat_cooldown" end
local function owner(i) return i.components.inventoryitem:GetGrandOwner() end

function R.Plan(a,m)
    if not (m and valid(m.workstation) and a:IsNear(m.workstation,12) and valid(m.wagboss)
        and m.wagboss.prefab=="wagboss_robot" and not m.wagboss:IsSocketed()
        and m:GetStateString()=="CONSTRUCT") then return end
    local inv=a.components.inventory
    if not inv:Has("gestalt_cage",1) or inv:Has("gestalt_cage_filled3",1) then return end
    local r,b=W.Drones(m)
    local _,one=inv:Has("gestalt_cage_filled1",1)
    local _,two=inv:Has("gestalt_cage_filled2",1)
    if r+b+one+two<6 or r+one==0 or b+two==0 then return end
    local helmet=inv:GetEquippedItem(EQUIPSLOTS.HEAD)
    return {revenantSite=m,key="lunar_revenant",chain={"alterguardian_phase1_lunarrift"},
        capture=true,armor=true,floor=.25,heal=120,phases={day=true,dusk=true,night=Gear.DarkHelm(a,helmet)}}
end

function R.Start(c,a,m)
    local f={a=a,c=c,m=m,robot=m.wagboss,at=GetTime()}
    fights[c]=f
    c.revenantStep="perimeter"
    Live.Bind(c,f.robot)
end

local function nearby(a)
    local p=a:GetPosition()
    return TheSim:FindEntities(p.x,0,p.z,1.2,{"gestalt_cage_filled"},{"INLIMBO"})
end

-- OnCaptured runs synchronously *before* vanilla removes the empty tool
-- and drops the filled one. Snapshot here, and diff on action success.
function R.Captured(c,v,a)
    local f=fights[c] or {a=a}
    fights[c]=f
    c.revenantStep,c.finale="capture",GetTime()
    f.at=GetTime()
    if not (Live.Bound(v) and f.v==v and f.a==a and f.act and valid(f.empty)) then
        f.failed="unattributed capture"
        return
    end
    f.before={}
    for _,i in ipairs(nearby(a)) do f.before[i]=true end
end

function R.Arm(c,a,v,empty,act)
    local f=fights[c] or {a=a}
    fights[c]=f
    f.v,f.empty,f.act=v,empty,act
    act:AddSuccessAction(function()
        if not (f.act==act and Live.Bound(v) and f.before and not valid(empty)) then return end
        local result
        for _,i in ipairs(nearby(a)) do
            if i.prefab=="gestalt_cage_filled3" and i:GetTimeAlive()==0 and not f.before[i] then
                if result then f.failed="ambiguous captured cage" return end
                result=i
            end
        end
        if not result then f.failed="no captured cage" return end
        f.item,f.before,f.act=result,nil,nil
        c.revenantStep="pickup"
        Live.Bind(c,result)
    end)
end

function R.Update(c,a)
    local f=fights[c]
    if not f or f.a~=a then return "lost capture context" end
    if f.failed then return f.failed end
    local step=c.revenantStep
    if GetTime()-f.at>(step=="perimeter" and 110 or step=="capture" and 2 or 45) then
        return "revenant "..tostring(step).." timeout"
    end
    if f.m and (not valid(f.robot) or f.m.wagboss~=f.robot or not valid(f.m.workstation)) then
        return "lost workstation"
    end
    if step=="perimeter" then
        local r,b=W.Drones(f.m)
        if f.robot:IsSocketed() then return "unexpected core" end
        if r+b==6 and r*b>0 then
            local spawner=TheWorld.components.lunaralterguardianspawner
            local v=spawner and spawner:GetGuardian()
            if valid(v) and v.prefab=="alterguardian_phase1_lunarrift" and a:IsNear(v,55) then
                c.revenantStep=nil
                return nil,v
            end
        end
    elseif step=="pickup" then
        if not valid(f.item) or owner(f.item) and owner(f.item)~=a then return "lost captured cage" end
        if f.picked and owner(f.item)==a then
            if not f.m then return "victory" end
            c.revenantStep,f.at="deliver",GetTime()
            Live.Bind(c,f.robot)
        end
    elseif step=="deliver" then
        if f.given then
            if f.robot:IsSocketed() and f.m:GetStateString()=="LEVER" and valid(f.m.lever)
                and f.m.lever.extended and not f.m.lever:HasTag("NOCLICK") then return "victory" end
        elseif not valid(f.item) or owner(f.item)~=a then return "lost core before delivery" end
    end
end

function R.Work(h,c)
    local f,a=fights[c],h.actor
    if not f or f.failed or a.sg:HasStateTag("busy") then return wait("awaiting cage") end
    if f.m and (c.revenantStep=="perimeter" or c.revenantStep=="deliver") then
        local act,why,delay,signal=W.DefendConstruction(h,f)
        if act or signal then return act,why,delay,signal end
        if W.Thermal(h,f,fights) then return true end
    end
    if c.revenantStep=="perimeter" then
        local r,b=W.Drones(f.m)
        if r+b<6 then return W.Build(h,f,true) end
    elseif c.revenantStep=="pickup" then
        local i=f.item
        local function allowed()
            return valid(i) and Live.Bound(i) and not owner(i) and not i:HasTag("NOCLICK")
                and a.components.inventory:CanAcceptCount(i,1)>0
        end
        if allowed() then
            local act=BufferedAction(a,i,ACTIONS.PICKUP)
            act.validfn,act.wickerStep,act.wickerDuelTarget=allowed,"REVENANT_PICKUP",i
            act:AddSuccessAction(function() f.picked=valid(i) and owner(i)==a end)
            h.submit(act)
            return true
        end
    elseif c.revenantStep=="deliver" and not f.given then
        return W.Build(h,f,false,f.item)
    end
    return wait("awaiting Revenant or installation")
end
return R
