-- A live shoal, the bird that chose it, and its own bill. The fixture
-- never supplies a target to attack or a point to aim at.
local Live=require("wicker_commitment_live")
local Cave=require("wicker_combat_cave")
local Gear=require("wicker_combat_gear")
local Deck=require("wicker_combat_deck")
local Duel=require("wicker_combat_duel")
local wait=Deck.wait
local M={}
local trips=setmetatable({},{__mode="k"})
local function valid(v) return v and v:IsValid() end
local retry=setmetatable({},{__mode="k"})
function M.NextShoal(sites)
    for _,site in ipairs(sites) do
        if valid(site) and (retry[site] or 0)<=GetTime() then return site end
    end
end
local function home(v)
    return v and v.components.entitytracker:GetEntity("feedingshoal")
end
local function item(h,name) return Cave.find(h,function(i) return i.prefab==name end) end
function M.Plan(a,threat)
    local b=a:GetCurrentPlatform()
    if not Deck.aboard(a,b) or b.components.health:GetPercent()<.55 then return nil,"unsafe hull" end
    local p=a:GetPosition()
    local site=home(threat) or M.NextShoal(TheSim:FindEntities(p.x,0,p.z,40,{"oceanshoalspawner"}))
    if not valid(site) or not a:IsNear(site,45) then return nil,"missing shoal" end
    local inv=a.components.inventory
    local function has(id) return inv:FindItems(function(i) return i.prefab==id end)[1] end
    if not inv:FindItems(function(i) return i.components.oar end)[1] then return nil,"missing oar" end
    if not has("boatpatch") and not has("boatpatch_kelp") then return nil,"missing patch" end
    if not threat then
        local rod=has("oceanfishingrod")
        local tackle=rod and rod.components.oceanfishingrod.gettackledatafn(rod)
        if not tackle or not tackle.lure or not tackle.bobber then return nil,"missing rigged sea rod" end
        local center=b:GetPosition()
        local anchor,lightning
        for _,e in ipairs(TheSim:FindEntities(center.x,0,center.z,b:GetPhysicsRadius(4)+1,nil,{"INLIMBO","burnt"})) do
            if e:GetCurrentPlatform()==b then
                anchor=anchor or e.components.anchor
                lightning=lightning or e:HasTag("lightningrod") or valid(e._lightningrod)
                if e.components.mast and e.components.mast:CalcSailForce()>0 then return nil,"furl sails first" end
            end
        end
        if not anchor then return nil,"missing anchor" end
        if (TheWorld.state.isspring or TheWorld.state.israining) and not lightning then return nil,"missing lightning protection" end
    end
    if not Gear.Blade(a) then return nil,"need melee weapon" end
    local exit
    for n=0,15 do
        local dir=Vector3(math.cos(n*math.pi/8),0,math.sin(n*math.pi/8))
        local q=b:GetPosition()+dir*(b:GetPhysicsRadius(4)-1)
        if q:Dist(p)>1 and Deck.safe(a,b,q) and Deck.clear(b,b:GetPosition(),dir) then exit={x=q.x,z=q.z} break end
    end
    if not exit then return nil,"no clear side of the boat" end
    return {key="malbatross",chain={"malbatross"},floor=.2,heal=160,armor=true,exit=exit,deck=b,site=site},threat or site
end
local function bind(f,v)
    f.v=v
    Live.Bind(f.c,v)
end
local function watch(f,v)
    f.bird=v
    bind(f,v)
    f.at=GetTime()
    Live.Hook(f.c,v,"healthdelta",function(_,d)
        if d and d.newpercent<d.oldpercent then
            if d.afflicter~=f.a then f.failed="outside damage" else f.hit=true f.at=GetTime() end
        end
    end)
    Live.Hook(f.c,v,"death",function(_,d)
        if d and d.afflicter==f.a and f.hit then
            f.dead=GetTime()
            -- A death over water can precede loot by 1.4 s. Keep the deck
            -- under observation until the bill can take over the binding.
            if not f.bill then bind(f,f.boat) end
        else
            f.failed="unconfirmed bird death"
        end
    end)
    Live.Hook(f.c,v,"loot_prefab_spawned",function(_,d)
        if d.loot and d.loot.prefab=="malbatross_beak" then f.bill=d.loot bind(f,f.bill) end
    end)
end
function M.Start(c,a,target,spec)
    local f={a=a,boat=spec.deck,site=spec.site,c=c,at=GetTime()}
    trips[c]=f
    bind(f,target)
    if target.prefab=="malbatross" then watch(f,target) end
end
function M.Update(c,a)
    local f=trips[c]
    if not f then return "sea encounter interrupted" end
    if not Deck.aboard(a,f.boat) then return "left the boat" end
    if f.failed then return f.failed end
    if f.dead then
        if f.bill and not valid(f.bill) then return "lost bill" end
        if f.bill and f.bill.components.inventoryitem:GetGrandOwner()==a and not Deck.leak(f.boat) then return "victory" end
        if GetTime()-f.dead>75 then return "bill not recovered" end
    elseif f.bird then
        if not valid(f.bird) or home(f.bird)~=f.site then return "bird relocated" end
        if GetTime()-f.at>75 then return "no firing opportunity" end
    else
        if not valid(f.site) or not a:IsNear(f.site,48) then return "lost shoal" end
        local p=f.site:GetPosition()
        for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,50,{"malbatross"})) do
            if home(v)==f.site and not v.components.health:IsDead() then watch(f,v) return end
        end
        -- Do not hand the next worker a live line or immediately open
        -- another 210-second attempt at the same shoal.
        if GetTime()-f.at>=210 then
            if not f.closing then
                f.closing=GetTime()
                retry[f.site]=GetTime()+TUNING.TOTAL_DAY_TIME
            end
            local rod=a.components.inventory:GetEquippedItem(EQUIPSLOTS.HANDS)
            local line=rod and rod.components.oceanfishingrod
            if not line or not line.target and not line.fisher then return "no arrival" end
            if GetTime()-f.closing>=20 then return "line still out" end
        end
    end
end
local function fish(h,f)
    local a,b,site=f.a,f.boat,f.site
    local rod=item(h,"oceanfishingrod")
    if not rod then f.failed="lost rod" return wait(f.failed) end
    local c=rod.components.oceanfishingrod
    local t=c.target
    if t then
        local id=require("wicker_combat_frostjaw").LineAction(a,c)
        if not id and t.components.oceanfishinghook and a:HasTag("fishing_idle") and not t:HasTag("projectile")
            and not a.sg:HasStateTag("reeling") and GetTime()-(f.reel or 0)>(f.closing and .5 or 5) then
            id=t:HasTag("oceanfishing_catchable") and ACTIONS.OCEAN_FISHING_STOP or ACTIONS.OCEAN_FISHING_REEL
        end
        if not id then return wait("watching the spinner") end
        f.reel=GetTime()
        local before=c.line_dist
        if h:point(t:GetPosition(),rod,id,function()
            return Live.Bound(site) and valid(t) and c.target==t and c.fisher==a
        end,function() return not c.target or before and c.line_dist and c.line_dist<before end,id.id) then return true end
        return wait("checking the hook")
    end
    if f.closing then return wait("checking the returned line") end
    local q,p=site:GetPosition(),b:GetPosition()
    if p:Dist(q)>14 then return Deck.row(h,f,q,12) end
    if Deck.lower(h,f) then return true end
    if not Cave.equip(h,rod) then return wait("equipping the rod") end
    local best,distance
    for child in pairs(site.components.childspawner.childrenoutside) do
        if valid(child) and child.prefab=="oceanfish_medium_2" and not child:IsInLimbo() then
            local pos=child:GetPosition()
            local d=pos:Dist(a:GetPosition())
            local score=math.abs(d-9)
            if pos:Dist(p)>b:GetPhysicsRadius(4)+.8 and (not distance or score<distance) then best,distance=pos,score end
        end
    end
    local aim=best or q
    if aim:Dist(p)<b:GetPhysicsRadius(4)+.5 then return wait("looking for open water") end
    f.reel=GetTime()
    if h:point(aim,rod,ACTIONS.OCEAN_FISHING_CAST,function()
        return Live.Bound(site) and not c.target and Deck.aboard(a,b)
    end,function() return c.fisher==a and c.target~=nil end,"SEA_CAST") then return true end
    return wait("waiting for a shoal fish")
end
function M.DodgeScore(p,q,dir,swoop)
    local delta=p-q
    if swoop then return math.abs(delta.x*dir.z-delta.z*dir.x) end
    return delta:Length()
end
local function dodge(h,f,v,swoop)
    local here,center,q=f.a:GetPosition(),f.boat:GetPosition(),v:GetPosition()
    local theta=-v.Transform:GetRotation()*DEGREES
    local dir=Vector3(math.cos(theta),0,math.sin(theta))
    local best,score=nil,M.DodgeScore(here,q,dir,swoop)+.35
    for n=0,15 do
        local p=center+Vector3(math.cos(n*math.pi/8),0,math.sin(n*math.pi/8))*(f.boat:GetPhysicsRadius(4)-.72)
        local value=M.DodgeScore(p,q,dir,swoop)-p:Dist(here)*.11
        if value>score and Deck.safe(f.a,f.boat,p) then best,score=p,value end
    end
    if best then return Deck.step(h,f,best,"DECK_DODGE") end
end
function M.Work(h,c)
    local f=trips[c]
    if not f or f.failed then return wait("checking the boat") end
    local a,b,v=f.a,f.boat,f.bird
    if not Deck.aboard(a,b) then return wait("checking footing") end
    -- RAISE_ANCHOR succeeds on the first frame. Walking or swapping
    -- weapons then cancels the continuous work and lowers it again.
    if a.sg.currentstate.name=="raiseanchor" then return wait("hauling up the anchor") end
    Cave.armor(h,EQUIPSLOTS.BODY)
    if TheWorld.state.isday then Cave.armor(h,EQUIPSLOTS.HEAD)
    else
        local helm=Cave.find(h,function(i) return Gear.DarkHelm(a,i) or Gear.ChaseLamp(a,i) end)
        if helm then Cave.equip(h,helm) end
    end
    local leak=Deck.leak(b)
    if leak then return Deck.patch(h,f,leak) end
    if f.dead then
        if valid(f.bill) and not f.bill.components.inventoryitem.owner then return Deck.pick(h,f,f.bill) end
        return wait("looking for the dropped bill")
    end
    local p=a:GetPosition()
    local target=v
    for _,e in ipairs(TheSim:FindEntities(p.x,0,p.z,8,{"_combat"},{"INLIMBO","FX"})) do
        if e.prefab=="killerbee" and e.components.combat.target==a and not e.components.health:IsDead() then target=e break end
    end
    if v then
        local st=v.sg.currentstate.name
        local swoop=st=="swoop_loop" or st=="swoop_pre" and v.sg:GetTimeInState()>=11*FRAMES
        if swoop or (st=="wavesplash" or st=="attack") and v.sg:GetTimeInState()<.95 and a:IsNear(v,6) then
            local ok=dodge(h,f,v,swoop)
            if ok then return true end
        end
    end
    if a.components.health:GetPercent()<.72 and Cave.eat(h,f,"dragonpie","SEA_HEAL") then return true end
    local dish=Duel.ClimateDish(h)
    if dish and h:inventoryAction(dish,ACTIONS.EAT,function() return Live.Bound(f.v) end,"DUEL_TEMP") then return true end
    if not target then return fish(h,f) end
    local combat=a.components.combat
    if not combat:CanTarget(target) or target.components.health:IsInvincible() then return wait("tracking the dive") end
    local blade=Gear.Blade(h.actor,h)
    if not blade then f.failed="spent weapon" return wait(f.failed) end
    local reach=combat.attackrange+(blade.components.weapon.attackrange or 0)+target:GetPhysicsRadius(0)
    if v and v.components.combat.target==a and not v.staredown and f.hit
        and a:IsNear(v,11) and Deck.lower(h,f) then return true end
    if not a:IsNear(target,reach-.1) then
        local q,center=target:GetPosition(),b:GetPosition()
        if q:Dist(center)>reach+b:GetPhysicsRadius(4)-1.5 then return Deck.row(h,f,q,3) end
        return Deck.step(h,f,center+(q-center):GetNormalized()*(b:GetPhysicsRadius(4)-.85),"DECK_AIM")
    end
    if combat:InCooldown() or not Cave.equip(h,blade) then return wait("readying a blade") end
    local act=BufferedAction(a,target,ACTIONS.ATTACK)
    -- Stay put. Native combat checks projectile range. A land approach
    -- to a bird over water would reject even a shot from the rail.
    act.options.do_not_locomote=true
    act.wickerEffect=false
    act.wickerCombat={target=target,weapon=blade,boss=target==v}
    act.validfn=function()
        return Live.Bound(f.v) and valid(target) and Deck.aboard(a,b) and a:IsNear(target,reach)
            and combat:GetWeapon()==blade and combat:CanTarget(target) and Gear.CanSpend(h,blade)
    end
    return Cave.submit(h,f,act,"DUEL_STRIKE")
end
return M
