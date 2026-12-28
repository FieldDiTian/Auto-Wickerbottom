-- V13 runs this observer after the scheduler. No action or order is issued.
local function observeAccounts(s,a)
    local c=a.components
    s.in_light=a:IsInLight()
    s.temperature=c.temperature:GetCurrent()
    s.hot=c.temperature:IsOverheating()
    s.wetness=c.moisture:GetMoisture()
    s.insane=c.sanity:IsInsane()
    s.solo=survivor.soloPlayer==true
    if s.tick%30==0 then
        local brain=a._wickerBrain
        local home=brain and brain:Home()
        if home and brain.house and brain.house.eachStock then
            local st,food=require("wicker_strategy").Read(brain.house,home)
            s.stock={food=food,fuel=st.fuel,demand=st.hungerPerDay,
                night=require("robot/ledger").FirePerNight(st,st.season)}
        end
        s.home=WICKER_SV_HOME()
    end
end
