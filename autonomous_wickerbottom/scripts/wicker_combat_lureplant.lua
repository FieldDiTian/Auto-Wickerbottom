-- A lureplant that takes root at home covers the hearth and the icebox with
-- eyeplants. Every step there was refused as a contact hazard while she froze
-- beside her own fire. The bulb has 300 health and no attack, and one swing
-- fells an eyeplant, so she clears it like a player would.
local Gear=require("wicker_combat_gear")
local Move=require("wicker_combat_movement")
local Targets=require("wicker_combat_targets")
local Range=require("wicker_home_range")
local Keep=require("wicker_keepout")
local Hunger=require("robot/homeostasis").Hunger
local Fight={}
local WAIVE="contact hazard"
local FLOOR=.5
-- Beyond the yard it is still hers: rooted 38 from the hearth, its garden shut
-- the way home from the far field, and 27 eyes bit her to death in two days (E05).
Fight.REACH=48
Fight.GARDEN=16

local function alive(v)
    return v and v:IsValid() and not v:IsInLimbo() and v.components.health and not v.components.health:IsDead()
end

local function active(h)
    local c=h.actor.components
    return c.health:GetPercent()>=FLOOR and not c.health:IsDead() and c.hunger:GetPercent()>Hunger.CRISIS
        -- Heat is weighed where the danger is chosen (Survival.Danger): one blow
        -- short of killing it she passed 70 degrees, stopped, and burned up.
        and not c.temperature:IsFreezing()
        and not (c.rider and c.rider:IsRiding()) and require("wicker_dark").FightLight(h.actor)
        and not (h.lureRetry and GetTime()<h.lureRetry)
end

local function eyes(root)
    local p,out=root:GetPosition(),{}
    for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,24,{"eyeplant"},{"INLIMBO"})) do
        if alive(v) and v.minionlord==root then out[#out+1]=v end
    end
    return out
end

-- Remember the specific garden that refused a homeward action, not a
-- larger hunting radius. A changed home or an abandoned leg drops it.
function Fight.Blocked(h,home,root)
    h.lureBlock={root=root,home=home,when=GetTime()}
end

-- A bulb somebody planted on purpose is not a pest. Its garden counts, not
-- the bulb alone: one rooted 57 out had eyes 47 from the hearth, in the only way
-- back from the far field. At full health, spear and grass coat in her pack, she
-- let it be, was bitten 16 times trying to pass, and died (SV1).
local function target(h,home,v)
    local p=v:GetPosition()
    if not alive(v) or v.prefab~="lureplant" or v:HasTag("planted") or Keep.Contains(p) then return false end
    if Range.Contains(home,p,Fight.REACH) then return true end
    local block=h.lureBlock
    if block and block.root==v and home:DistSq(block.home)<1 then
        local run=h.lureFight
        if run and run.root==v and GetTime()-run.last<=5 then return true end
        if GetTime()-block.when<=16 and #eyes(v)>0 then return true end
    end
    for _,eye in ipairs(eyes(v)) do
        if Range.Contains(home,eye:GetPosition(),Fight.REACH) then return true end
    end
    return false
end

local function reaches(actor) return TUNING.EYEPLANT_ATTACK_DIST+actor:GetPhysicsRadius(.5) end

-- The eyeplant that is biting her comes first, then the bulb once it is in
-- reach (its death removes them all), then whatever still covers the way in.
local function choose(actor,root,list)
    local p,q=actor:GetPosition(),root:GetPosition()
    local r=reaches(actor)
    local biting,cover,near,first
    local dx,dz=q.x-p.x,q.z-p.z
    local length=math.max(.001,dx*dx+dz*dz)
    for _,v in ipairs(list) do
        local o=v:GetPosition()
        local d=p:Dist(o)
        if d<=r+.2 and (not near or d<near) then biting,near=v,d end
        local t=math.max(0,math.min(1,((o.x-p.x)*dx+(o.z-p.z)*dz)/length))
        if (o.x-p.x-t*dx)^2+(o.z-p.z-t*dz)^2<=r*r and (not first or d<first) then cover,first=v,d end
    end
    local reach=actor.components.combat.attackrange+root:GetPhysicsRadius(0)
    if biting then return biting end
    if p:DistSq(q)<=reach*reach then return root end
    return cover or root
end

-- OnAttackOther can drop a wet weapon directly into the bulb's reach.
-- For voluntary clearing, wait for a secure grip. A wet weapon already
-- owned is not a supply deficit. Emergency escape remains independent.
local function secure(actor,item)
    local c=actor.components
    return not c.moisture or c.moisture:GetSegs()<4 or c.rainimmunity
        or actor:HasTag("stronggrip") or not item:GetIsWet() or item:HasTag("stickygrip")
        or TheWorld.state.wetness==0
end

local function kit(h,v,armed,stockOnly)
    local plan
    local items=Gear.Items(h)
    for _,item in ipairs(items) do
        if Gear.Melee(item,v) and (stockOnly or secure(h.actor,item)) then
            local candidate=Gear.Weapon(h.actor,v,{item},true,true,false,nil,40)
            if candidate and candidate.damage>=TUNING.EYEPLANT_HEALTH*.5
                and (not plan or candidate.damage>plan.damage) then plan=candidate end
        end
    end
    -- A dormant bulb has no eyeplants, so it needs no armor.
    if not plan or not armed then return plan end
    local raw,stopped=TUNING.EYEPLANT_DAMAGE,0
    local best=Gear.ArmorBySlot(h.actor,v,items,raw)
    for _,slot in ipairs({EQUIPSLOTS.HEAD,EQUIPSLOTS.BODY}) do
        local piece=best[slot]
        if piece and piece.n>0 and not require("wicker_amulet").Is(piece.item) then
            stopped=math.max(stopped,piece.n)
            if not plan.equip and not piece.item.components.equippable:IsEquipped() then plan.equip=piece.item end
        end
    end
    if stopped>=raw*.5 then return plan end
end

-- Without a coat she never went near it. The eyeplants grew over the hearth
-- and the chests, and she walked round them until the dark killed her with
-- 129 grass in store (E05). Grass armor is enough, and it is made in the hand.
function Fight.Provision(h,home)
    if not home then return end
    local actor=h.actor
    local function root()
        if not TheWorld.state.isday or actor.components.combat.target then return end
        for _,v in ipairs(TheSim:FindEntities(home.x,0,home.z,Fight.REACH+Fight.GARDEN,{"lureplant"},{"INLIMBO"})) do
            if target(h,home,v) and #eyes(v)>0 then return v end
        end
    end
    local bulb=root()
    if not bulb then return end
    local eye=eyes(bulb)[1]
    if kit(h,eye,true,true) then return end
    local gear=require("wicker_village_gear")
    if not kit(h,eye,false,true) then
        return gear.RaidStock(h,function() return root()~=nil end,gear.Sidearm,true,nil,true,home,{"spear","goldenaxe"})
    end
    local function coat(_,item)
        if not item.components.armor then return end
        local best=0
        for _,piece in pairs(Gear.ArmorBySlot(actor,bulb,{item},TUNING.EYEPLANT_DAMAGE)) do best=math.max(best,piece.n) end
        return best>=TUNING.EYEPLANT_DAMAGE*.5 and best or nil
    end
    return gear.RaidStock(h,function() return root()~=nil end,coat,true,nil,true,home,{"armorgrass","armorwood"})
end

local function free(s) return s and not (s.moveOrder or s.playerOrder or s.standby or s.follow) end

local function open(actor,v)
    return require("wicker_land_navigation").Leg(actor,actor:GetPosition(),v:GetPosition(),true,nil,WAIVE)
end

function Fight.AtHome(h,home,bulbs)
    if not home or not free(TheWorld.components.wicker_survivor) then return end
    local p=h.actor:GetPosition()
    local best,score
    for _,v in ipairs(bulbs) do
        local d=p:Dist(v:GetPosition())
        if (not score or d<score) and target(h,home,v) then best,score=v,d end
    end
    if not best or not active(h) then return end
    local list=eyes(best)
    local v=choose(h.actor,best,list)
    if open(h.actor,v) and kit(h,v,#list>0) then return best end
end

local function submit(h,a,v,step,valid)
    a.wickerDuelTarget,a.wickerStep,a.wickerShadeFight=v,step,WAIVE
    local native=a.validfn
    a.validfn=function(act)
        return (not native or native(act)) and alive(v) and h.actor.components.health:GetPercent()>=FLOOR
            and free(TheWorld.components.wicker_survivor) and valid()
    end
    h.submit(a)
    return true
end

-- Too hurt, or not equipped, to clear them: walk out of reach. Eyeplants are
-- rooted, but every ordinary leg that starts beside one is refused, and she
-- stood between three of them from 113 health to her death (E05).
function Fight.Leave(h,threat)
    local actor=h.actor
    if not threat or threat.prefab~="eyeplant" or not alive(threat) then return false end
    -- One already after her keeps striking to its longer give-up range.
    local p,r=actor:GetPosition(),math.max(reaches(actor),TUNING.EYEPLANT_STOPATTACK_DIST)
    local spots={}
    for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,20,{"eyeplant"},{"INLIMBO"})) do
        if alive(v) then spots[#spots+1]=v:GetPosition() end
    end
    local function bites(x,z,margin)
        local n=0
        for _,q in ipairs(spots) do if (q.x-x)^2+(q.z-z)^2<=(r+margin)^2 then n=n+1 end end
        return n
    end
    local Nav=require("wicker_land_navigation")
    -- Out on the side towards home where there is a choice: stepping back each
    -- time left the same eye in the way of the next try (SV1).
    local home=h.currentHome and h.currentHome()
    local from=home and p:Dist(home) or 0
    local best,score
    for i=0,15 do
        local dx,dz=math.cos(i*math.pi/8),math.sin(i*math.pi/8)
        local cost=0
        for d=1,14 do
            local x,z=p.x+dx*d,p.z+dz*d
            local n=bites(x,z,.5)
            cost=cost+n+.1
            if score and cost-.25*d>=score then break end
            if n==0 then
                local pt=Vector3(x,0,z)
                local total=cost+(home and .25*(pt:Dist(home)-from) or 0)
                if (not score or total<score) and not Keep.Contains(pt) and Nav.Leg(actor,p,pt,true,nil,WAIVE) then best,score=pt,total end
                break
            end
        end
    end
    if not best then return false end
    local a=BufferedAction(actor,nil,ACTIONS.WALKTO,nil,best)
    a.wickerStep,a.wickerShadeFight="LEAVE_EYEPLANTS",WAIVE
    h.submit(a)
    return true
end

local function giveUp(h,why,seconds)
    h.lureFight,h.lureRetry=nil,GetTime()+seconds
    return false,why
end

function Fight.Work(h,root)
    local actor=h.actor
    local home=h.currentHome and h.currentHome()
    if not free(TheWorld.components.wicker_survivor) or not active(h) or not home or not root
        or not root:IsValid() or not target(h,home,root) then return giveUp(h,"lureplant no longer a target",5) end
    local list=eyes(root)
    local v=choose(actor,root,list)
    local plan=kit(h,v,#list>0)
    if not plan then return giveUp(h,"no weapon or armor for the lureplant",60) end
    if not open(actor,v) then return giveUp(h,"no open way to the lureplant",30) end
    local now=GetTime()
    local run=h.lureFight
    if not run or run.root~=root or now-run.last>5 then
        run={root=root,progress=now}
        h.lureFight=run
    end
    run.last=now
    if now-run.progress>14 then return giveUp(h,"no progress against the lureplant",60) end
    if plan.equip then
        local picker=actor.components.playeractionpicker
        local a=h.findAction(picker:GetInventoryActions(plan.equip,false),ACTIONS.EQUIP)
            or h.findAction(picker:GetInventoryActions(plan.equip,true),ACTIONS.EQUIP)
        if not a then return giveUp(h,"cannot put on armor",60) end
        return submit(h,a,v,"LURE_ARMOR",function() return true end)
    end
    local combat=actor.components.combat
    if not Move.Equip(h,plan.weapon) and combat:GetWeapon()~=plan.weapon then return giveUp(h,"cannot equip",15) end
    if combat:InCooldown() or Move.SameSwing(actor,v) then
        Move.Wait(h,run,"lureFight",2*FRAMES,true)
        return false,"waiting for native attack cooldown",2*FRAMES,"combat_cooldown"
    end
    local a=BufferedAction(actor,v,ACTIONS.ATTACK)
    a.wickerEffect=false
    a.wickerCombat={target=v,weapon=plan.weapon,onConfirmed=function() run.progress=GetTime() end}
    return submit(h,a,v,v==root and "LURE_BULB" or "LURE_EYE",function()
        return combat:GetWeapon()==plan.weapon and secure(actor,plan.weapon) and GetTime()-now<5
    end)
end

return Fight
