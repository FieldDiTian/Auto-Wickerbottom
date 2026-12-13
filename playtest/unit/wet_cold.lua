-- Exercise preparation through the same survival hooks the server brain calls.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local function pt(x,z)
    local p={x=x,y=0,z=z or 0}
    function p:Get() return self.x,0,self.z end
    function p:DistSq(q) return (self.x-q.x)^2+(self.z-q.z)^2 end
    function p:Dist(q) return math.sqrt(self:DistSq(q)) end
    return p
end
function Vector3(x,y,z) return pt(x,z) end
EQUIPSLOTS={HEAD="head"}
SEASONS={WINTER="winter"}
ACTIONS={EQUIP={id="EQUIP"},WALKTO={id="WALKTO"}}
function BufferedAction(actor,target,action,item,point) return {action=action,point=point} end
local reachable=true
TheWorld={state={isday=true},Map={IsAboveGroundAtPoint=function() return true end,IsPointNearHole=function() return false end},
    Pathfinder={IsClear=function() return reachable end}}
local fires={}
TheSim={FindEntities=function(_,x,y,z,r,must) return must and must[1]=="HASHEATER" and fires or {} end}
local temp={current=4,rate=-.8,delta=-12,GetCurrent=function(t) return t.current end}
local wet={pct=.65,GetMoisturePercent=function(w) return w.pct end}
local coat={prefab="winterhat",components={insulator={IsType=function(_,s) return s=="winter" end,GetInsulation=function() return 120 end},
    inventoryitem={},equippable={equipslot="head",IsRestricted=function() return false end}}}
local torch={prefab="minerhat",components={equippable={equipslot="head"}}}
local inv={items={coat},GetEquippedItem=function(i) return i.head end}
function inv:FindItems(pred) local choices={}; for _,v in ipairs(self.items) do if pred(v) then choices[#choices+1]=v end end;return choices end
local a={pos=pt(32),components={temperature=temp,moisture=wet,inventory=inv}}
function a:GetPosition() return self.pos end
function a:GetDistanceSqToInst(v) return self.pos:DistSq(v:GetPosition()) end
function a:IsNear(v,r) return self:GetDistanceSqToInst(v)<=r*r end
local issued
local h={actor=a,inventoryAction=function(_,v,action) issued={action=action,item=v};return true end,
    submit=function(action) issued=action end}
local C=require("wicker_wetcold")
local original=0
local S={PreparationReason=function() return "original" end,Prepare=function() original=original+1;return "original" end,
    Emergency=function() return "existing emergency" end}
local fallback=S
package.loaded.wicker_provisions={Reason=function(_,...)return fallback.PreparationReason(...)end,
    Work=function(_,...)return fallback.Prepare(...)end}
local policy=require("wicker_survival_policy")
local base={BaseEmergency=fallback.Emergency}
S={PreparationReason=function(...)return policy.Reason(base,...)end,
   Prepare=function(...)return policy.Prepare(base,...)end,
   Emergency=function(...)return policy.Emergency(base,...)end}
assert(C.Work and not C.Install and not base.Prepare)
assert(S.PreparationReason(h)=="wet and cooling toward freezing")
assert(S.Prepare(h,pt(0)) and issued.action==ACTIONS.EQUIP and issued.item==coat)
inv.head=coat
EQUIPSLOTS.HANDS="hands"
inv.GetEquippedItem=function(i,slot)return i[slot] end
local umbrella={prefab="umbrella",components={equippable={IsRestricted=function() return false end}}}
function h:held(id) if id=="umbrella" then return umbrella end end
function wet:GetWaterproofness() return 0 end
TheWorld.state.israining=true
assert(S.Prepare(h,pt(0)) and issued.item==umbrella,"keep the winter hat and stop accumulating rain wetness")
TheWorld.state.israining=false
assert(S.Prepare(h,pt(0)) and issued.wickerStep=="WET_COLD_RETURN" and issued.point.x<32 and issued.validfn())
local heater={prefab="firepit",IsValid=function() return true end,GetPosition=function() return pt(48) end,
    components={heater={GetHeat=function() return 90 end,IsExothermic=function() return true end}}}
fires={heater}
assert(S.Prepare(h,pt(0)) and issued.wickerStep=="WET_COLD_SEEK_HEAT" and issued.point.x>32)
reachable=false;assert(not S.Prepare(h,pt(0)));reachable=true
-- Don't remove the sole head light for insulation at night.
TheWorld.state.isday=false;inv.head=torch
assert(S.Prepare(h,pt(0)) and issued.action==ACTIONS.WALKTO)
-- Regression from the live star fixture. Survive_cold takes over at 0 degrees.
-- Home is LEFT of the actor and the local negative source lies to the left:
-- follow an actual confirmed path away to the RIGHT even below freezing.
temp.current=-.1
local star={prefab="staffcoldlight",IsValid=function() return true end,GetPosition=function() return pt(30) end,
    components={heater={GetHeat=function() return -100 end,IsEndothermic=function() return true end,
        GetHeatRadiusCutoff=function() return nil end}}}
fires={star}
assert(S.Emergency(h,"cold",nil,pt(0)) and issued.wickerStep=="WET_COLD_ESCAPE" and issued.validfn())
assert(issued.point.x>32 and issued.point:Dist(pt(30))>a.pos:Dist(pt(30)))
assert(S.Emergency(h,"pursuit",nil,pt(0))=="existing emergency")
reachable=false
assert(S.Emergency(h,"cold",nil,pt(0))=="existing emergency")
reachable=true
-- No takeover for safe daytime temperatures, dry actors, ongoing natural
-- warming, or a small fall toward a harmless positive equilibrium.
for _,v in ipairs({{18,-1,-20,.8},{5,.3,15,.8},{5,-.8,-1,.8},{4,-1,-9,.1},{0,-1,-20,.8}}) do
    temp.current,temp.rate,temp.delta,wet.pct=unpack(v)
    assert(S.PreparationReason(h)=="original" and S.Prepare(h)=="original")
end
assert(original==5)
print("PASS native wet-cold forecast, insulation, light retention, reachable heat, homeward walk and ordinary task recovery")
