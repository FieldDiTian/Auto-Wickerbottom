-- The pond, the fighter and the trader are three observations of the
-- same native arena. Never create a fish, set aggro, or remove the hole.
local Live=require("wicker_commitment_live")
local Cave=require("wicker_combat_cave")
local Duel=require("wicker_combat_duel")
local Gear=require("wicker_combat_gear")
local F={}
local fights=setmetatable({},{__mode="k"})
local function valid(v) return v and v:IsValid() end
local function owned(a,v) return valid(v) and v.components.inventoryitem:GetGrandOwner()==a end
-- Has() omits equipped items. A blank hand auto-equips a boot on PICKUP.
local function carries(inv,id,n)
    local hand=inv:GetEquippedItem(EQUIPSLOTS.HANDS)
    if hand and hand.prefab==id then
        n=n-(hand.components.stackable and hand.components.stackable:StackSize() or 1)
    end
    return n<=0 or inv:Has(id,n)
end
local function wait(reason) return false,reason,.1,"combat_cooldown" end
local function item(h,id)
    return Cave.find(h,function(i) return i.prefab==id end)
end
local function safe(f,p)
    return f.arena.origin:Dist(p)<f.arena.radius-1.5
        and TheWorld.Map:GetTileAtPoint(p:Get())==WORLD_TILES.OCEAN_ICE
        and TheWorld.Map:IsPassableAtPoint(p:Get())
end
local function bind(f,v) f.v=v Live.Bind(f.c,v) end
local function nearby(f,tag,d)
    local p=f.a:GetPosition()
    return TheSim:FindEntities(p.x,0,p.z,d,{tag},{"INLIMBO","FX"})
end
function F.Plan(a,trade,threat)
    local m=TheWorld.components.sharkboimanager
    local arena=m and m.arena
    local v=arena and arena.sharkbois and next(arena.sharkbois)
    local target=v or arena and arena.fishinghole
    if not valid(target) or threat and threat~=v or not m:IsPointInArena(a.Transform:GetWorldPosition())
        or not a:IsNear(target,24) then return nil,"missing ice arena" end
    if v and v.components.trader then return nil,"already trading" end
    local inv=a.components.inventory
    if not v and not carries(inv,"oceanfishingrod",1) then return nil,"missing sea rod" end
    if not Gear.Blade(a) then return nil,"need melee weapon" end
    if trade and carries(inv,"bootleg",1) then return nil,"bootleg already carried" end
    -- Winter ice shrinks to radius 10. The land worker's 12-unit
    -- straight retreat would run into water. Check the smaller disk too.
    local p,q=a:GetPosition(),target:GetPosition()
    local angle=math.atan2(p.z-q.z,p.x-q.x)
    local exit
    for _,turn in ipairs({0,1,-1,2,-2,3,-3,4,-4}) do
        local t=angle+turn*math.pi/8
        local pt=p+Vector3(math.cos(t),0,math.sin(t))*4.5
        if pt:Dist(arena.origin)<m.MIN_ARENA_SIZE-1.5 and safe({arena=arena},pt)
            and pt:Dist(q)>5 and Duel.ClearLeg(a,p,pt) then exit={x=pt.x,z=pt.z} break end
    end
    if not exit then return nil,"no clear lane on the inner ice" end
    return {key="sharkboi",chain={"sharkboi"},floor=.18,heal=160,armor=true,ice=m,trade=trade,exit=exit},target
end
local function watch(f,v)
    if f.shark then return end
    f.shark=v
    bind(f,v)
    Live.Hook(f.c,v,"healthdelta",function(_,d)
        if d and d.newpercent<d.oldpercent then
            if d.afflicter==f.a then f.hit=true else f.failed="outside damage" end
            f.at=GetTime()
        end
    end)
    Live.Hook(f.c,v,"newstate",function(_,d)
        if d.statename=="defeat" then f.surrender=true end
    end)
    Live.Hook(f.c,v,"trade",function(_,d)
        if d.giver==f.a and d.item==f.offered then f.accepted=true f.at=GetTime() end
    end)
end
function F.Start(c,a,target,spec)
    local m=spec.ice
    local f={c=c,a=a,m=m,arena=m.arena,trade=spec.trade,at=GetTime(),weights={},old={}}
    c.iceTrade=spec.trade or false
    fights[c]=f
    bind(f,target)
    if target.prefab=="sharkboi" then watch(f,target) end
    Live.Hook(c,a,"fishcaught",function(_,data)
        local fish=data and data.fish
        if fish and fish.components.weighable and fish.fish_def and f.line==fish then
            f.weights[fish.components.weighable:GetWeight()]=fish.fish_def.prefab.."_inv"
            f.at=GetTime()
            f.caught=fish
        end
    end)
end
function F.Surrendered(v)
    return valid(v) and v.components.health.currenthealth==1 and v.components.trader~=nil and v:HasTag("notarget")
end
function F.Received(f,v)
    return f.accepted and v.stock==4 and owned(f.a,f.boot)
end
function F.Update(c,a)
    local f=fights[c]
    if not f then return "ice encounter interrupted" end
    if f.failed then return f.failed end
    local m=f.m
    if f.arena~=m.arena or not m:IsPointInArena(a.Transform:GetWorldPosition()) then return "left the ice" end
    local v=f.arena.sharkbois and next(f.arena.sharkbois)
    if not v then
        if f.shark or not valid(f.arena.fishinghole) then return "lost ice encounter" end
    else
        if not valid(v) or f.shark and v~=f.shark then return "lost Frostjaw" end
        watch(f,v)
        if F.Surrendered(v) then
            if not f.surrender or not f.hit then return "unconfirmed surrender" end
            if not f.trade or F.Received(f,v) then return "victory" end
            if f.accepted and GetTime()-f.at>15 then return "boot not recovered" end
        end
    end
    if GetTime()-f.at>90 then return "ice encounter stalled" end
end
function F.LineAction(a,c)
    local t=c.target
    if not valid(t) or c.fisher~=a or not a:HasTag("fishing_idle") or t:HasTag("projectile")
        or a.sg:HasStateTag("reeling") and not a.sg.statemem.allow_repeat then return end
    -- The bare bobber also has oceanfishable. Reeling it out before
    -- the pond rolls for a fish cancels the native listener.
    if t:HasTag("fishinghook") or t.components.oceanfishinghook then return end
    if t:HasTag("oceanfishing_catchable") then
        return t.components.oceanfishable and ACTIONS.OCEAN_FISHING_CATCH or ACTIONS.OCEAN_FISHING_STOP
    end
    if t:HasTag("partiallyhooked") or t.components.oceanfishable and not c:IsLineTensionHigh()
        and (c:IsLineTensionLow() or not t.components.oceanfishable:IsStruggling()) then return ACTIONS.OCEAN_FISHING_REEL end
end
local function thermal(h,f)
    local dish=Duel.ClimateDish(h)
    return dish and h:inventoryAction(dish,ACTIONS.EAT,function() return Live.Bound(f.v) end,"DUEL_TEMP")
end
local function take(h,f,i)
    local act=BufferedAction(f.a,i,ACTIONS.PICKUP)
    act.validfn=function() return Live.Bound(f.v) and valid(i) and not i.components.inventoryitem.owner and safe(f,i:GetPosition()) end
    return Cave.submit(h,f,act,"ICE_PICKUP")
end
-- A fish flops and can slide off a small ice floe during the fight.
-- Keep one legal catch before the next cast. Never claim another player's.
function F.OurFish(f,i)
    local w=i.components.weighable
    return i.components.inventoryitem and w and w.owner_name==f.a.name and w.owner_userid==f.a.userid
        and f.weights[w:GetWeight()]==i.prefab and w:GetWeight()>=150
end
local function landed(f)
    local best
    for _,i in ipairs(nearby(f,"oceanfish",24)) do
        if F.OurFish(f,i) and safe(f,i:GetPosition()) and (not best or
            i.components.weighable:GetWeightPercent()>best.components.weighable:GetWeightPercent()) then best=i end
    end
    return best
end
local function storeCatch(h,f)
    if not f.trade or not f.caught or owned(f.a,f.saved) or GetTime()-f.at>5 then return end
    local i=landed(f)
    if i then
        f.saved=i
        return take(h,f,i)
    end
    if GetTime()-f.at<1.4 then return wait("waiting for the fish to land") end
end
local function fish(h,f)
    local a,hole=f.a,f.arena.fishinghole
    if not valid(hole) then return wait("waiting for the ice hole") end
    local rod=item(h,"oceanfishingrod")
    if not rod then f.failed="lost rod" return wait("no rod") end
    local c=rod.components.oceanfishingrod
    local t=c.target
    if t then
        local id=F.LineAction(a,c)
        if not id then return wait("watching line tension") end
        f.line=t
        local before=c.line_dist
        local ok=h:point(t:GetPosition(),rod,id,function()
            return Live.Bound(hole) and c.target==t and valid(t) and c.fisher==a
        end,function()
            if id==ACTIONS.OCEAN_FISHING_CATCH then return f.caught==t end
            return c.target==nil or before and c.line_dist and c.line_dist<before
        end,id.id)
        if ok then return true end
        return wait("waiting for the reel action")
    end
    if a:HasTag("fishing") then return wait("finishing the cast") end
    if thermal(h,f) then return true end
    local done,why,delay,signal=storeCatch(h,f)
    if done or signal then return done,why,delay,signal end
    local p,q=a:GetPosition(),hole:GetPosition()
    local d=p:Dist(q)
    if d>4.2 or d<2.5 then
        local angle=math.atan2(p.z-q.z,p.x-q.x)
        for _,k in ipairs({0,1,-1,2,-2,3,-3,4,-4}) do
            local r=angle+k*math.pi/8
            local pt=q+Vector3(math.cos(r),0,math.sin(r))*3.7
            if safe(f,pt) and Duel.ClearLeg(a,p,pt) then return Cave.walk(h,f,pt,"ICE_CAST_POSITION") end
        end
        return wait("blocked ice hole")
    end
    if not Cave.equip(h,rod) then return wait("equipping fishing rod") end
    if h:point(q,rod,ACTIONS.OCEAN_FISHING_CAST,function()
        return Live.Bound(hole) and not c.target and f.arena.fishinghole==hole and valid(hole)
    end,function() return c.fisher==a and c.target~=nil end,"ICE_CAST") then return true end
    return wait("waiting for cast")
end
-- LaunchAt throws the reward toward the giver with up to 30 degrees
-- of scatter. On the small floe approach from the side facing the hole.
function F.TradeStep(p,q,origin,radius)
    local d=q:Dist(origin)
    if d<=radius-6.5 then return end
    local inward=(origin-q)*(1/d)
    local side=Vector3(-inward.z,0,inward.x)
    local offset=p-q
    local along=offset.x*inward.x+offset.z*inward.z
    local across=offset.x*side.x+offset.z*side.z
    if along>0 and along>=math.abs(across) then return end
    -- Step around the body before closing, never through it.
    if across<0 then side=side*(-1) end
    if along<0 then return q+side*2.5+inward*.65 end
    return q+inward*2.6+side*.55
end
local function trade(h,f,v)
    if not f.trade then return wait("surrender confirmed") end
    if f.accepted then
        if v.stock==4 then
            for _,i in ipairs(nearby(f,"_inventoryitem",18)) do
                if i.prefab=="bootleg" and not f.old[i] and i.components.inventoryitem.is_landed and safe(f,i:GetPosition()) then
                    f.boot=i
                    return take(h,f,i)
                end
            end
        end
        return wait("waiting for the boot")
    end
    local trader=v.components.trader
    local function acceptable(i)
        return i:HasTag("oceanfish") and i.components.weighable and trader:WantsToAccept(i,f.a,1)
    end
    local offer=owned(f.a,f.saved) and acceptable(f.saved) and Gear.CanSpend(h,f.saved) and f.saved or Cave.find(h,acceptable)
    if not offer then
        local best=landed(f)
        if best then return take(h,f,best) end
        f.failed="no eligible landed fish"
        return wait("missing trade fish")
    end
    if not trader:AbleToAccept(offer,f.a,1) then return wait("waiting for the trader") end
    local p=f.a:GetPosition()
    local pt=F.TradeStep(p,v:GetPosition(),f.arena.origin,f.arena.radius)
    if pt then
        local d=p:Dist(pt)
        if d>3.5 then pt=p+(pt-p)*(3.5/d) end
        if safe(f,pt) and Duel.ClearLeg(f.a,p,pt) then return Cave.walk(h,f,pt,"ICE_TRADE_SIDE") end
        return wait("waiting for a clear approach to the trader")
    end
    for _,i in ipairs(nearby(f,"_inventoryitem",30)) do if i.prefab=="bootleg" then f.old[i]=true end end
    f.offered=offer
    local act=BufferedAction(f.a,v,ACTIONS.GIVE,offer)
    act.validfn=function()
        return Live.Bound(v) and owned(f.a,offer) and acceptable(offer) and trader:AbleToAccept(offer,f.a,1)
            and not F.TradeStep(f.a:GetPosition(),v:GetPosition(),f.arena.origin,f.arena.radius)
    end
    return Cave.submit(h,f,act,"ICE_TRADE")
end
local function sidestep(h,f,v,charge)
    local a,p,q=f.a,f.a:GetPosition(),v:GetPosition()
    local theta=math.atan2(p.z-q.z,p.x-q.x)
    local best,cost
    for k=0,15 do
        local t=theta+k*math.pi/8
        local pt=p+Vector3(math.cos(t),0,math.sin(t))*3.5
        if safe(f,pt) and Duel.ClearLeg(a,p,pt) then
            local score=pt:Dist(f.arena.origin)*.22+math.abs(pt:Dist(q)-8)
            if charge then score=score-5*math.abs(math.sin(t-theta)) end
            if not cost or score<cost then best,cost=pt,score end
        end
    end
    if best then return Cave.walk(h,f,best,"ICE_DODGE") end
end
-- After takeoff the landing is fixed. Blink across the direction of
-- travel and fire during the dig. Three interrupts expose the shark.
local function blink(h,f,v,recover)
    local a=f.a
    local staff=item(h,"orangestaff")
    if not staff or a.components.sanity.current<25 or not Cave.equip(h,staff) then return end
    local p,q=a:GetPosition(),v:GetPosition()
    local theta=-v.Transform:GetRotation()*DEGREES
    local best,cost
    for n=0,15 do
        local t=theta+n*math.pi/8
        local pt=p+Vector3(math.cos(t),0,math.sin(t))*5.2
        if safe(f,pt) and not TheWorld.Map:IsGroundTargetBlocked(pt) then
            local score=pt:Dist(f.arena.origin)*.6+math.abs(pt:Dist(q)-5)-6*math.abs(math.sin(t-theta))
            if not cost or score<cost then best,cost=pt,score end
        end
    end
    if recover then
        best,cost=nil,nil
        for n=0,15 do
            local t=theta+n*math.pi/8
            local pt=f.arena.origin+Vector3(math.cos(t),0,math.sin(t))*3.6
            if safe(f,pt) and not TheWorld.Map:IsGroundTargetBlocked(pt)
                and not require("wicker_keepout").Contains(pt) and p:Dist(pt)<30 then
                local score=math.abs(pt:Dist(q)-6)
                if not cost or score<cost then best,cost=pt,score end
            end
        end
    end
    if not best then return end
    local act=h.findAction(a.components.playeractionpicker:GetPointActions(best,staff,true),ACTIONS.BLINK)
    if not act then return end
    local native=act.validfn
    act.wickerLanding=best
    act.validfn=function(action)
        return Live.Bound(v) and safe(f,best) and (not native or native(action))
            and a.components.inventory:GetEquippedItem(EQUIPSLOTS.HANDS)==staff and Gear.CanSpend(h,staff)
    end
    act:AddSuccessAction(function() f.blink=GetTime() end)
    return Cave.submit(h,f,act,recover and "ICE_RETURN" or "ICE_BLINK")
end
function F.Work(h,c)
    local f=fights[c]
    if not f or f.failed then return wait("rechecking the ice") end
    local a,v=f.a,f.shark
    local dark=TheWorld.state.isnight or TheWorld.state.isdusk
    if dark then
        local head=a.components.inventory:GetEquippedItem(EQUIPSLOTS.HEAD)
        if not Gear.ChaseLamp(a,head) and not Gear.DarkHelm(a,head) then
            local helm=Cave.find(h,function(i) return Gear.ChaseLamp(a,i) or Gear.DarkHelm(a,i) end)
            if helm then Cave.equip(h,helm)
            elseif not a:IsInLight() and Cave.eat(h,f,"wormlight") then return true end
        end
    end
    if not v then
        for _,e in ipairs(nearby(f,"_combat",9)) do
            if e.prefab=="hound" and e.components.combat.target==a and not e.components.health:IsDead() then
                local w=Gear.Blade(h.actor,h)
                if not Cave.equip(h,w) or a.components.combat:InCooldown() then return wait("warding off the hound") end
                local act=BufferedAction(a,e,ACTIONS.ATTACK)
                act.wickerEffect=false
                act.wickerCombat={target=e,weapon=w}
                act.validfn=function()
                    return Live.Bound(f.v) and valid(e) and e.components.combat.target==a and Gear.CanSpend(h,w)
                        and a.components.combat:GetWeapon()==w and a.components.combat:CanTarget(e)
                end
                return Cave.submit(h,f,act,"ICE_DEFEND")
            end
        end
        return fish(h,f)
    end
    if not f.hit and not v:HasTag("hostile") then
        local done,why,delay,signal=storeCatch(h,f)
        if done or signal then return done,why,delay,signal end
    end
    local hp=v.components.health
    if F.Surrendered(v) then return trade(h,f,v) end
    if hp.currenthealth<=1 then return wait("waiting for Frostjaw to stand up") end
    Cave.armor(h,EQUIPSLOTS.BODY)
    if not dark then Cave.armor(h,EQUIPSLOTS.HEAD) end
    if a:GetPosition():Dist(f.arena.origin)>f.arena.radius-2.1 and (not f.blink or GetTime()-f.blink>.7)
        and blink(h,f,v,true) then return true end
    local st=v.sg.currentstate.name
    local charge=st=="torpedo_pre" or st=="torpedo_jump" or st=="torpedo"
    if st=="dive_jump" and v.sg:GetTimeInState()<.37 and (not f.blink or GetTime()-f.blink>1) then
        if blink(h,f,v) or sidestep(h,f,v,true) then return true end
    elseif v.sg:HasStateTag("fin") or st=="dive_jump_pre" then
        if sidestep(h,f,v,true) then return true end
    end
    if (charge or (st:find("^attack") or st=="ice_summon") and a:IsNear(v,6.6)) and sidestep(h,f,v,charge) then return true end
    if not v.sg:HasStateTag("digging") then
        if a.components.health:GetPercent()<.74 and Cave.eat(h,f,"dragonpie","ICE_HEAL") then return true end
        if thermal(h,f) then return true end
        if a.components.sanity.current<75 and Cave.eat(h,f,"vegstinger","ICE_MIND") then return true end
    end
    if v.sg:HasStateTag("defeated") or hp:IsInvincible() then return wait("under the ice") end
    local target=v
    for _,e in ipairs(nearby(f,"_combat",9)) do
        if e.prefab=="hound" and e.components.combat.target==a and not e.components.health:IsDead() then target=e break end
    end
    local combat=a.components.combat
    local w=Gear.Blade(h.actor,h)
    -- Never follow a torpedo off the inner ring. Wait for a return
    -- instead of letting an out-of-range ATTACK chase over the coast.
    if target==v and not a:IsNear(v,8.5) and v:GetPosition():Dist(f.arena.origin)>f.arena.radius-1.5 then
        return wait("watching the rim")
    end
    if not w then f.failed="spent weapon" return wait("spent weapon") end
    if combat:InCooldown() or not combat:CanTarget(target) or not Cave.equip(h,w) then return wait("blade cooldown") end
    local act=BufferedAction(a,target,ACTIONS.ATTACK)
    act.wickerEffect=false
    act.wickerCombat={target=target,weapon=w,boss=true}
    act.validfn=function()
        return Live.Bound(v) and valid(target) and hp.currenthealth>1 and not hp:IsInvincible()
            and combat:GetWeapon()==w and combat:CanTarget(target) and Gear.CanSpend(h,w)
            and (target==v or target.components.combat.target==a)
    end
    return Cave.submit(h,f,act,"DUEL_STRIKE")
end
return F
