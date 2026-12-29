-- Exercise the live bridge using arbitrary buildings, reversed costs and
-- mutable inventory. No building name is a condition of the planner.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local P=require("robot/resource_plan")
local Runtime=require("wicker_resource_plan")
local stages={{name="shelter"},{name="workshop"},{name="shed"},{name="gate"}}
local invalidations=0
package.loaded.wicker_settle={Upcoming=function() return stages end,
    Forget=function() invalidations=invalidations+1 end}
package.loaded.wicker_field_expand={PLOW="opener"}
package.loaded.wicker_craft_permission={Blocked=function() return false end}
package.loaded.wicker_knowledge={ToolUsable=function() return true end,
    ToolStats=function(_,item,action)
        if item.components.tool==action then return {remaining=item.uses} end
    end}
ACTIONS={MINE="mine",CHOP="chop"}
TheWorld={state={phase="day"}}
function GetTime() return 1 end
function RoundBiasedUp(n) return math.floor(n+.5) end
local recipes={}
local function recipe(name,cost)
    local list={}
    for k,n in pairs(cost) do list[#list+1]={type=k,amount=n} end
    recipes[name]={ingredients=list,numtogive=1}
end
function GetValidRecipe(k) return recipes[k] end
recipe("shelter",{rocks=8})
recipe("workshop",{rocks=2,goldnugget=1})
recipe("shed",{boards=2})
recipe("boards",{log=4})
recipe("gate",{wire=6})
recipe("pickaxe",{flint=2,twigs=2})
recipe("axe",{flint=1,twigs=1})
recipe("opener",{boards=1})
recipe("coldkit",{cloth=1})
recipe("rainkit",{cloth=2})
local stock={flint=2,twigs=3,boards=1}
local inv={equipslots={}}
local h={actor={components={inventory=inv,builder={ingredientmod=1}}}}
function h:available() return true end
function h:held() return nil end
function h:reserved(k) return self.reserve and self.reserve[k] or 0 end
function h:eachStock(fn)
    for k,n in pairs(stock) do
        local v={prefab=k,GUID=k,components={stackable={StackSize=function() return n end}},
            HasTag=function() return false end}
        fn(v,true)
    end
end
local resident={}
local function read()
    local s={counts=stock}
    Runtime.Observe(h,s,resident)
    assert(h.resourcePlanFacts==s.resourcePlanFacts)
    return s.resourcePlanFacts
end
local plan=read()
assert(plan.due.rocks==8 and not plan.due.goldnugget and plan.total.goldnugget==1)
assert(plan.total.log==4 and not plan.total.wire)
assert(P.ProtectedFor(plan,"shovel").flint==2 and P.ProtectedFor(plan,"pickaxe").flint==0)
assert(resident.settleTargets.rocks==8 and not resident.settleTargets.goldnugget)
read()
assert(invalidations==1)
inv.equipslots.hand={components={tool="mine"},uses=20}
assert(not read().tools.MINE and invalidations==2)
inv.equipslots.hand.uses=1
plan=read()
assert(plan.tools.MINE and not plan.due.flint and plan.total.flint==2)
stock.rocks=8
assert(not read().tools.MINE)
h.reserve={rocks=2}
assert(read().tools.MINE,"the protected stock cannot complete the bill")
h.reserve=nil
do
    TheWorld.state.isspring=true
    h.strategyAgenda={cooling=2,coolingTarget=2,items={{id="heatrock",due=15}}}
    recipe("heatrock",{pickaxe=1,rocks=10,flint=3})
    recipe("rod",{cutstone=1})
    recipe("cutstone",{rocks=3})
    stages={{name="rod"}}
    stock.rocks=23
    local bill=read()
    assert(bill.due.rocks==23 and bill.due.flint==10 and bill.due.twigs==4)
    assert(bill.bills[1].name=="rod" and bill.bills[2].source=="prepare_survival")
    assert(bill.bills[2].deadline==15 and not resident.craftGoal)
    stages={}
    stock.pickaxe=1
    assert(read().due.flint==8)
    stock.heatrock=1
    assert(read().due.rocks==10 and read().due.flint==3)
    stock.heatrock=2
    assert(not read().due.rocks)
    stock.heatrock,stock.pickaxe,stock.rocks=nil,nil,8
    for _,key in ipairs({"playerOrder","hounds","danger","foodUrgent","hearthDeadline","fireReturn"}) do
        Runtime.Observe(h,{counts=stock,[key]={}},resident)
        assert(not h.resourcePlanFacts.due.rocks)
    end
    TheWorld.state.isspring=nil
    TheWorld.state.issummer=true
    assert(read().due.rocks==20,"the unpaid bill survives the first day of summer")
    TheWorld.state.issummer=nil
    assert(not read().due.rocks)
end
stages={}
resident.fieldExpansion={source="missing"}
h.strategyAgenda={goals={"rainkit","coldkit"},items={{id="coldkit",due=5},{id="rainkit",due=8}}}
plan=read()
assert(not resident.settleTargets and resident.craftGoal.name=="coldkit")
assert(plan.due.boards==1 and not plan.due.log and plan.due.cloth==1 and plan.total.cloth==3)
stock.coldkit=1
assert(read().due.cloth==2)
resident.fieldExpansion=nil
h.strategyAgenda=nil
plan=read()
assert(not next(plan.claims.held) and not next(plan.total))
-- A recipe asks for seeds but holds none back from the field.
recipe("growthbook",{seeds=5,cloth=2})
stock.seeds,stock.cloth=3,1
h.strategyAgenda={goals={"growthbook"},items={}}
plan=read()
assert(plan.due.seeds==5 and plan.claims.held.cloth==1 and (plan.claims.held.seeds or 0)==0)
stock.seeds,stock.cloth,h.strategyAgenda=nil,nil,nil
plan=read()
assert(not next(plan.claims.held))
-- Select one live variant. Replenishing another material can change
-- the selected bill, but cannot reserve the costs of both alternatives.
stages={{name="variant"}}
recipe("first",{cloth=2})
recipe("second",{ore=1})
package.loaded.wicker_knowledge.Candidates=function(name)
    if name=="variant" then return {recipes.first,recipes.second} end
    return {GetValidRecipe(name)}
end
plan=read()
assert(plan.due.ore==1 and not plan.due.cloth)
stock.cloth=2
plan=read()
assert(plan.due.cloth==2 and not plan.due.ore)
-- Native work left can exceed the number of products by several hits.
-- A change to the same site or tool must clear the spare claim.
ACTIONS.MINE={id="MINE"}
local left=6
h.resourceScan={{prefab="rock2",IsValid=function() return true end,components={
    workable={CanBeWorked=function() return true end,GetWorkAction=function() return ACTIONS.MINE end,
        GetWorkLeft=function() return left end},lootdropper={loot={"rocks","goldnugget"}}}}}
package.loaded.wicker_knowledge.ToolStats=function(_,v,act,site)
    if v.components.tool==act then return {remaining=v.uses,hits=site and left or 1} end
end
inv.equipslots.hand={prefab="miner",components={tool=ACTIONS.MINE},uses=2}
stock.rocks=nil
recipe("fixture",{rocks=1,goldnugget=1})
stages={{name="fixture"}}
plan=read()
assert(plan.capabilities.MINE.work==6 and plan.tools.MINE and not plan.due.flint)
left=2
assert(not read().tools.MINE)
h.reserve={miner=1}
assert(read().due.flint==2)
h.reserve=nil
local machine={stalls={settle_base={hold=5}}}
Runtime.Observe(h,{counts=stock},resident,machine)
assert(not next(h.resourcePlanFacts.claims.held))
-- A farm or a night supply request may be the only outstanding job.
stages={}
recipe("farm_hoe",{flint=2,twigs=2})
recipe("torch",{cutgrass=2,twigs=2})
local hoe=0
package.loaded.wicker_farm={TillCapacity=function() return hoe end}
local survey={counts=stock,tillDemand=3}
Runtime.Observe(h,survey,resident)
assert(survey.resourcePlanFacts.claims.held.flint==2)
hoe=4
Runtime.Observe(h,survey,resident)
assert(not survey.resourcePlanFacts.claims.held.flint)
survey={counts=stock,hearthDeadline=true,portableSeconds=0,lightGoal=30}
Runtime.Observe(h,survey,resident)
assert(survey.resourcePlanFacts.due.twigs==2)
survey.portableSeconds=35
Runtime.Observe(h,survey,resident)
assert(not survey.resourcePlanFacts.tools.LIGHT)
-- A different weapon can serve the hunt, but a harvesting tool, a
-- locked item or one with insufficient wear can't stand in for it.
package.loaded.wicker_combat_gear={PreparationWeapon=function(_,v,hp)
    if v.uses*30>=hp then return 30 end
end}
TUNING={SPIDER_HEALTH=100}
local hunt=require("wicker_spider_hunt")
local blade={prefab="blade",uses=3,components={equippable={},inventoryitem={}}}
inv.equipslots.hand=blade
assert(not hunt.Supply(h,"spear"))
blade.uses=4
assert(hunt.Supply(h,"spear")==blade)
blade.components.tool=true
assert(not hunt.Supply(h,"spear"))
blade.components.tool=nil
blade.components.inventoryitem.islockedinslot=true
assert(not hunt.Supply(h,"spear"))
print("PASS rolling settlement, farm and agenda bills with changing tools and player reserves")
