-- The costly home observers take turns: one stale observer refreshes per
-- brain pass, the chore under way always sees fresh results, and a plan
-- whose target vanished is never reused.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
unpack=unpack or table.unpack
local clock=0
GetTime=function() return clock end
local Spread=require("wicker_observe_spread")
-- The mechanism below uses the original short timings; the shipped
-- timings are checked at the end.
local shipped={TTL=Spread.TTL,MAX_AGE=Spread.MAX_AGE,VERSION_AGE=Spread.VERSION_AGE,FRESH_AGE=Spread.FRESH_AGE}
Spread.TTL,Spread.MAX_AGE,Spread.VERSION_AGE,Spread.FRESH_AGE=1,3,0,0
local actor={}
local house={actor=actor}
local home={x=0,z=0}
local runs={}
local function entity(owner)
    local e={valid=true,limbo=owner~=nil,components={inventoryitem={GetGrandOwner=function() return owner end}}}
    function e:IsValid() return self.valid end
    function e:IsInLimbo() return self.limbo end
    return e
end
local results={a={entity=entity()},b={entity=entity()},c={entity=entity()}}
local function observer(key) return function() runs[key]=(runs[key] or 0)+1 return results[key],key.."-extra" end end
local function pass(version,fresh)
    fresh=fresh or {}
    Spread.Begin(house,version or 1,home)
    local out={}
    for _,k in ipairs({"a","b","c"}) do out[k]={Spread.Run(house,k,fresh[k],observer(k))} end
    Spread.End(house)
    return out
end

-- The first pass runs everything.
local out=pass()
assert(runs.a==1 and runs.b==1 and runs.c==1)
assert(out.a[1]==results.a and out.a[2]=="a-extra","every return value is kept")

-- Within the time-to-live and the same stock, nothing reruns.
clock=.5
pass()
assert(runs.a==1 and runs.b==1 and runs.c==1,"fresh results are reused")

-- Once stale, only one observer refreshes per pass, the oldest first.
clock=1.2
pass()
assert(runs.a+runs.b+runs.c==4,"one refresh per pass")
clock=1.3
pass()
clock=1.4
pass()
assert(runs.a==2 and runs.b==2 and runs.c==2,"the observers take turns")

-- A stock change marks results stale, but still one refresh per pass.
clock=1.5
pass(2)
assert(runs.a+runs.b+runs.c==7)

-- The chore under way runs on every pass.
clock=1.6
pass(2,{c=true})
clock=1.7
pass(2,{c=true})
assert(runs.c>=4,"the engaged observer is always fresh")

-- No result is older than MAX_AGE.
clock=1.7+Spread.MAX_AGE+.1
runs={}
pass(2)
assert(runs.a==1 and runs.b==1 and runs.c==1,"results past the age cap rerun")

-- A remembered target that vanished or was picked up by someone else is
-- dropped; one in her own pack is kept.
clock=clock+.2
results.a.entity.valid=false
local mine=entity(actor)
results.b.entity=mine
runs={}
pass(2)
assert(runs.a==1,"a vanished target reruns the observer")
clock=clock+.2
results.a={entity=entity()}
runs={}
pass(2)
clock=clock+.1
runs={}
pass(2)
assert(not runs.a,"a fresh plan is reused")
results.a.entity.limbo=true
results.a.entity.components.inventoryitem.GetGrandOwner=function() return {} end
clock=clock+.1
runs={}
pass(2)
assert(runs.a==1,"a target carried by someone else reruns the observer")
assert(not runs.b,"a target in her own pack is kept")

-- Outside a brain pass (other callers) every observer runs fresh.
runs={}
Spread.Run(house,"a",false,observer("a"))
Spread.Run(house,"a",false,observer("a"))
assert(runs.a==2,"no reuse outside a pass")

-- Moving home drops every remembered result.
clock=clock+.1
runs={}
home={x=50,z=0}
pass(2)
assert(runs.a==1 and runs.b==1 and runs.c==1,"a new home reruns all observers")
-- Shipped timings: a stock change alone does not rerun a result younger
-- than VERSION_AGE, and the engaged observer reruns at most every FRESH_AGE
-- unless its stock changed.
Spread.TTL,Spread.MAX_AGE,Spread.VERSION_AGE,Spread.FRESH_AGE=shipped.TTL,shipped.MAX_AGE,shipped.VERSION_AGE,shipped.FRESH_AGE
assert(Spread.TTL==10 and Spread.VERSION_AGE>0 and Spread.FRESH_AGE>0,"resources, farm and storage refresh every 10 seconds")
clock=clock+Spread.MAX_AGE+1
runs={}
results={a={entity=entity()},b={entity=entity()},c={entity=entity()}}
pass(10)
assert(runs.a==1 and runs.b==1 and runs.c==1)
clock=clock+.5
pass(11)
assert(runs.a+runs.b+runs.c==3,"a picked-up item does not rerun young observers")
clock=clock+.3
pass(10,{c=true})
assert(runs.c==1,"the engaged observer waits FRESH_AGE with no stock change")
clock=clock+.1
pass(12,{c=true})
assert(runs.c==2,"a landed step reruns the engaged observer")
clock=clock+Spread.FRESH_AGE+.05
pass(12,{c=true})
assert(runs.c==3,"the engaged observer refreshes after FRESH_AGE")
-- Past TTL they take turns refreshing, one per pass.
clock=clock+Spread.TTL
runs={}
pass(12); pass(12); pass(12)
assert(runs.a==1 and runs.b==1 and runs.c==1,"after 10 seconds each observer refreshes once, in turn")
local scans=0
local function observe(_,s)
    scans=scans+1
    s.extra,s.pen,s.check=s.input,false,observer
    s.alternate={entity=entity()}
    return nil
end
local function survey(input,scope)
    local s={input=input,pen=true}
    Spread.Begin(house,12,home)
    assert(Spread.Observe(house,"survey",true,s,observe,scope)==nil)
    Spread.End(house)
    assert(s.pen==false and s.check==observer and s.input==input)
    return s.extra,s.alternate
end
assert(survey("one","order 1")=="one")
assert(survey("two","order 1")=="one" and scans==1)
assert(survey("three","order 2")=="three" and scans==2)
local current,alt=survey("four",nil)
assert(current=="four" and scans==3)
alt.entity.valid=false
assert(survey("five",nil)=="five" and scans==4,"a secondary plan must recheck its target too")
local accessible=false
local function target() return accessible end
for _,revision in ipairs({1,2}) do
    Spread.Begin(house,12,home,revision)
    assert(Spread.Run(house,"storage",false,target)==accessible,"an access change must discard a cached refusal")
    Spread.End(house)
    accessible=true
end
print("observe_spread ok")
