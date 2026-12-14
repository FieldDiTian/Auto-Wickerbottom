-- Run from the project root with Lua 5.1.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path

local Dark=require("wicker_dark")
local Forage=require("wicker_field_safety")
local Lights=require("wicker_equipped_light")
local function yes() return true end
local function no() return false end
local Vec={}
Vec.__index=Vec
function Vector3(x,y,z) return setmetatable({x=x,y=y,z=z},Vec) end
function Vec:Get() return self.x,self.y,self.z end
function Vec.__add(a,b) return Vector3(a.x+b.x,0,a.z+b.z) end
function Vec.__sub(a,b) return Vector3(a.x-b.x,0,a.z-b.z) end
function Vec.__mul(v,n) return Vector3(v.x*n,0,v.z*n) end
function Vec:LengthSq() return self.x*self.x+self.z*self.z end
function Vec:GetNormalized() return self*(1/math.sqrt(self:LengthSq())) end
function Vec:DistSq(v) return (self-v):LengthSq() end
function Vec:Dist(v) return math.sqrt(self:DistSq(v)) end

local world,ambient={},no
local point=Vector3(0,0,0)
TheSim={FindEntities=function() return world end,GetLightAtPoint=function(_,x,_,z)
    return ambient(x,z) and .25 or 0
end}
TheWorld={state={isnight=true},HasTag=no,Map={IsPassableAtPoint=yes,IsPointNearHole=no},Pathfinder={IsClear=yes}}
Forage.SafePoint=yes
local inv={equipslots={}}
local actor={components={inventory=inv,locomotor={pathcaps={},GetRunSpeed=function() return 5 end},
    temperature={overheattemp=70,temp=24,GetCurrent=function(c) return c.temp end}},GetPosition=function() return point end}
function actor:IsInLight() return ambient(point.x,point.z) end
Lights.Active=function(_,item) return item.active end
package.loaded.wicker_perish={PerishRate=function(source,item,owner)
    assert(owner==source and item.components.perishable)
    return .25
end}
local received,failed
local house={actor=actor,available=yes,failed=function(_,key) failed=key end,submit=function(a) received=a end}
ACTIONS={WALKTO={}}
function BufferedAction(doer,target,id,item,p)
    assert(doer==actor and target==nil and id==ACTIONS.WALKTO and not item)
    return {point=p,AddSuccessAction=function(a,f) a.succeed=f end,AddFailAction=function(a,f) a.fail=f end}
end
local function stock(name,x,tags)
    local v={GUID=#world+1,prefab=name,pos=Vector3(x,0,0),tags=tags or {},components={},IsValid=yes,IsAsleep=no}
    function v:HasTag(k) return self.tags[k] end
    function v:GetPosition() return self.pos end
    function v:GetPhysicsRadius(default) return default end
    world[#world+1]=v
    return v
end
local function fuel(n)
    return {currentfuel=n,rate=1,consuming=true,rate_modifiers={Get=function() return 1 end},
        IsEmpty=function(f) return f.currentfuel<=0 end}
end
local function emitter(v,r)
    v.Light={radius=r,on=true,IsEnabled=function(l) return l.on end,GetCalculatedRadius=function(l) return l.radius end}
end
local torch=stock("torch",0)
torch.components.fueled=fuel(40)
torch.active=true
inv.equipslots.hands=torch
local hat=stock("minerhat",0)
hat.components.fueled=fuel(40)
inv.equipslots.head=hat
assert(Dark.NeedsEquippedLight(actor,torch,{prefab="umbrella",components={}}),
    "a dark but fueled miner hat cannot replace the player's last live light")
hat.active=true
assert(not Dark.NeedsEquippedLight(actor,torch,{prefab="umbrella",components={}}))
hat.active=false
-- Gear without fuel, such as the Celestial Crown, is judged the same way.
local crown=stock("alterguardianhat",0)
inv.equipslots.head=crown
assert(Dark.NeedsEquippedLight(actor,torch,{prefab="pickaxe",components={}}))
assert(not Dark.NeedsEquippedLight(actor,torch,crown),"light for light is a fair swap")
crown.active=true
assert(not Dark.NeedsEquippedLight(actor,torch,nil),"the crown still lights her")
inv.equipslots.head=hat

ambient=yes
local player=stock("wilson",1)
local portable=stock("lanternlight",1)
emitter(portable,20)
assert(not Dark.AtRainRefuge(actor) and not Dark.RainRefuge(house),"teammate's lantern and our torch cannot support a hand swap")

local pit=stock("firepit",15,{structure=true,campfire=true})
local glow=stock("firefx_light",15)
emitter(glow,10)
local b={on=false,IsBurning=function(self) return self.on end,fxchildren={{components={firefx={light=glow}}}}}
pit.components.burnable=b
pit.components.fueled=fuel(22)
assert(not Dark.RainRefuge(house),"an extinguished firepit does not qualify in a bright area")
b.on=true
pit.components.fueled.rate=2
assert(not Dark.RainRefuge(house),"use current rain fuel rate rather than raw fuel")
pit.components.fueled.currentfuel=100
glow.IsAsleep=yes
assert(not Dark.RainRefuge(house),"do not attribute torch-only brightness to a sleeping fire FX")
glow.IsAsleep=no
local plan=assert(Dark.RainRefuge(house))
assert(not plan.here and plan.source==pit and plan.distance>0 and plan.seconds==50)
assert(Dark.WorkRainRefuge(house,plan) and received.wickerStep=="REACH_RAIN_LIGHT" and received.validfn())
assert(inv.equipslots.hands==torch and not Dark.AtRainRefuge(actor),"retain torch until the measured fixed light covers this position")
b.on=false
assert(not received.validfn(),"teammate puts the fire out during approach")
b.on=true
TheWorld.Pathfinder.IsClear=no
assert(not Dark.RainRefuge(house) and not received.validfn())
TheWorld.Pathfinder.IsClear=yes
point=plan.point
received.succeed()
assert(received.wickerEffect and Dark.RainRefuge(house).here and not Dark.WorkRainRefuge(house,Dark.RainRefuge(house)))
assert(not failed,"an arrived actor can hold without another WALKTO")
glow.Light.radius=.3
assert(not Dark.AtRainRefuge(actor),"a shrinking campfire cannot borrow brightness from a held torch")
glow.Light.radius=10
ambient=no
assert(not Dark.AtRainRefuge(actor),"source existence alone cannot substitute for the field and LightWatcher")
point=Vector3(0,0,0)
ambient=function(x) return x<2 or x>9 end
inv.equipslots={}
assert(not Dark.RainRefuge(house),"do not cross an unlit gap on foot without personal light")
inv.equipslots.hands=torch
torch.components.fueled.currentfuel=.2
assert(not Dark.RainRefuge(house),"torch must last the trip")
torch.components.fueled.currentfuel=40
assert(Dark.RainRefuge(house),"an already active equipped torch covers the approach")
inv.equipslots={}
ambient=yes
assert(Dark.RainRefuge(house),"a continuously lit route can be walked without a portable lamp")
Forage.SafePoint=function(_,p) return p.x<4 or p.x>11 end
assert(not Dark.RainRefuge(house),"avoid actual danger between the actor and the hearth")
Forage.SafePoint=yes

world={}
point=Vector3(3,0,0)
local star=stock("stafflight",6,{staffstar=true})
emitter(star,14)
local lifetime=15
star.components.timer={GetTimeLeft=function(_,name) assert(name=="extinguish");return lifetime end}
assert(not Dark.AtRainRefuge(actor),"the dwarf star is about to extinguish")
lifetime=40
assert(Dark.AtRainRefuge(actor))
star.components.heater={GetHeat=function() return 100 end,IsExothermic=yes,IsEndothermic=no}
actor.components.temperature.temp=68
assert(not Dark.AtRainRefuge(actor),"a player close to overheating should not hold by a dwarf star")
actor.components.temperature.temp=24
star._killed=true
assert(not Dark.AtRainRefuge(actor),"the dying animation can still emit light")
star._killed=nil
star.prefab="staffcoldlight"
star.components.heater={GetHeat=function() return -100 end,IsExothermic=no,IsEndothermic=yes}
assert(Dark.AtRainRefuge(actor),"a lasting polar light can serve as a refuge")
actor.components.temperature.temp=3
assert(not Dark.AtRainRefuge(actor),"reject a polar light that would worsen near-freezing body temperature")
actor.components.temperature.temp=24
world={}
local lamp=stock("mushroom_light2",4,{structure=true})
emitter(lamp,6)
local bulb=stock("lightbulb",4,{lightbattery=true})
bulb.components.perishable={perishremainingtime=.75}
lamp.components.container={slots={[2]=bulb}}
assert(not Dark.AtRainRefuge(actor),"reject a mushroom light about to lose its battery")
bulb.components.perishable.perishremainingtime=10
assert(Dark.AtRainRefuge(actor))
lamp.prefab="winona_spotlight"
assert(not Dark.AtRainRefuge(actor),"a moving spotlight beam is not a fixed source")
lamp.tags.lantern_post=true
assert(Dark.AtRainRefuge(actor),"lit stock lantern posts share the battery rules")
lamp.components.container.slots={}
assert(not Dark.AtRainRefuge(actor),"recheck power if another player removed the bulb")
print("PASS rain refuge: fixed light attribution, routes, fuel deadlines, mushroom lights, stars and interrupted native walks")
