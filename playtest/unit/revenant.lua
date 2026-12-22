-- The capture event alone, an older cage, another owner's pickup and
-- merely beginning GIVE must never grant credit.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local function yes() return true end
local function no() return false end
GetTime=function() return 7 end
local floor={}
TheSim={FindEntities=function() return floor end}
local bound
package.loaded.wicker_commitment_live={Bound=function(i) return i==bound end,Bind=function(_,i) bound=i end}
package.loaded.wicker_combat_wag={Thermal=no,DefendConstruction=no,Drones=function() return 1,5 end,
    Build=function(h,f,_,i) assert(i==f.item and i==bound.expected) f.given=true return true end}
package.loaded.wicker_combat_gear={DarkHelm=yes}
ACTIONS={PICKUP={}}
EQUIPSLOTS={HEAD=1}
BufferedAction=function(_,i) return {target=i,AddSuccessAction=function(act,fn) act.done=fn end} end
local R=require("wicker_combat_revenant")
local a={GetPosition=function() return {x=0,z=0} end,sg={HasStateTag=no},components={inventory={CanAcceptCount=function() return 1 end}}}
local h_action
local h={actor=a,submit=function(act) h_action=act end}
local function cage()
    local i={prefab="gestalt_cage_filled3",IsValid=yes,HasTag=no,GetTimeAlive=function() return 0 end,components={}}
    i.components.inventoryitem={GetGrandOwner=function() return i.holder end}
    return i
end
local function capture(n,site)
    local v,c,empty,act={},{},{IsValid=yes},BufferedAction()
    if site then R.Start(c,a,site) end
    bound,floor=v,{cage()}
    R.Arm(c,a,v,empty,act)
    R.Captured(c,v,a)
    assert(R.Update(c,a)==nil)
    empty.IsValid=no
    for i=1,n do floor[#floor+1]=cage() end
    act.done()
    return c,floor[2]
end
local c=capture(0)
assert(R.Update(c,a)=="no captured cage")
c=capture(2)
assert(R.Update(c,a)=="ambiguous captured cage")
local i
c,i=capture(1)
assert(R.Work(h,c) and h_action.target==i and h_action.validfn())
i.holder={}
assert(not h_action.validfn() and R.Update(c,a)=="lost captured cage")
c,i=capture(1)
assert(R.Work(h,c))
i.holder=a
assert(not R.Update(c,a))
h_action.done()
assert(R.Update(c,a)=="victory")
local m={workstation={IsValid=yes},wagboss={IsValid=yes,IsSocketed=no},lever={IsValid=yes,HasTag=no},GetStateString=function() return "LEVER" end}
c,i=capture(1,m)
assert(R.Work(h,c))
i.holder=a
h_action.done()
assert(not R.Update(c,a) and c.revenantStep=="deliver")
m.wagboss.expected=i
assert(R.Work(h,c) and not R.Update(c,a))
m.wagboss.IsSocketed=yes
assert(not R.Update(c,a))
m.lever.extended=true
assert(R.Update(c,a)=="victory")
