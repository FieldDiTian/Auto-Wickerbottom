name = "Autonomous Wickerbottom"
description = "Summon Wickerbottom with the Wickerbottom Singularity, then give her orders with the Wickerbottom Guide."
author = "Di Tian"
version = "0.4.0"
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
        name = "autonomous_missions",
        label = "Autonomous missions / 自主主线",
        hover = "Allow mission progress, optional cave trips and boss hunts. Guide orders and home defense work with this off. / 开启自主任务、下洞和讨伐。关闭时照常听令和守家。",
        options = {{description="Off / 关",data=false},{description="On / 开",data=true}},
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
        hover = "Keeps recent decisions and Guide issue reports in the shard save folder / 在分片存档中保留近期决策及指南标记的异常现场",
        options = {
            {description="On / 开",data=true},
            {description="Off / 关",data=false},
        },
        default=true,
    },
    {
        name = "agent",
        label = "Adviser bridge / 外部顾问接口",
        hover = "Lets a program beside the game (for example a language model) read her situation and send bounded advice. Chat lines are included in what it reads. / 让游戏外的程序（如大模型）读取她的处境并给出有限建议；读取内容包含聊天。",
        options = {
            {description="Off / 关",data="off"},
            {description="Read only / 只读",data="read"},
            {description="Advise / 可建议",data="advise"},
        },
        default="off",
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
