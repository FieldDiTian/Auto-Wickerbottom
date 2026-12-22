package.path="./autonomous_wickerbottom/scripts/?.lua;"..package.path
local C=require("robot/craft_goal")
local R={
    spear={ingredients={{type="twigs",amount=2},{type="rope",amount=1},{type="flint",amount=1}}},
    armorwood={ingredients={{type="log",amount=8},{type="rope",amount=2}}},
    rope={ingredients={{type="cutgrass",amount=3}}},
    boards={ingredients={{type="log",amount=4}}},
    treasurechest={ingredients={{type="boards",amount=3}}},
}
local function recipe(p) return R[p] end
local function eq(a,b,msg) if a~=b then error(msg..": "..tostring(a).."~="..tostring(b),2) end end

local n=C.Needs("spear",{},recipe)
eq(n.twigs,2,"spear twigs");eq(n.flint,1,"spear flint");eq(n.cutgrass,3,"spear grass");eq(n.rope,nil,"no rope raw")
n=C.Needs("armorwood",{rope=1},recipe)
eq(n.log,8,"suit logs");eq(n.rope,1,"held rope claimed");eq(n.cutgrass,3,"one rope from grass")
n=C.Needs("treasurechest",{},recipe)
eq(n.log,12,"chest logs")
eq(C.Needs("nothing",{},recipe),nil,"no recipe")
eq(C.Pick({"spear","armorwood"},function(x) return x=="spear" end),"armorwood","first unowned")
eq(C.Pick({"spear"},function() return true end),nil,"all owned")
local short,any=C.Short({log=8,cutgrass=6},{log=8,cutgrass=2})
eq(short.log,nil,"logs met");eq(short.cutgrass,4,"grass short");eq(any,true,"short")
eq(C.Describe({log=8,flint=1},{log=3,flint=5}),"flint 1/1, log 3/8","describe")
local o={craftGoal={name="armorwood",needs={log=8,cutgrass=6}},settleTargets={log=4}}
eq(C.Target(o,"log"),8,"goal target");eq(C.Target(nil,"log"),nil,"no owner")
eq(C.Claimed(o,"log",false),12,"goal and base claim logs");eq(C.Claimed(o,"log",true),0,"emergency burns them")
eq(C.Claimed(o,"twigs",false),0,"unclaimed")
print("craft_goal ok")
