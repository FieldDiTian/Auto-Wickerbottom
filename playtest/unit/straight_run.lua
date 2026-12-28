-- With the Deerclops after her she runs one straight line, not back round
-- toward home: each turn gave the lead away until she froze (E05).
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local V={};V.__index=V
function Vector3(x,y,z) return setmetatable({x=x,y=y or 0,z=z or 0},V) end
function V.__add(a,b) return Vector3(a.x+b.x,0,a.z+b.z) end
function V.__sub(a,b) return Vector3(a.x-b.x,0,a.z-b.z) end
function V.__mul(a,n) return Vector3(a.x*n,0,a.z*n) end
function V:Dist(b) return math.sqrt((self.x-b.x)^2+(self.z-b.z)^2) end
function V:DistSq(b) return self:Dist(b)^2 end
FRAMES=1/30
TUNING={DEERCLOPS_DAMAGE=150,DEERCLOPS_DAMAGE_PLAYER_PERCENT=.5}
EQUIPSLOTS={BODY="body",HANDS="hands",HEAD="head"}
ACTIONS={WALKTO={},EQUIP={}}
local clock=100
function GetTime() return clock end
TheWorld={state={iswinter=true,isday=true}}
TheSim={FindEntities=function() return {} end}
local function stub(name,t) package.preload[name]=function() return setmetatable(t or {},{__index=function() return function() return false end end}) end end
for _,n in ipairs({"wicker_combat","wicker_retreat","wicker_combat_duel","wicker_combat_targets","wicker_combat_movement","wicker_combat_gear","wicker_dark","wicker_light_gear","wicker_survival","wicker_brightshade"}) do stub(n) end
stub("wicker_land_navigation",{Leg=function() return true end,Clearance=function() return true end})
function BufferedAction(_,_,action,_,point) return {action=action,point=point} end
local Response=require("wicker_combat_response")
local at,there=Vector3(40,0,0),Vector3(30,0,0)
local actor={prefab="wickerbottom",components={temperature={rate=-.2,GetCurrent=function() return 12 end},health={currenthealth=125},
    inventory={GetEquippedItem=function() end,itemslots={},FindItems=function() return {} end},locomotor={GetRunSpeed=function() return 6 end}}}
function actor:GetPosition() return at end
local boss={prefab="deerclops",sg={HasStateTag=function() return false end},components={combat={target=actor},health={currenthealth=3000,IsDead=function() return false end}}}
function boss:IsValid() return true end
function boss:GetPosition() return there end
local step
local home=Vector3(0,0,0)
local h={actor=actor,currentHome=function() return home end,available=function() return true end,submit=function(a) step=a.point end}
local first
for lap=1,12 do
    step=nil
    if not Response.Shake(h,boss) then break end
    assert(step,"with a leg to run")
    local dx,dz=step.x-at.x,step.z-at.z
    local d=math.sqrt(dx*dx+dz*dz)
    first=first or {x=dx/d,z=dz/d}
    assert(first.x*dx/d+first.z*dz/d>.7,"still the same way on leg "..lap)
    at=step
    there=there+(at-there)*(d*4.9/6/math.max(.01,there:Dist(at)))
    clock=clock+d/6
end
assert(first and at:Dist(there)>=24,"she runs until it is well behind")
print("PASS straight run from the Deerclops")
