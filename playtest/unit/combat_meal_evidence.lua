-- Verify the actual closure captured by Actuator:Submit without loading
-- the whole server or adding a public API just for the test.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
package.loaded.cooking={}
package.loaded.wicker_worker_dispatch={}
local submit=require("robot/actuator").Submit
local evidence
for index=1,100 do
    local key,fn=debug.getupvalue(submit,index)
    if key=="evidence" then evidence=fn break end
    if not key then break end
end
assert(evidence)
local quantity,groggy,buffs=2,true,{}
local temp={bellytime=5,bellytemperaturedelta=-40}
local actor={HasDebuff=function(_,id)return buffs[id] end,components={
    health={currenthealth=125},sanity={current=250},hunger={current=150},
    temperature=temp,inventory={Has=function()return quantity>0,quantity end},
    grogginess={IsGroggy=function()return groggy end},
}}
local function observe(name,step,delta)
    return evidence(actor,{action={id="EAT"},wickerStep=step,
        invobject={prefab=name,components={edible={temperaturedelta=delta or 0}}}})
end
local awake=observe("shroomcake","DUEL_AWAKE")
groggy=false
buffs.shroomsleepimmunity=true
assert(not awake(),"buff without spending a cake")
quantity=1
assert(awake(),"full meters must not hide a successful cake")
groggy=true
assert(not awake(),"still groggy")
groggy=false
buffs.shroomsleepimmunity=false
assert(not awake(),"immunity missing")
local warm=observe("mitegland","DUEL_TEMP")
quantity=0
assert(not warm(),"no warming effect")
buffs.mitegland_debuff=true
assert(warm())
quantity=2
local duplicate=observe("mitegland","DUEL_TEMP")
quantity=1
assert(not duplicate(),"do not credit a pre-existing effect")
local cold=observe("frozenbananadaiquiri","DUEL_TEMP",-40)
quantity=0
assert(not cold(),"old belly temperature")
temp.bellytime,temp.bellytemperaturedelta=20,40
assert(not cold(),"wrong direction")
temp.bellytemperaturedelta=-40
assert(cold())
quantity=1
local meal=observe("dragonpie","DUEL_HEAL",40)
quantity=0
assert(not meal(),"ordinary healing still requires a stat gain")
quantity=2
local toxin=observe("firenettles_dried","DUEL_TEMP")
quantity=1
assert(not toxin(),"the gland buff cannot confirm a nettle")
buffs.firenettle_toxin=true
assert(toxin())
quantity=2
local cap=observe("green_cap","DUEL_CAP")
actor.components.sanity.current=200
assert(not cap(),"passive drain without spending the cap")
quantity=1
actor.components.sanity.current=250
assert(not cap(),"a consumed cap without a sanity drop")
actor.components.sanity.current=200
assert(cap(),"a deliberate loss of sanity is a successful meal")

quantity=2
local guard=observe("shroomcake","DUEL_YAWN")
quantity=1
assert(not guard(),"eating without the expected immunity")
buffs.shroomsleepimmunity=true
assert(guard())
local duplicateGuard=observe("shroomcake","DUEL_YAWN")
quantity=0
assert(not duplicateGuard(),"existing protection must not count twice")
