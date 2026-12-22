-- lua playtest/unit/quill_ground.lua /path/to/unpacked/DST/scripts
-- Runs installed mouse/controller input, native components and buffered cast.
local native = arg[1] or os.getenv("DST_SCRIPTS")
if not native then
    print("SKIP quill ground input (set DST_SCRIPTS to the installed scripts directory)")
    return
end
package.path = "autonomous_wickerbottom/scripts/?.lua;"..native.."/?.lua;"..package.path
local function read(name)
    local file = assert(io.open(native.."/"..name..".lua","rb"))
    local contents = file:read("*a"):gsub("\r\n","\n")
    file:close()
    return contents
end
local function loadMethod(source, pattern)
    assert(loadstring(assert(source:match("("..pattern..".-\nend)"),pattern)))()
end
local function yes() return true end
local function no() return false end
local function noop() end
dofile(native.."/class.lua")
local Point = Class(function(self,x,y,z) self.x,self.y,self.z=x,y,z end)
function Point:Get() return self.x,self.y,self.z end
Vector3 = Point
DynamicPosition = Class(function(self,pt) self.local_pt=pt end)
function DynamicPosition:GetPosition() return self.local_pt end
function net_bool()
    return {value=function(self) return self.v end, set=function(self,v) self.v=v end}
end
function net_tinybyte()
    return {v=0, value=function(self) return self.v end, set=function(self,v) self.v=v end}
end
TheWorld = {ismastersim=true, Map={CanCastAtPoint=function(_,pos,always,water,radius)
    assert(not always and not water and radius==0)
    return pos.z >= 0
end}}
local locale="en"
TILE_SCALE=4
TheNet,TheInput,LOC = {IsDedicated=no},{GetHUDEntityUnderMouse=noop},{GetLocaleCode=function() return locale end}
GetInventoryItemAtlas = function(name) return name end
GetMinimapAtlas = function(name) assert(name=="friendlyfruitfly.png"); return "minimap" end
GetTime = function() return 1 end
ACTIONS = {CASTAOE={code=13,invalid_hold_action=true,distance=8},LOOKAT={code=14},WALKTO={code=15}}
CONTROL_PRIMARY,CONTROL_CONTROLLER_ACTION,CONTROL_ACCEPT=1,2,3
ShouldItemMimicBeRevealedFor,CanEntitySeeTarget = no,no
SetClientRequestedAction,ClearClientRequestedAction = noop,noop
CanEntitySeePoint = yes
dofile(native.."/bufferedaction.lua")
loadMethod(read("actions"),"ACTIONS%.CASTAOE%.fn = function%(act%)")
PlayerController, EntityScript = {}, {}
local controllerSource = read("components/playercontroller")
for _,name in ipairs({"StartAOETargetingUsing","GetActiveSpellBook","CancelAOETargeting","IsAOETargeting",
    "DoControllerActionButton","OnLeftClick","OnRemoteLeftClick","OnRemoteControllerActionButtonPoint",
    "GetGroundUseAction","GetMapTarget","DoAction","DoActionAutoEquip"}) do
    loadMethod(controllerSource,"function PlayerController:"..name.."%(")
end
loadMethod(read("entityscript"),"function EntityScript:PerformBufferedAction%(")
Reticule={}
local reticuleSource=read("components/reticule")
loadMethod(reticuleSource,"function Reticule:UpdatePosition%(")
loadMethod(reticuleSource,"function Reticule:PingReticuleAt%(")
local quill, buffered, nativePings, ping
local player = {components={combat={SetTarget=noop}}, replica={inventory={ReturnActiveItem=noop}},
    IsValid=yes,HasTag=no,PushEvent=noop}
player.HUD = {OpenSpellWheel=function(_,_,items) assert(#items==10) end}
player.userid = "quill-issuer"
function player:GetBufferedAction() return self.bufferedaction end
ThePlayer = player
local pc = setmetatable({
    inst=player,ismastersim=true,map=TheWorld.Map,remote_controls={},UsingMouse=yes,IsBusy=no,IsEnabled=yes,
    CancelPlacement=noop,CancelDeployPlacement=noop,ClearActionHold=noop,ClearControlMods=noop,
    DecodeControlMods=noop,EncodeControlMods=function() return 0 end,
    RefreshReticule=function(self,inst) self.reticule=inst and inst.components.reticule end,
    PullUpMap=function() error("point orders must stay in the world view") end,
},{__index=PlayerController})
local serverMotor = {PushAction=function(_,act) player.bufferedaction=act; buffered=act end}
pc.locomotor=serverMotor
player.components.playercontroller=pc
local cursor = Vector3(3,0,4)
local function groundAction(pt,book)
    if not TheWorld.Map:CanCastAtPoint(pt,false,false,0) then return nil end
    return BufferedAction(player,nil,ACTIONS.CASTAOE,book,pt)
end
function pc:GetRightMouseAction() return groundAction(cursor,quill) end
local function ring()
    return {DoTaskInTime=noop, Remove=noop, AddChild=function(self,child) self.child=child end,AnimState={SetBloomEffectHandle=noop,SetMultColour=noop,SetAddColour=noop,
        Hide=function(self,layer) assert(layer=="Layer 70") end,SetScale=function(self,x,y) self.scaleX,self.scaleY=x,y end},
        Transform={SetScale=function(self,x,y,z) self.scale=x end,SetPosition=function(self,x,y,z) self.x,self.z=x,z end}}
end
function SpawnPrefab(name)
    assert(name=="reticuleaoe_1d2_12" or name=="reticule" or name=="tile_outline")
    if name~="reticuleaoe_1d2_12" then return ring() end
    nativePings=nativePings+1
    ping=ring()
    return ping
end
local function checkRing(fx,radius)
    assert(fx.Transform.x==cursor.x and fx.Transform.z==cursor.z)
    assert(fx.AnimState.scaleX==1.5*radius/12 and fx.AnimState.scaleY==1.5*radius/12,"preview boundary differs from work or spell radius")
end
player.components.playeractionpicker={
    HasContainerWidgetAction=no,
    GetPointActions=function(_,pos,book,right) return right and {groundAction(pos,book)} or {} end,
    DoGetMouseActions=function(_,pos,target,book) return nil,groundAction(pos,book) end,
}
local issued,rpcs,handlers={}, {}, {}
function net_bool() local n={v=false}; function n:set(v) self.v=v end; function n:value() return self.v end; return n end
function net_tinybyte() local n={v=0}; function n:set(v) self.v=v end; function n:value() return self.v end; return n end
package.loaded.wicker_books={Rules={book_silviculture=true}}
package.loaded.wicker_player_orders={Issue=function(who,tool,kind,args)
    assert(who==player and tool==quill)
    issued[#issued+1]={kind=kind,args=args}
    return true
end}
local Quill = require("wicker_quill_ui")
local function rpcName(_,name) return name end
Quill.Register({
    AddComponentPostInit=function(key,bind) assert(key=="playercontroller"); bind(pc) end,
    AddModRPCHandler=function(_,name,f) handlers[name]=f end,
    AddClientModRPCHandler=function(_,name,f) handlers["client_"..name]=f end,
    GetModRPC=rpcName,GetClientModRPC=rpcName,
    SendModRPCToClient=function(name,who,...) assert(who==player.userid); handlers["client_"..name](...) end,
    SendModRPCToServer=function(name,...) rpcs[#rpcs+1]={name=name,args={...}} end
})
local owns = function(_,p) return p==player end
quill={prefab="wicker_command_quill",_wickerGuideActive=true,components={inventoryitem={GetGrandOwner=function() return player end}},
    replica={inventoryitem={IsGrandOwner=owns,IsHeldBy=owns}},IsValid=yes,events={},tags={},OnUsedAsItem=noop}
function quill:ListenForEvent(event,fn) self.events[event]=fn end
function quill:DoTaskInTime() end
function quill:AddTag(tag) self.tags[tag]=true end
function quill:HasTag(tag) return self.tags[tag]==true end
function quill:AddComponent(name)
    if name=="reticule" then
        self.components[name]={inst=self,targetpos=cursor,reticule=ring(),UpdateColour=noop,OnRemoveFromEntity=noop,
            PingReticuleAt=Reticule.PingReticuleAt}
    else
        self.components[name]=require("components/"..name)(self)
    end
end
function quill:RemoveComponent(name)
    self.components[name]:OnRemoveFromEntity()
    self.components[name]=nil
end
FRAMES=1/30
TUNING=setmetatable({BOOK_FIRE_RADIUS=16},{__index=function()return 10 end})
Prefabs,STRINGS={}, {NAMES={}}
for _,id in ipairs(require("wicker_book_catalog").Ordered) do Prefabs[id]=true end
local slot={farm=1,harvest=2,beefalo=4,manure=5,axe=7,battle=8,read=9}
local areaLabels={
    zh={"锄这片田","给这片作物浇水","在这片田播种（先用她背包里的种子）","照料这片作物"},
    en={"Till this area","Water these crops","Sow this plot (her pack's seeds first)","Tend these crops"},
}
local battleLabels={
    zh={"备战","坚守阵地","讨伐"},
    en={"Prepare","Hold ground","Hunt"},
}
for _,code in ipairs({"zh","en"}) do
    locale=code
    Quill.Configure(quill)
    local menu=quill.components.spellbook
    local old=ChatHistory
    local notice
    ChatHistory={OnSystemMessage=function(_,message) notice=message end}
    for i,key in ipairs({"battle","hold","hunt"}) do
        local title=battleLabels[code][i]
        assert(menu.items[slot.battle].nestedwheel.items[i].label==title)
        handlers.client_feedback("server details",key)
        assert(notice==title)
    end
    ChatHistory=old
    for i,title in ipairs(areaLabels[code]) do
        assert(menu.items[slot.farm].nestedwheel.items[i].label==title)
    end
end
local wheel = quill.components.spellbook
do
    local function noop() end
    local button={image={AddChild=function(_,child) return child end},SetImageNormalColour=noop,SetFocusScale=noop}
    local old=package.loaded["widgets/image"]
    package.loaded["widgets/image"]=function(atlas,tex)
        assert(atlas and type(tex)=="string")
        return {SetSize=function(_,w,h) assert(type(w)=="number" and w>0 and h==w) end,
            SetTint=noop,SetPosition=function(_,x,y) assert(type(x)=="number" and type(y)=="number") end,SetClickable=noop}
    end
    local manage=wheel.items[10]
    manage.postinit(button)
    for _,child in ipairs(manage.nestedwheel.items) do child.postinit(button) end
    package.loaded["widgets/image"]=old
end
local function choose(index,child)
    wheel:OpenSpellBook(player)
    local parent=wheel.items[index]
    if child then
        assert(not parent.execute)
        parent.nestedwheel.items[child].execute()
    else
        assert(wheel:SelectSpell(index))
        parent.execute(quill)
    end
end
local aoe=quill.components.aoetargeting
nativePings=0
assert(aoe:GetRange()==8 and not aoe.allowwater)
choose(slot.farm,4)
assert(pc:IsAOETargeting() and pc.reticule.mouseenabled and pc.reticule.twinstickrange==8)
assert(pc.reticule.pingprefab=="reticuleaoe_1d2_12" and pc.reticule.updatepositionfn)
Reticule.UpdatePosition(pc.reticule)
checkRing(pc.reticule.reticule,16)
pc:CancelAOETargeting()
assert(#issued==0 and #rpcs==0 and not pc:IsAOETargeting())
local function finish(kind)
    assert(buffered and player.bufferedaction==buffered and EntityScript.PerformBufferedAction(player))
    assert(issued[#issued].kind==kind and issued[#issued].args.x==cursor.x and issued[#issued].args.z==cursor.z)
    player.bufferedaction=buffered
    assert(not EntityScript.PerformBufferedAction(player),"one cast cannot issue twice")
    buffered=nil
end
choose(slot.farm,4)
cursor.z=-1
pc:OnLeftClick(true)
assert(pc:IsAOETargeting() and #issued==0 and nativePings==0)
cursor.z=4
pc:OnLeftClick(true)
assert(not pc:IsAOETargeting() and #issued==0 and nativePings==1)
checkRing(ping,16)
finish("tend")
choose(slot.farm,2)
pc:DoControllerActionButton()
finish("water")
assert(nativePings==2 and #issued==2)
-- A remote client sends the parameter receipt, followed by an ordinary DST
-- ground-action RPC. Run both native server input handlers against their RPCs.
RPC = {LeftClick="mouse",ControllerActionButtonPoint="pad"}
local wire
function SendRPCToServer(name,...)
    wire={name=name,args={...}}
end
local manureMenu=wheel.items[slot.manure].nestedwheel
assert(manureMenu and #manureMenu.items==3 and wheel.items[slot.manure].execute==nil)
manureMenu.items[2].execute()
local pastureRequest=table.remove(rpcs)
assert(pastureRequest.name=="issue" and pastureRequest.args[2]=="pasture_manure")
manureMenu.items[3].execute()
assert(wheel.items[wheel:GetSelectedSpell()].wickerOrder=="fertilize")
Reticule.UpdatePosition(pc.reticule)
checkRing(pc.reticule.reticule,4*TILE_SCALE)
pc:CancelAOETargeting()
assert(#rpcs==0 and #issued==2)

for _,case in ipairs({{"mouse","harvest"},{"pad","harvest"},{"mouse","fertilize"},{"pad","fertilize"},{"mouse","mine"},{"pad","dig"},{"mouse","chop"}}) do
    local input,kind=case[1],case[2]
    local n=#issued
    TheWorld.ismastersim=false
    pc.ismastersim,pc.locomotor=false,nil
    -- The real client controller has no master-only DoAction wrapper.
    local bound=pc.DoAction
    pc.DoAction=PlayerController.DoAction
    local tool={mine=1,chop=2,dig=3}
    if kind=="fertilize" then manureMenu.items[3].execute()
    elseif tool[kind] then choose(slot.axe,tool[kind])
    else choose(slot.harvest) end
    if input=="mouse" then pc:OnLeftClick(true) else pc:DoControllerActionButton() end
    assert(wire.name==input and rpcs[#rpcs].name=="aim" and #issued==n)
    pc.ismastersim,pc.locomotor=true,serverMotor
    pc.DoAction=bound
    TheWorld.ismastersim=true
    local receipt=table.remove(rpcs)
    handlers.aim(player,unpack(receipt.args,1,7))
    assert(#issued==n and not player.bufferedaction)
    if input=="mouse" then
        local code,x,z,target,up,mods,force,mod,_,_,book,spell=unpack(wire.args,1,12)
        pc:OnRemoteLeftClick(code,Vector3(x,0,z),target,up,mods,force,mod,book,spell)
    else
        local code,x,z,up,force,mod,_,_,special,book,spell=unpack(wire.args,1,11)
        pc:OnRemoteControllerActionButtonPoint(code,Vector3(x,0,z),up,force,mod,special,book,spell)
    end
    finish(kind)
    assert(#issued==n+1)
end
-- An early aim, another owner's args, a changed location, an interrupted cast
-- or a drop/reacquire must never move a player's selected stack or issue work.
local n=#issued
handlers.issue(player,quill,"tend",0,"",3,4)
assert(#issued==n)
-- Only isolate the popup here; the material chooser and transfer run in the final pass.
local dialogs=require("wicker_quill_dialogs")
local function selectLeaf(root,child)
    local original=dialogs.Choose
    dialogs.Choose=noop
    choose(root,child)
    dialogs.Choose=original
    return wheel:GetSelectedSpell()
end
-- Sowing is a plain area order: no seeds are chosen or handed over.
selectLeaf(slot.farm,3)
handlers.aim(player,quill,"plant",0,"",3,4)
pc:DoAction(groundAction(cursor,quill),quill)
finish("plant")
assert(issued[n+1].args.item==nil and issued[n+1].args.quantity==nil,"the sow order carries only the plot")
local function bookIndex(name)
    for i,item in ipairs(wheel.items[slot.read].nestedwheel.items) do
        if item.book==name then return i end
    end
    error("missing native book "..name)
end
selectLeaf(slot.read,bookIndex("book_web"))
handlers.aim(player,quill,"read",0,"book_silviculture",3,4)
pc:DoAction(groundAction(cursor,quill),quill)
assert(not buffered,"a different book in the same menu must not authorize a cast")
selectLeaf(slot.read,bookIndex("book_silviculture"))
handlers.aim(player,quill,"read",0,"book_silviculture",3,4)
pc:DoAction(groundAction(cursor,quill),quill)
finish("read")
assert(issued[n+2].args.book=="book_silviculture")
choose(slot.battle,1)
assert(not pc:IsAOETargeting() and #rpcs==1 and rpcs[1].name=="issue","combat preparation is immediate")
handlers.issue(player,unpack(rpcs[1].args,1,7))
assert(issued[#issued].kind=="battle")
-- Both tile actions require a point, neither sends a mode toggle.
do
    local menu=wheel.items[slot.battle].nestedwheel.items
    assert(#menu==7,"prepare, hold, hunt, two summons and two multi-night hunts")
    for i=2,#menu do
        local before=#rpcs
        choose(slot.battle,i)
        assert(pc:IsAOETargeting() and #rpcs==before)
        if i<=3 then assert(aoe:GetRange()>1000) else assert(aoe:GetRange()>0) end
        pc:CancelAOETargeting()
    end
end
-- Stand-by aims a post; while she stands by the same button ends it at once.
-- Logging out also aims the spot where she should leave.
do
    local manage=wheel.items[10].nestedwheel.items
    assert(manage[4].label:find("Stand by",1,true) or manage[4].label:find("待机",1,true))
    choose(10,4)
    assert(pc:IsAOETargeting(),"stand-by aims a post")
    assert(aoe:GetRange()>1000,"a stand-by post can be marked anywhere on screen without walking closer")
    pc:CancelAOETargeting()
    choose(10,6)
    assert(pc:IsAOETargeting(),"logout aims a spot")
    pc:CancelAOETargeting()
    local before,beforeRpc=#issued,#rpcs
    quill._wickerStandby:set(true)
    choose(10,4)
    assert(not pc:IsAOETargeting(),"ending stand-by does not aim")
    local sent=issued[#issued] and #issued>before and issued[#issued].kind=="end_standby"
    for i=beforeRpc+1,#rpcs do if rpcs[i].args[2]=="end_standby" then sent=true end end
    assert(sent,"End stand-by is sent at once")
    quill._wickerStandby:set(false)
end
print("PASS bilingual labels, four-turf preview and ping, native quill mouse and controller point casting, remote RPCs, cancellation, book receipt and duplicate suppression")

-- Run the installed spells' own target scans, then request the actual catalog
-- through the Guide. Click each book and compare its preview and its cast ping.
do
    FRAMES=1/30
    TUNING=setmetatable({BOOK_FIRE_RADIUS=16},{__index=function()return 10 end})
    package.loaded.wicker_books=nil
    local books=require("wicker_books")
    local stocked={book_horticulture=30,book_horticulture_upgraded=30,book_silviculture=30,book_fire=16}
    local shelf={}
    for name in pairs(stocked) do
        shelf[#shelf+1]={prefab=name,IsValid=yes,components={inventoryitem={},book={},
            finiteuses={GetUses=function()return 3 end}}}
    end
    local reader={IsValid=yes,Transform={GetWorldPosition=function()return cursor:Get() end},
        components={inventory={GetNumSlots=function()return #shelf end,GetOverflowContainer=noop,
            GetItemInSlot=function(_,i)return shelf[i] end}}}
    TheWorld.components={wicker_survivor={actor=reader}}
    local scanned
    local stockEnv=setmetatable({Asset=noop,TheSim={FindEntities=function(_,x,y,z,r)
        assert(x==cursor.x and z==cursor.z);scanned=r;return {}
    end}},{__index=_G})
    local source=assert(read("prefabs/books"):match("^(.-)local function MakeBook%("))
    local defs=setfenv(assert(loadstring(source.."return book_defs")),stockEnv)()
    local receiver=handlers.client_book_list
    local checked=false
    handlers.client_book_list=function(ticket,names,ranges,ready)
        assert(ticket==901)
        local available={}
        for id in ready:gmatch("[^,]+") do available[id]=true end
        local catalog={}
        local nextRange=ranges:gmatch("[^,]+")
        for id in names:gmatch("[^,]+") do catalog[id]=tonumber(nextRange()) end
        for _,def in ipairs(defs) do
            assert(catalog[def.name]==books.Rules[def.name].range,"missing native book or radius: "..def.name)
            assert((available[def.name] or false)==(stocked[def.name]~=nil))
        end
        checked=true
    end
    handlers.books(player,quill,901)
    assert(checked,"spell catalog must include books absent from the shelf")
    handlers.client_book_list=receiver
    local reading=wheel.items[slot.read].nestedwheel.items
    assert(#reading==#defs)
    local byBook={}
    for i,item in ipairs(reading) do
        assert(not byBook[item.book])
        byBook[item.book]=i
    end
    TheWorld.Map.GetTileCenterPoint=function(_,x,y,z) return x,0,z end
    for _,def in ipairs(defs) do
        local index=assert(byBook[def.name],def.name)
        if stocked[def.name] then
            scanned=nil
            def.fn({},reader)
            assert(scanned==stocked[def.name])
        end
        choose(slot.read,index)
        assert(pc:IsAOETargeting() and wheel.items[wheel:GetSelectedSpell()].book==def.name)
        local radius=books.Rules[def.name].range
        if def.name~="book_rain" and radius>0 then
            Reticule.UpdatePosition(pc.reticule)
            checkRing(pc.reticule.reticule,radius)
        end
        pc:DoControllerActionButton()
        finish("read")
        assert(issued[#issued].args.book==def.name)
    end
    -- World effects have no finite radial boundary. Rain still wets the farm
    -- tiles intersected by the native +/- one turf sample square.
    local target=require("wicker_quill_target")
    target.SetPreview(quill,"read","book_moon",0)
    assert(aoe.reticule.reticuleprefab=="reticule" and aoe.reticule.pingprefab=="reticule")
    target.SetPreview(quill,"read","book_rain",4)
    TheWorld.Map.GetTileCenterPoint=function(_,x,y,z)
        return math.floor((x+2)/4)*4,0,math.floor((z+2)/4)*4
    end
    local square=ring()
    aoe.reticule.updatepositionfn(quill,cursor,square)
    assert(square.child.Transform.scale==3 and square.child.Transform.x+cursor.x==4)
    assert(square.child.Transform.z+cursor.z==4 and square.Transform.x==cursor.x)
    target.SetPreview(quill,"read","book_birds",12)
    local annulus=ring()
    aoe.reticule.updatepositionfn(quill,cursor,annulus)
    checkRing(annulus,12)
    assert(annulus.child.AnimState.scaleX==1.5*6/12)

    -- Host settings, including a value unlike any default, also reach previews.
    local config={}
    setfenv(assert(loadfile("autonomous_wickerbottom/modinfo.lua")),config)()
    local defaults={}
    for _,opt in ipairs(config.configuration_options) do defaults[opt.name]=opt.default end
    local area=require("wicker_command_area")
    for _,kind in ipairs({"tend","water","harvest","till","plant","chop","mine","dig"}) do
        assert(area.Radius(kind)==TILE_SCALE*defaults["radius_"..kind])
    end
    area.Configure(function(key)return key=="radius_tend" and 5 end)
    choose(slot.farm,4)
    Reticule.UpdatePosition(pc.reticule)
    checkRing(pc.reticule.reticule,20)
    pc:CancelAOETargeting()
    assert(area.Radius("tend")==20 and area.Radius("water")==16)
end
print("PASS both native Horticulture spells and Silviculture scan 30; selected book catalog, preview and confirmed cast match; independent host turf settings")

-- A native menu parent cannot serve as a ground cast.
do
    assert(wheel:SelectSpell(slot.axe))
    handlers.aim(player,quill,"mine",0,"",cursor.x,cursor.z)
    pc:DoAction(groundAction(cursor,quill),quill)
    assert(not buffered)
    for i,goal in ipairs({"ornery","rider","pudgy","default"}) do
        choose(slot.beefalo,i)
        local request=table.remove(rpcs)
        assert(request.name=="issue" and not pc:IsAOETargeting())
        handlers.issue(player,unpack(request.args,1,7))
        assert(issued[#issued].kind=="beefalo" and issued[#issued].args.tendency==goal)
    end
end
print("PASS native CASTAOE selects the exact child and book and rejects stale receipts, mounted-training preference travels over RPC")

-- Reuse this native client/controller harness with the production order receiver.
for i=#rpcs,1,-1 do rpcs[i]=nil end
dofile("playtest/fixtures/guide_leaf_orders.lua")({
    player=player, quill=quill, wheel=wheel, choose=choose, cursor=cursor, pc=pc,
    flush=function(name)
        assert(#rpcs==1,"expected exactly one outgoing "..name.." RPC, got "..#rpcs)
        local request=table.remove(rpcs)
        assert(request.name==name, tostring(request.name).." instead of "..name)
        handlers[name](player,unpack(request.args,1,7))
    end,
    cast=function()
        assert(pc:IsAOETargeting())
        local bound=pc.DoAction
        TheWorld.ismastersim=false
        pc.ismastersim,pc.locomotor,pc.DoAction=false,nil,PlayerController.DoAction
        wire=nil
        pc:OnLeftClick(true)
        assert(wire and wire.name=="mouse" and #rpcs==1 and not pc:IsAOETargeting())
        local receipt=table.remove(rpcs)
        assert(receipt.name=="aim")
        TheWorld.ismastersim=true
        pc.ismastersim,pc.locomotor,pc.DoAction=true,serverMotor,bound
        handlers.aim(player,unpack(receipt.args,1,7))
        local code,x,z,target,up,mods,force,mod,_,_,guide,spell=unpack(wire.args,1,12)
        pc:OnRemoteLeftClick(code,Vector3(x,0,z),target,up,mods,force,mod,guide,spell)
        local ok=buffered~=nil and EntityScript.PerformBufferedAction(player)
        buffered=nil
        return ok
    end,
})
