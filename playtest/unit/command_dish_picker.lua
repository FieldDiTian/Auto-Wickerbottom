-- The guide's native catalog RPCs, per-player stars, and independent menu commits.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
LOC={GetLocaleCode=function() return "en" end}
STRINGS={NAMES={MEATBALLS="Meatballs",DRAGONPIE="Dragonpie",SPECIAL="Chef Special"}}
ThePlayer={HUD={},userid="one",HasTag=function() return false end}
local other={HUD={},userid="two",HasTag=ThePlayer.HasTag}
local guide={prefab="wicker_command_quill",_wickerGuideActive=true,IsValid=function() return true end,
    components={inventoryitem={GetGrandOwner=function() return ThePlayer end}},
    replica={inventoryitem={IsGrandOwner=function(_,p) return p==ThePlayer end}}}
TheWorld={components={wicker_survivor={preferredDishes={"special"}}}}
TheFrontEnd={
    PushScreen=function(self,s) self.screen=s end,
    GetActiveScreen=function(self) return self.screen or ThePlayer.HUD end,
}
local recipes=require("wicker_command_recipes")
local function recipe(hunger,health,sanity) return {test=function() end,hunger=hunger,health=health,sanity=sanity} end
package.loaded.cooking={recipes={cookpot={meatballs=recipe(62.5,3,5),dragonpie=recipe(75,40,5)}},
    cookbook_recipes={portablecookpot={special=recipe(25,0,33)}}}
assert(table.concat(recipes.Selection(recipes.Decode("meatballs,dragonpie")),",")=="meatballs,dragonpie")
assert(not recipes.Selection({"dragonpie","fake"}) and not recipes.Selection({"meatballs","meatballs"}))
assert(not recipes.Selection({"special"}))
assert(not recipes.Decode(",dragonpie") and not recipes.Decode("dragonpie,,meatballs"))
-- Force paginated input and a catalog size typical of a modded world.
for i=1,85 do package.loaded.cooking.recipes.cookpot["extra"..i]=recipe(25,0,5) end
local reads,writes,disk={},{},{}
TheSim={
    GetPersistentString=function(_,key,cb) reads[#reads+1]=function() cb(disk[key]~=nil,disk[key]) end end,
    SetPersistentString=function(_,key,s,_,cb)
        writes[#writes+1]=function() disk[key]=s;cb(true) end
    end,
}
local function finish(queue) table.remove(queue,1)() end
package.loaded["screens/wicker_order_cookbook"]=function(rows,opts)
    local timers={}
    return {rows=rows,opts=opts,timers=timers,WaitingForServer=function(self) self.delayed=true end,
        inst={IsValid=function()return true end,DoTaskInTime=function(_,time,fn)
            local timer={call=fn,Cancel=function(t) t.cancelled=true end}
            timers[time]=timer
            return timer
        end},CompleteSubmission=function(self,ok,message,latest)
        self.result,self.message,self.latest=ok,message,latest
        if ok then TheFrontEnd.screen=nil end
    end}
end
ChatHistory={OnSystemMessage=function() end}
local issued,busy=0,false
package.loaded.wicker_player_orders={Issue=function(player,quill,kind,args)
    assert(player==ThePlayer and quill==guide and kind=="cook")
    if busy then return false,"already assigned" end
    if not recipes.Selection(args.dishes) then return false,"invalid order" end
    issued=issued+1
    return true,"accepted"
end}
local replies={}
local handlers,packets,messages={},{},{}
local legacy,ticket=false,nil
-- The installed game's mod RPC bridge delivers false as nil, even in the
-- middle of a packet. Preserve trailing arguments, including the attempt ID.
local function nativePacket(...)
    local data={n=select("#",...), ...}
    for i=1,data.n do if data[i]==false then data[i]=nil end end
    return data
end
local Quill=require("wicker_quill_ui")
Quill.Register({
    AddComponentPostInit=function() end,
    AddModRPCHandler=function(_,k,fn) handlers[k]=fn end,
    AddClientModRPCHandler=function(_,k,fn) handlers["client_"..k]=fn end,
    GetModRPC=function(_,k) return k end,
    GetClientModRPC=function(_,k) return k end,
    SendModRPCToServer=function(k,...)
        local raw={n=select("#",...), ...}
        if k=="dishes" then ticket=raw[2] end
        if k=="cookbook_submit" then
            assert(type(raw[4])=="string","unchanged menu must survive native RPC")
            if legacy and raw[4]==":" then raw[4]=false end
        end
        local received=nativePacket(unpack(raw,1,raw.n))
        handlers[k](ThePlayer,unpack(received,1,received.n))
    end,
    SendModRPCToClient=function(k,u,...) assert(u==ThePlayer.userid);if k=="dish_list" then
        packets[#packets+1]={...}
    elseif k=="cookbook_result" then
        local id,status,reason,latest,attempt=...
        assert(status=="ok" or status=="error","result needs a reliable wire value")
        if legacy then
            status=status=="ok"
            if latest==":" then latest=false end
        end
        replies[#replies+1]=nativePacket(id,status,reason,latest,attempt)
    else messages[#messages+1]=(...) end end,
})
-- Enter through the real Guide entry to exercise its client-side encoder.
local function noop() end
TheNet={IsDedicated=function() return false end}
guide.AddComponent=noop
guide.DoTaskInTime=noop
function net_bool() return {set=noop,value=function() return false end} end
function net_tinybyte() return {set=noop,value=function() return 0 end} end
guide.AddTag=noop
guide.components.aoetargeting={SetRange=noop,SetAllowWater=noop,SetDeployRadius=noop,reticule={}}
guide.components.spellbook={SetRadius=noop,SetFocusRadius=noop,SetOnOpenFn=noop,SetOnCloseFn=noop,
    SelectSpell=noop,SetSpellName=noop,SetItems=function(self,items) self.items=items end}
package.loaded.wicker_book_catalog={Ordered={}}
Quill.Configure(guide)
local cook
for _,entry in ipairs(guide.components.spellbook.items) do
    if entry.label=="Cooking" then cook=entry.nestedwheel.items[1].execute end
end
local function open()
    packets={}
    TheFrontEnd.screen=nil
    assert(cook)(guide)
    assert(#packets>=2)
    handlers.client_dish_list(ticket-1,1,1,"wrong")
    for i=#packets,1,-1 do
        handlers.client_dish_list(unpack(packets[i]))
        handlers.client_dish_list(unpack(packets[i]))
    end
    if #reads>0 then finish(reads) end
    return assert(TheFrontEnd.screen)
end
local screen=open()
assert(table.concat(screen.opts.cookers,",")=="cookpot")
local found={}
for _,row in ipairs(screen.rows) do found[row.id]=row end
assert(#screen.rows==88 and found.dragonpie.health==40 and found.meatballs.hunger==62.5)
assert(not found.special.cookable and found.special.sanity==33 and screen.opts.diet.special)
assert(not next(screen.opts.favorites))
screen.opts.onFavorite("special",true)
screen.opts.onFavorite("meatballs",true)
screen.opts.onFavorite("special",false)
assert(#writes==1)
finish(writes);finish(writes)
assert(disk.wicker_dish_favorites_one=="meatballs")
local function ack()
    local packet=table.remove(replies,1)
    handlers.client_cookbook_result(unpack(packet,1,packet.n))
end
local function saved() return table.concat(TheWorld.components.wicker_survivor.preferredDishes,",") end
local function wanted() return table.concat(TheWorld.components.wicker_survivor.playerDishes or {},",") end
-- Another player edited her menu while this book was open: nothing is saved,
-- the latest menu comes back, and only one submission is in flight at a time.
TheWorld.components.wicker_survivor.preferredDishes={"meatballs"}
assert(screen.opts.onConfirm({"meatballs"},{"dragonpie"}))
assert(not screen.opts.onConfirm({"meatballs"},{"dragonpie"}))
ack()
assert(screen.result==false and screen.latest.meatballs and TheFrontEnd.screen==screen)
assert(saved()=="meatballs" and wanted()=="")
-- Confirm saves both menus and starts no cooking. A late reply to the old
-- attempt is ignored, and the resent request is answered from its receipt.
assert(screen.opts.onConfirm({"meatballs"},{"dragonpie","meatballs"}))
handlers.client_cookbook_result(ticket,false,"late refusal",false,1)
assert(not screen.result and TheFrontEnd.screen==screen)
screen.timers[5].call();screen.timers[10].call()
assert(screen.delayed)
ack();ack()
assert(screen.result and not TheFrontEnd.screen and issued==0)
assert(saved()=="dragonpie,meatballs" and wanted()=="meatballs")
-- Reopened, both menus come back in their saved order.
package.loaded.wicker_dish_favorites=nil
screen=open()
assert(screen.opts.favorites.meatballs and screen.opts.diet.dragonpie and not screen.opts.favorites.special)
assert(table.concat(screen.opts.dietOrder,",")=="dragonpie,meatballs","her menu keeps its priority order")
assert(table.concat(screen.opts.playerOrder,",")=="meatballs","the player's menu is filled in")
assert(not screen.opts.onConfirm(nil,nil),"nothing changed")
assert(screen.opts.onConfirm({"dragonpie","meatballs"},nil))
ack()
assert(screen.result and wanted()=="dragonpie,meatballs" and saved()=="dragonpie,meatballs" and issued==0)
screen=open()
assert(table.concat(screen.opts.playerOrder,",")=="dragonpie,meatballs")
-- Both menus can be cleared.
assert(screen.opts.onConfirm({},{}))
ack()
assert(screen.result and saved()=="" and wanted()=="")
-- A dish her crock pots cannot make refuses the whole submission.
screen=open()
assert(screen.opts.onConfirm({"special"},{"dragonpie"}))
ack()
assert(not screen.result and saved()=="" and wanted()=="")
assert(screen.opts.onConfirm({"dragonpie"},nil))
ack()
assert(screen.result and saved()=="" and wanted()=="dragonpie")
-- A book open on the old wire format sends an unchanged diet as nil.
legacy=true
TheWorld.components.wicker_survivor.preferredDishes={"special"}
screen=open()
assert(screen.opts.onConfirm({"meatballs"},nil))
ack()
assert(screen.result and saved()=="special" and wanted()=="meatballs" and issued==0)
-- An older client sent an empty dish list to mean "no order"; it must not
-- clear the player's menu.
screen=open()
handlers.cookbook_submit(ThePlayer,guide,ticket,"","dragonpie","special",1)
local reply=table.remove(replies,1)
assert(reply[2]==true and saved()=="dragonpie" and wanted()=="meatballs")
legacy=false
ThePlayer=other
screen=open()
assert(not next(screen.opts.favorites))
print("PASS cookbook: catalog, stars, saved menus in order, stale menu, clear, replay, retries and legacy wire formats")
