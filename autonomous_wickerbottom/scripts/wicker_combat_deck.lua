-- Distances are measured anew on the current moving platform. Only a
-- native oar stroke can move it. Never use a land dodge to leave the deck.
local Live=require("wicker_commitment_live")
local Cave=require("wicker_combat_cave")
local Gear=require("wicker_combat_gear")
local Nav=require("wicker_land_navigation")
local Keep=require("wicker_keepout")
local D={}
function D.wait(reason) return false,reason,.1,"combat_cooldown" end
function D.aboard(a,b)
    return b and b:IsValid() and b.components.boatphysics and b.components.hullhealth
        and b.components.health and not b.components.health:IsDead() and a:GetCurrentPlatform()==b
end
function D.safe(a,b,p)
    return D.aboard(a,b) and b:GetPosition():Dist(p)<b:GetPhysicsRadius(4)-.55
        and TheWorld.Map:GetPlatformAtPoint(p.x,p.z)==b and Nav.Leg(a,a:GetPosition(),p,true)
end
function D.step(h,f,p,step)
    local a,b=f.a,f.boat
    if not D.safe(a,b,p) or a:GetPosition():Dist(p)<.5 then return D.wait("checking the deck") end
    local act=BufferedAction(a,nil,ACTIONS.WALKTO,nil,p)
    local deadline=GetTime()+1
    act.validfn=function()
        return GetTime()<deadline and Live.Bound(f.v) and D.safe(a,b,act:GetActionPoint() or p)
    end
    return Cave.submit(h,f,act,step)
end
function D.leak(b)
    local hull=b.components.hullhealth
    for _,leaks in ipairs({hull.leak_indicators,hull.leak_indicators_dynamic}) do
        for _,leak in pairs(leaks) do
            if leak:IsValid() and leak:HasTag("boat_leak") then return leak end
        end
    end
end
function D.patch(h,f,leak)
    if f.patching and GetTime()<f.patching then return D.wait("waiting for the patch to seal") end
    local patch=Cave.find(h,function(i) return i.prefab=="boatpatch" or i.prefab=="boatpatch_kelp" end)
    if not patch then f.failed="no patch left" return D.wait(f.failed) end
    local act=BufferedAction(f.a,leak,ACTIONS.REPAIR_LEAK,patch)
    act.validfn=function()
        return Live.Bound(f.v) and D.aboard(f.a,f.boat) and leak:IsValid() and leak:HasTag("boat_leak")
            and leak:GetCurrentPlatform()==f.boat and Gear.CanSpend(h,patch)
    end
    act:AddSuccessAction(function() f.patching=GetTime()+.55 end)
    return Cave.submit(h,f,act,"DECK_PATCH")
end
function D.steering(delta,velocity,stop)
    local d=delta:Length()
    if d<.01 then return end
    local speed=math.min(3,math.max(.38,(d-stop)*.36))
    local impulse=delta*(speed/d)-velocity
    if d<=stop or impulse:Length()<.18 then return end
    return impulse:GetNormalized()
end
-- Small course corrections for the last few metres. Do not row into
-- a stack, shore or another ship when a knockback changed the approach.
function D.clear(b,from,dir,quarry)
    local p=from+dir*(b:GetPhysicsRadius(4)+2)
    if Keep.Blocks(from,p) or not TheWorld.Map:IsOceanAtPoint(p:Get()) then return false end
    for _,o in ipairs(TheSim:FindEntities(p.x,0,p.z,5,nil,{"INLIMBO","FX"},{"BLOCKER","boat","seastack"})) do
        if o~=b and not (quarry and o:HasTag("seastack")) and p:Dist(o:GetPosition())<o:GetPhysicsRadius(1)+1.3 then return false end
    end
    return true
end
function D.lower(h,f)
    local b=f.boat
    local p=b:GetPosition()
    for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,b:GetPhysicsRadius(4)+1,nil,{"INLIMBO","burnt"})) do
        local anchor=v.components.anchor
        if anchor and anchor.boat==b and not anchor.is_anchor_lowered and not anchor.is_anchor_transitioning then
            local act=BufferedAction(f.a,v,ACTIONS.LOWER_ANCHOR)
            act.validfn=function() return Live.Bound(f.v) and D.aboard(f.a,b) and anchor.boat==b and not anchor.is_anchor_lowered end
            return Cave.submit(h,f,act,"DECK_LOWER")
        end
    end
end
function D.row(h,f,q,stop,quarry)
    local a,b=f.a,f.boat
    local at=b:GetPosition()
    local p=b.components.boatphysics
    local dir=D.steering(q-at,Vector3(p.velocity_x,0,p.velocity_z),stop)
    if not dir or f.lastRow and GetTime()-f.lastRow<.52 then return D.wait("coasting") end
    for _,v in ipairs(TheSim:FindEntities(at.x,0,at.z,b:GetPhysicsRadius(4)+1,nil,{"INLIMBO","burnt"})) do
        if v:GetCurrentPlatform()==b and v.components.anchor and v.components.anchor.is_anchor_lowered then
            return Cave.submit(h,f,BufferedAction(a,v,ACTIONS.RAISE_ANCHOR),"DECK_RAISE")
        end
    end
    local oar=Cave.find(h,function(i) return i.components.oar~=nil end)
    if not oar then f.failed="lost oar" return D.wait(f.failed) end
    if not Cave.equip(h,oar) then return D.wait("holding the oar") end
    local heading
    for _,k in ipairs({0,1,-1,2,-2,3,-3}) do
        local c,s=math.cos(k*math.pi/6),math.sin(k*math.pi/6)
        local vec=Vector3(dir.x*c-dir.z*s,0,dir.z*c+dir.x*s)
        if D.clear(b,at,vec,quarry) then heading=vec break end
    end
    if not heading then return D.wait("blocked channel") end
    local act=BufferedAction(a,nil,ACTIONS.ROW,oar,a:GetPosition()+heading*(b:GetPhysicsRadius(4)+4))
    act.validfn=function()
        return Live.Bound(f.v) and D.aboard(a,b) and D.clear(b,b:GetPosition(),heading,quarry)
            and a.components.inventory:GetEquippedItem(EQUIPSLOTS.HANDS)==oar and Gear.CanSpend(h,oar)
    end
    f.lastRow=GetTime()
    return Cave.submit(h,f,act,"DECK_ROW")
end
function D.pick(h,f,i)
    local a,b=f.a,f.boat
    local center,q=b:GetPosition(),i:GetPosition()
    local r=b:GetPhysicsRadius(4)
    -- A floating bill can ride the bow at radius + .65. Rowing keeps
    -- pushing it away. Approach the near rail and use vanilla pickup.
    if center:Dist(q)>r+1 then return D.row(h,f,q,r+.8) end
    if center:Dist(q)>r and not a:IsNear(i,1.65) then
        local rail=center+(q-center):GetNormalized()*(r-.62)
        -- WALKTO stops short. If she is already there, hand off the
        -- remaining step to PICKUP with its native extra water reach.
        if a:GetPosition():Dist(rail)>=.5 then
            if D.safe(a,b,rail) then return D.step(h,f,rail,"DECK_RAIL") end
            if not a:IsNear(i,2.1) then
                -- A winch or mast can block a straight walk to the bow.
                local u=(q-center):GetNormalized()
                for _,angle in ipairs({.3,-.3,.6,-.6}) do
                    local c,s=math.cos(angle),math.sin(angle)
                    local side=center+Vector3(c*u.x-s*u.z,0,c*u.z+s*u.x)*(r-.62)
                    if D.safe(a,b,side) then
                        if a:GetPosition():Dist(side)<.5 then break end
                        return D.step(h,f,side,"DECK_RAIL")
                    end
                end
                if not a:IsNear(i,3) then return D.wait("blocked rail") end
            end
        end
    end
    local act=BufferedAction(a,i,ACTIONS.PICKUP)
    act.validfn=function()
        return Live.Bound(f.v) and D.aboard(a,b) and i:IsValid() and not i.components.inventoryitem.owner
            and b:GetPosition():Dist(i:GetPosition())<=r+1.1
    end
    return Cave.submit(h,f,act,"DECK_RECOVER")
end
return D
