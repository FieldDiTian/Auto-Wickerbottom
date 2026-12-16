-- Test where a job is allowed to come from at the production ranker, and
-- which observed yield can safely count as a prerequisite.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local D=require("wicker_decision")
local G=require("robot/goals")
local K=require("robot/knowledge")
local s={home={x=0,z=0},speed=6,homeDistance=0,foodSeconds=500,counts={},targets={},provenance=G.For}
local t={kind="CHOP",item="log",distance=5,urgency=48,seconds=6,reason="wood missing"}
s.resources=t
local rejected={}
assert(#D.Rank(s,nil,nil,nil,rejected)==0)
assert(rejected[1].reason=="no_goal_source")
s.targets.log=10
local plan=D.Rank(s)
assert(#plan==1 and plan[1].origin.quantity==10)
s.counts.log=10
assert(#D.Rank(s)==0)
s.counts.log=2
s.playerOrder={kind="mine",id=17}
local o=D.Rank(s,nil,function(id) return id=="player_order" and 200 or 1,0 end)
D.Sequence(s,o,nil)
assert(o[1].id=="player_order" and o[1].origin.order==17 and o[1].origin.source=="guide")
assert(not D.MayStart(s,o[2]))
print("PASS no threshold jobs, demand delta, donation and priority above cost")
ACTIONS={CHOP={id="CHOP"},DIG={id="DIG"}}
local flags={}
local function tag(_,k)return flags[k] end
local function yes()return true end
local function check(v,a,what)
    for _,row in ipairs(K.Observe(v)) do
        if row.action==a and row.product==what then return row end
    end
    error("missing "..what)
end
local v={IsValid=yes,HasTag=tag,components={},prefab="evergreen"}
local action=ACTIONS.CHOP
v.components.workable={GetWorkAction=function()return action end,CanBeWorked=yes}
v.components.lootdropper={loot={"log","log"},lootsetupfn=function()error("never run")end}
flags.burnt=true
assert(check(v,"CHOP","charcoal").minimum==1 and check(v,"CHOP","log").minimum==0)
flags={stump=true}
action=ACTIONS.DIG
v.components.lootdropper.loot={}
assert(check(v,"DIG","log").certainty=="certain")
v.prefab="farm_plant_carrot"
v.plant_def={seed="carrot_seeds",product="carrot",product_oversized="carrot_oversized"}
v.components={pickable={CanBePicked=yes,caninteractwith=true,use_lootdropper_for_product=true}}
flags={farm_plant=true}
assert(check(v,"PICK","carrot").minimum==1 and check(v,"PICK","carrot_seeds").minimum==0)
v.is_oversized=true
assert(check(v,"PICK","carrot_oversized").ready)
v.prefab="birdcage"
local bird={HasTag=tag}
v.components={occupiable={GetOccupant=function()return bird end}}
flags={}
assert(check(v,"GIVE","bird_egg").minimum==0)
flags.bird_mutant=true
assert(check(v,"GIVE","rottenegg"))
flags.bird_mutant_rift=true
assert(check(v,"GIVE","purebrilliance").certainty=="unknown")
bird.do_drop_brilliance=true
assert(check(v,"GIVE","purebrilliance").certainty=="possible")
print("PASS burnt tree, stump, crop size, seeds and bird variants")

local function request(t) return G.For(s,"resources",t,"check supply") end
s.playerOrder,s.targets,s.reserves=nil,{},{fishmeat_small=3}
local small={kind="shore_fishing",stage="equip",item="fishmeat_small"}
assert(request(small).quantity==3 and not request({kind="shore_fishing",item="fishmeat"}))
s.counts.fishmeat_small=3
assert(not request(small))
assert(request({kind="shore_fishing",fishingHere=true,stage="abandon"}))
assert(request({kind="crystal_ice",stage="mine",ward={}}))
assert(request({kind="crystal_ice",stage="chill"}))
assert(not G.For(s,"scout_pig_king",{stage="start"},"routine survey"))
s.manureGap=4
assert(request({kind="pickup",item="poop"}).quantity==4)
assert(request({kind="pack_pig_bait"}).quantity==4)
s.manureGap=0
assert(not request({kind="pack_pig_bait"}))
print("PASS fish size and active line, crystalizer, farm demand and scouting")
