-- A shadow hand creeping to the hearth is seen by night and answered (SV1).
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local src=io.open("autonomous_wickerbottom/scripts/wicker_survival.lua"):read("*a")
local a=src:find("function Survival.ShadowHand(house)",1,true)
local b=src:find("-- An unlit pit supplies no light",a,true)
local lit=true
local function P(x,z) return setmetatable({x=x,z=z},{__index={DistSq=function(s,o) return (s.x-o.x)^2+(s.z-o.z)^2 end,
    Dist=function(s,o) return math.sqrt((s.x-o.x)^2+(s.z-o.z)^2) end,Get=function(s) return s.x,0,s.z end},
    __add=function(p,q) return P(p.x+q.x,p.z+q.z) end,__sub=function(p,q) return P(p.x-q.x,p.z-q.z) end,__mul=function(p,k) return P(p.x*k,p.z*k) end}) end
_G.P=P
local env=setmetatable({Survival={},WARMTH={firepit=true},COOLING={},activeFire=function() return lit end,Dark={HearthRadius=function() return 10 end},
    ACTIONS={WALKTO={}},BufferedAction=function(_,_,_,_,q) return {q=q} end},{__index=_G})
package.loaded.wicker_field_safety={SafeLeg=function() return true end}
package.loaded.wicker_combat_movement={Speed=function() return 6 end}
local covered=true
env.Dark.CoveredLeg=function(_,from,to,seconds)
    assert(seconds>=from:Dist(to)/6)
    return covered
end
local here=P(3,0)
local fire={prefab="firepit",IsValid=function() return true end,GetPosition=function() return P(0,0) end}
local hand={fire=fire,at=P(8.5,0),IsValid=function() return true end};hand.GetPosition=function() return hand.at end
TheWorld={state={isnight=true},Map={IsPassableAtPoint=function() return true end}}
TheSim={FindEntities=function() return {hand} end}
local chunk=assert(loadstring(src:sub(a,b-1).."\nreturn chaseHand"));setfenv(chunk,env)
local chase=chunk()
local went
local house={actor={GetPosition=function() return here end,IsNear=function() return true end},submit=function(w) went=w end}
assert(env.Survival.ShadowHand(house)==hand,"within a step of the lit ground")
hand.at=P(14,0);assert(not env.Survival.ShadowHand(house),"one out of reach is left alone");hand.at=P(8.5,0)
assert(chase(house,hand)==true and math.abs(went.q.x-7)<.01,"no farther out than the fire lights")
assert(went.validfn())
covered=false
assert(not went.validfn() and not chase(house,hand),"two lit fires cannot justify a dark crossing")
covered=true
here=P(7,0);went=nil
assert(chase(house,hand)=="continue" and not went,"she waits at the edge of the light")
hand.at=P(2,0);assert(chase(house,hand)==true and went.q.x==2,"straight at it")
hand.dissipating=true;assert(not env.Survival.ShadowHand(house));hand.dissipating=nil
lit=false;assert(not env.Survival.ShadowHand(house),"nothing left to guard");lit=true
TheWorld.state.isnight=false;assert(not env.Survival.ShadowHand(house))
print("PASS the shadow hand is driven off the fire")
