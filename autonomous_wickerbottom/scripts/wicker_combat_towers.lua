-- key1. All four guards share aggro. Keep their identities even when
-- switching aim, and collect both copies of part 3 from their own drops.
local Live=require("wicker_commitment_live")
local Cave=require("wicker_combat_cave")
local Gear=require("wicker_combat_gear")
local Duel=require("wicker_combat_duel")
local T={}
local fights=setmetatable({},{__mode="k"})
local function valid(v) return v and v:IsValid() end
local function alive(v) return valid(v) and v.components.health and not v.components.health:IsDead() end
local function wait(why) return false,why,.1,"combat_cooldown" end
local function get(t,id) return t.components.entitytracker:GetEntity(id) end
local function owned(i,a) return valid(i) and i.components.inventoryitem:GetGrandOwner()==a end
local function item(h,id) return Cave.find(h,function(i) return i.prefab==id end) end
local function bind(f,v) f.v=v Live.Bind(f.c,v) end
local function progress(f) f.at=GetTime() end
function T.Plan(a,t,key)
    if not valid(t) or t.prefab~="vault_key_trial" or not TheWorld.Map:IsPointInVaultRoom(a.Transform:GetWorldPosition())
        or not a:IsNear(t,32) then return nil,"outside key room" end
    local empty=0
    for n=1,4 do
        local p=get(t,"activator"..n)
        if not p or not (get(t,"pillar"..n) or alive(get(t,"guard"..n))) then return nil,"incomplete trial" end
        if not p:GotSpark() then empty=empty+1 end
    end
    local inv=a.components.inventory
    if empty>0 and not inv:Has("security_pulse_cage_full",empty) then return nil,"missing captured pulses" end
    if not Gear.Blade(a) then return nil,"missing melee weapon" end
    if key and inv:Has("vault_key",1) then return nil,"key already carried" end
    return {key="towers",chain={"vault_pillar_guard"},floor=.24,heal=160,armor=true,towers=true,puzzle=key}
end
function T.Start(c,a,t,spec)
    local f={c=c,t=t,actor=a,guards={},dead={},drops={},n=0,key=spec.puzzle}
    fights[c]=f
    if f.key then
        Live.Hook(c,a,"picksomething",function(_,d)
            local plate=get(t,"keypedestal")
            if d and plate and plate.activator==d.object and d.loot and d.loot.prefab=="vault_key" then
                f.picked=d.loot
            end
        end)
    end
    bind(f,t)
    progress(f)
end
function T.DropIndex(n,name,last)
    if name=="vault_pillar_guard_piece_"..math.min(n,3) then return n end
    if last and name=="chesspiece_vault_pillar_guard_sketch" then return 5 end
end
local function track(f,v,n)
    if v.trial~=f.t or not alive(v) then f.failed="wrong trial" return end
    f.guards[n]=v
    progress(f)
    Live.Hook(f.c,v,"healthdelta",function(_,d)
        if d and d.newpercent<d.oldpercent then
            if d.afflicter~=f.actor then f.failed="outside damage" end
            progress(f)
        end
    end)
    Live.Hook(f.c,v,"death",function(_,d)
        if not d or d.afflicter~=f.actor then f.failed="outside kill" return end
        if not f.dead[n] then
            f.dead[n]=true
            f.n=f.n+1
            if f.n==4 then f.last=v end
            progress(f)
        end
    end)
    Live.Hook(f.c,v,"loot_prefab_spawned",function(_,d)
        local i=d.loot
        local name=i.GetSpecificSketchPrefab and i:GetSpecificSketchPrefab() or i.prefab
        local k=T.DropIndex(n,name,v==f.last)
        if k and f.dead[n] then f.drops[k]=i progress(f) end
    end)
end
function T.Update(c,a)
    local f=fights[c]
    if not f or not valid(f.t) or not TheWorld.Map:IsPointInVaultRoom(a.Transform:GetWorldPosition()) then return "lost trial" end
    if f.failed then return f.failed end
    -- A charged plate closes and removes its child. The same gap
    -- exists between a guard dying and the loot appearing.
    if not valid(f.v) or f.v.components.health and not alive(f.v) or f.v.components.inventoryitem and owned(f.v,a) then bind(f,f.t) end
    if GetTime()-f.at>60 then return "trial stalled" end
    for n=1,4 do
        local v=get(f.t,"guard"..n)
        if v and not f.guards[n] then track(f,v,n) end
        if f.guards[n] and not f.dead[n] and f.guards[n]~=v then return "lost guard" end
    end
    if f.n==4 then
        for k=1,5 do if not owned(f.drops[k],a) then return end end
        if not f.key or owned(f.picked,a) then return "victory" end
    end
end
local function move(h,f,pt)
    Cave.equip(h,item(h,"cane"))
    return Cave.walk(h,f,pt,"TOWER_MOVE")
end
-- Score short legs by clearance across the whole group. Bias tangential
-- steps away from the corners so the next retreat still has room.
local function kite(h,f,threats,target,close)
    local a=h.actor
    local p,q,o=a:GetPosition(),target:GetPosition(),f.t:GetPosition()
    local best,score
    for k=0,15 do
        local d=Vector3(math.cos(k*math.pi/8),0,math.sin(k*math.pi/8))
        local dest=p+d*4.2
        local radius=dest:Dist(o)
        if (radius<17 or radius<p:Dist(o)) and Duel.ClearLeg(a,p,dest) then
            local gap,pass=30,30
            for _,v in ipairs(threats) do
                local w=v:GetPosition()
                gap=math.min(gap,dest:Dist(w))
                pass=math.min(pass,(p+d*math.clamp((w-p):Dot(d),0,4.2)):Dist(w))
            end
            local s=math.min(9,gap)+2*math.min(6,pass)-.5*math.abs(dest:Dist(q)-7.8)
                -math.max(0,radius-14)*2+1.25*(d.x*(p.z-o.z)-d.z*(p.x-o.x))/12
            if close>8.1 then s=s-dest:Dist(q) end
            if not score or score<s then score,best=s,dest end
        end
    end
    if best then return move(h,f,best) end
    -- A slam may throw her against a corner outside the preferred ring.
    local inward=o-p
    local rad=inward:Length()
    if rad>1 then
        for _,k in ipairs({0,1,-1,2,-2,3,-3,4,-4}) do
            local x,z=math.cos(k*math.pi/8),math.sin(k*math.pi/8)
            local pt=p+Vector3(inward.x*x-inward.z*z,0,inward.z*x+inward.x*z)*(3/rad)
            if require("wicker_land_navigation").Leg(a,p,pt,true) then return move(h,f,pt) end
        end
    end
    return wait("no clear retreat")
end
local function strike(h,f,v)
    local a=h.actor
    local w=Gear.Blade(a,h)
    if not w then f.failed="spent weapon" return wait("withdraw") end
    local combat=a.components.combat
    if combat:InCooldown() or not combat:CanTarget(v) or not Cave.equip(h,w) then return wait("cooldown") end
    local act=BufferedAction(a,v,ACTIONS.ATTACK)
    act.wickerEffect=false
    act.wickerCombat={target=v,weapon=w,boss=true}
    act.validfn=function()
        return Live.Bound(v) and alive(v) and combat:GetWeapon()==w and Gear.CanSpend(h,w)
            and combat:CanTarget(v) and a:IsNear(v,4.5)
    end
    return Cave.submit(h,f,act,"DUEL_STRIKE")
end
local function use(h,f,v,kind,i,step)
    bind(f,v)
    local act=BufferedAction(h.actor,v,kind,i)
    act.validfn=function() return Live.Bound(v) and valid(v) and (not i or owned(i,h.actor) and Gear.CanSpend(h,i)) end
    return Cave.submit(h,f,act,step)
end
-- Pull a single lever and get behind the curled crawler. Recompute the
-- line after every native push, including when the crawler rolls away.
local function puzzle(h,f)
    local t,a=f.t,h.actor
    local ball,lever,goal,dist
    local filled=0
    for n=1,4 do
        local v=get(t,"crawler"..n)
        if v and not v.socket then ball=v end
        local l=get(t,"activator"..n).activator
        if l and l.prefab=="vault_crawler_lever" and not l:HasTag("NOCLICK") then lever=l end
        if get(t,"socket"..n):IsSocketed() then filled=filled+1 end
    end
    if f.filled~=filled then progress(f) f.filled=filled end
    if filled==4 then
        local p=get(t,"keypedestal").activator
        if p and p.prefab=="vault_key_pedestal" and not p:HasTag("NOCLICK") and p.components.pickable:CanBePicked() then
            return use(h,f,p,ACTIONS.PICK,nil,"TOWER_KEY")
        end
    elseif ball then
        bind(f,ball)
        if not ball.components.pushable then
            if ball.sg and not ball.sg:HasAnyStateTag("hiding","hide_pre","noattack","temp_invincible")
                and ball.components.health.currenthealth>1 then return strike(h,f,ball) end
            return wait("rolling")
        end
        local b=ball:GetPosition()
        for n=1,4 do
            local s=get(t,"socket"..n)
            local d=b:Dist(s:GetPosition())
            if not s:IsSocketed() and (not dist or d<dist) then goal,dist=s:GetPosition(),d end
        end
        if not goal or dist<.1 then return wait("socket") end
        local u=(goal-b)/dist
        local p=a:GetPosition()
        local back=b-u*1.8
        if p:Dist(back)>.32 then
            if (p-b):Dot(u)>0 then
                local side=Vector3(-u.z,0,u.x)
                back=b+side*((p-b):Dot(side)>0 and 2 or -2)-u*.25
            end
            return Cave.walk(h,f,back,"TOWER_ALIGN")
        end
        return use(h,f,ball,ACTIONS.START_PUSHING,nil,"TOWER_PUSH")
    elseif lever and GetTime()>(f.pulling or 0) then
        f.pulling=GetTime()+5
        return use(h,f,lever,ACTIONS.ACTIVATE,nil,"TOWER_LEVER")
    end
    return wait("pedestal")
end
function T.Work(h,c)
    local f,a=fights[c],h.actor
    if not f or f.failed or a.sg:HasStateTag("busy") then return wait("trial") end
    if not Cave.armor(h,EQUIPSLOTS.HEAD) then f.failed="lost helmet" return wait("withdraw") end
    -- Finish retreat from a lit stack before eating or engaging an add.
    for _,e in ipairs(TheSim:FindEntities(a:GetPosition().x,0,a:GetPosition().z,9,{"_combat"},{"INLIMBO"})) do
        if e.prefab=="hound" and alive(e) and e.components.combat.target==a then
            bind(f,e)
            return strike(h,f,e)
        end
    end
    local glow=a.wormlight
    local spell=valid(glow) and glow.components.spell
    if not (spell and spell.active and spell.duration-spell.lifetime>8) and Cave.eat(h,f,"wormlight") then return true end
    if a.components.health:GetPercent()<.95 and not a:HasDebuff("healthregenbuff") and Cave.eat(h,f,"jellybean") then return true end
    if a.components.health:GetPercent()<.76 and Cave.eat(h,f,"dragonpie","TOWER_HEAL") then return true end
    local thermal=Duel.ClimateDish(h)
    if thermal and h:inventoryAction(thermal,ACTIONS.EAT,function() return Live.Bound(f.v) end,"DUEL_TEMP") then return true end
    if f.n==4 then
        for k=1,5 do
            local i=f.drops[k]
            if not owned(i,a) then
                if valid(i) and not i.components.inventoryitem:GetGrandOwner() then
                    return use(h,f,i,ACTIONS.PICKUP,nil,"TOWER_COLLECT")
                end
                return wait("guard drops")
            end
        end
        if f.key then return puzzle(h,f) end
        return wait("all parts")
    end
    local targets,nearest,close,best,score={},nil,100
    local danger=false
    for n=1,4 do
        local p=get(f.t,"activator"..n)
        if not p:GotSpark() then
            local i=item(h,"security_pulse_cage_full")
            if not i then f.failed="missing pulse" return wait("withdraw") end
            if p.activator and p.activator:IsEmpty() then return use(h,f,p.activator,ACTIONS.USEITEMON,i,"TOWER_CHARGE") end
            return wait("plate opening")
        end
        local v=f.guards[n]
        if alive(v) then
            targets[#targets+1]=v
            if v.sg and a:IsNear(v,7.4) and (v.sg.currentstate.name=="attack3" or
                v.sg.currentstate.name=="spin_loop") then danger=true end
            local d=a:GetPosition():Dist(v:GetPosition())
            if d<close then nearest,close=v,d end
            if d<=4.5 and not v.components.health:IsInvincible() and a.components.combat:CanTarget(v) then
                local s=v.components.health:GetPercent()+d*.01
                if not score or s<score then best,score=v,s end
            end
        end
    end
    bind(f,best or nearest or f.t)
    if not nearest then return wait("awakening") end
    if danger or close>8.1 then return kite(h,f,targets,nearest,close) end
    if best then return strike(h,f,best) end
    if close>4.5 and Duel.ClearLeg(a,a:GetPosition(),nearest:GetPosition()) then return move(h,f,nearest:GetPosition()) end
    return wait("guard entry")
end
return T
