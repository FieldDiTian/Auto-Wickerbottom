-- Build native actions for the selected worker. The submit callback hands
-- each request to the actuator, which owns the in-flight token and result.
local Knowledge=require("wicker_knowledge")
local Dark=require("wicker_dark")
local Rain=require("wicker_rain")
local Storage=require("wicker_inventory")
local Giants=require("wicker_giant_harvest")
local Materials=require("wicker_material_index")
local Stock=require("wicker_stock")
local Reasons=require("robot/reasons")
local Actions={}

local function keepStockValidity(action,valid)
    if not valid then return end
    local native=action.validfn
    action.validfn=function(a)
        if native and not native(a) then return Reasons.Else("game_check") end
        local ok,why=valid(a)
        if not ok then return Reasons.Else("no_longer_wanted",{said=type(why)=="string" and why or nil}) end
        return ok
    end
end

-- For the records: why this candidate cannot be used now. The answers of
-- available() and the workers' own checks stay as they are.
local function block(self,target,check,why)
    local d=Reasons.Hear()
    local untilTime=check=="retry_backoff" and self.retry and self.retry[target]
    Reasons.Block(d and d.check or check,target,d and d.values
        or {said=type(why)=="string" and why or nil,seconds=untilTime and math.max(0,untilTime-GetTime()) or nil})
end

-- A lamp that must stay in reserve cannot unlock this trip. The
-- actuator rechecks with the latest observation while the leg is live.
local function workAccess(h,target,point,slot,departure)
    local reserve=false
    if h.needsCover then
        local owner=TheWorld.components.wicker_survivor
        local task=owner and owner.machine and owner.machine.current
        local tasks=require("robot/tasks")
        if tasks.ReserveLight(h,task) and not tasks.Flag(task.id,"survivalSupplies") then
            local dest=target and target:GetPosition() or point
            reserve=dest and h.actor:GetPosition():DistSq(dest)>4
        end
    end
    return Dark.WorkAccess(h.actor,target,point,slot,departure or reserve,h,reserve)
end

-- Check the approach to the entire plant care cycle and to chests. Only
-- EQUIP completes here. The original action must be selected again.
local function litApproach(h,target,valid,label,access,point,shorter)
    local safe,lamp=access()
    if safe then return true end
    if shorter then
        local leg=shorter()
        if leg and workAccess(h,nil,leg,nil,true) then return true,nil,leg end
    end
    Reasons.Block("dark_route",target,{lamp=lamp or nil,step=label})
    if not lamp then return false,false end
    return false,require("wicker_light_control").Equip(h,lamp,target,point,function()
        if target and not target:IsValid() or valid and not valid() then return false end
        local _,needed=access()
        return needed==lamp
    end,"EQUIP_FOR_DARK_ROUTE")
end

-- Prefer progress under the current light. A lamp change is a separate
-- native action, so the worker must plan its next walk from fresh facts.
function Actions.LitWalk(h,point,valid,shorter)
    local function access() return workAccess(h,nil,point,nil,true) end
    local ready,equipped,leg=litApproach(h,nil,valid,"WALKTO",access,point,shorter)
    return ready and (leg or point),equipped
end

function Actions:action(target, wanted, item, valid, settled, label,bank,onDispatch)
    -- The Guide worker supplies its marked-area maturity and loot checks.
    -- Autonomous picking uses the connected planting around the crop.
    if wanted==ACTIONS.PICK and target.plant_def and label~="HARVEST_MARKED_CROP" then
        local original=valid
        valid=function()
            return not Giants.Pending(TheWorld.components.wicker_hearth)
                and require("wicker_crop_group").Ready(target,nil,self.actor) and (not original or original())
        end
    end
    if not self:available(target,label) then block(self,target,"retry_backoff"); return false end
    if valid then
        Reasons.Hear()
        local ok,why=valid()
        if not ok then block(self,target,"precondition",why); return false end
    end
    local cropWork=wanted==ACTIONS.PICK or wanted==ACTIONS.HARVEST or wanted==ACTIONS.FERTILIZE
        or wanted==ACTIONS.PLANTSOIL or wanted==ACTIONS.INTERACT_WITH
    local flinger=target.prefab=="firesuppressor" and (wanted==ACTIONS.TURNON or wanted==ACTIONS.TURNOFF
        or wanted==ACTIONS.ADDFUEL or wanted==ACTIONS.ADDWETFUEL)
    if (flinger or cropWork or wanted==ACTIONS.PICKUP and not Dark.Portable[target.prefab])
        and (TheWorld.state.isnight or TheWorld.state.isdusk) and not TheWorld:HasTag("cave") then
        local function access() return workAccess(self,target,nil,nil,flinger) end
        local ready,acted=litApproach(self,target,valid,label,access)
        if not ready then return acted end
        local needed=valid
        valid=function(a) return (not needed or needed(a)) and access() end
    end
    local picker = self.actor.components.playeractionpicker
    local action
    for _, right in ipairs({false, true}) do
        local candidates = item and picker:GetUseItemActions(target, item, right) or picker:GetSceneActions(target, right)
        action = self.findAction(candidates, wanted)
        if action then break end
    end
    if not action then
        Reasons.Block("game_offers_no_action",target,{action=wanted.id})
        if wanted==ACTIONS.PICKUP or wanted==ACTIONS.PICK or wanted==ACTIONS.HARVEST then
            local why="native picker has no "..tostring(wanted.id or wanted)
            require("robot/resource_outcome").Note(self,self.resourceWorker or "resources","select",why,target,target.prefab)
            return false,why
        end
        return false
    end
    keepStockValidity(action,valid)
    action.wickerStep = label
    action.wickerOnDispatch=onDispatch
    if label=="FILL_WATERING_CAN" then action.wickerSpringBank=bank end
    local name = target.prefab
    action:AddFailAction(function()
        if action.wickerCancelled or wanted==ACTIONS.RUMMAGE and valid and not valid() then return end
        if wanted==ACTIONS.INTERACT_WITH and target:IsValid() and target.components.farmplanttendable
            and not target:HasTag("tendable_farmplant") then return end
        self:failed(target)
    end)
    local function confirm()
        if action.wickerCancelled then return false end
        if settled then
            action.wickerEffect = settled(action) ~= false
            if not action.wickerEffect then return false end
        end
        print("[Wickerbot] HOUSEWORK " .. wanted.id .. " " .. name .. " succeeded")
        return true
    end
    if wanted == ACTIONS.RUMMAGE and settled then
        action.wickerContainerTransfer = confirm
    else
        action:AddSuccessAction(confirm)
    end
    self.submit(action, function()
        if wanted~=ACTIONS.RUMMAGE or not valid or valid() then self:failed(target) end
    end)
    return true
end

-- Two needs that want the same slot put their things on in turn, every tick:
-- umbrella and torch 1260 times in two nights of rain, and the field went
-- unplanted until she starved that winter (SV1). After five changes in fifteen
-- seconds what she wears stays on for a while. A light she needs is exempt,
-- and by night the torch wins over whatever else she holds: left with the
-- umbrella she could not walk back under the lightning rod (SV1).
local SWAPS,SWAP_SECONDS=5,15
local function swapped(actor,item)
    local log=item._wickerEquips
    if not log or #log<SWAPS or GetTime()-log[1]>SWAP_SECONDS+10 or log[#log]-log[1]>SWAP_SECONDS then return false end
    local light=require("wicker_light_gear")
    if not light.Is(item) then return true end
    local eq=item.components.equippable
    local worn=eq and actor.components.inventory:GetEquippedItem(eq.equipslot)
    return not (Dark.Unsafe(actor) or TheWorld.state.isnight and not (worn and light.Is(worn)))
end

function Actions:inventoryAction(item, wanted, valid, label)
    -- She never puts on or uses an amulet herself; only the player may.
    if require("wicker_amulet").Is(item) then return false end
    local function allowed()
        if not item:IsValid() then return Reasons.Say("item_gone",{item=item}) end
        if not self:available(item) then return Reasons.Say("retry_backoff",{item=item}) end
        if valid and not valid() then return Reasons.Else("no_longer_wanted",{item=item}) end
        if wanted==ACTIONS.EQUIP then
            -- Worn-out sewables stay off until mended.
            if require("wicker_worn_out").Is(item) then return Reasons.Say("worn_out",{item=item}) end
            if swapped(self.actor,item) then return Reasons.Say("changed_too_often",{item=item}) end
            local worn=self.actor.components.inventory:GetEquippedItem(item.components.equippable.equipslot)
            if Dark.NeedsEquippedLight(self.actor,worn,item) and
                not (label=="EQUIP_RAIN_GEAR" and Rain.CanRetireLight(self.actor)) then return Reasons.Say("needs_worn_light",{worn=worn,item=item}) end
            local machine=TheWorld.components.wicker_survivor.machine
            if not (machine and machine.current and machine.current.tier==5) then
                if Rain.KeepCover(self.actor,worn,item) then return Reasons.Say("keep_rain_cover",{worn=worn,item=item}) end
                local head=self.actor.components.inventory:GetEquippedItem(EQUIPSLOTS.HEAD)
                if (item.components.tool or item.components.farmtiller or item:HasTag("wateringcan")) and worn and (worn.prefab=="umbrella" or worn.prefab=="grass_umbrella")
                    and not (head and head.prefab=="eyebrellahat") then
                    local climate=require("wicker_climate")
                    if climate.NeedsCover(self,worn) and not climate.ToolWindow(self,worn,item,machine) then
                        return Reasons.Say("keep_weather_cover",{worn=worn,item=item})
                    end
                end
            end
        end
        return true
    end
    Reasons.Hear()
    if not allowed() then block(self,item,"precondition"); return false end
    local picker = self.actor.components.playeractionpicker
    local action = self.findAction(picker:GetInventoryActions(item, false), wanted)
        or self.findAction(picker:GetInventoryActions(item, true), wanted)
    if not action then Reasons.Block("game_offers_no_action",item,{action=wanted.id}); return false end
    local stockValid=action.validfn
    action.validfn=function(a) return allowed() and (not stockValid or stockValid(a)) end
    action.wickerStep=label
    -- Every light she puts on stays on for the shared minimum (wicker_light_control).
    if wanted==ACTIONS.EQUIP and require("wicker_light_gear").Is(item) and action.AddSuccessAction then
        action:AddSuccessAction(function() require("wicker_light_control").Hold(self.actor) end)
    end
    if wanted==ACTIONS.EQUIP and action.AddSuccessAction then
        action:AddSuccessAction(function()
            local log=item._wickerEquips or {}
            item._wickerEquips=log
            log[#log+1]=GetTime()
            if #log>SWAPS then table.remove(log,1) end
        end)
    end
    self.submit(action, function() self:failed(item) end)
    return true
end

function Actions:point(pt, item, wanted, valid, settled, label, wholeStack)
    Reasons.Hear()
    if valid and not valid() then block(self,wanted.id,"precondition"); return false end
    -- A directed drop can walk to a distant pile just like a chest
    -- transfer. At-foot drops (including emergency cooling) need no trip.
    if wanted==ACTIONS.DROP and (TheWorld.state.isnight or TheWorld.state.isdusk)
        and self.actor:GetPosition()~=pt then
        local function access()
            local eq=item and item.components.equippable
            local slot=eq and eq:IsEquipped() and eq.equipslot or nil
            local safe,lamp=workAccess(self,nil,pt,slot)
            if lamp~=item then return safe,lamp end
            return safe
        end
        local ready,acted=litApproach(self,nil,valid,label,access,pt)
        if not ready then return acted end
        local needed=valid
        valid=function(a) return (not needed or needed(a)) and access() end
    end
    local key = string.format("%s:%.2f,%.2f", wanted.id, pt.x, pt.z)
    self.pointRetry = self.pointRetry or {}
    if (self.pointRetry[key] or 0) > GetTime() then
        Reasons.Block("retry_backoff",wanted.id,{x=pt.x,z=pt.z,seconds=self.pointRetry[key]-GetTime()})
        return false
    end
    local picker = self.actor.components.playeractionpicker
    local action = self.findAction(picker:GetPointActions(pt, item, true), wanted)
        or self.findAction(picker:GetPointActions(pt, item, false), wanted)
    if not action then Reasons.Block("game_offers_no_action",item,{action=wanted.id,x=pt.x,z=pt.z}); return false end
    if wholeStack and wanted==ACTIONS.DROP then action.options.wholestack=true end
    keepStockValidity(action,valid)
    local function failed() self.pointRetry[key] = GetTime() + 15 end
    action:AddFailAction(function() if not action.wickerCancelled then failed() end end)
    action.wickerStep = label
    action:AddSuccessAction(function()
        if action.wickerCancelled then return end
        self.pointRetry[key] = nil
        if settled then action.wickerEffect=settled()==true end
    end)
    self.submit(action, failed)
    return true
end

function Actions:work(target, wanted, toolname, valid, lootOrder, roundTrip)
    local function workable()
        local w = target:IsValid() and target.components.workable
        return w and w:CanBeWorked() and w:GetWorkAction() == wanted
    end
    local function allowed()
        if not workable() then return Reasons.Say("not_workable",{target=target,action=wanted.id}) end
        if valid and not valid() then return Reasons.Else("no_longer_wanted",{target=target}) end
        return true
    end
    if not self:available(target) then block(self,target,"retry_backoff"); return false end
    Reasons.Hear()
    if not allowed() then block(self,target,"precondition"); return false end
    local inv=self.actor.components.inventory
    local hand=inv:GetEquippedItem(EQUIPSLOTS.HANDS)
    local tool,held,ground,blocked=Knowledge.FindTool(self,wanted,target)
    -- A tool still to be made has no identity yet. For a ground
    -- pickup retain the actual copy only after the inventory changes.
    if wanted.id and not ground then
        self.toolLease=self.toolLease or {}
        self.toolLease[wanted.id]=GetTime()+30
    end
    if not tool then
        if blocked then self:needRoom(blocked); return false,"no capacity for tool" end
        if target.components.workable.tough and not self.actor:HasTag("toughworker") then return false,"requires stronger tool" end
        return self:craft(toolname,function()
            if not allowed() then return false end
            local ready,_,_,needsSpace=Knowledge.FindTool(self,wanted,target)
            return not ready and not needsSpace
        end)
    end
    local machine=TheWorld.components.wicker_survivor.machine
    if machine and machine.current and (held or tool==hand) then
        self.workTool={item=tool,target=target,task=machine.current,action=wanted,valid=valid,roundTrip=roundTrip}
    end
    if tool~=hand then
        local function stillChosen() return allowed() and Knowledge.FindTool(self,wanted,target)==tool end
        if ground then return self:pickup(tool,stillChosen,nil,"GET_TOOL",true) end
        if held then return self:inventoryAction(tool,ACTIONS.EQUIP,stillChosen) end
        local _,already=inv:Has(tool.prefab,1)
        return self:fetch(tool.prefab,already+1,stillChosen,function(v) return v==tool end)
    end
    local picker = self.actor.components.playeractionpicker
    local action = self.findAction(picker:GetEquippedItemActions(target, hand, false), wanted)
        or self.findAction(picker:GetEquippedItemActions(target, hand, true), wanted)
    if not action then
        local why="native picker has no "..tostring(wanted.id or wanted)
        require("robot/resource_outcome").Note(self,self.resourceWorker or "resources","select",why,target,target.prefab)
        return false,why
    end
    local work=target.components.workable
    local iceStage=target.prefab=="rock_ice_temperature" and target.stage
    local before=work:GetWorkLeft()
    local woodSite=(wanted==ACTIONS.CHOP and target:HasTag("tree") or wanted==ACTIONS.DIG and target:HasTag("stump")) and target:GetPosition()
    local nativeValid=action.validfn
    action.validfn=function(a)
        if not allowed() then return false end
        if target.components.workable~=work then return Reasons.Say("not_workable",{target=target}) end
        if inv:GetEquippedItem(EQUIPSLOTS.HANDS)~=hand then
            return Reasons.Say("tool_not_equipped",{tool=hand,held=inv:GetEquippedItem(EQUIPSLOTS.HANDS)})
        end
        if not Knowledge.ToolUsable(self,hand,wanted,target) then return Reasons.Say("tool_unusable",{tool=hand,target=target}) end
        if nativeValid and not nativeValid(a) then return Reasons.Else("game_check") end
        before=work:GetWorkLeft()
        return true
    end
    action:AddSuccessAction(function()
        if action.wickerCancelled then return end
        action.wickerWorkFinished=work.lastworker==self.actor and not workable()
        -- The crystalizer boulder resets work left when it loses a stage.
        action.wickerEffect=action.wickerWorkFinished or work.lastworker==self.actor
            and (work:GetWorkLeft()<before or iceStage and target.stage~=iceStage or false)
        if action.wickerWorkFinished then
            -- A newly spawned drop can be absent from both the outer
            -- observer and the inner scene cache. Refresh before more work.
            self.resourceScan=nil
            require("wicker_observe_spread").Forget(self,"resources")
            self.settleCache=nil
        end
        if woodSite and action.wickerWorkFinished then require("wicker_timber").Note(woodSite,6) end
        if not action.wickerEffect and workable() then self:failed(target) end
    end)
    local function failed()
        if allowed() and inv:GetEquippedItem(EQUIPSLOTS.HANDS)==hand and Knowledge.ToolUsable(self,hand,wanted,target) then
            self:failed(target)
        end
    end
    action:AddFailAction(function() if not action.wickerCancelled then failed() end end)
    if lootOrder then require("wicker_landwork_loot").Track(self.actor,action,lootOrder) end
    self.submit(action, failed)
    return true
end

function Actions:craft(name,neededFor)
    return Knowledge.Craft(self,name,nil,neededFor)
end

function Actions:walkOut(gate, point, valid, label)
    if not self:available(gate) or not TheWorld.Map:IsPassableAtPoint(point:Get()) then return false end
    local action=BufferedAction(self.actor,nil,ACTIONS.WALKTO,nil,point)
    action.wickerStep=label
    action.validfn=function()
        if not gate:IsValid() then return Reasons.Say("target_gone") end
        return not valid or valid() or Reasons.Else("no_longer_wanted",{beside=gate,x=point.x,z=point.z})
    end
    self.submit(action,function() self:failed(gate) end)
    return true
end

function Actions:homeward(home,submit)
    local origin=self.actor:GetPosition()
    local heading=math.atan2(origin.z-home.z,origin.x-home.x)
    local map=TheWorld.Map
    local Nav=require("wicker_land_navigation")
    local night=TheWorld.state.isnight and not submit
    local blocked,leg
    -- Pots, chests and the fire often ring the hearth: step past them.
    for _,radius in ipairs({3.5,5,6.5,10,14,18}) do
        for _,offset in ipairs({0,1,-1,2,-2,3,-3,4}) do
            local a=heading+offset*math.pi/4
            local p=Vector3(home.x+radius*math.cos(a),0,home.z+radius*math.sin(a))
            if map:IsPassableAtPoint(p:Get()) and not Nav.NearHole(map,p) and not map:IsGroundTargetBlocked(p)
                and not require("wicker_route_hazards").At(p.x,p.z) and Nav.Clearance(self.actor,p) then
                -- Refusal applies to this approach, not to the whole base.
                -- Prefer a way in with the current gear over a lamp change.
                local ok,lamp=true
                if night then ok,lamp=Dark.WorkAccess(self.actor,nil,p,nil,true) end
                if ok then
                    local send=submit or self.submit
                    send(BufferedAction(self.actor,nil,ACTIONS.WALKTO,nil,p))
                    return true
                end
                -- WorkAccess budgets a round trip. A shorter torch may still
                -- get her home via a different approach. Keep the first
                -- verified leg while looking for a direct walk.
                leg=leg or Dark.OneWay(self.actor,p)
                if not blocked or lamp and not blocked.lamp then blocked={lamp=lamp,point=p} end
            end
        end
    end
    if blocked then
        local lamp,p=blocked.lamp,blocked.point
        if leg then
            local walk=BufferedAction(self.actor,nil,ACTIONS.WALKTO,nil,leg)
            walk.wickerStep="WALK_HOME_ON_TORCH"
            self.submit(walk)
            return true
        end
        if lamp and require("wicker_light_gear").Seconds(lamp,self.actor)>Dark.WornLightSeconds(self.actor) then
            return require("wicker_light_control").Equip(self,lamp,nil,p,function()
                return select(2,Dark.WorkAccess(self.actor,nil,p,nil,true))==lamp
            end,"EQUIP_FOR_DARK_ROUTE")
        end
        return false,"no lit return route",1,"dark_light"
    end
    return false,"no open ground beside the hearth",4
end

-- Opening and closing use the same native container interface as a player.
-- A queued walk may span several ticks, so re-read the inventory when it opens.
function Actions:atContainer(target, operate, valid, label, reportAccess)
    local actor, container = self.actor, target:IsValid() and target.components.container
    if not container then Reasons.Block("container_gone",target,{step=label}); return false end
    -- The emergency lamp fetch has its own shorter Grue deadline and route.
    local function safeAccess()
        if label=="WITHDRAW_LIGHT" then return true end
        return Storage.ContainerAccess(self,target)
    end
    local home=self.materialHome
    local shared=false
    for _,store in ipairs(self.stores or {}) do
        if store==target then shared=true; break end
    end
    local function stillNeeded()
        if not target:IsValid() or target.components.container~=container then return Reasons.Say("container_gone",{container=target}) end
        if container:IsOpenedByOthers(actor) then return Reasons.Say("container_in_use",{container=target}) end
        if shared and not Storage.AtHome(self,target,home) then return Reasons.Say("container_not_at_home",{container=target}) end
        if valid then
            local ok,why=valid()
            if not ok then return Reasons.Else("transfer_not_needed",{step=label,said=type(why)=="string" and why or nil}) end
        end
        return true
    end
    if not self:available(target) then block(self,target,"retry_backoff"); return false end
    Reasons.Hear()
    if not stillNeeded() then block(self,target,"precondition"); return false end
    local ready,acted=litApproach(self,target,stillNeeded,label,safeAccess)
    if reportAccess and not ready and not acted then return false,"dark_route" end
    if not ready then return acted end
    -- The root's freeze is not serialized. A reload can leave her at
    -- the lid, exposed to two vine strikes before controls come back.
    -- Put on spare body armor before the approach while she can act.
    if (shared or target.prefab=="dragonflyfurnace") and label~="WITHDRAW_LIGHT" and not container:IsOpenedBy(actor)
        and require("wicker_brightshade").Present() then
        local frost=require("wicker_frost_harvest")
        local root=frost.Over(target)
        local function guarded()
            return root and root:IsValid() and frost.Left(root)>0 and stillNeeded() and safeAccess()
        end
        if guarded() and require("wicker_retreat").Dress(self,guarded) then return true end
    end
    local function allowed()
        if not stillNeeded() then return false end
        local ok,need=safeAccess()
        if not ok then
            local p=actor:GetPosition()
            return Reasons.Say("dark_route",{lamp=need,light_here=TheSim.GetLightAtPoint and TheSim:GetLightAtPoint(p.x,0,p.z) or nil,
                distance=target:IsValid() and p:Dist(target:GetPosition()) or nil})
        end
        return ok
    end
    local function transfer(action)
        if target:IsValid() and container:IsOpenedBy(actor) then
            local ready=allowed() and actor:IsNear(target,4)
            local moved=ready and operate(action)
            Stock.StockChanged(target)
            Stock.StockChanged(actor)
            require("robot/perception").Bump()
            -- A cancelled order or changed demand says nothing about the chest.
            if ready and not moved and stillNeeded() then
                print(string.format("[Wickerbot] CONTAINER_IDLE %s step=%s",target.prefab,tostring(label)))
                self:failed(target)
            end
            container:Close(actor)
            return moved == true
        end
        return false
    end
    if container:IsOpenedBy(actor) then
        local done=transfer()
        if done then
            self.transferReceipt={name=target.prefab,point=target:GetPosition(),label=label}
        else
            local d=Reasons.Hear()
            Reasons.Block(d and d.check or "transfer_moved_nothing",target,d and d.values or {step=label})
        end
        return done
    end
    return self:action(target, ACTIONS.RUMMAGE, nil, allowed, transfer, label)
end

-- Both the worker and the general ingredient planner can fetch a
-- tool. Another copy may have too few uses to finish the selected job.
local function packTool(h,item)
    if not (item.GUID and item:IsValid() and item.components.tool) then return end
    h.packedFor=h.packedFor or {}
    local now=GetTime()
    for guid,untilTime in pairs(h.packedFor) do
        if now>=untilTime then h.packedFor[guid]=nil end
    end
    h.packedFor[item.GUID]=math.max(h.packedFor[item.GUID] or 0,now+30)
end

function Actions:pickup(item, needed, collected, label, forWork)
    if not item:IsValid() or not item.components.inventoryitem then return false,"pickup target gone" end
    if Storage.IsPlayerSupply(item.prefab) then return false,"player supply" end
    if item==self.chillingAtPit and TheWorld.state.issummer and label~="RECOVER_CHILLED_STONE" then
        return false,"stone still cooling"
    end
    local fieldPickup=label=="COLLECT_VILLAGE_MANURE" or label=="RECOVER_VILLAGE_BAIT" or label=="COLLECT_WEREPIG_LOOT"
    local inventory, prefab = self.actor.components.inventory, item.prefab
    local function collectable()
        if not item:IsValid() or not item.components.inventoryitem then return false,"target gone" end
        if item.prefab=="pondfish" and not item.persists then return false,"temporary fish" end
        if not fieldPickup and require("wicker_pig_claims").IsFieldStock(item) then return false,"field stock" end
        if Giants.LeaveMixed(TheWorld.components.wicker_hearth,item) then return false,"protected harvest" end
        if item.components.inventoryitem.owner or item:IsInLimbo() then return false,"already taken" end
        if not TheWorld.Map:IsAboveGroundAtPoint(item.Transform:GetWorldPosition()) then return false,"not on land" end
        if needed then
            local ok,why=needed()
            if not ok then return false,why or "demand changed" end
        end
        if inventory:CanAcceptCount(item,1)<=0 then return false,"no capacity" end
        return true
    end
    local ok,why=collectable()
    if not ok then
        if why=="no capacity" then self:needRoom(item) end
        Reasons.Block("pickup",item,{said=tostring(why)})
        return false,"pickup: "..tostring(why)
    end
    local _, before = inventory:Has(prefab, 1)
    return self:action(item, ACTIONS.PICKUP, nil, collectable, function(action)
        local gained=Storage.PickupGain(inventory,item,before)
        if gained<=0 then
            if action then action.wickerMissingEffect="no inventory gain" end
            self:failed(item)
            print("[Wickerbot] PICKUP no inventory gain: " .. prefab)
            return false
        end
        if action then action.wickerPickupGain=gained end
        if forWork then packTool(self,item) end
        if collected then collected(gained) end
        print(string.format("[Wickerbot] PICKUP %s +%d",prefab,gained))
    end,label)
end

-- also: optional {{prefab=,total=},...} taken from the same store while it
-- is open (the other ingredients of one recipe), so one opening is enough.
function Actions:fetch(prefab, desiredTotal, valid, eligible, also, allowExtra)
    if Storage.IsPlayerSupply(prefab) then return false end
    local actor = self.actor
    local inventory = actor.components.inventory
    local function shortfall()
        local _, held = inventory:Has(prefab, desiredTotal)
        return desiredTotal - held
    end
    local function needed() return shortfall() > 0 and (not valid or valid()) end
    if not needed() then return false end
    local function usable(item)
        local ii=item and item.components.inventoryitem
        return item and item:IsValid() and self:available(item) and not (ii and ii.islockedinslot)
            and (not eligible or eligible(item))
    end
    local selected
    if self.context and self.context.world then
        local rows={}
        local function offer(item,box)
            if not item or item.prefab~=prefab or not usable(item) or inventory:CanAcceptCount(item,1)<1 then return end
            local fresh=item.components.perishable and item.components.perishable:GetPercent() or 1
            local units=item.components.stackable and item.components.stackable:StackSize() or 1
            local n=math.min(shortfall(),units)
            local stock="source:lot/"..item.GUID
            rows[#rows+1]={id=tostring(item.GUID),kind="withdraw",entity=box or item,item=item,box=box,
                name=prefab,action=box and "FETCH" or "PICKUP",facts={[stock]=units},consume={[stock]=n},
                penalty=fresh*3+math.max(0,shortfall()-n)*.25,verify="inventory gain from selected source"}
        end
        for _,box in ipairs(self.stores) do
            local c=Storage.Usable(self,box)
            if c then
                for i=1,c:GetNumSlots() do offer(c:GetItemInSlot(i),box) end
            end
        end
        for _,v in ipairs(self.nearby) do
            if v.prefab==prefab and Materials.LocalDrop(actor,self.materialHome,v) then offer(v) end
        end
        local status
        selected,status=require("robot/methods").Select(self,self.context,"fetch_"..prefab,rows)
        if status=="budget" then return "continue" end
        if not selected then
            for _,box in ipairs(self.stores) do
                local c=Storage.Usable(self,box)
                if c then
                    for i=1,c:GetNumSlots() do
                        local v=c:GetItemInSlot(i)
                        if v and v.prefab==prefab and usable(v) and self:needRoom(v) then return false end
                    end
                end
            end
            return false
        end
        if not selected.box then
            return self:pickup(selected.item,function()
                return needed() and Materials.LocalDrop(actor,self.materialHome,selected.item)
                    and (not eligible or eligible(selected.item))
            end,nil,nil,true)
        end
    end
    for _, target in ipairs(selected and {selected.box} or self.stores) do
        local container = target:IsValid() and target.components.container
        local function source()
            if not container or Storage.Usable(self,target)~=container then return end
            local chosen, found, freshness
            for slot = 1, container:GetNumSlots() do
                local item = container:GetItemInSlot(slot)
                if item and (not selected or item==selected.item) and item.prefab == prefab and usable(item) and not self:needRoom(item) then
                    local value = item.components.perishable and item.components.perishable:GetPercent() or 1
                    if not freshness or value < freshness then chosen, found, freshness = slot, item, value end
                end
            end
            return chosen, found
        end
        local function canFetch()
            if shortfall()<=0 then return Reasons.Say("already_held",{item=prefab,wanted=desiredTotal}) end
            if valid and not valid() then return Reasons.Else("no_longer_wanted",{item=prefab}) end
            return source()~=nil or Reasons.Say("not_in_store",{item=prefab,store=target})
        end
        if canFetch() and self:atContainer(target, function()
            local slot, item = source()
            if not slot then return false end
            local missing = shortfall()
            local count = inventory:CanAcceptCount(item, missing)
            if count <= 0 then return false end
            container:MoveItemFromCountOfSlot(slot, actor, count, actor)
            local taken = missing - shortfall()
            if taken > 0 then
                packTool(self,item)
                Stock.Fetched(self,prefab,desiredTotal-missing,taken)
                print(string.format("[Wickerbot] WITHDRAW %s x%d target_total=%d",prefab,taken,desiredTotal))
                for _,extra in ipairs(also or {}) do
                    for s2=1,container:GetNumSlots() do
                        local _,have=inventory:Has(extra.prefab,extra.total)
                        local want=extra.total-have
                        if want<=0 then break end
                        local v=container:GetItemInSlot(s2)
                        if v and v.prefab==extra.prefab and usable(v) and not Storage.IsPlayerSupply(extra.prefab)
                            and Storage.Usable(self,target)==container and (not allowExtra or allowExtra(extra.prefab,extra.total)) then
                            local n=inventory:CanAcceptCount(v,want)
                            if n>0 then
                                container:MoveItemFromCountOfSlot(s2,actor,n,actor)
                                local _,after=inventory:Has(extra.prefab,extra.total)
                                if after>have then
                                    Stock.Fetched(self,extra.prefab,have,after-have)
                                    print(string.format("[Wickerbot] WITHDRAW %s x%d target_total=%d (same visit)",extra.prefab,after-have,extra.total))
                                end
                            end
                        end
                    end
                end
            end
            return taken > 0
        end, canFetch,"WITHDRAW_"..prefab) then return true end
    end
    if selected then return false end
    for _, item in ipairs(self.nearby) do
        if item.prefab == prefab and Materials.LocalDrop(actor,self.materialHome,item) and
            (not eligible or eligible(item)) and self:pickup(item, needed) then return true end
    end
    return false
end

return Actions
