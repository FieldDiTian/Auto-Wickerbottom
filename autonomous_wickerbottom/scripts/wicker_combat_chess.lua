-- Shadow Pieces. A prepared trio is supplied explicitly by the caller.
-- Never search a player's base for sculptures to break. Combat can also
-- start reactively when an already active trio attacks Wickerbottom.
local Chess={}
local Live=require("wicker_commitment_live")
local Gear=require("wicker_combat_gear")
local Movement=require("wicker_combat_movement")
local Profiles=require("wicker_combat_profiles")
local order={"shadow_knight","shadow_bishop","shadow_rook"}
local fights=setmetatable({},{__mode="k"})

local function alive(v)
    return v and v:IsValid() and not v:IsInLimbo() and v.components.health and not v.components.health:IsDead()
end
local function nearby(pt,radius,tag)
    return TheSim:FindEntities(pt.x,0,pt.z,radius,{tag},{"INLIMBO","FX"})
end
local function ready(v)
    return v and v:IsValid() and not v:IsInLimbo() and v:HasTag("chess_moonevent")
        and v.components.workable and v.components.workable:CanBeWorked() and v._task~=nil
end
local function trigger(v)
    for i,name in ipairs(order) do
        local id=name:sub(8)
        if v.prefab=="chesspiece_"..id.."_stone" or v.prefab=="chesspiece_"..id.."_marble"
            or v.prefab=="chesspiece_"..id and (v.materialid==1 or v.materialid==2) then return i end
    end
end
function Chess.Layout(actor,pieces)
    if not (TheWorld.state.isnewmoon and TheWorld.state.isnight) or TheWorld:HasTag("cave") then return nil,"new moon" end
    if type(pieces)~="table" or #pieces~=3 then return nil,"three sculptures" end
    local set,points={},{}
    for _,v in ipairs(pieces) do
        local i=ready(v) and trigger(v)
        if not i or set[i] or v.components.workable:GetWorkAction()~=ACTIONS.HAMMER or not actor:IsNear(v,18) then
            return nil,"unready sculpture"
        end
        set[i],points[i]=v,v:GetPosition()
    end
    for i,v in ipairs(set) do
        for k,o in ipairs(set) do
            if i~=k and not v:IsNear(o,11.9) then return nil,"unlinked sculptures" end
        end
        for _,o in ipairs(nearby(points[i],12,"chess_moonevent")) do
            if o~=set[1] and o~=set[2] and o~=set[3] then return nil,"extra sculpture" end
        end
    end
    if #nearby(points[1],37,"shadowchesspiece")>0 then return nil,"another board" end
    return {pieces=set,points=points,starting=true}
end

-- Budget for this melee strategy only. Do not turn away from an
-- already hostile board because some of the initial stock was spent.
function Chess.Supplies(actor,sculpture,items)
    local body,damage=0,0
    for _,item in ipairs(items) do
        local c=item.components
        local eq=c.equippable
        if eq and Gear.Swappable(actor,item) then
            if c.armor and eq.equipslot==EQUIPSLOTS.BODY and (c.armor:GetAbsorption(nil,nil) or 0)>=.9 then
                body=body+(c.armor.indestructible and math.huge or c.armor.condition)
            elseif item.prefab~="hammer" and Gear.BossWeapon(actor,item,sculpture) and c.weapon.damage>=50 then
                damage=damage+c.weapon.damage*Gear.WearLeft(actor,item)
            end
        end
    end
    -- 900 + 2500 + 10000 HP and rounding on all three final blows.
    if damage<13600 then return false,"weapon durability" end
    -- Six marble suits (4410) ran out with 949 HP still on the rook.
    if body<5000 then return false,"body armor durability" end
    if actor.components.inventory:IsFull() then return false,"heart slot" end
    return true
end

local function source(v,i)
    for _,name in ipairs(v.levelupsource or {}) do if name==order[i] then return true end end
    return false
end
-- On load or a new pursuit, rediscover only a unique chain with the
-- expected level sources. Never silently replace a removed living member.
function Chess.Observe(pt,required)
    local set={}
    for _,v in ipairs(nearby(pt,25,"shadowchesspiece")) do
        if alive(v) then
            for i,name in ipairs(order) do
                if v.prefab==name then
                    if set[i] then return nil,"duplicate piece" end
                    set[i]=v
                end
            end
        end
    end
    local stage=set[1] and 1 or set[2] and 2 or 3
    for i=stage,3 do
        local v=set[i]
        if not v or v.level~=stage then return nil,"incomplete board" end
        for k=1,stage-1 do if not source(v,k) then return nil,"wrong chain" end end
        for k=stage,i-1 do if not v:IsNear(set[k],25) then return nil,"split board" end end
    end
    if required and required~=set[1] and required~=set[2] and required~=set[3] then return nil,"wrong board" end
    return {set=set,stage=stage}
end

local function refocus(actor)
    if actor:IsValid() and actor.brain and actor.brain.WakeForDecision then actor.brain:WakeForDecision() end
end
local function focus(c,f)
    local v=f.set[c.stage]
    Live.Bind(c,v)
    c.boss=v.prefab
    f.since=GetTime()
    print("[Wickerbot] CHESS focus",c.stage,v.prefab,v.GUID)
end

local function attach(c,f,actor)
    c.stage=f.stage or 1
    focus(c,f)
    for i=c.stage,3 do
        local v,index=f.set[i],i
        Live.Hook(c,v,"death",function()
            if index~=c.stage or v.level~=index then f.failure="wrong death order"
            elseif index==3 then
                c.finale=GetTime()
            else
                c.stage=index+1
                focus(c,f)
            end
            refocus(actor)
        end)
        if i==3 then
            Live.Hook(c,v,"loot_prefab_spawned",function(_,data)
                if c.finale and data and data.loot and data.loot.prefab=="shadowheart" then
                    f.heart=data.loot
                    Live.Bind(c,f.heart)
                    refocus(actor)
                end
            end)
        end
        Live.Hook(c,v,"newstate",function(_,data)
            if data and (data.statename=="attack" or data.statename=="attack_loop"
                or data.statename=="attack_teleport" or data.statename=="levelup") then
                actor:DoTaskInTime(FRAMES,function()
                    if Live.Get(c) and f.reflex and actor:IsValid() then f.reflex() end
                end)
            end
        end)
    end
end

function Chess.Start(c,f,actor)
    c.chain={order[1],order[2],order[3]}
    fights[c]=f
    f.since=GetTime()
    if f.starting then
        Live.Bind(c,f.pieces[1])
        Live.Hook(c,f.pieces[1],"worked",function(_,data)
            if data and data.worker==actor then f.struck=true end
        end)
    else attach(c,f,actor) end
end

function Chess.Ready(set,stage)
    for i=stage,3 do
        local v=set[i]
        if not alive(v) or v.level~=stage or v:WantsToLevelUp() or v.sg:HasStateTag("levelup") then return false end
        for k=1,stage-1 do if not source(v,k) then return false end end
    end
    return true
end

function Chess.Update(c,actor)
    local f=fights[c]
    if not f then
        if not c.reobserve or c.finale then return "lost board" end
        local seen=Chess.Observe(actor:GetPosition())
        if not seen or seen.stage~=c.stage then
            if GetTime()-c.reobserveSince>6 then return "lost board" end
            return
        end
        c.reobserve=nil
        Chess.Start(c,seen,actor)
        f=seen
    end
    if f.failure then return f.failure end
    if c.finale then
        local heart=f.heart
        if heart then
            if not heart:IsValid() then return "heart lost" end
            local owner=heart.components.inventoryitem:GetGrandOwner()
            if owner==actor then return "victory" end
            if owner then return "heart taken" end
        end
        if GetTime()-c.finale>20 then return "heart missing" end
        return
    end
    if f.starting then
        if GetTime()-f.since>14 then return "activation timeout" end
        if not f.struck then
            if not Chess.Layout(actor,f.pieces) then return "board changed" end
            return
        end
        local board=Chess.Observe(f.points[1])
        if not board or board.stage~=1 then return end
        for i,v in ipairs(board.set) do
            if f.pieces[i]:IsValid() or v:GetPosition():Dist(f.points[i])>2 then return "unrelated piece" end
        end
        f.set,f.starting=board.set,nil
        attach(c,f,actor)
    end
    for i=c.stage,3 do
        local v=f.set[i]
        if not alive(v) then return "lost piece" end
        if not actor:IsNear(v,40) then return "out of range" end
    end
    local v=f.set[c.stage]
    local pt=v:GetPosition()
    c.x,c.z,c.seen=pt.x,pt.z,GetTime()
    if not Chess.Ready(f.set,c.stage) and GetTime()-f.since>12 then return "missing upgrade" end
end

local function wait(why) return false,why,.12,"combat_cooldown" end
local function start(h,c,f)
    if f.struck then return wait("waiting for linked sculptures") end
    local actor=h.actor
    if not Chess.Layout(actor,f.pieces) then return wait("board changed") end
    local v=f.pieces[1]
    local inv=actor.components.inventory
    local stocked,why=Chess.Supplies(actor,v,Gear.Items(h))
    if not stocked then f.failure=why return wait(why) end
    local function hammer(item)
        return item and item.prefab=="hammer" and Gear.CanSpend(h,item)
            and item.components.finiteuses:GetUses()>0
    end
    local tool=inv:GetEquippedItem(EQUIPSLOTS.HANDS)
    if not hammer(tool) then
        tool=inv:FindItem(hammer)
        if not tool or not Movement.Equip(h,tool) then return wait("need hammer") end
    end
    local a=BufferedAction(actor,v,ACTIONS.HAMMER,tool)
    a.wickerStep="CHESS_OPEN"
    a.wickerDuelTarget=v
    a.validfn=function()
        return Live.Bound(v) and not f.struck and hammer(tool) and inv:GetEquippedItem(EQUIPSLOTS.HANDS)==tool
            and Chess.Layout(actor,f.pieces)~=nil
    end
    h.submit(a)
    return true
end
local function collect(h,f)
    local v=f.heart
    if not v or not v:IsValid() then return wait("waiting for shadow heart") end
    local actor=h.actor
    if actor.components.inventory:CanAcceptCount(v,1)<1 then return wait("no room for shadow heart") end
    local a=BufferedAction(actor,v,ACTIONS.PICKUP)
    a.wickerStep="CHESS_HEART"
    a.wickerDuelTarget=v
    a.validfn=function()
        return Live.Bound(v) and v:IsValid() and not v:IsInLimbo() and not v.components.inventoryitem:GetGrandOwner()
    end
    h.submit(a)
    return true
end

local function hazard(f,actor)
    local rook=f.set[3]
    if alive(rook) then
        local sg=rook.sg
        local name=sg.currentstate.name
        if name=="attack" or name=="attack_teleport" and sg:GetTimeInState()<17*FRAMES then return rook end
    end
    local bishop=f.set[2]
    if alive(bishop) then
        local name=bishop.sg.currentstate.name
        if name=="attack" or name=="attack_loop" and actor:IsNear(bishop,5) then return bishop end
    end
end
local function walk(h,f,v,pt,dodge)
    Movement.Equip(h,Gear.Cane(h))
    local a=BufferedAction(h.actor,nil,ACTIONS.WALKTO,nil,pt)
    local untilTime=GetTime()+(dodge and .55 or .8)
    a.wickerDuelTarget=v
    a.wickerStep=dodge and "CHESS_DODGE" or "CHESS_APPROACH"
    a.validfn=function()
        return Live.Bound(v) and GetTime()<untilTime and (dodge or not hazard(f,h.actor))
    end
    h.submit(a)
    return true
end

-- Keep running through the rook's teleport. Turning around to face it
-- when it reappears wastes the 17 frames before the area hit.
local function escape(h,f,v,hazardous,Duel)
    local here=h.actor:GetPosition()
    local d=here-hazardous:GetPosition()
    if f.run==hazardous and f.heading then d=f.heading end
    local angle=d:LengthSq()<.01 and 0 or math.atan2(d.z,d.x)
    local best,score
    for _,turn in ipairs({0,.55,-.55,1.1,-1.1,1.6,-1.6,2.2,-2.2,math.pi}) do
        local dir=Vector3(math.cos(angle+turn),0,math.sin(angle+turn))
        local pt=here+dir*6
        local cost=math.abs(turn)*3+math.max(0,pt:Dist(f.center)-10)
        if (not score or score>cost) and Duel.ClearLeg(h.actor,here,pt) then
            best,score=pt,cost
        end
    end
    if best then
        f.run,f.heading=hazardous,best-here
        return walk(h,f,v,best,true)
    end
    return wait("no clear dodge")
end

function Chess.Work(h,c,armorUp)
    local f=fights[c]
    if not f then return wait("observing board") end
    if f.starting then return start(h,c,f) end
    if c.finale then return collect(h,f) end
    local actor,v=h.actor,f.set[c.stage]
    if not alive(v) then return wait("changing target") end
    f.reflex=h.reflex
    f.center=f.center or v:GetPosition()
    local Duel=require("wicker_combat_duel")
    if armorUp(h,v) then return true end
    local risk=hazard(f,actor)
    if risk then
        -- Teleport lands at her current position. Even a cane on turf
        -- covers just 4.25 in 17 frames against a level-three radius of
        -- 5.36. Hold a protected position, unless fast enough to clear it.
        if c.stage==3 then
            Movement.Equip(h,Gear.Cane(h))
            if Movement.Speed(actor)*17*FRAMES<=v.components.combat.hitrange then
                f.run=nil
                if Duel.Heal(h,v,Profiles.Get(v)) then return true end
                return wait("holding through rook teleport")
            end
        end
        return escape(h,f,v,risk,Duel)
    end
    f.run=nil
    if Duel.Heal(h,v,Profiles.Get(v)) then return true end
    local combat=actor.components.combat
    local function available()
        if not Live.Bound(v) or not Chess.Ready(f.set,c.stage) or v.components.health:IsInvincible()
            or v.sg:HasStateTag("noattack") or not combat:CanTarget(v) then return false end
        for i=c.stage+1,3 do
            if not v:IsNear(f.set[i],21) then return false end
        end
        return true
    end
    if not available() then return wait("waiting for shadow pieces") end
    local items={}
    for _,item in ipairs(Gear.Items(h)) do
        if Gear.BossWeapon(actor,item,v) then table.insert(items,item) end
    end
    local kit=Gear.Weapon(actor,v,items,true,true,false,1,38,true)
    if not kit then return wait("need chess weapon") end
    if not actor:IsNear(v,kit.reach+.1) then
        local here,there=actor:GetPosition(),v:GetPosition()
        local pt=here+(there-here):GetNormalized()*math.min(7,here:Dist(there)-kit.reach+.5)
        if not Duel.ClearLeg(actor,here,pt) then pt=Duel.EyeRejoin(actor,v) end
        if pt then return walk(h,f,v,pt,false) end
        return wait("no clear approach")
    end
    if combat:GetWeapon()~=kit.weapon then
        Movement.Equip(h,kit.weapon)
        if combat:GetWeapon()~=kit.weapon then return wait("equipping chess weapon") end
    end
    local a=BufferedAction(actor,v,ACTIONS.ATTACK)
    a.wickerDuelTarget=v
    a.wickerStep="DUEL_STRIKE"
    a.wickerEffect=false
    a.wickerCombat={target=v,weapon=kit.weapon,dart=kit.dart,boss=true,chess=true}
    a.validfn=function()
        return available() and not hazard(f,actor) and combat:GetWeapon()==kit.weapon and Gear.CanSpend(h,kit.weapon)
    end
    h.submit(a)
    return true
end

return Chess
