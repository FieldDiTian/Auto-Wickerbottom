-- Replay the actual loot and health callbacks without a world or a second
-- server run. In #50 a spider hit the Scion after a clean first fight.
local function read(path)
    local f=assert(io.open(path))
    local text=f:read("*a")
    f:close()
    return text
end
local fixture=read("playtest/fixtures/champion.lua")
assert(loadfile("playtest/fixtures/champion.lua"))
local drops=assert(fixture:match("(local function scionRewards.-\nend)"))
local receive=assert(fixture:match("(if war and v==j.nextWar then%s+j.scionLoot=.-)\n                if war and v==war.robot"))
local damage=assert(fixture:match('out%("WAR","target".-\n        v:ListenForEvent%("healthdelta",(function%(_,d%).-\n        end)%)'))
local bind=assert(loadstring(drops.."\n"..[[
return function(j,robot,v)
    local war,a=true,{}
    local function out() end
    local function attributed(_,d)
        return d.afflicter.prefab=="wickerbottom" or d.afflicter.prefab=="bomb_lunarplant"
    end
    return function(loot,name)
]]..receive.."\nend,"..damage..",scionRewards end"))()
local trials=read("docs/reports/boss-20261217/trials.txt")
for n=49,50 do
    local text=assert(trials:match("## wag_"..n.."_1(.*)")):match("^(.-)## ") or trials:match("## wag_"..n.."_1(.*)")
    local first,second=text:match("WAR transition (%S+) (%S+)")
    local function target(id)
        return {GUID=id,components={health={currenthealth=0}}}
    end
    local robot,successor=target(first),target(second)
    local j={nextWar=successor,hit={}}
    local _,bot=bind(j,true,robot)
    local gift,scion,complete=bind(j,false,successor)
    for id,name in text:gmatch("WAR damage (%S+) (%S+)") do
        assert(id==first or id==second)
        local fn=id==first and bot or scion
        fn(nil,{afflicter={prefab=name},newpercent=0,oldpercent=1})
    end
    assert(j.hit[robot] and j.hit[successor] and not j.robotForeign)
    assert((j.foreign or false)==(n==50) and (j.scionForeign or false)==(n==50))
    assert(not complete(j))
    for id,guid,name in text:gmatch("WAR scion_drop (%S+) (%S+) (%S+)") do
        assert(id==second)
        local loot={GUID=tonumber(guid)}
        gift(loot,name)
        gift(loot,name)
    end
    assert(complete(j)==(n==49))
    if n==49 then
        j.scionLoot.lunar_seed=4
        assert(not complete(j))
    end
end
