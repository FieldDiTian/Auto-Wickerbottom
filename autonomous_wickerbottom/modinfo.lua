name = "Autonomous Wickerbottom"
description = "Summon Wickerbottom with the Wickerbottom Singularity, then give her orders with the Wickerbottom Guide."
author = "Di Tian"
version = "0.3.19"
api_version = 10
dst_compatible = true
server_only_mod = false
all_clients_require_mod = true
client_only_mod = false

configuration_options = {
    {
        name = "mode",
        label = "Autonomous behavior",
        options = {
            { description = "Forage", data = "forage" },
            { description = "Isolated smoke test", data = "smoke" },
            { description = "Isolated test home", data = "home" },
        },
        default = "forage",
    },
    {
        name = "test_auto_summon",
        label = "Offline fixture auto-summon",
        options = {{description="Off",data=false},{description="On",data=true}},
        default = false,
    },
    {
        name = "perf_sampling",
        label = "Isolated playtest performance log",
        options = {
            {description="Off",data=false},
            {description="Record frame and decision timings",data=true},
        },
        default=false,
    },
    {
        name = "test_observer",
        label = "Local test Wilson",
        options = {
            {description="Off",data=false},
            {description="Protect the registered observer",data=true},
        },
        default=false,
    },
    {
        name = "debug_log",
        label = "Bot debug log / 机器人调试日志",
        hover = "Keeps her recent decisions in save/wickerbot_debug.txt for bug reports / 在存档 save/wickerbot_debug.txt 里保留最近的决策记录，便于反馈问题",
        options = {
            {description="On / 开",data=true},
            {description="Off / 关",data=false},
        },
        default=true,
    },
    {
        name = "learning",
        label = "World experience",
        options = {
            {description="Record outcomes",data=false},
            {description="Use learned estimates",data=true},
        },
        default=false,
    },
}

local radiusOptions={}
for tiles=1,8 do
    radiusOptions[tiles]={description=""..tiles,data=tiles}
end
local areaSettings={
    {"tend","照料 / Tend",4}, {"water","浇水 / Water",4},
    {"plant","播种 / Sow",4}, {"till","锄地 / Till",4},
    {"harvest","采收 / Harvest",4}, {"chop","砍树 / Chop",4},
    {"mine","开采 / Mine",4}, {"dig","挖掘 / Dig",4},
}
for i=1,#areaSettings do
    local entry=areaSettings[i]
    configuration_options[#configuration_options+1]={
        name="radius_"..entry[1], label=entry[2].." · 地皮半径 / Turf radius",
        options=radiusOptions, default=entry[3],
    }
end
