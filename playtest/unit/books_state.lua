-- Run with Lua 5.1. Exercise the online task transitions without launching DST.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
TILE_SCALE=4
TUNING=setmetatable({BOOK_USES_SMALL=3,BOOK_USES_LARGE=5,SANITY_LARGE=33,SANITY_HUGE=50,TOTAL_DAY_TIME=480},
    {__index=function() return 10 end})
function Vector3(x,y,z) return {x=x,y=y,z=z} end
function GetTime() return TheWorld.state.time*480 end

local books=require("wicker_books")
local records={}
local survivor={Record=function(_,event,_,_,data)
    assert(event=="book_result")
    records[#records+1]=data
end}
TheWorld={components={wicker_survivor=survivor},state={cycles=0,time=0,moonphase="new"}}
local house={}
local function begin()
    survivor.reading={name="book_moon",reason="full moon requested",phase="awaiting_effect",due=3,
        x=1,z=1,before={count=0,targets={}},usesBefore=3,usesAfter=2,sanityBefore=250,sanityAfter=200}
    return books.Observe(house,{})
end

local plan=begin()
local acted,why,seconds,signal=books.Work(house,{},plan)
assert(plan.phase=="confirm_spell" and not acted and seconds==3 and signal=="book_effect")
assert(#records==0 and survivor.reading.phase=="awaiting_effect")
TheWorld.state.moonphase="full"
TheWorld.state.time=3/480
plan=books.Observe(house,{})
assert(survivor.reading.observed==1 and survivor.reading.phase=="observed" and #records==1)
acted,why=books.Work(house,{},plan)
assert(acted=="completed" and not survivor.reading and #records==1)
TheWorld.state.moonphase="new"
TheWorld.state.time=0
begin()
TheWorld.state.time=3/480
plan=books.Observe(house,{})
assert(survivor.reading.observed==0 and #records==2)
assert(books.Work(house,{},plan)=="failed" and not survivor.reading)
assert(house.bookRetry.book_moon>GetTime())
assert(books.Describe("book_moon").maxUses==3 and books.Describe("book_moon").sanity==-50)
print("PASS native read charge and final spell effects are separate task outcomes; confirmed and unconfirmed effects settle once")
