-- Exploration fixture (E06). Run on a smoke-mode server after SMOKE PASS:
-- the household brain is live. A request for exploration is made at her
-- home; she walks to frontier cells while daylight leaves time to return.
--
-- EXPLORE_CONFIG = {limit=600, timescale=4, daysegs=16}
local cfg=EXPLORE_CONFIG or {}
local a
for _,p in ipairs(AllPlayers) do
    if p.prefab=="wickerbottom" and (p.userid or "")=="" then a=p end
end
assert(a,"no server-controlled Wickerbottom")
local function out(...)
    local parts={}
    for i=1,select("#",...) do parts[#parts+1]=tostring((select(i,...))) end
    print("[Explore] "..table.concat(parts," "))
end
local segs=cfg.daysegs or 16
TheWorld:PushEvent("ms_setclocksegs",{day=segs,dusk=16-segs,night=0})
TheWorld:PushEvent("ms_setphase","day")
local home=a:GetPosition()
TheWorld.components.wicker_hearth:SetHome(home)
for _=1,6 do a.components.inventory:GiveItem(SpawnPrefab("meatballs")) end
local Explore=require("wicker_explore")
Explore.Want("fixture: explore")
local grid=Explore.Grid()
local start=grid.count
out("SETUP home",string.format("%.0f,%.0f",home.x,home.z),"seen="..start)
TheSim:SetTimeScale(cfg.timescale or 4)
local t0=GetTime()
local far=0
local task
task=TheWorld:DoPeriodicTask(10,function()
    local t=GetTime()-t0
    local p=a:GetPosition()
    local d=p:Dist(home)
    far=math.max(far,d)
    local owner=TheWorld.components.wicker_survivor
    local m=owner.machine
    local failed=0
    for _ in pairs(grid.failed) do failed=failed+1 end
    out(string.format("t=%.0f seen=%d failed=%d home_d=%.0f task=%s budget=%s",t,grid.count,failed,d,
        tostring(m and m.current and m.current.id),tostring(Explore.Budget(a) and math.floor(Explore.Budget(a)))))
    if t>(cfg.limit or 600) then
        out("RESULT",grid.count-start>=8 and "pass" or "fail","new_cells="..(grid.count-start),string.format("farthest=%.0f",far),"failed="..failed)
        task:Cancel()
        TheSim:SetTimeScale(1)
        out("DONE")
    end
end)
