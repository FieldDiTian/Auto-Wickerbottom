-- Dusk regression from the spring parallel trial. A numeric fuel request
-- from a chest reached an undeclared COOLING lookup under DST's strict.lua.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
TUNING={SEG_TIME=30}
FUELTYPE={BURNABLE="burnable",USAGE="usage"}
local fuel=require("wicker_fire_fuel")
local function yes() return true end
local target={prefab="coldfirepit",IsValid=yes,components={fueled={CanAcceptFuelItem=yes,fueltype="cold"}}}
local nitre={prefab="nitre",IsValid=yes,GetIsWet=function() return false end,
    components={fuel={fuelvalue=60,fueltype="cold"}}}
local house={actor={components={inventory={FindItems=function() return {} end}}}}
function house:eachStock(fn) fn(nitre,false) end
function house:counts() return {nitre=4} end -- fewer than the six she would take
function house:reserved() return 0 end
local fetched
function house:fetch(name,n,needed,valid)
    assert(name=="nitre" and needed() and valid(nitre))
    fetched=n
    return true
end
assert(fuel.UseFuel(house,target,true,false,function() return 1 end))
assert(fetched==4,"Keep the cold fire reserve when fetching nitre")
target.prefab="other_fueled_object"
assert(fuel.UseFuel(house,target,true,false,function() return 1 end))
assert(fetched==1,"Do not apply the cold fire reserve to other targets")
-- A few wet tufts in hand do not stand in for the twigs in the chest (E05).
TUNING.WET_FUEL_PENALTY=.75
TheWorld={state={isnight=true},components={}}
package.loaded.wicker_field_safety=package.loaded.wicker_field_safety or {SafePoint=yes,SafeLeg=yes}
local pit={prefab="firepit",IsValid=yes,components={fueled={CanAcceptFuelItem=yes,fueltype="burnable",GetPercent=function() return .1 end}}}
local function burn(name,value,wet)
    return {prefab=name,IsValid=yes,GetIsWet=function() return wet end,components={fuel={fuelvalue=value,fueltype="burnable"},
        inventoryitem={GetGrandOwner=function() return nil end}}}
end
local tuft,twig=burn("cutgrass",15,true),burn("twigs",60,false)
house.actor.components.inventory.FindItems=function(_,fn) return fn(tuft) and {tuft} or {} end
house.counts=function() return {twigs=40,cutgrass=30} end
house.eachStock=function(_,fn) fn(twig,false) end
local got
house.fetch=function(_,name) got=name;return true end
house.action=function(_,_,_,item) got=item.prefab;return true end
ACTIONS=ACTIONS or {ADDFUEL={},ADDWETFUEL={}}
assert(fuel.UseFuel(house,pit,true,false,function() return 200 end) and got=="twigs","the better fuel is fetched")
assert(fuel.UseFuel(house,pit,true,false,function() return 5 end) and got=="cutgrass","enough in hand")
house.eachStock=function() end
TheSim={FindEntities=function() return {} end}
house.actor.Transform={GetWorldPosition=function() return 0,0,0 end}
assert(fuel.UseFuel(house,pit,true,false,function() return 200 end) and got=="cutgrass","nothing better, so this")
print("PASS night fire takes the better fuel")
do
    local recipe,round=GetValidRecipe,RoundBiasedUp
    GetValidRecipe=function(name)
        if name=="coldfire" then return {name=name,ingredients={{type="cutgrass",amount=3},{type="nitre",amount=2}}} end
    end
    RoundBiasedUp=math.ceil
    TheWorld.state={issummer=true,isday=true}
    local buffered,stock,held,level=false,100,3,.4
    local machine={prefab="firesuppressor",IsValid=yes,components={fueled={CanAcceptFuelItem=yes,GetPercent=function()return level end}}}
    local inv={Has=function(_,_,n)return held>=n,held end}
    local builder={KnowsRecipe=yes,IsBuildBuffered=function()return buffered end,ingredientmod=1}
    local h={actor={components={builder=builder,inventory=inv}},reserved=house.reserved,
        counts=function()return {cutgrass=stock,nitre=10} end}
    local carried,stored=burn("cutgrass",15,false),burn("cutgrass",15,false)
    function inv:FindItems(fn) return fn(carried) and {carried} or {} end
    function h:eachStock(fn) fn(stored,false) end
    local take
    function h:fetch(name,n) take=n;return true end
    function h:action() take="burn";return true end
    local function nextStep()
        take=nil
        assert(fuel.UseFuel(h,machine,true,false,function() return true end))
        return take
    end
    assert(nextStep()==4,"fetch above the three grass needed for a field fire")
    held=4;assert(nextStep()=="burn")
    held,stock=3,3;assert(nextStep()=="burn","no alternative in storage")
    stock,buffered=100,true;assert(nextStep()=="burn","already paid for the fire")
    buffered,level=false,0;assert(nextStep()=="burn","dry machine before a reserve")
    machine.prefab="coldfirepit"
    assert(nextStep()==4,"a dry pit alone does not justify spending the field kit")
    h.actor.components.temperature={IsOverheating=yes}
    assert(nextStep()=="burn","immediate heat damage takes precedence")
    TheWorld.state={isnight=true}
    GetValidRecipe,RoundBiasedUp=recipe,round
end
-- The planner turned down what she held: the chest is looked at, no crash.
do
    house.eachStock=function(_,fn) fn(twig,false) end
    house.context={world={}}
    local asked=0
    package.loaded["robot/preparation"]={Fuel=function(_,_,_,rows)
        asked=asked+1
        if asked==1 then return end
        return {item=rows[#rows].item,value=60}
    end}
    got=nil
    assert(fuel.UseFuel(house,pit,true,false,function() return 5 end) and got=="twigs","then the chest")
    house.context=nil
end
print("PASS refused fuel in hand")
-- One trip for grass brings a night's worth, not the single tuft now missing.
do
    house.context=nil
    house.eachStock=function(_,fn) fn(burn("cutgrass",15,false),false) end
    house.actor.components.inventory.FindItems=function() return {} end
    house.counts=function() return {cutgrass=400} end
    local n,valid
    local wayBack,stillCold=true,true
    house.fetch=function(_,_,qty,needed) n,valid=qty,needed;return true end
    local function need(fetching) if stillCold and (fetching or wayBack) then return 5 end end
    assert(fuel.UseFuel(house,pit,true,false,need) and n==20,"a stack of grass for the night")
    wayBack=false
    assert(valid(),"a blocked return route does not cancel a withdrawal")
    stillCold=false
    assert(not valid(),"the need passed at the chest")
    house.counts=function() return {cutgrass=9} end
    assert(fuel.UseFuel(house,pit,true,false,function() return 5 end) and n==9,"or what there is")
    print("PASS grass comes by the stack")
end
-- A refuel called off because the fire had enough is no fault of the pit's.
do
    local Stock=require("wicker_stock")
    ACTIONS=ACTIONS or {ADDFUEL="ADDFUEL",ADDWETFUEL="ADDWETFUEL"}
    function GetTime() return 100 end
    pit.components.fueled.currentfuel=20
    local h={retry={},failed=Stock.failed,calledOff=Stock.calledOff,wasCalledOff=Stock.wasCalledOff}
    h:failed(pit);assert(h.retry[pit],"a refused pit rests");h.retry[pit]=nil
    h:calledOff(pit);assert(h:wasCalledOff(pit));h:failed(pit,45)
    assert(not h.retry[pit],"a called-off one does not")
    assert(not h:wasCalledOff(nil))
    local stick=burn("twigs",15,true)
    house.actor.components.inventory.FindItems=function() return {stick} end
    house.eachStock=function(_,fn) fn(stick,true) end
    house.calledOff,house.wasCalledOff=Stock.calledOff,Stock.wasCalledOff
    local short,check=true
    house.action=function(_,_,_,_,valid) check=valid;return true end
    fuel.UseFuel(house,pit,false,false,function() return short and 5 end)
    assert(check,"she goes to feed it");short=false
    assert(not check() and house:wasCalledOff(pit),"the need passed on the way")
    print("PASS a called-off refuel leaves the pit free")
end
-- The last twigs are for torches while there is grass to burn (SV1).
do
    house.context=nil
    house.actor.components.inventory.FindItems=function() return {} end
    local grass,stick=burn("cutgrass",15,false),burn("twigs",15,false)
    house.eachStock=function(_,fn) fn(stick,false);fn(grass,false) end
    local took,n
    house.fetch=function(_,name,qty) took,n=name,qty;return true end
    house.counts=function() return {twigs=8,cutgrass=300} end
    assert(fuel.UseFuel(house,pit,true,false,function() return 5 end) and took=="cutgrass","grass, not the last twigs")
    house.counts=function() return {twigs=8,cutgrass=5} end
    assert(fuel.UseFuel(house,pit,true,false,function() return 5 end) and took=="twigs","no grass: twigs burn")
    house.counts=function() return {twigs=22,cutgrass=20} end
    assert(fuel.UseFuel(house,pit,true,false,function() return 5 end) and took=="twigs" and n==14,"only the spare ones")
    print("PASS twigs kept for torches")
end
-- A full pack by a dying pit: a piece of gear makes way for the fuel.
do
    house.context=nil
    house.point=function() end
    local inv=house.actor.components.inventory
    inv.FindItems=function() return {} end
    local room=0
    inv.CanAcceptCount=function() return room end
    local goop=burn("glommerfuel",180,false)
    house.counts=function() return {glommerfuel=19} end
    house.eachStock=function(_,fn) fn(goop,false) end
    local shed,got=0
    package.loaded.wicker_storage={ShedGear=function(_,needed) assert(needed());shed=shed+1;room=1;return true end}
    house.fetch=function(_,name) got=name;return room>0 end
    assert(fuel.UseFuel(house,pit,true,false,function() return 200 end) and shed==1 and not got,"a piece is put down first")
    assert(fuel.UseFuel(house,pit,true,false,function() return 200 end) and shed==1 and got=="glommerfuel","then the fuel comes")
end
print("PASS a full pack makes room for fuel")
-- The scarcer of twigs and grass is left alone while the other is plenty (SV1).
assert(fuel.Kindling({twigs=40,cutgrass=300},"twigs")==40 and fuel.Kindling({twigs=40,cutgrass=300},"cutgrass")==8,"burn the grass")
assert(fuel.Kindling({twigs=200,cutgrass=300},"twigs")==8 and fuel.Kindling({twigs=5,cutgrass=10},"twigs")==0,"plenty of both, or neither")
print("PASS the scarcer kindling is kept")

do
    local time=GetTime
    GetTime=function() return 3 end
    TheWorld.state={isday=true,issummer=true}
    local stock={spoiled_food=9,poop=5,boards=4,log=350}
    local floor={}
    local rot,dung,plank,log=burn("spoiled_food",15,true),burn("poop",45,false),burn("boards",180,false),burn("log",45,false)
    local f={fueltype=FUELTYPE.BURNABLE,bonusmult=5,maxfuel=2400,currentfuel=540,CanAcceptFuelItem=yes,GetPercent=function(self)return self.currentfuel/self.maxfuel end}
    local machine={prefab="firesuppressor",components={fueled=f},IsValid=yes}
    for _,v in ipairs({log,plank,dung,rot}) do
        local count=stock[v.prefab]
        v.components.stackable={StackSize=function()return count end}
    end
    local pack={log}
    local stored={plank,dung,rot}
    local h={actor={components={inventory={}}},counts=function()return stock end,reserved=function(_,id)return floor[id] or 0 end}
    local inv=h.actor.components.inventory
    function inv:FindItems(match)
        local out={}
        for _,v in ipairs(pack) do if match(v) then out[#out+1]=v end end
        return out
    end
    function h:eachStockOf(id,fn,accessible)
        assert(accessible)
        for _,v in ipairs(pack) do if v.prefab==id then fn(v,true) end end
        for _,v in ipairs(stored) do if v.prefab==id then fn(v,false) end end
    end
    function h:eachStock(fn,accessible)
        assert(accessible)
        for _,v in ipairs(stored) do fn(v,false) end
    end
    local take,n
    function h:fetch(id,qty,needed,valid)
        assert(needed() and valid(({spoiled_food=rot,poop=dung,boards=plank,log=log})[id]))
        take,n=id,qty
        return true
    end
    function h:action(v,verb,item,valid,done)
        take=item.prefab
        assert(valid() and not done(),"submitting a fuel item alone proves nothing")
        local tank=v.components.fueled
        tank.currentfuel=tank.currentfuel+item.components.fuel.fuelvalue*(tank.bonusmult or 1)
        assert(done())
        return true
    end
    local function nextFuel()
        take,n=nil,nil
        assert(fuel.UseFuel(h,machine,true,false,function()return require("wicker_flingomatic").Low(machine)end))
        return take
    end
    assert(nextFuel()=="spoiled_food" and n==6,"wet rot in storage beats a carried log, even with abundant wood")
    do
        local clock,now=GetTime,3
        GetTime=function()return now end
        local inventory=require("wicker_inventory")
        assert(inventory.FlingerLoad(h) and not h.flingerLoad.packed)
        now,h.held=7,function()return rot end
        assert(inventory.FlingerLoad(h).packed)
        now=35
        assert(inventory.FlingerLoad(h),"allow a return trip measured from receipt")
        now=38
        f.currentfuel=70
        assert(inventory.FlingerLoad(h),"protect actual cargo through a long interruption below reserve")
        f.currentfuel=540
        assert(not inventory.FlingerLoad(h),"rechecks do not extend the same delivery")
        h.held,GetTime=nil,clock
    end
    floor.spoiled_food=8
    assert(nextFuel()=="spoiled_food" and n==1 and h.flingerLoad.count==1)
    floor.spoiled_food=9
    assert(nextFuel()=="poop" and n==2)
    dung.components.inventoryitem.islockedinslot=true
    assert(nextFuel()=="boards" and n==1)
    f.CanAcceptFuelItem=function(_,item)return item~=plank end
    local grass=burn("cutgrass",15,false)
    grass.components.inventoryitem.GetGrandOwner=function() return h.actor end
    stock.cutgrass,stock.twigs=250,240
    pack,stored={grass},{log,plank,dung,rot}
    assert(nextFuel()=="log" and n==2,"stored logs before carried grass")
    local visible=log.components.stackable
    local accessible=2
    log.components.stackable={StackSize=function()return accessible end}
    floor.log=1
    assert(nextFuel()=="log" and n==1,"one accessible log beyond the claim")
    accessible=1
    assert(nextFuel()=="cutgrass" and not n,"distant boxes cannot pay for a reserved log")
    f.currentfuel=540
    log.components.stackable=visible
    floor.log=stock.log
    assert(nextFuel()=="cutgrass" and not n,"leave reserved logs alone")
    f.currentfuel=540
    floor.log=0
    pack,stored={grass,log},{plank,dung,rot}
    log.components.inventoryitem.GetGrandOwner=function() return h.actor end
    assert(nextFuel()=="log" and not n)
    floor.spoiled_food=0
    pack={log,rot}
    rot.components.inventoryitem.GetGrandOwner=log.components.inventoryitem.GetGrandOwner
    assert(nextFuel()=="spoiled_food" and not n)
    pit.components.fueled.currentfuel=0
    assert(fuel.UseFuel(h,pit,false,false,function()return true end) and take=="log","the pit keeps its own policy")
    -- Run the installed action and both fuel components with a controlled
    -- inventory. Field saves do not always have accessible boards.
    local native=arg[1] or os.getenv("DST_SCRIPTS")
    if native then
        package.path=package.path..";"..native.."/?.lua"
        dofile(native.."/class.lua")
        math.clamp=math.clamp or function(n,lo,hi) return math.max(lo,math.min(hi,n)) end
        local Fuel=dofile(native.."/components/fuel.lua")
        local Fueled=dofile(native.."/components/fueled.lua")
        local fp=assert(io.open(native.."/actions.lua","rb"))
        local body=assert(fp:read("*a"):match("(ACTIONS%.ADDFUEL%.fn = function%(act%).-\nend)"))
        fp:close()
        assert(loadstring(body))()
        machine.AddTag,machine.RemoveTag,machine.PushEvent=yes,yes,yes
        local tank=Fueled(machine)
        machine.components.fueled=tank
        tank.accepting,tank.bonusmult=true,5
        tank:InitializeFuelLevel(2400)
        tank.currentfuel=540
        plank.AddTag,plank.RemoveTag,plank.PushEvent=yes,yes,yes
        plank.components.fuel=Fuel(plank)
        plank.components.fuel.fuelvalue=180
        plank.components.inventoryitem.GetGrandOwner=log.components.inventoryitem.GetGrandOwner
        plank.Remove=function(self) self.gone=true end
        inv.RemoveItem=function(_,v) assert(v==plank);return v end
        pack,stored={grass,log,plank},{}
        function h:action(v,verb,item,valid,done)
            assert(valid() and not done() and verb==ACTIONS.ADDFUEL)
            assert(verb.fn({doer=self.actor,target=v,invobject=item}))
            return done()
        end
        assert(fuel.UseFuel(h,machine,true,false,function()return require("wicker_flingomatic").Low(machine)end))
        assert(plank.gone and tank.currentfuel==1440,"the selected board was consumed and added 900 seconds")
        print("PASS native ADDFUEL consumed a board ahead of logs and grass")
    end
    GetTime=time
end

-- Cold first. Once warm, use available kindling before the field kit.
do
    local recipe,round=GetValidRecipe,RoundBiasedUp
    GetValidRecipe=function(name)
        if name=="campfire" then return {ingredients={{type="log",amount=2},{type="cutgrass",amount=3}}} end
        if name=="torch" then return {ingredients={{type="cutgrass",amount=2},{type="twigs",amount=2}}} end
    end
    RoundBiasedUp=math.ceil
    TheWorld={state={iswinter=true,isdusk=true},components={}}
    local logs,grass,heat=2,24,36
    local log=burn("log",90,false)
    local straw=burn("cutgrass",30,false)
    straw.components.stackable={StackSize=function() return grass end}
    local inv={Has=function(_,name,n) return name=="log" and logs>=n end}
    function inv:FindItems(fn)
        local items={}
        for _,v in ipairs({log,straw}) do if fn(v) then items[#items+1]=v end end
        return items
    end
    local h={actor={components={inventory=inv,builder={ingredientmod=1},
        temperature={GetCurrent=function() return heat end,IsFreezing=function() return heat<0 end}}},action=function(_,_,_,item) got=item.prefab;return true end,reserved=house.reserved}
    function h:counts() return {log=logs,cutgrass=250,twigs=250} end
    local function selected()
        got=nil
        assert(fuel.UseFuel(h,pit,true,false,function() return 180 end))
        return got
    end
    assert(selected()=="cutgrass","two logs are the only way to start the next fire")
    heat=10;assert(selected()=="cutgrass","a full stack at the pit covers immediate warmth and the field fire")
    heat=8;assert(selected()=="log","still losing heat in the cold danger zone")
    h.actor.components.temperature.rate=1
    assert(selected()=="cutgrass","already warming beside the pit, keep the replacement fire")
    heat=-1;assert(selected()=="log","even a rising temperature can still mean freezing damage")
    heat=8
    local sticks=burn("twigs",30,false)
    sticks.components.stackable={StackSize=function() return 24 end}
    grass=5
    local find=inv.FindItems
    function inv:FindItems(fn)
        local items=find(self,fn)
        if fn(sticks) then items[#items+1]=sticks end
        return items
    end
    assert(selected()=="twigs","the grass paying for the next campfire isn't spare fuel")
    inv.FindItems=find
    h.actor.components.temperature.rate=nil
    grass=24
    heat=3;assert(selected()=="log","emergency warmth")
    heat=36;grass=12;assert(selected()=="cutgrass","two logs can only build one fire")
    logs=4;assert(selected()=="log","the same grass cannot cover both fires and torch")
    logs=2;grass=10;assert(selected()=="log","the only replacement fire and torch still need their grass")
    grass=24;logs=5;assert(selected()=="log","burn surplus wood")
    GetValidRecipe,RoundBiasedUp=recipe,round
end

do
    TheWorld.state={issummer=true,isdusk=true}
    local allow,stock=true,{nitre=12,cutgrass=1}
    local detector=require("wicker_flingomatic")
    detector.AllowsBuild=function()return allow end
    RoundBiasedUp=math.ceil
    GetValidRecipe=function(name)
        if name=="coldfire" then return {ingredients={{type="cutgrass",amount=3},{type="nitre",amount=2}}} end
        return {ingredients={{type="cutgrass",amount=2}}}
    end
    local fire={prefab="coldfire",IsValid=yes,GetPosition=function()return {} end,
        components={burnable={IsBurning=yes},fueled={fueltype="cold",maxfuel=270,currentfuel=80,
            CanAcceptFuelItem=yes,GetPercent=function(f)return f.currentfuel/f.maxfuel end}}}
    local kept
    local h={actor={components={builder={IsBuildBuffered=function()return false end,ingredientmod=1},
        inventory={FindItems=function()return {} end}}},available=yes,counts=function()return stock end,
        eachStock=function(_,fn)fn(nitre,false)end,reserved=function()return 0 end,
        fetch=function(_,name,n,valid)assert(name=="nitre" and valid());kept=valid;return true end}
    assert(fuel.KeepColdFire(h,fire,false))
    stock.cutgrass=3;assert(not kept(),"a spare build ends the obligation")
    stock.cutgrass=1;stock.heatrock=1;assert(not kept(),"give the stone priority")
    stock.heatrock=0;allow=false;assert(not kept(),"do not feed a suppressed flame")
    allow=true;assert(kept());fire.components.fueled.currentfuel=170
    assert(not kept(),"stop after a confirmed charge")
    fire.components.fueled.currentfuel=80
    TheWorld.state={issummer=true,isday=true}
    h.actor.components.builder.KnowsRecipe=yes
    h.actor.components.inventory={Has=function(_,_,n)return n<=2 end,
        FindItems=function(_,fn)return fn(nitre) and {nitre} or {} end}
    h.fetch=function()error("the last two nitre must not prompt another chest trip")end
    h.action=function(_,target,action,item)return target==fire and action==ACTIONS.ADDFUEL and item==nitre end
    assert(fuel.KeepColdFire(h,fire,false))
    h.reserved=function(_,name)return name=="nitre" and 12 or 0 end
    assert(not fuel.KeepColdFire(h,fire,true),"honour reserved nitre")
end
