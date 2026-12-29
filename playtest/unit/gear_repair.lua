package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
TUNING={HEATROCK_NUMUSES=8}
FUELTYPE={USAGE="usage",BURNABLE="burnable"}
SEASONS={WINTER="winter",SUMMER="summer"}
EQUIPSLOTS={HEAD="head",BODY="body",HANDS="hands"}
ACTIONS={SEW={id="SEW"}}
local function no() return false end
local function yes() return true end
local now,warn,dark=10,false,false
function GetTime() return now end
local reserves={}
TheWorld={state={},components={hounded={GetWarning=function() return warn end,GetAttacking=no},wicker_hearth={reserves=reserves}}}
local actor={userid="wicker",x=0,components={health={IsDead=no},combat={},locomotor={GetRunSpeed=function() return 5 end}},HasTag=no}
local bag,chest={},{x=10}
local slots,worn,contents,ground={},{},{},{}
local inv={equipslots=worn}
actor.components.inventory=inv
function inv:GetEquippedItem(slot) return worn[slot] end
function inv:FindItems(predicate)
    local result={}
    for _,group in ipairs({slots,worn,contents}) do
        for _,v in pairs(group) do if v:IsValid() and predicate(v) then result[#result+1]=v end end
    end
    return result
end
function inv:Has(name)
    local n=0
    for _,v in ipairs(self:FindItems(function(i) return i.prefab==name end)) do n=n+(v.stack or 1) end
    return n>0,n
end
function inv:CanAcceptCount() return 1 end
function actor:GetDistanceSqToInst(v) return (self.x-v.x)^2 end
function actor:GetDistanceSqToPoint(p) return (self.x-p.x)^2 end
local groundScans,craftScans=0,0
local queued,guard
local canCraft=false
local onlyCarried=false
package.loaded.wicker_knowledge={
    Plan=function(h,name,onHand,stored)
        craftScans=craftScans+1
        assert(onHand==onlyCarried and stored)
        if name=="sewing_kit" and canCraft then return {kind="craft"} end
    end,
    Craft=function(h,name,onHand,valid,stored) assert(onHand==onlyCarried and valid() and stored);guard=valid;return true end,
}
package.loaded.wicker_spare_gear={
    Find=function(h,score)
        groundScans=groundScans+1
        for _,kit in ipairs(ground) do if not kit.components.inventoryitem.owner and score(kit) then return kit end end
    end,
    Work=function(h,kit,valid) assert(valid());guard=valid;return true end,
}
package.loaded.wicker_dark={Unsafe=function() return dark end,WorkAccess=function() return not dark end}
for _,m in ipairs({"wicker_meals","wicker_resources","wicker_farm","wicker_book_harvest",
    "wicker_giant_harvest","wicker_rain","wicker_materials"}) do package.loaded[m]={} end
package.loaded["prefabs/farm_plant_defs"]={PLANT_DEFS={}}
local House=require("wicker_housework")
local Repair=require("wicker_gear_repair")
local h=House.new(actor,function(action) queued=action end,function(actions,wanted)
    for _,a in ipairs(actions) do if a.action==wanted then return a end end
end)
local stores={}
function h:eachStock(fn)
    for _,v in ipairs(inv:FindItems(yes)) do fn(v,true) end
    for _,v in ipairs(stores) do fn(v,false) end
end
function h:eachStockOf(name,fn)
    self:eachStock(function(v,held) if v.prefab==name then fn(v,held) end end)
end
function h:counts()
    local counts={}
    self:eachStock(function(v) counts[v.prefab]=(counts[v.prefab] or 0)+(v.stack or 1) end)
    return counts
end
function h:fetch(name,count,valid,eligible)
    assert(eligible(stores[1]) and valid() and count==1)
    guard=valid
    return true
end
local serial=0
local function item(name,owner)
    serial=serial+1
    local v={GUID=serial,prefab=name,components={},x=4}
    v.components.inventoryitem={owner=owner,GetGrandOwner=function(self) return self.owner==bag and actor or self.owner end}
    function v:IsValid() return not self.gone end
    function v:HasTag(tag)
        local f=self.components.fueled
        return tag=="needssewing" and f and f.currentfuel<f.maxfuel and not f.no_sewing and not self.untagged
    end
    return v
end
local function garment(name,slot,percent,max,owner)
    local v=item(name,owner or actor)
    if slot then v.components.equippable={equipslot=slot,IsRestricted=no} end
    v.components.fueled={fueltype=FUELTYPE.USAGE,maxfuel=max,currentfuel=max*percent,rate=1,
        rate_modifiers={Get=function() return 1 end},GetPercent=function(f) return f.currentfuel/f.maxfuel end}
    return v
end
local function sewing(name,uses,owner)
    local v=item(name,owner)
    v.components.sewing={repair_value=2400}
    if name=="sewing_kit" then
        v.uses=uses
        v.components.finiteuses={GetUses=function() return v.uses end}
    else
        v.stack=uses
        v.components.stackable={StackSize=function() return v.stack end}
    end
    return v
end
actor.components.playeractionpicker={GetUseItemActions=function(_,target,kit)
    if not target:HasTag("needssewing") then return {} end
    return {{action=ACTIONS.SEW,target=target,invobject=kit,
        AddSuccessAction=function(a,fn) a.success=fn end,AddFailAction=function(a,fn) a.fail=fn end}}
end}
local home={x=0}
local function plan() return Repair.Plan(h,home) end
local function begin()
    queued=nil
    local p=assert(plan())
    assert(Repair.Work(h,home,p))
    return p
end
local function finish(gain,spend)
    assert(queued.wickerStep=="REPAIR_GEAR" and queued.validfn(queued))
    local f=queued.target.components.fueled
    f.currentfuel=math.min(f.maxfuel,f.currentfuel+gain)
    local kit=queued.invobject
    if kit.uses then kit.uses=kit.uses-spend;kit.gone=kit.uses==0
    else kit.stack=kit.stack-spend;kit.gone=kit.stack==0 end
    queued.success()
    return queued.wickerEffect
end

-- A hot or cold 26% stone does not need a kit. Its native eight wear
-- transitions and actual fuel, including while carried in overflow, matter.
local stone=garment("heatrock",nil,.26,100,bag)
stone.components.temperature={current=-10}
local kit=sewing("sewing_kit",5,actor)
contents={stone};slots={kit}
assert(not plan() and groundScans==0 and craftScans==0)
stone.components.fueled.currentfuel=25
assert(begin().item==stone and finish(2400,1))
assert(queued.wickerRepair.gain==75 and queued.wickerRepair.usesAfter==4 and not plan())

local hat=garment("eyebrellahat","head",.31,7200)
hat.components.waterproofer={}
hat.components.fueled.consuming=true
hat.components.fueled.rate_modifiers.Get=function() return 2 end
worn.head=hat
assert(not plan() and math.abs(h.nextRepairCheck-(now+36))<.0001)
hat.components.fueled.currentfuel=2100
assert(begin().urgent and not h.nextRepairCheck)
warn=true;assert(not queued.validfn(queued));warn=false
assert(finish(2400,1) and queued.wickerRepair.gain==2400)
worn.head=nil
local vest=garment("trunkvest_winter","body",.28,7200)
vest.components.insulator={GetInsulation=function() return 240,SEASONS.WINTER end}
contents={vest}
assert(not plan())
TheWorld.state.iswinter=true
assert(begin().urgent and finish(2400,1))
TheWorld.state.iswinter=false
local hat2=garment("tophat","head",.12,3840)
local umbrella=garment("umbrella","hands",.12,2880)
umbrella.components.waterproofer={}
contents={hat2,umbrella};hat2.components.inventoryitem.owner=actor
assert(begin().item==hat2 and finish(2400,1),"sew ordinary headwear without climate components")
do
    local spare=garment("featherhat","head",.1,1440)
    local fresh=garment("umbrella","hands",.55,2880)
    fresh.components.waterproofer={}
    local one=sewing("sewing_kit",1,actor)
    local old=contents
    worn.head=spare;slots={one};contents={fresh}
    assert(not plan(),"keep the final stitch even before the umbrella reaches its wear threshold")
    stores={sewing("sewing_tape",1,chest)}
    assert(begin().item==spare,"a spare use in home stock frees a charge")
    stores={}
    assert(not queued.validfn(queued),"losing the surplus cancels a queued repair")
    fresh.components.fueled.currentfuel=100
    assert(plan().item==fresh,"a worn secondary hat cannot displace the umbrella")
    worn.head=nil;contents=old;slots={kit}
end
local new=garment("umbrella","hands",1,2880)
new.components.waterproofer={}
contents={umbrella,new};assert(not plan(),"healthy duplicate replaces an unworn one")
contents={umbrella}
assert(begin().item==umbrella and not finish(2400,0),"gain alone does not prove a sewing use")
umbrella.components.fueled.currentfuel=120
begin();assert(not finish(0,1),"consuming the kit alone does not prove restored wear")
assert(kit.uses==0 and kit.gone)
contents={};slots={};local shared=garment("trunkvest_winter","body",.01,7200,chest)
stores={shared};canCraft=true
local scans=groundScans
assert(not plan() and groundScans==scans,"do not withdraw communal clothing to repair")
contents={umbrella}
umbrella.components.fueled.fueltype="other"
assert(not plan())
umbrella.components.fueled.fueltype=FUELTYPE.USAGE
umbrella.untagged=true;assert(not plan());umbrella.untagged=nil
umbrella.components.fueled.no_sewing=true;assert(not plan());umbrella.components.fueled.no_sewing=nil
local grass=item("grass_umbrella",actor);grass.components.perishable={}
contents={grass};assert(not plan())

contents={umbrella}
local stored=sewing("sewing_tape",1,chest)
stores={stored};reserves.sewing_tape=1
assert(begin().kind=="craft_kit")
local gift=sewing("sewing_kit",1,bag)
contents={umbrella,gift};assert(not guard(),"gift arriving cancels material withdrawal or BUILD")
assert(begin().kit==gift and finish(2400,1) and queued.wickerRepair.usesAfter==0)
umbrella.components.fueled.currentfuel=80
local tape=sewing("sewing_tape",2,nil)
ground={tape}
assert(begin().kind=="pickup_kit" and plan().distance==4)
dark=true;assert(not guard());dark=false
ground={};reserves.sewing_tape=0
assert(begin().kind=="fetch_kit" and plan().distance==10)
local carriedTape=sewing("sewing_tape",2,actor);slots={carriedTape}
assert(not guard(),"gift cancels box withdrawal")
stored.gone=true;stores={};reserves.sewing_tape=1
assert(begin().kit==carriedTape and finish(2400,1))
umbrella.components.fueled.currentfuel=80;canCraft=false
assert(not plan(),"last reserved tape remains available for teammates")
reserves.sewing_tape=0
assert(begin().kit==carriedTape and finish(2400,1) and carriedTape.gone)
umbrella.components.fueled.currentfuel=90
actor.x=80
canCraft,onlyCarried=true,true
local field=Repair.Plan(h,nil)
assert(field and field.kind=="craft_kit" and field.onHand)
assert(Repair.Work(h,nil,field))
slots={sewing("sewing_kit",1,actor)}
assert(not guard(),"an incoming kit cancels the wilderness craft")
actor.x=0
TheWorld.state.isday,TheWorld.state.issummer=true,true
stone.components.fueled.currentfuel=87.5
contents,slots,stores={stone},{},{sewing("sewing_kit",2,chest)}
contents[2]=garment("heatrock",nil,1,100)
assert(not plan(),"two usable stones can share the camp kit")
contents[2]=nil
local distant=sewing("sewing_kit",2,nil)
distant.GetDistanceSqToPoint,chest.GetDistanceSqToPoint=actor.GetDistanceSqToPoint,actor.GetDistanceSqToPoint
actor.x,distant.x,chest.x,ground=24,32,31,{distant}
assert(not plan(),"a spare must remain wanted all the way to its source")
distant.x=28
assert(plan().kit==distant,"the home boundary itself is eligible")
actor.x,chest.x,ground=0,10,{}
local packing=begin()
assert(packing.kind=="fetch_kit" and packing.packKit and packing.item==stone)
local packed=stores[1]
packed.components.inventoryitem.owner=actor
stores,slots={},{packed}
assert(not guard() and not plan(),"a packed kit waits until the stone actually needs sewing")
local wornUmbrella=garment("umbrella","hands",.12,2880)
wornUmbrella.components.waterproofer={}
worn.hands=wornUmbrella
stone.components.fueled.currentfuel=12.5
assert(plan().item==stone and plan().summerStone,"a worn umbrella must not hide the last cycle of the only summer stone")
worn.hands=nil
stone.components.fueled.currentfuel=25
assert(begin().kind=="sew" and finish(2400,1))
print("PASS native sewing receipts, wear deadlines, seasonal and ordinary clothes, gifts, interruptions and reserves")
