-- Live side of the boss commitment window (robot/commitment). Engage is the
-- one way a scripted boss fight opens; Update runs each brain step before
-- arbitration and ends the window on victory, the script's withdrawal,
-- her death, a forced move or a lost boss. Ending it hands the candidates
-- back to the Guide queue in arrival order (Orders.ReleaseCommitment).
local Commitment=require("robot/commitment")
local Live=require("wicker_commitment_live")
local Runtime={SEARCH=30,FINALE=240}

local function survivor() return TheWorld and TheWorld.components and TheWorld.components.wicker_survivor end

-- The script a profiled boss carries for a committed fight (E03 fills them).
function Runtime.Spec(boss)
    local p=boss and require("wicker_combat_profiles").Get(boss)
    return p and p.commit or nil
end

Runtime.Boss,Runtime.Bound,Runtime.Floor=Live.Boss,Live.Bound,Live.Floor

function Runtime.Release(s,reason)
    return require("wicker_player_orders").ReleaseCommitment(s,reason)
end

local function wake(actor)
    if actor and actor.brain and actor.brain.WakeForDecision then actor.brain:WakeForDecision() end
end

local died
local function watchHer(s,c)
    if s.actor then Live.Hook(c,s.actor,"death",function() Runtime.Release(s,"death") end) end
end

local function bind(s,c,boss)
    Live.Unhook(c)
    Live.Bind(c,boss)
    c.boss,c.reobserve,c.reobserveSince,c.awaiting=boss.prefab,nil,nil,nil
    local p=boss:GetPosition()
    c.x,c.z,c.seen=p.x,p.z,GetTime()
    if c.key=="minotaur" then require("wicker_combat_guardian").Watch(c,s.actor,boss) end
    Live.Hook(c,boss,"death",function() died(s,c,boss) end)
    if boss.prefab=="alterguardian_phase1_lunarrift" then
        Live.Hook(c,boss,"newstate",function(_,data)
            if s.commitment==c and data and data.statename=="captured" then
                require("wicker_combat_revenant").Captured(c,boss,s.actor)
                wake(s.actor)
            end
        end)
    end
    watchHer(s,c)
    print(string.format("[Wickerbot] COMMIT bind %s stage=%d/%d",boss.prefab,c.stage,#c.chain))
end

function died(s,c,boss)
    if s.commitment~=c or Live.Get(c)~=boss or c.finale then return end
    if c.key=="minotaur" then
        require("wicker_combat_guardian").Died(c,boss)
        wake(s.actor)
        return
    end
    -- A Fuelweaver that lost its gate kills itself (prefabs/stalker
    -- OnLostAtrium): no victory.
    if boss.atriumdecay or boss.IsAtriumDecay and boss:IsAtriumDecay() then
        Live.Unbind(c)
        return Runtime.Release(s,"boss decayed")
    end
    if c.key=="twins" then
        local other,why=require("wicker_combat_twins").Other(c,boss)
        if why then return Runtime.Release(s,why) end
        if other then
            c.chain[2],c.stage=other.prefab,2
            bind(s,c,other)
            wake(s.actor)
            return
        end
    end
    if c.key=="ancient_fuelweaver" and require("wicker_combat_fuelweaver").Died(c,boss) then
        wake(s.actor)
        return
    end
    if c.moonRoute and Commitment.Final(c) and boss.prefab=="alterguardian_phase3" then
        require("wicker_combat_champion").Died(c,s.actor,boss)
        wake(s.actor)
        return
    end
    local script=Runtime.Spec(boss)
    if Commitment.Final(c) and script and script.finale and boss:IsValid() then
        -- Dead, but the fight ends only when the boss itself is gone.
        c.finale=GetTime()
        Live.Hook(c,boss,"newstate",function(_,data)
            if data and data.statename=="death_final" then c.finishedEye=true end
        end)
        Live.Hook(c,boss,"onremove",function()
            if s.commitment==c then Runtime.Release(s,c.finishedEye and "victory" or "finale unfinished") end
        end)
        print(string.format("[Wickerbot] COMMIT finale %s %s",boss.prefab,tostring(script.finale)))
        return
    end
    Live.Unbind(c)
    if Commitment.Final(c) then return Runtime.Release(s,"victory") end
    -- An earlier stage died: its successor appears where it fell.
    c.awaiting=GetTime()
    watchHer(s,c)
end

local function alive(v)
    return v:IsValid() and not (v.components.health and v.components.health:IsDead())
end

-- The current stage or a later one, near where the fight was last seen.
local function find(c,radius)
    if not c.x then return end
    local wanted={}
    for i=c.stage,#c.chain do wanted[c.chain[i]]=i end
    local best,stage
    for _,v in ipairs(TheSim:FindEntities(c.x,0,c.z,radius,{"_combat"})) do
        local i=wanted[v.prefab]
        if i and alive(v) and (not stage or i>stage) then best,stage=v,i end
    end
    return best,stage
end

local function healing(actor)
    local inv=actor.components.inventory
    local total=0
    for _,v in ipairs(inv and inv:FindItems(function(item)
        local e=item.components.edible
        return e~=nil and (e.healthvalue or 0)>0
    end) or {}) do
        local n=v.components.stackable and v.components.stackable:StackSize() or 1
        total=total+v.components.edible.healthvalue*n
    end
    return total
end

local function has(actor,test)
    local inv=actor.components.inventory
    if not inv then return false end
    for _,slot in pairs(EQUIPSLOTS) do
        local v=inv:GetEquippedItem(slot)
        if v and test(v) then return true end
    end
    return #inv:FindItems(test)>0
end

-- A gate can leave just one side lane, with the far end turning back
-- parallel to her initial approach. Even a long second leg is unsafe
-- if it clips the swing on the way past. Test the nearest point.
function Runtime.AtriumExit(actor,here,bossPoint,angle,clear)
    for _,length in ipairs({6,9,7.5}) do
        for _,turn in ipairs({math.pi/2,-math.pi/2,1.4,-1.4,1,-1,.5,-.5,0}) do
            local dir=angle+turn
            local mid=here+Vector3(math.cos(dir),0,math.sin(dir))*length
            if clear(actor,here,mid) then
                local fromBoss=mid-bossPoint
                local heading=math.atan2(fromBoss.z,fromBoss.x)
                for _,bend in ipairs({0,.4,-.4,.8,-.8,1.2,-1.2,1.5,-1.5,1.75,-1.75,2,-2,2.2,-2.2}) do
                    local unit=Vector3(math.cos(heading+bend),0,math.sin(heading+bend))
                    for _,distance in ipairs({9,12,15}) do
                        local point=mid+unit*distance
                        local closest=mid+unit*math.max(0,math.min(distance,-fromBoss:Dot(unit)))
                        if point:DistSq(here)>=144 and point:DistSq(bossPoint)>=144
                            and closest:DistSq(bossPoint)>=5.5^2 and clear(actor,mid,point) then
                            return point,mid
                        end
                    end
                end
            end
        end
    end
end

-- Read the five pre-fight facts from vanilla components.
function Runtime.Facts(actor,spec,boss)
    local LightGear=require("wicker_light_gear")
    local Gear=require("wicker_combat_gear")
    local here=actor:GetPosition()
    local via
    local exit=spec.exit and Vector3(spec.exit.x,0,spec.exit.z)
    local duel=require("wicker_combat_duel")
    if spec.deck and exit then
        if not require("wicker_combat_deck").safe(actor,spec.deck,exit) then exit=nil end
    elseif exit then
        if not duel.ClearLeg(actor,here,exit) then exit=nil end
    elseif spec.fossilSite then
        -- Combat starts at the completed mound. The approach to the socket
        -- can be on the opposite side of a pillar from the actual fight.
        local origin=spec.fossilSite
        local delta=origin-boss:GetPosition()
        local angle=math.atan2(delta.z,delta.x)
        for i=0,15 do
            local dir=angle+math.floor((i+1)/2)*(i%2==0 and 1 or -1)*math.pi/8
            local point=origin+Vector3(math.cos(dir),0,math.sin(dir))*12.1
            if point:DistSq(boss:GetPosition())>=144 and duel.ClearLeg(actor,origin,point) then
                exit=point
                break
            end
        end
        if not exit then
            exit,via=Runtime.AtriumExit(actor,origin,origin,angle,duel.ClearLeg)
        end
    elseif boss then
        -- A pillar or abyss can block the radial escape at the gate.
        -- Keep the full 12-unit leg and never turn towards the attacker.
        local delta=here-boss:GetPosition()
        local angle=delta:LengthSq()<.01 and 0 or math.atan2(delta.z,delta.x)
        for _,turn in ipairs({0,.35,-.35,.7,-.7,1.05,-1.05,1.4,-1.4,math.pi/2,-math.pi/2}) do
            local point=here+Vector3(math.cos(angle+turn),0,math.sin(angle+turn))*12
            if duel.ClearLeg(actor,here,point) then exit=point break end
        end
        if not exit and boss.prefab=="batbosscave" and boss.components.childspawner.childreninside==1 then
            exit=require("wicker_combat_bat").DenExit(actor,here,boss:GetPosition(),angle,duel.ClearLeg)
        end
        -- In the Atrium the only way out can be around a corner. Check
        -- both legs. The bend goes sideways or away, the second leg
        -- must never cut back through the boss's reach.
        if not exit and (boss.prefab=="batbosscave" or boss.prefab=="bat_boss" or boss.prefab=="bat_boss_shadow" or boss.prefab=="rocky_boss" or boss.prefab=="rocky_boss_shadow" or boss.prefab=="minotaur" or boss.prefab=="junk_pile_big" or boss.prefab=="toadstool_cap" or boss.prefab=="daywalker" or boss.prefab=="stalker_atrium" or boss.prefab=="atrium_gate" or boss.prefab=="shrouden" or boss.prefab=="charlie_boss") then
            exit,via=Runtime.AtriumExit(actor,here,boss:GetPosition(),angle,duel.ClearLeg)
            if not exit and TheWorld._wickerDuelTrace then
                local rays={}
                for i=0,15 do
                    local dir=angle+i*math.pi/8
                    local offset=Vector3(math.cos(dir),0,math.sin(dir))
                    local reach=0
                    for _,step in ipairs({1,2,3,4,6,9,12}) do
                        if not duel.ClearLeg(actor,here,here+offset*step) then break end
                        reach=step
                    end
                    rays[#rays+1]=reach
                end
                print("[Wickerbot] COMMIT route blocked",here.x,here.z,angle,table.concat(rays,","))
            end
        end
    end
    return {
        heal=healing(actor),
        health=actor.components.health and actor.components.health:GetPercent() or nil,
        weapon=has(actor,function(v) return Gear.BossWeapon(actor,v,boss,boss and boss.prefab=='terrarium') end)
            and (not boss or boss.prefab~="charlie_boss" or has(actor,function(v) return Gear.QueenRanged(actor,v) end)),
        armor=has(actor,function(v)
            local armor,eq=v.components.armor,v.components.equippable
            return armor and eq and not eq:IsRestricted(actor)
                and (armor.indestructible or (armor.condition or 0)>0)
        end),
        phase=TheWorld.state.phase,
        lit=actor:IsInLight() or has(actor,function(v) return LightGear.Is(v) and LightGear.Working(v) end),
        cave=TheWorld:HasTag("cave"),
        darkHelm=has(actor,function(v) return Gear.DarkHelm(actor,v) end),
        exit=exit~=nil,
        exitPoint=exit,exitVia=via,
    }
end

-- Open the window for a live boss. Returns false and every unmet item when
-- the fight may not start.
function Runtime.Engage(actor,boss,spec)
    local s=survivor()
    if not s then return false,{"no survivor"} end
    if s.commitment then return false,{"already committed"} end
    if not (boss and alive(boss)) then return false,{"no boss"} end
    local script=spec or Runtime.Spec(boss)
    if not script then return false,{"no script"} end
    local plan={boss=boss.prefab,chain=script.chain,floor=script.floor,heal=script.heal,armor=script.armor,
        phases=script.phases,order=script.order,key=script.key,exit=script.exit}
    plan.deck=script.deck
    plan.fossilSite=script.atrium and script.atrium.pt
    -- Only the marked box's actual attacker may take over its hunt.
    if s.playerOrder and (script.key=="twins" or script.key=="eyeofterror") then
        local box=require("wicker_command_terrarium")
        if box.Matches(s.playerOrder,boss) then plan.order=s.playerOrder.id end
    end
    local facts=Runtime.Facts(actor,plan,boss)
    if script.war and not facts.lit and require("wicker_combat_wag").HasLight(actor) then
        facts.lit=true
    end
    plan.deck,plan.fossilSite=nil,nil
    if script.key=="toadstool" or script.key=="toadstool_dark" then
        facts.heal=facts.heal+require("wicker_combat_toad").Regen(actor)
    end
    local ok,failed=Commitment.Check(s,plan,facts)
    if script.key=="klaus" then
        local why=require("wicker_combat_klaus").Check(actor,boss)
        if why then failed[#failed+1]=why ok=false end
    end
    local board
    if script.key=="chess" then
        local Chess=require("wicker_combat_chess")
        local why
        if script.pieces then
            board,why=Chess.Layout(actor,script.pieces)
            if not has(actor,function(i) return i.prefab=="hammer" and i.components.finiteuses:GetUses()>0 end) then
                failed[#failed+1]="hammer"
                ok=false
            end
            local stocked,missing=Chess.Supplies(actor,boss,actor.components.inventory:FindItems(function() return true end))
            if not stocked then
                failed[#failed+1]=missing
                ok=false
            end
        else
            board,why=Chess.Observe(boss:GetPosition(),boss)
        end
        if not board then failed[#failed+1]=why ok=false end
        plan.boss="shadow_knight"
    end
    local manager
    if script.key=="twins" then
        manager=require("wicker_combat_twins").Find(boss)
        if not manager then failed[#failed+1]="missing twin manager" ok=false end
    end
    if (boss.prefab=="eyeofterror" or manager or board or script.key=="klaus" and facts.phase~="day" or boss.prefab=="minotaur" and TheWorld:HasTag("cave")) and not facts.darkHelm and not require("wicker_dark").Moonlit(actor)
        and not (manager and require("wicker_combat_gear").GlowAmulet(actor.components.inventory:GetEquippedItem(EQUIPSLOTS.BODY)))
        and not has(actor,function(i) return require("wicker_combat_gear").ChaseLamp(actor,i) end) then
        failed[#failed+1]="hands-free light"
        ok=false
    end
    if script.capture and not has(actor,function(i) return i.prefab=="gestalt_cage" end) then
        failed[#failed+1]="empty gestalt cage"
        ok=false
    end
    if not ok then
        print("[Wickerbot] COMMIT refused "..boss.prefab.." "..table.concat(failed,", "))
        return false,failed
    end
    plan.exit=facts.exitPoint and {x=facts.exitPoint.x,z=facts.exitPoint.z} or plan.exit
    local c=Commitment.Begin(s,plan,boss:GetPosition(),GetTime())
    if facts.exitVia then c.exitVia={x=facts.exitVia.x,z=facts.exitVia.z} end
    if TheWorld._wickerDuelTrace and plan.exit then
        print("[Wickerbot] COMMIT route",boss.prefab,c.exitVia and "bend" or "direct",plan.exit.x,plan.exit.z)
    end
    if script.atrium then
        require("wicker_combat_fuelweaver").Start(c,script.atrium)
        watchHer(s,c)
        wake(actor)
        return true,c
    end
    if script.moon then
        require("wicker_combat_champion").Start(c,actor,boss)
        watchHer(s,c)
        wake(actor)
        return true,c
    end
    if script.deck then
        local sea=script.key=="crabking" and require("wicker_combat_crabking") or require("wicker_combat_malbatross")
        sea.Start(c,actor,boss,script)
        watchHer(s,c)
        wake(actor)
        return true,c
    end
    if script.ice then
        require("wicker_combat_frostjaw").Start(c,actor,boss,script)
        watchHer(s,c)
        wake(actor)
        return true,c
    end
    if script.revenantSite then
        require("wicker_combat_revenant").Start(c,actor,script.revenantSite)
        watchHer(s,c)
        wake(actor)
        return true,c
    end
    if script.war then
        require("wicker_combat_wag").Start(c,actor,script.war)
        watchHer(s,c)
        wake(actor)
        return true,c
    end
    if script.towers then
        require("wicker_combat_towers").Start(c,actor,boss,script)
        watchHer(s,c)
        wake(actor)
        return true,c
    end
    if script.bat then
        require("wicker_combat_bat").Start(c,actor,boss,script)
        watchHer(s,c)
        wake(actor)
        return true,c
    end
    if script.rock then
        require("wicker_combat_rock").Start(c,actor,boss,script.npc,script.ritual)
        watchHer(s,c)
        wake(actor)
        return true,c
    end
    if script.worm then
        require("wicker_combat_worm").Start(c,actor,boss,script.npc)
        watchHer(s,c)
        wake(actor)
        return true,c
    end
    if script.fossil then
        require("wicker_combat_stalker").Start(c,script.fossil)
        watchHer(s,c)
        wake(actor)
        return true,c
    end
    if script.key=="toadstool" or script.key=="toadstool_dark" then
        require("wicker_combat_toad").Start(c,actor,boss,script.powder,script.capChest)
        watchHer(s,c)
        wake(actor)
        return true,c
    end
    if script.key=="daywalker2" then
        require("wicker_combat_scrappy").Start(c,actor,boss)
        watchHer(s,c)
        wake(actor)
        return true,c
    end
    if script.key=="daywalker" then
        require("wicker_combat_daywalker").Start(c,actor,boss)
        watchHer(s,c)
        wake(actor)
        return true,c
    end
    if script.key=="beequeen" then
        require("wicker_combat_beequeen").Start(c,actor,boss)
        watchHer(s,c)
        wake(actor)
        return true,c
    end
    if script.key=="dragonfly" then
        require("wicker_combat_dragonfly").Start(c,actor,boss)
        watchHer(s,c)
        wake(actor)
        return true,c
    end
    if script.key=="klaus" then
        require("wicker_combat_klaus").Start(c,actor,boss)
        watchHer(s,c)
        wake(actor)
        return true,c
    end
    if board then
        require("wicker_combat_chess").Start(c,board,actor)
        watchHer(s,c)
        wake(actor)
        return true,c
    end
    if plan.order and (script.key=="twins" or script.key=="eyeofterror") then
        require("wicker_command_terrarium").Engaged(s.playerOrder)
    end
    if manager then
        boss=require("wicker_combat_twins").Start(c,manager,actor)
        c.chain,c.stage={boss.prefab},1
    end
    if boss.prefab=="eyeofterror" then
        boss._wickerDuelOrigin=actor:GetPosition()
        actor._wickerChaseSide=nil
    end
    bind(s,c,boss)
    wake(actor)
    return true,c
end

function Runtime.OpenMoonDevice(actor,site)
    local spec,target=require("wicker_combat_champion").Plan(actor,site)
    if not spec then return false,{target} end
    return Runtime.Engage(actor,target,spec)
end

function Runtime.OpenCrabKing(actor,king)
    local spec,target=require("wicker_combat_crabking").Plan(actor,king)
    if not spec then return false,{target} end
    return Runtime.Engage(actor,target,spec)
end

function Runtime.OpenMalbatross(actor,threat)
    local spec,target=require("wicker_combat_malbatross").Plan(actor,threat)
    if not spec then return false,{target} end
    return Runtime.Engage(actor,target,spec)
end

function Runtime.OpenFrostjaw(actor,trade,threat)
    local spec,target=require("wicker_combat_frostjaw").Plan(actor,trade,threat)
    if not spec then return false,{target} end
    return Runtime.Engage(actor,target,spec)
end

function Runtime.OpenWag(actor)
    local m=TheWorld.components.wagpunk_arena_manager
    local spec,why=require("wicker_combat_wag").Plan(actor,m)
    if not spec then return false,{why} end
    return Runtime.Engage(actor,m.wagboss,spec)
end

function Runtime.OpenTowers(actor,t,key)
    local spec,why=require("wicker_combat_towers").Plan(actor,t,key)
    if not spec then return false,{why} end
    return Runtime.Engage(actor,t,spec)
end

function Runtime.OpenBat(actor,v,dark)
    local spec,why=require("wicker_combat_bat").Plan(actor,v,dark)
    if not spec then return false,{why} end
    return Runtime.Engage(actor,v,spec)
end

function Runtime.OpenRock(actor,v,dark)
    local spec,why=require("wicker_combat_rock").Plan(actor,v,dark)
    if not spec then return false,{why} end
    return Runtime.Engage(actor,v,spec)
end

function Runtime.OpenCap(actor,cap,dark,powder,capChest)
    local why=require("wicker_combat_toad").Check(actor,cap,dark,powder)
    if why then return false,{why} end
    if capChest and not require("wicker_combat_toad_cache").Valid(capChest,cap) then
        return false,{"invalid cap supply chest"}
    end
    local key=dark and "toadstool_dark" or "toadstool"
    return Runtime.Engage(actor,cap,{powder=powder,capChest=capChest,key=key,chain={key},floor=.24,armor=true,heal=320})
end

function Runtime.OpenHeap(actor,pile)
    local why=require("wicker_combat_scrappy").Check(actor,pile)
    if why then return false,{why} end
    return Runtime.Engage(actor,pile,{key="daywalker2",chain={"daywalker2"},floor=.24,armor=true,heal=320})
end

function Runtime.OpenPrison(actor,v)
    local why=require("wicker_combat_daywalker").Check(actor,v)
    if why then return false,{why} end
    return Runtime.Engage(actor,v,{key="daywalker",chain={"daywalker"},floor=.24,armor=true,heal=320})
end

-- Hammer only an explicitly assigned hive, never a passing encounter.
function Runtime.OpenHive(actor,hive)
    local why=require("wicker_combat_beequeen").Check(actor,hive)
    if why then return false,{why} end
    return Runtime.Engage(actor,hive,{key="beequeen",chain={"beequeen"},floor=.24,armor=true,heal=400})
end

-- Passing through the desert alone does not spend a flute.
function Runtime.OpenDragonfly(actor,v)
    if not v or not v:IsValid() or v.prefab~="dragonfly" then return false,{"missing dragonfly"} end
    local why=require("wicker_combat_dragonfly").Check(actor,v)
    if why then return false,{why} end
    return Runtime.Engage(actor,v,{key="dragonfly",chain={"dragonfly"},floor=.24,armor=true,heal=400})
end

function Runtime.OpenAtrium(actor,gate)
    local spec,v=require("wicker_combat_fuelweaver").Plan(actor,gate)
    if not spec then return false,{v} end
    return Runtime.Engage(actor,v,spec)
end

-- Only an assigned, non-Atrium expedition can spend the ordinary heart.
-- Reassigning an existing mound resumes the observed build stage.
function Runtime.OpenFossil(actor,mound)
    local plan,why=require("wicker_combat_stalker").Plan(actor,mound)
    if not plan then return false,{why} end
    return Runtime.Engage(actor,mound or plan.fossil.heart,plan)
end

-- The route must assign the locked sack. Proximity never spends an antler.
function Runtime.OpenStash(actor,sack)
    if not (sack and sack.prefab=="klaus_sack") then return false,{"missing loot stash"} end
    return Runtime.Engage(actor,sack,Runtime.Spec({prefab="klaus"}))
end

-- Only a caller with an assigned trio may open a dormant board.
function Runtime.OpenChess(actor,pieces)
    local board,why=require("wicker_combat_chess").Layout(actor,pieces)
    if not board then return false,{why} end
    local script={pieces=board.pieces}
    for k,v in pairs(Runtime.Spec({prefab="shadow_knight"})) do script[k]=v end
    return Runtime.Engage(actor,board.pieces[1],script)
end

-- A scripted boss that has turned on her opens the window when the
-- pre-fight check passes. A refusal is not retried for a few seconds.
local refusedUntil=setmetatable({},{__mode="k"})
function Runtime.Offer(actor,threat)
    local s=survivor()
    if not s or s.commitment or not threat or not threat.IsValid or not threat:IsValid() then return end
    if threat.prefab=="eyeofterror_mini" then
        threat=require("wicker_combat_twins").Pursuer(actor) or threat
    end
    local combat=threat.components and threat.components.combat
    if not (combat and combat.target==actor) then return end
    if (refusedUntil[threat] or 0)>GetTime() then return end
    local spec
    if threat.prefab=="crabking" and #threat.socketed==9 then
        local ok=Runtime.OpenCrabKing(actor,threat)
        if not ok then refusedUntil[threat]=GetTime()+5 end
        return ok
    end
    if threat.prefab=="malbatross" then
        local ok=Runtime.OpenMalbatross(actor,threat)
        if not ok then refusedUntil[threat]=GetTime()+5 end
        return ok
    end
    if threat.prefab=="sharkboi" then
        local ok=Runtime.OpenFrostjaw(actor,false,threat)
        if not ok then refusedUntil[threat]=GetTime()+5 end
        return ok
    end
    if threat.prefab=="wagboss_robot" then
        local ok=Runtime.OpenWag(actor)
        if not ok then refusedUntil[threat]=GetTime()+5 end
        return ok
    end
    if threat.prefab=="vault_pillar_guard" and threat.trial then
        local ok=Runtime.OpenTowers(actor,threat.trial)
        if not ok then refusedUntil[threat]=GetTime()+5 end
        return ok
    end
    if threat.prefab=="bat_boss" or threat.prefab=="bat_boss_shadow" then
        spec=require("wicker_combat_bat").Plan(actor,threat,threat.prefab=="bat_boss_shadow")
        if not spec then refusedUntil[threat]=GetTime()+5 return end
    elseif threat.prefab=="rocky_boss" or threat.prefab=="rocky_boss_shadow" then
        spec=require("wicker_combat_rock").Defense(actor,threat)
        if not spec then refusedUntil[threat]=GetTime()+5 return end
    elseif not Runtime.Spec(threat) then return end
    local ok=Runtime.Engage(actor,threat,spec)
    if not ok then refusedUntil[threat]=GetTime()+5 end
    return ok
end

-- The virtual room has no escape back to camp. During the entrance
-- animation the boss is still untargetable, but the player has already
-- crossed the threshold. Run the normal checks before a raid retreat
-- walks into a corner. Never infer this from a surface encounter.
local prepared=setmetatable({},{__mode="k"})
local function prepareArena(actor)
    local map=TheWorld.Map
    if not (map and map.IsPointInCharlieBossArena and actor.Transform
        and map:IsPointInCharlieBossArena(actor.Transform:GetWorldPosition())) then return end
    local p=actor:GetPosition()
    for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,30,{"_combat"})) do
        if (v.prefab=="shrouden" or v.prefab=="charlie_boss") and v:IsInArena()
            and v.sg:HasStateTag("spawning") and Runtime.Spec(v)
            and not prepared[v] and (refusedUntil[v] or 0)<=GetTime() then
            local ok=Runtime.Engage(actor,v)
            if ok then prepared[v]=true else refusedUntil[v]=GetTime()+1 end
            return
        end
    end
end

-- Each brain step, before arbitration.
function Runtime.Update(actor)
    local s=survivor()
    local c=s and s.commitment
    if not c then
        if s and not s.moveOrder and not actor.components.health:IsDead() then
            local order=s.playerOrder
            if order and order.switched then
                local source=require("wicker_player_orders").ObserveTerrarium(s)
                if source then
                    local target=require("wicker_command_terrarium").Attacker(actor,source)
                    if target and Runtime.Offer(actor,target) then return end
                end
            end
            local stage=s.missionStage
            local arena=TheWorld.components.wagpunk_arena_manager
            if arena and arena.workstation and require("wicker_combat_wag").Arrived(actor,arena) then
                stage=require("wicker_mission").Update(true)
            end
            if stage and stage.status=="active" and (stage.node=="shadow_S031" or stage.node=="shadow_S035"
                or stage.node=="shadow_S036" or stage.node=="shadow_S037" or stage.node=="shadow_S038")
                and (refusedUntil[actor] or 0)<=GetTime() then
                if Runtime.OpenAtrium(actor) then return end
                refusedUntil[actor]=GetTime()+5
            end
            -- C072 may already be satisfied by the orb in her pack,
            -- leaving C073 active while the device still needs that orb.
            if stage and stage.status=="active" and (stage.node=="celestial_C071" or stage.node=="celestial_C073")
                and (refusedUntil[actor] or 0)<=GetTime() then
                if Runtime.OpenMoonDevice(actor) then return end
                refusedUntil[actor]=GetTime()+5
            end
            if stage and stage.status=="active" and stage.node=="celestial_C058"
                and actor:GetCurrentPlatform() and (refusedUntil[actor] or 0)<=GetTime() then
                if Runtime.OpenCrabKing(actor) then return end
                refusedUntil[actor]=GetTime()+10
            end
            if stage and stage.status=="active" and stage.node=="side_custom_bc32889bd51659f486cb30d84ffb5d80"
                and actor:GetCurrentPlatform() and (refusedUntil[actor] or 0)<=GetTime() then
                if Runtime.OpenMalbatross(actor) then return end
                refusedUntil[actor]=GetTime()+10
            end
            -- Optional Guide task "Trade for a Bootleg". Proximity to an
            -- unmarked pond alone never authorizes a new boss fight.
            if stage and stage.status=="active" and stage.node=="side_custom_82e02a1693615b31be9de89ef90a58ce" then
                local m=TheWorld.components.sharkboimanager
                local hole=m and m.arena and m.arena.fishinghole
                if hole and actor:IsNear(hole,12) and (refusedUntil[hole] or 0)<=GetTime() then
                    if Runtime.OpenFrostjaw(actor,true) then return end
                    refusedUntil[hole]=GetTime()+5
                end
            end
            if stage and stage.status=="active" and stage.node=="celestial_C098" and arena
                and arena.wagboss and (refusedUntil[arena.wagboss] or 0)<=GetTime() then
                local spec=require("wicker_combat_revenant").Plan(actor,arena)
                if spec then
                    if Runtime.Engage(actor,arena.wagboss,spec) then return end
                    refusedUntil[arena.wagboss]=GetTime()+5
                end
            end
            if stage and stage.status=="active" and (stage.node=="celestial_C101" or stage.node=="celestial_C102") then
                local m=TheWorld.components.wagpunk_arena_manager
                if m and m.wagboss and (refusedUntil[m.wagboss] or 0)<=GetTime()
                    and require("wicker_combat_wag").Prepared(actor,m) then
                    local started,reasons=Runtime.OpenWag(actor)
                    if started then return end
                    if TheWorld._wickerDuelTrace then print("[Wickerbot] WAR declined",table.concat(reasons,",")) end
                    refusedUntil[m.wagboss]=GetTime()+5
                end
            end
            prepareArena(actor)
            if not s.commitment and TheSim and TheWorld.HasTag and TheWorld:HasTag("cave") and actor.Transform then
                local v,spec=require("wicker_combat_worm").Discover(actor)
                if v and not prepared[v] and (refusedUntil[v] or 0)<=GetTime() then
                    if Runtime.Engage(actor,v,spec) then prepared[v]=true else refusedUntil[v]=GetTime()+5 end
                end
            end
        end
        return
    end
    local now=GetTime()
    if s.moveOrder then return Runtime.Release(s,"forced move") end
    local health=actor.components.health
    if health:IsDead() or actor:HasTag("playerghost") then return Runtime.Release(s,"death") end
    if c.atriumStep then
        if health:GetPercent()<=Commitment.Floor(c) then return Runtime.Release(s,"withdraw") end
        local reason,first=require("wicker_combat_fuelweaver").Update(c,actor)
        if reason then return Runtime.Release(s,reason) end
        if first then bind(s,c,first) wake(actor) end
        return
    end
    if c.moonStep then
        if health:GetPercent()<=Commitment.Floor(c) then return Runtime.Release(s,"withdraw") end
        local reason,first=require("wicker_combat_champion").Update(c,actor)
        if reason then return Runtime.Release(s,reason) end
        if first then bind(s,c,first) wake(actor) end
        return
    end
    -- After a load: observe the stage afresh. No earlier action is replayed.
    if c.reobserve and not c.reobserveSince then c.reobserveSince,c.seen=now,now end
    if c.revenantStep then
        if health:GetPercent()<=Commitment.Floor(c) then return Runtime.Release(s,"withdraw") end
        local reason,first=require("wicker_combat_revenant").Update(c,actor)
        if reason then return Runtime.Release(s,reason) end
        if first then bind(s,c,first) wake(actor) end
        return
    end
    if c.key=="wagboss_robot" then
        -- Crossing the one-way wall is no longer an available retreat.
        local reason=require("wicker_combat_wag").Update(c,actor)
        if reason then return Runtime.Release(s,reason) end
        return
    end
    if c.key=="crabking" then
        if health:GetPercent()<=Commitment.Floor(c) then return Runtime.Release(s,"withdraw") end
        local reason=require("wicker_combat_crabking").Update(c,actor)
        if reason then return Runtime.Release(s,reason) end
        return
    end
    if c.key=="malbatross" then
        if health:GetPercent()<=Commitment.Floor(c) then return Runtime.Release(s,"withdraw") end
        local reason=require("wicker_combat_malbatross").Update(c,actor)
        if reason then return Runtime.Release(s,reason) end
        return
    end
    if c.key=="sharkboi" then
        if health:GetPercent()<=Commitment.Floor(c) then return Runtime.Release(s,"withdraw") end
        local reason=require("wicker_combat_frostjaw").Update(c,actor)
        if reason then return Runtime.Release(s,reason) end
        return
    end
    if c.key=="towers" then
        if health:GetPercent()<=Commitment.Floor(c) then return Runtime.Release(s,"withdraw") end
        local reason=require("wicker_combat_towers").Update(c,actor)
        if reason then return Runtime.Release(s,reason) end
        return
    end
    if c.key=="bat_boss" or c.key=="bat_boss_shadow" then
        if health:GetPercent()<=Commitment.Floor(c) then return Runtime.Release(s,"withdraw") end
        local reason=require("wicker_combat_bat").Update(c,actor)
        if reason then return Runtime.Release(s,reason) end
        return
    end
    if c.key=="rocky_boss" or c.key=="rocky_boss_shadow" then
        if health:GetPercent()<=Commitment.Floor(c) then return Runtime.Release(s,"withdraw") end
        local reason=require("wicker_combat_rock").Update(c,actor)
        if reason then return Runtime.Release(s,reason) end
        return
    end
    if c.key=="worm_boss" or c.key=="worm_boss_shadow" then
        if health:GetPercent()<=Commitment.Floor(c) then return Runtime.Release(s,"withdraw") end
        local reason=require("wicker_combat_worm").Update(c,actor)
        if reason then return Runtime.Release(s,reason) end
        return
    end
    if c.key=="toadstool" or c.key=="toadstool_dark" then
        if health:GetPercent()<=Commitment.Floor(c) then return Runtime.Release(s,"withdraw") end
        local reason=require("wicker_combat_toad").Update(c,actor)
        if reason then return Runtime.Release(s,reason) end
        return
    end
    if c.key=="daywalker2" then
        if health:GetPercent()<=Commitment.Floor(c) then return Runtime.Release(s,"withdraw") end
        local reason=require("wicker_combat_scrappy").Update(c,actor)
        if reason then return Runtime.Release(s,reason) end
        return
    end
    if c.key=="daywalker" then
        if health:GetPercent()<=Commitment.Floor(c) then return Runtime.Release(s,"withdraw") end
        local reason=require("wicker_combat_daywalker").Update(c,actor)
        if reason then return Runtime.Release(s,reason) end
        return
    end
    if c.key=="beequeen" then
        if health:GetPercent()<=Commitment.Floor(c) then return Runtime.Release(s,"withdraw") end
        local reason=require("wicker_combat_beequeen").Update(c,actor)
        if reason then return Runtime.Release(s,reason) end
        return
    end
    if c.key=="dragonfly" then
        if health:GetPercent()<=Commitment.Floor(c) then return Runtime.Release(s,"withdraw") end
        local reason=require("wicker_combat_dragonfly").Update(c,actor)
        if reason then return Runtime.Release(s,reason) end
        return
    end
    if c.key=="stalker_forest" or c.key=="stalker" then
        if health:GetPercent()<=Commitment.Floor(c) then return Runtime.Release(s,"withdraw") end
        local reason=require("wicker_combat_stalker").Update(c,actor)
        if reason then return Runtime.Release(s,reason) end
        return
    end
    if c.key=="klaus" then
        if health:GetPercent()<=Commitment.Floor(c) then return Runtime.Release(s,"withdraw") end
        local reason=require("wicker_combat_klaus").Update(c,actor)
        if reason then return Runtime.Release(s,reason) end
        return
    end
    if c.key=="minotaur" and c.finale then
        local reason=require("wicker_combat_guardian").Update(c,actor)
        if reason then return Runtime.Release(s,reason) end
        return
    end
    if c.key=="chess" then
        if not c.finale and health:GetPercent()<=Commitment.Floor(c) then return Runtime.Release(s,"withdraw") end
        if c.reobserve and not Live.Get(c) then
            Live.Unhook(c)
            watchHer(s,c)
        end
        local reason=require("wicker_combat_chess").Update(c,actor)
        if reason then return Runtime.Release(s,reason) end
        return
    end
    local boss=Live.Get(c)
    if c.finale then
        if not (boss and boss:IsValid()) then return Runtime.Release(s,c.finishedEye and "victory" or "finale unfinished") end
        if now-c.finale>Runtime.FINALE then return Runtime.Release(s,"finale unfinished") end
        return
    end
    -- Gone without dying (removed, despawned): no victory.
    if boss and not boss:IsValid() and not c.finale then return Runtime.Release(s,"boss removed") end
    if boss and not alive(boss) then
        died(s,c,boss)
        if s.commitment~=c then return end
        boss=nil
    end
    if not boss then
        local found,stage=find(c,Runtime.SEARCH)
        if found then
            if stage>c.stage then Commitment.Advance(c,found.prefab,found:GetPosition(),now) end
            if c.key=="twins" then
                local twins=require("wicker_combat_twins")
                local manager=twins.Find(found)
                if not manager then return Runtime.Release(s,"lost pair") end
                found=twins.Start(c,manager,actor)
                c.chain,c.stage={found.prefab},1
            end
            bind(s,c,found)
            boss=found
        elseif c.awaiting and now-c.awaiting>Commitment.SUCCESSOR
            or not c.awaiting and now-(c.seen or now)>Commitment.LOST then
            return Runtime.Release(s,"lost")
        else
            return
        end
    end
    if c.key=="celestial_champion" and not actor:IsNear(boss,60) then
        c.moonFar=c.moonFar or now
        if now-c.moonFar>20 then return Runtime.Release(s,"lost") end
    else c.moonFar=nil end
    local p=boss:GetPosition()
    c.x,c.z,c.seen=p.x,p.z,now
    local floor=Commitment.Floor(c)
    if c.seekingCover or health.currenthealth<=health.maxhealth*floor then
        -- charlie_boss_trial opens its exit only after ms_defeated_shrouden.
        -- Crossing the HP floor must stop attacks immediately, but running
        -- to the other wall does not put her safely back on the Guide job.
        if (boss.prefab~="shrouden" and boss.prefab~="charlie_boss") or not boss.IsInArena or not boss:IsInArena()
            or not TheWorld.Map:IsPointInCharlieBossArena(actor.Transform:GetWorldPosition()) then
            return Runtime.Release(s,"withdraw")
        end
        if health.currenthealth+1e-6>=health.maxhealth*(floor+.4) then
            c.seekingCover=nil
            print("[Wickerbot] COMMIT recovered "..boss.prefab,health.currenthealth,#c.waiting)
        elseif not c.seekingCover then
            c.seekingCover=true
            print("[Wickerbot] COMMIT cover "..boss.prefab,health.currenthealth,#c.waiting)
        end
    end
    local script=Runtime.Spec(boss)
    local why=script and script.withdraw and script.withdraw(actor,boss)
    if why then return Runtime.Release(s,"withdraw: "..tostring(why)) end
end

return Runtime
