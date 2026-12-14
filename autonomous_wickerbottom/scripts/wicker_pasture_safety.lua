local Pen=require("wicker_beefalo_pen")
local Pasture={Sight=21}
local SIGHT=Pasture.Sight
local OMIT={"INLIMBO","FX","NOCLICK","outofreach","playerghost"}
local TAGS={"fertilizer","beefalo","_combat","fire"}
local function loose(v)
    return v:IsValid() and v.prefab=="poop" and not v:IsInLimbo() and v.components.inventoryitem and not v.components.inventoryitem.owner
end
local function scene(h)
    local actor=h.actor
    local pos=actor:GetPosition()
    local old=h.pastureSight
    local shade=require("wicker_brightshade")
    if old and GetTime()<old.untilTime and old.from:DistSq(pos)<9 and old.shade==shade.Revision() then return old end
    local view={from=pos,untilTime=GetTime()+1.5,droppings={},cows={},dangers={},shade=shade.Revision()}
    for _,v in ipairs(TheSim:FindEntities(pos.x,0,pos.z,SIGHT,nil,OMIT,TAGS)) do
        if v~=actor and v:IsValid() then
            local cow=v.prefab=="beefalo"
            if cow then view.cows[#view.cows+1]=v end
            if loose(v) then view.droppings[#view.droppings+1]=v end
            if cow or v:HasTag("fire") or not shade.Frozen(v) and (v:HasTag("hostile") or v:HasTag("werepig")
                or v.components.combat and v.components.combat.target==actor) then
                view.dangers[#view.dangers+1]=v
            end
        end
    end
    h.pastureSight=view
    return view
end

-- Check both the destination and the approach to it. Starting within a danger
-- radius still permits a step away from the animal.
local function clearance(h,to,picking)
    local from=h.actor:GetPosition()
    local dx,dz=to.x-from.x,to.z-from.z
    local length=dx*dx+dz*dz
    for _,v in ipairs(scene(h).dangers) do
        if v:IsValid() and (v.prefab~="beefalo" or Pen.UnsafeCow(v)) then
            local p=v:GetPosition()
            local u=length>0 and math.max(0,math.min(1,((p.x-from.x)*dx+(p.z-from.z)*dz)/length)) or 0
            local x,z=from.x+u*dx-p.x,from.z+u*dz-p.z
            local radius=v.prefab=="beefalo" and TUNING.BEEFALO_TARGET_DIST+4 or 9
            local start=from:DistSq(p)
            local finish=to:DistSq(p)
            if x*x+z*z<math.min(start-.01,radius^2) or finish<radius^2 and (picking or finish<=start+.1) then return false end
        end
    end
    return true
end

function Pasture.SafePickup(h,v)
    return loose(v) and h.actor:GetPosition():DistSq(v:GetPosition())<=SIGHT^2 and clearance(h,v:GetPosition(),true)
end

Pasture.Loose,Pasture.Scene,Pasture.Clearance=loose,scene,clearance
return Pasture
