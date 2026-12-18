-- Invoked after the native input tests in quill_ground.lua. Only the world,
-- inventories and popup widgets are fixtures. Order validation and workers are real.
return function(ui)
    local player,book,pc=ui.player,ui.quill,ui.pc
    local function yes() return true end
    local function no() return false end
    local function noop() end
    local function position() return ui.cursor end
    local function inventory(owner,slots)
        return {
            GetNumSlots=function() return #slots end,
            GetItemInSlot=function(_,i) return slots[i] end, GetOverflowContainer=noop,
            CanAcceptCount=function(_,_,n) return n end,
            GiveItem=function(_,item)
                slots[#slots+1]=item
                item.components.inventoryitem.owner=owner
            end,
            Has=function(_,name,n)
                local count=0
                for _,item in ipairs(slots) do
                    if item.prefab==name then count=count+item.count end
                end
                return count>=n,count
            end,
            GetActiveItem=noop, IsItemEquipped=no, ReturnActiveItem=noop,
        }
    end
    FOODTYPE={VEGGIE="VEGGIE"}
    local function stack(name,n,owner)
        local seed=name=="dragonfruit_seeds"
        local item={prefab=name,count=n,IsValid=yes,GetDisplayName=function()return name end}
        function item:HasTag(tag) return tag==(seed and "deployedfarmplant" or "edible_VEGGIE") end
        local ii={owner=owner,GetGrandOwner=function(self)return self.owner end,IsLockedInSlot=no}
        local sizes={StackSize=function() return item.count end,Get=function(_,amount)
            assert(amount<item.count)
            item.count=item.count-amount
            return stack(name,amount,nil)
        end}
        item.components={inventoryitem=ii,stackable=sizes,farmplantable=seed and {} or nil,
            edible=not seed and {foodtype=FOODTYPE.VEGGIE} or nil}
        item.replica={inventoryitem=ii,stackable=sizes}
        return item
    end
    local seeds,petals=stack("dragonfruit_seeds",8,player),stack("petals",8,player)
    local held={book}
    local contents,pack={},inventory(player,{seeds,petals})
    player.replica.inventory=inventory(player,held)
    player.replica.inventory.GetOverflowContainer=function() return pack end
    player.components.inventory=player.replica.inventory
    book.replica.inventoryitem.IsLockedInSlot=no
    player.IsNear=yes
    player.DoTaskInTime=function() return {Cancel=noop} end
    local actor={IsValid=yes,HasTag=no,PushEvent=noop,ListenForEvent=noop,GetPosition=position,
        GetDistanceSqToInst=function()return 0 end,components={health={IsDead=no}}}
    actor.components.inventory=inventory(actor,contents)
    EQUIPSLOTS={HANDS="hands",HEAD="head",BODY="body"}
    actor.components.inventory.GetEquippedItem=noop
    local state={actor=actor}
    TheWorld.components={wicker_survivor=state}
    TheWorld.state={season="autumn",remainingdaysinseason=10,time=0}
    TheWorld.Map.GetTileCoordsAtPoint=function()return 0,0 end
    TheWorld.Map.GetTile=function() return 1 end
    TheWorld.Map.IsPassableAtPoint=no
    WORLD_TILES={FARMING_SOIL=3}
    -- The fertilize mode reads the turf under the mark.
    local markTile=WORLD_TILES.FARMING_SOIL
    TheWorld.Map.GetTileAtPoint=function() return markTile end
    GetFarmTillSpacing=function() return 1.2 end
    function Vector3:DistSq(p) return (self.x-p.x)^2+(self.z-p.z)^2 end
    local queries={}
    TheSim={FindEntities=function(_,x,y,z,r,tags)
        if tags then queries[tags[1]]={x=x,z=z,r=r} end
        return {}
    end}
    STRINGS.UI={HELP={CANCEL="Cancel"}}
    local messages={}
    ChatHistory={OnSystemMessage=function(_,s) messages[#messages+1]=s end}
    ChatHistory.OnSay=function(_,_,_,_,_,prefab,s)
        assert(prefab=="wickerbottom")
        messages[#messages+1]=s
    end
    local previousPlayers=AllPlayers
    package.loaded["languages/loc"]={GetLocaleCode=function() return "en" end}
    AllPlayers={player}
    require("wicker_feedback").Register({
        AddClientModRPCHandler=function(_,_,fn) ui.explain=fn end,AddShardModRPCHandler=noop,
        GetClientModRPC=function(_,name) return name end,
        SendModRPCToClient=function(name,user,...)
            assert(name=="explain" and user==player.userid)
            ui.explain(...)
        end,
    })
    local active
    TheFrontEnd={GetActiveScreen=function()return active or player.HUD end,
        PushScreen=function(_,popup) active=popup end,PopScreen=function(_,popup) assert(active==popup);active=nil end}
    package.loaded["screens/redux/textlistpopup"]=function(rows)return {rows=rows} end
    package.loaded["screens/redux/inputdialog"]=function(_,buttons)
        return {buttons=buttons,edit_text={SetTextLengthLimit=noop,SetEditing=noop,OnControl=noop},
            SetValidChars=noop,OverrideText=function(s,v)s.value=v end,GetActualString=function(s)return s.value end}
    end
    package.loaded["prefabs/farm_plant_defs"]={PLANT_DEFS={dragonfruit={seed="dragonfruit_seeds"}}}
    package.loaded.cooking={recipes={cookpot={dragonpie={test=yes},meatballs={test=yes}}}}
    package.loaded.wicker_dish_favorites={Open=function(_,callback) callback({},noop) end}
    package.loaded["screens/wicker_order_cookbook"]=function(rows,options)
        return {rows=rows,options=options,inst={IsValid=yes,DoTaskInTime=function()return {Cancel=noop} end},
            CompleteSubmission=function(self,ok) assert(ok);TheFrontEnd:PopScreen(self) end}
    end
    package.loaded.wicker_player_orders=nil
    local orders=require("wicker_player_orders")
    local h={actor=actor,nearby={},eachStock=noop,canReceive=no,counts=function() return {} end,reserved=function() return 0 end,held=function(_,name)
        for _,v in ipairs(contents) do if v.prefab==name then return v end end
    end}
    local function check(kind,args)
        local order=assert(state.playerOrder,"no order after clicking "..kind)
        assert(order.kind==kind,kind.." opened "..order.kind)
        for key,value in pairs(args or {}) do assert(order[key]==value,kind.." wrong "..key) end
        return order
    end
    local function run(kind,expected,obs,args)
        local o=check(kind,args)
        if require("wicker_command_area").Targeted[kind] then
            assert(o.x==ui.cursor.x and o.z==ui.cursor.z,kind.." lost marked location")
        end
        local acted,reason=orders.Work(h,obs or {},o)
        assert(reason and reason:find(expected,1,true),kind.." got "..tostring(reason))
        if acted=="completed" then assert(state.playerOrder==nil)
        else
            assert(acted==false and state.playerOrder==o)
            ui.choose(10,2); ui.flush("issue")
            assert(o.cancel and orders.Work(h,obs or {},o)=="completed",kind.." did not cancel")
        end
    end
    local function number(n)
        active:OverrideText(tostring(n));active.buttons[1].cb()
    end
    local function supply(i,n)
        ui.flush("supplies")
        assert(#active.rows==1 and active.rows[1].text:find(i,1,true))
        active.rows[1].onclick();number(n)
    end
    local function ground(root,child)
        ui.choose(root,child)
        assert(ui.cast(),"cast rejected")
    end

    -- Sowing marks only the plot; the player's seeds stay in the player's bag.
    ground(1,3)
    assert(seeds.count==8 and #contents==0)
    run("plant","Out of seeds")

    ground(1,1);run("till","no vacant tillable spots")
    ground(1,2);run("water","field moisture observations")
    ground(1,4);run("tend","no remaining tend work")
    ground(2);run("harvest","no remaining harvest work")
    for i,row in ipairs({{"mine","MINE_workable"},{"chop","tree"},{"dig","DIG_workable"}}) do
        queries={}
        ground(7,i);run(row[1],"No remaining work in the marked area")
        local scan=assert(queries[row[2]],"no "..row[2].." scan")
        assert(scan.x==ui.cursor.x and scan.z==ui.cursor.z and scan.r==require("wicker_command_area").Radius(row[1]))
    end
    local library=ui.wheel.items[9].nestedwheel.items
    assert(#library==18)
    for i,entry in ipairs(library) do
        ground(9,i);run("read","Reading position is unsafe",{}, {book=entry.book})
    end

    petals.components.edible.foodtype="MEAT"
    ui.choose(5,1);ui.flush("supplies")
    assert(not active and not state.playerOrder and messages[#messages]:find("Carry vegetable fodder",1,true))
    petals.components.edible.foodtype=FOODTYPE.VEGGIE
    ui.choose(5,1);supply("petals",4);ui.flush("issue")
    assert(petals.count==4 and contents[1].prefab=="petals" and contents[1].count==4)
    run("manure","Waiting for a home hearth",{}, {material=petals.prefab,quantity=4,remaining=4})
    ui.choose(5,2);ui.flush("issue");run("pasture_manure","Waiting for a home hearth")
    ground(5,3);run("fertilize","Waiting for farm soil",nil,{mode="farm"})
    markTile=1
    ground(5,3);check("fertilize",{mode="wild"})
    assert(orders.Status(state.playerOrder):find("Wild plants",1,true))
    ui.choose(10,2);ui.flush("issue")
    assert(orders.Work(h,{},state.playerOrder)=="completed" and not state.playerOrder,"wild fertilize did not cancel")
    markTile=WORLD_TILES.FARMING_SOIL
    local cow={prefab="beefalo",IsValid=yes,HasTag=no,GetPosition=position,
        GetBeefBellOwner=function()return actor end,components={wicker_beefalo_training={},
        domesticatable={IsDomesticated=no,GetDomestication=function()return .3 end},
        health={IsDead=no},rideable={IsBeingRidden=no}}}
    h.materialHome,h.nearby=ui.cursor,{cow}
    for i,goal in ipairs({"ornery","rider","pudgy","default"}) do
        ui.choose(4,i);ui.flush("issue")
        run("beefalo","Set ongoing home training",{home=ui.cursor},{tendency=goal})
        assert(cow.components.wicker_beefalo_training.goal==goal)
    end

    ui.choose(6);number(0)
    assert(active and not state.playerOrder and active.value=="40")
    number(80);ui.flush("issue")
    local bulbOrder=check("bulbs",{quantity=80,remaining=80})
    local manage=ui.wheel.items[10]
    assert(manage.nestedwheel.name=="wicker_manage" and #manage.nestedwheel.items==13 and not manage.execute)
    do
        local recorder=require("wicker_recorder")
        local saved,after={},nil
        local oldTime,oldPeriodic,oldTag=TheWorld.DoTaskInTime,TheWorld.DoPeriodicTask,TheWorld.HasTag
        TheWorld.DoTaskInTime=function(_,dt,fn) assert(dt==30);after=fn end
        TheWorld.DoPeriodicTask=noop
        TheWorld.HasTag=no
        TheSim.SetPersistentString=function(_,key,data,_,done) saved[key]=data;done(true) end
        recorder.Install(TheWorld,"test",true)
        held[1]=nil
        assert(not orders.Issue(player,book,"report",{}) and not after)
        held[1]=book
        local peer
        TheWorld.components.wicker_shard_travel={forwardGuide=function(p,kind)
            assert(p==player)
            peer=kind
            return true
        end}
        assert(orders.Issue(player,book,"report",{}) and peer=="report" and not after)
        TheWorld.components.wicker_shard_travel=nil
        ui.choose(10,12);ui.flush("issue")
        assert(state.playerOrder==bulbOrder and not bulbOrder.cancel and not state.moveOrder)
        assert(after and messages[#messages]:find("Issue marked",1,true))
        assert(saved["wicker_report_01.json"]:find('"command":"bulbs"',1,true))
        after()
        assert(saved["wicker_report_01.json"]:find('"complete":true',1,true))
        recorder.Install(TheWorld,"test",false)
        TheWorld.DoTaskInTime,TheWorld.DoPeriodicTask,TheWorld.HasTag=oldTime,oldPeriodic,oldTag
        TheSim.SetPersistentString=nil
    end
    ui.choose(10,1);ui.flush("issue")
    assert(state.playerOrder==bulbOrder and messages[#messages]:find("0/80",1,true))
    ground(10,3)
    assert(state.moveOrder.x==ui.cursor.x and state.moveOrder.z==ui.cursor.z and state.playerOrder==bulbOrder)
    ui.choose(10,2);ui.flush("issue")
    assert(not state.moveOrder and not bulbOrder.cancel)
    local travel=TheWorld.components.wicker_shard_travel
    local switched
    TheWorld.components.wicker_shard_travel={SetOnline=function(_,enabled) switched=enabled;return true,"ok" end,
        OwnsPlayer=function() return true end}
    local worldHasTag=TheWorld.HasTag
    TheWorld.HasTag=worldHasTag or function() return false end
    ground(10,4)
    assert(state.standby and state.standby.x==ui.cursor.x and state.playerOrder==bulbOrder)
    ground(10,6)
    assert(state.moveOrder.logout and switched==nil,"logging out waits for her to reach the mark")
    ui.choose(10,2);ui.flush("issue")
    assert(not state.moveOrder)
    ui.choose(10,5);ui.flush("issue");assert(switched==true)
    state.standby=nil
    TheWorld.components.wicker_shard_travel=travel
    TheWorld.HasTag=worldHasTag
    run("bulbs","Waiting for a home hearth")
    ui.choose(10,2);ui.flush("issue")
    assert(not state.playerOrder and messages[#messages]:find("No active order",1,true))

    ui.choose(3,1);ui.flush("dishes")
    assert(#active.rows==2 and active.options.onConfirm({"dragonpie"},{"meatballs"}))
    ui.flush("cookbook_submit")
    -- Confirm saves both menus; cooking starts from the second button.
    assert(not active and state.preferredDishes[1]=="meatballs" and state.playerDishes[1]=="dragonpie")
    assert(not state.playerOrder,"confirming the cookbook starts no order")
    ui.choose(3,2);ui.flush("issue")
    local menuOrder=check("cook",{fromMenu=true})
    assert(menuOrder.dishes[1]=="dragonpie" and #menuOrder.dishes==1,"the button cooks the player's menu")
    run("cook","Waiting for a home")
    ui.choose(10,2);ui.flush("issue")
    state.playerDishes={}
    ui.choose(3,2);ui.flush("issue")
    assert(not state.playerOrder and messages[#messages]:find("player’s menu",1,true))
    -- A destination picked on the map becomes the same move order.
    local picked
    package.loaded.wicker_map_pick={Open=function(_,fn) picked=fn end}
    ui.choose(10,7)
    assert(picked,"the map opens for a destination")
    picked(ui.cursor.x+300,ui.cursor.z)
    ui.flush("issue")
    assert(state.moveOrder and state.moveOrder.x==ui.cursor.x+300,"a far map point is accepted")
    state.moveOrder=nil
    ui.choose(8,1);ui.flush("issue")
    run("battle","Waiting for gear or crafting materials")
    TheWorld.Map.GetTileCenterPoint=function(_,x,y,z) return x,0,z end
    ground(8,2)
    assert(state.standby and state.standby.defend and state.standby.x==ui.cursor.x)
    ui.choose(10,2);ui.flush("issue")
    assert(not state.standby)
    ground(8,3)
    run("hunt","Tile cleared")
    for n,kind in ipairs({"summon_eye","summon_twins","hunt_eye","hunt_twins"}) do
        ground(8,n+3)
        local o=check(kind)
        assert(o.x==ui.cursor.x and o.z==ui.cursor.z)
        local result,reason=orders.Work(h,{},o)
        assert(result=="failed" and reason:find("Mark one Terrarium",1,true) and not state.playerOrder)
    end
    AllPlayers=previousPlayers
    print("PASS every Guide leaf issues the expected real player order and reaches its worker; stack handover, cancellation, status, cookbook and tendencies")
end
