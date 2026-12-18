package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local L=require("robot/ledger")
local I=require("robot/investment")
local function base()
    return {day=10,season="autumn",seasonLeft=11,lengths={autumn=20,winter=15,spring=20,summer=15},
        segs={autumn={day=8,dusk=6,night=2},winter={day=5,dusk=5,night=6},spring={day=5,dusk=8,night=3},summer={day=11,dusk=1,night=4}},
        segTime=30,hungerPerDay=75,stomach=100,sanity=200,sanityMax=200,sanityLow=.15,food={},fuel=0,fireShare=.5,
        sanityNight=0,sanityResidual=0,sources={{name="forage",perDay=80,keepDays=6,seasons={winter=.3}}},fuelPerDay=200}
end
-- Far from winter, no shortage: a small standing pantry, no fuel or stone.
local st=base()
local a=I.Agenda(st,L.Forecast(st),{logFuel=45,heatrockTech=true})
assert(math.abs(a.pantry-75*I.PANTRY_DAYS)<1e-6,"standing pantry")
assert(a.targets.log==nil and not a.craft.heatrock,"nothing else far from winter")
-- Winter in 4 days: bigger pantry, logs for three winter nights, a stone.
st=base(); st.seasonLeft=4
local f=L.Forecast(st)
a=I.Agenda(st,f,{logFuel=45,heatrockTech=true})
assert(a.pantry==75*I.PANTRY_ALERT_DAYS,"winter pantry")
local want=math.ceil(L.FirePerNight(st,"winter")*3/45)
assert(a.targets.log==want,"winter logs "..tostring(a.targets.log).." vs "..want)
assert(a.targets.rocks==10 and a.targets.flint==3 and a.craft.heatrock,"thermal stone")
local found
for _,it in ipairs(a.items) do if it.id=="heatrock" then found=it end end
assert(found and found.gain=="fixed","the stone fixes the cold shortage")
-- Without the science tier at home, no stone is planned.
a=I.Agenda(st,f,{logFuel=45,heatrockTech=false})
assert(not a.craft.heatrock and a.targets.rocks==nil,"no stone without the tech")
-- Fuel already at home lowers the log target.
st.fuel=600
a=I.Agenda(st,L.Forecast(st),{logFuel=45})
local logs=math.ceil((L.FirePerNight(st,"winter")*3-600)/45)
assert(a.targets.log==(a.hunt and math.max(10,logs) or logs),"stock counts")
assert(I.Describe(a):find("pantry"),"describe")
-- Forage below her burn: hunt spiders for monster meat.
st=base(); st.sources[1].perDay=50
a=I.Agenda(st,L.Forecast(st),{logFuel=45})
assert(a.hunt and a.targets.monstermeat==I.MEAT_TARGET,"hunt when the wild falls short")
st=base()
a=I.Agenda(st,L.Forecast(st),{logFuel=45})
assert(not a.hunt,"no hunt when the wild feeds her")
print("PASS investment stocks a pantry, winter fuel and a thermal stone from the forecast")
