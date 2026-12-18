-- Maxwell's stock point action carries a spellbook and spell index. Keep the
-- additional book/seed choice attached to that one native buffered cast.
local Target = {}
local Area = require("wicker_command_area")
Target.Kinds = Area.Targeted
Target.ValidPoint = Area.IsGround

local function defaultControllerPoint()
    local pos = Vector3()
    for range = 7, 0, -.25 do
        pos.x, pos.y, pos.z = ThePlayer.entity:LocalToWorldSpace(range,0,0)
        if TheWorld.Map:CanCastAtPoint(pos,false,false,0) then break end
    end
    return pos
end

-- Maxwell's worker outline is calibrated for a 12-unit work area. Its small
-- summon ring ("Layer 70") belongs to the minion, not the spell boundary.
local workerRing="reticuleaoe_1d2_12"
local innerRadius={book_birds=6,book_tentacles=3,book_brimstone=3}
local function sizeRing(fx,radius)
    fx.AnimState:Hide("Layer 70")
    local scale=1.5*radius/12
    fx.AnimState:SetScale(scale,scale)
end

-- Moving her, standing her by and logging her out take a mark anywhere on
-- screen without walking the reader closer first. Work areas keep the stock
-- casting distance.
local FAR={move=true,standby=true,offline=true,home_area=true,avoid_area=true,hunt=true,hold=true}
local function setRange(inst,kind)
    local aoe=inst.components.aoetargeting
    if not aoe then return end
    aoe:SetRange(FAR[kind] and 4096 or 8)
    if aoe.reticule then aoe.reticule.twinstickrange=FAR[kind] and 24 or 8 end
end
Target.Far=FAR

function Target.SetPreview(inst,kind,book,bookRadius)
    setRange(inst,kind)
    local r=inst.components.aoetargeting.reticule
    local radius=kind=="read" and bookRadius or Area.Radius(kind)
    local rain=book=="book_rain"
    local tile=kind=="hold" or kind=="hunt" or kind=="summon_eye" or kind=="summon_twins" or kind=="hunt_eye" or kind=="hunt_twins"
    local circle=radius and radius>0 and not rain
    r.reticuleprefab=circle and workerRing or "reticule"
    -- The confirmation uses the same geometry. Vanilla's animated worker ping
    -- grows by 8%, which would briefly show targets outside the selected area.
    r.pingprefab=r.reticuleprefab
    r.updatepositionfn=function(_,pos,fx)
        fx.Transform:SetPosition(pos.x,0,pos.z)
        if tile then
            if not fx._wickerTile then
                fx._wickerTile=SpawnPrefab("tile_outline")
                fx:AddChild(fx._wickerTile)
            end
            local x,z=Area.Tile(pos.x,pos.z)
            fx._wickerTile.Transform:SetPosition(x-pos.x,0,z-pos.z)
        end
        if not fx._wickerPreview then
            fx._wickerPreview=true
            if circle then
                sizeRing(fx,radius)
                fx:AddChild(SpawnPrefab("reticule")) -- fixed-size reading/work position
                if innerRadius[book] then
                    local inner=SpawnPrefab(workerRing)
                    fx:AddChild(inner)
                    sizeRing(inner,innerRadius[book])
                end
            elseif rain then
                fx._wickerRainSoil=SpawnPrefab("tile_outline")
                fx:AddChild(fx._wickerRainSoil)
                fx._wickerRainSoil.Transform:SetScale(3,3,3)
            end
        end
        if fx._wickerRainSoil then
            -- books.lua samples +/- one full turf from the reader, wetting
            -- farming soil on the reader's turf and its eight neighbours.
            local x,_,z=TheWorld.Map:GetTileCenterPoint(pos:Get())
            fx._wickerRainSoil.Transform:SetPosition(x-pos.x,0,z-pos.z)
        end
    end
end

function Target.Configure(inst, commit)
    inst:AddTag("book") -- selects the native inventory-book casting state, including with empty hands
    inst:AddComponent("aoetargeting")
    local aoe = inst.components.aoetargeting
    aoe:SetRange(8)
    aoe:SetAllowWater(false)
    aoe:SetDeployRadius(0)
    local r = aoe.reticule
    r.targetfn = defaultControllerPoint
    r.mouseenabled, r.ease = true, true
    r.twinstickmode, r.twinstickrange = 1, 8
    r.validcolour, r.invalidcolour = {1,.75,0,1}, {.5,0,0,1}
    if TheWorld.ismastersim then
        inst:AddComponent("aoespell")
        inst.components.aoespell:SetSpellFn(function(quill, player, pos)
            local action = player:GetBufferedAction()
            local receipt = action and action.wickerQuillAim
            if not receipt or action.invobject ~= quill or receipt.owner ~= player
                or receipt.generation ~= quill._wickerAimGeneration then return false end
            action.wickerQuillAim = nil
            return commit(player,quill,receipt.kind,receipt.args,pos)
        end)
        local function dropped()
            inst._wickerAim = nil
            inst._wickerAimGeneration = (inst._wickerAimGeneration or 0) + 1
        end
        inst:ListenForEvent("ondropped",dropped)
        inst:ListenForEvent("onputininventory",dropped)
    end
end

function Target.Select(inst, name)
    local wheel = inst.components.spellbook
    wheel:SetSpellName(name)
    wheel:SetSpellAction(nil)
end

function Target.Start(player, quill, confirm, cancel)
    local controller = player.components.playercontroller
    controller:StartAOETargetingUsing(quill)
    local reticule = quill.components.reticule
    if not reticule or controller.reticule ~= reticule then return false end
    -- Both mouse and controller ping only on a legal confirmation. Right-click,
    -- escape, dropping the quill and closing the wheel do not send any payload.
    local remove = reticule.OnRemoveFromEntity
    function reticule:OnRemoveFromEntity()
        if cancel then cancel() end
        return remove(self)
    end
    local native = reticule.PingReticuleAt
    function reticule:PingReticuleAt(point)
        self.PingReticuleAt = native
        local pos = point and point:GetPosition()
        if pos then confirm(pos) end
        local draw=self.updatepositionfn
        self.updatepositionfn=function(item,p,ping)
            draw(item,p,ping)
            ping:DoTaskInTime(.5,ping.Remove)
        end
        local result=native(self,point)
        self.updatepositionfn=draw
        return result
    end
    return true
end

function Target.Stage(player, quill, kind, args, x, z)
    setRange(quill,kind)
    quill._wickerAim = {owner=player,kind=kind,args=args,x=x,z=z,generation=quill._wickerAimGeneration,expires=GetTime()+5}
end

function Target.Bind(controller)
    if not controller.ismastersim then return end
    local native = controller.DoAction
    function controller:DoAction(action, spellbook)
        local quill = action and action.invobject
        if quill and quill.prefab == "wicker_command_quill" and action.action == ACTIONS.CASTAOE then
            local pending = quill._wickerAim
            local p = action:GetActionPoint()
            local wheel = quill.components.spellbook
            local selected = wheel.items[wheel:GetSelectedSpell()]
            -- Consume even mismatches: a rejected delivery must not authorize a later click.
            quill._wickerAim = nil
            if not pending or spellbook ~= quill or not p or pending.owner ~= self.inst or GetTime() > pending.expires
                or not selected or selected.wickerOrder ~= pending.kind
                or pending.kind == "read" and selected.book ~= pending.args.book
                or math.abs(pending.x-p.x) > .125 or math.abs(pending.z-p.z) > .125 then return end
            action.wickerQuillAim = pending
        end
        return native(self,action,spellbook)
    end
end
return Target
