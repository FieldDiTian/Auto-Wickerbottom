-- Strategy S1: the day-by-day ledger projects stock, production, spoilage,
-- fuel, sanity and the season calendar, and names the first day of trouble.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local L=require("robot/ledger")
local SEGS={autumn={day=8,dusk=6,night=2},winter={day=5,dusk=5,night=6},
    spring={day=5,dusk=8,night=3},summer={day=11,dusk=1,night=4}}
local function base()
    return {day=10,season="autumn",seasonLeft=5,lengths={autumn=20,winter=15,spring=20,summer=15},
        segs=SEGS,segTime=30,hungerPerDay=75,stomach=75,sanity=200,sanityMax=250,sanityLow=.15,
        food={{hunger=150,days=10}},fuel=10000,fireShare=.5,sanityNight=0,sanityResidual=0,
        coldReady=false,heatReady=false,sources={}}
end
local lit=base()
lit.sanityNight=-5/60
assert(L.SanityPerDay(lit,"autumn")==-20 and L.SanityPerDay(lit,"winter")==-27.5)
-- Stock: 150 in food + 75 in the stomach = 3 days of burn; trouble on day 13.
local st=base()
local f=L.Forecast(st)
assert(f.buffer.food==3,"three days of food: "..tostring(f.buffer.food))
-- Five autumn days left counting today (10..14): winter starts day 15.
assert(f.forecast.cold==15,"first winter day 15: "..tostring(f.forecast.cold))
assert(f.forecast.heat==50,"summer after 5 autumn, 15 winter and 20 spring days")
assert(L.Project(st,true,60).heat==15+15+20,"summer after winter and spring")
-- Spoilage: the same food spoiling in 1 day is lost before it can be eaten.
st=base(); st.food={{hunger=150,days=1}}
assert(L.Forecast(st).buffer.food==1,"spoiled food does not count")
-- Production: a home source covering the burn means no food trouble in
-- autumn, but it stops in winter (factor 0), so the forecast lands there.
st=base(); st.food={}; st.stomach=150
st.sources={{name="berries",perDay=75,keepDays=3,seasons={winter=0}}}
local g=L.Forecast(st)
assert(g.buffer.food==2,"stock alone: two days")
assert(g.forecast.food==16,"production carries her to winter, then two days of stomach")
-- Fuel: winter nights burn 6 night segs + half the dusk = 255 s per night.
assert(L.FirePerNight(st,"winter")==6*30+.5*5*30)
st=base(); st.fuel=0
assert(L.Forecast(st).forecast.fuel==11,"no fuel: trouble on the first night")
-- Sanity: losing 20 a day from 200 to below 37.5 takes 9 days.
st=base(); st.sanityResidual=-20
assert(L.Forecast(st).forecast.sanity==19,tostring(L.Forecast(st).forecast.sanity))
-- Readiness clears the season flag.
st=base(); st.coldReady=true
assert(L.Forecast(st).forecast.cold==nil)
assert(L.Describe({food=18,cold=21})=="food=18 fuel=- sanity=- cold=21 heat=-")
assert(L.Blend(nil,10,0)==10 and math.abs(L.Blend(10,20,3)-13)<1e-9)
-- Fuel she brings in each day keeps the fire going.
st=base(); st.fuel=0; st.fuelPerDay=1000
assert(L.Forecast(st).forecast.fuel==nil and L.Forecast(st).buffer.fuel==1)
-- Coupling: a dark night costs sanity at the dark rate.
st=base(); st.fuel=0; st.darkSanity=-100/(2*30*2)  -- vanilla SANITY_NIGHT_DARK for 2 night segs
local quiet=base(); quiet.fuel=99999
assert(L.Forecast(st).forecast.sanity and not L.Forecast(quiet).forecast.sanity,"dark nights drive sanity down")
-- A hungry day costs part of a dark night.
local hungry=base(); hungry.food={}; hungry.stomach=0; hungry.darkSanity=-100/120; hungry.shortDarkShare=.5
assert(L.Forecast(hungry).forecast.sanity,"hunger pulls sanity down with it")
-- Below her recovery threshold she works on sanity: the low-regime rate holds it.
local rec=base(); rec.sanityResidual=-20; rec.sanityRecoverAt=.55; rec.sanityResidualLow=5
assert(L.Forecast(rec).forecast.sanity==nil,"recovery below 55% keeps her above the alarm")
print("PASS ledger projects stock, production, spoilage, fuel, sanity and seasons")
