package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local T=require("robot/resource_trip")
local facts={source=true,outward=18,back=24,room=true,speed=6,work=5,uses=6,hits=6,daylight=30,food=40}
assert(T.Check(facts)==20)
local function reject(k,v,why)
    local before=facts[k]
    facts[k]=v
    local time,reason=T.Check(facts)
    assert(not time and reason==why,tostring(reason))
    facts[k]=before
end
reject("source",false,"source unconfirmed")
reject("uses",0,"missing tool")
reject("uses",5,"insufficient durability")
reject("back",nil,"no return route")
reject("food",19,"insufficient food")
reject("expires",2,"source expired")
reject("daylight",12,"insufficient light")
reject("room",false,"no capacity")
reject("unsafe",true,"unsafe site")
reject("climate",function(seconds) return seconds>=20 end,"unsafe temperature")
facts.daylight,facts.light=12,14
assert(T.Check(facts)==20)
-- A measured crossing must not survive a shifted start or an expired view.
local sea=require("wicker_sea_route")
local now=0
function GetTime() return now end
local function at(x)
    return {x=x,z=0,DistSq=function(self,p) return (self.x-p.x)^2 end}
end
local wet=true
TheWorld={Map={IsOceanAtPoint=function() return wet end}}
TheSim={FindEntities=function() return {} end}
local runtime={}
assert(sea.Estimate(runtime,nil,at(0),at(24))>=24)
local quote=runtime.crossing
assert(sea.Estimate(runtime,nil,at(4),at(24))>=20 and runtime.crossing~=quote)
now,wet=15,false
assert(select(2,sea.Estimate(runtime,nil,at(4),at(24)))=="no sea route")
print("PASS resource trip approach, return, wear and survival budget")
