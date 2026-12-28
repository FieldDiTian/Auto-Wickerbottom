-- Isolated encounter, one per world. See playtest/boss_cases.py for setup.
-- The live server brain owns every player action after stocking.
local cfg=assert(CHAMPION_CONFIG)
local garden=cfg.arena=="garden"
local junk=cfg.arena=="junkyard"
local function attributed(a,d)
    local i=d and d.afflicter
    if i==a then return true end
    local e=i and i.prefab=="bomb_lunarplant" and i.components.explosive
    return e and (e.pvpattacker or e.attacker)==a or false
end
local moon=cfg.arena=="moon_device" and {} or nil
local reef=cfg.arena=="reef" and {} or nil
local sea=cfg.arena=="shoal" and {} or nil
local ice=cfg.arena=="ice_hole" and {} or nil
local war=cfg.arena=="wag_arena" and {} or nil
local site=war or cfg.revenantSite and {}
local vault=cfg.arena=="vault_trial" and {} or nil
local roost=cfg.arena=="bat_cave" and {} or nil
local herd=cfg.arena=="rock_herd" and {} or nil
local wormTest=cfg.arena=="worm_wave"
local capTest=cfg.arena=="cap"
local prison=cfg.arena=="prison"
local cavern=cfg.arena=="cave_fossil"
assert(cfg.trials==1,"use one fresh world per trial")
TheWorld._wickerDuelTrace=cfg.trace or nil
local a
for _,p in ipairs(AllPlayers) do
    if p.prefab=="wickerbottom" and (p.userid or "")=="" then a=p end
end
assert(a,"no server-controlled Wickerbottom")
assert(a._wickerBrain,"brain not running")
local owner=TheWorld.components.wicker_survivor
-- cfg.boss picks the fight: the Celestial Champion's three phases, the
-- Celestial Scion, or the Umbral Abomination (its eye puddle finale ends
-- the fight only when she has stepped through it 12 times).
local BOSSES={
    champion={chain={"alterguardian_phase1","alterguardian_phase2","alterguardian_phase3"},state="spawn",keep=true},
    -- 16000 HP on a planar body: about 280 brightshade hits, more than
    -- one sword's 200 uses.
    scion={chain={"alterguardian_phase4_lunarrift"},
        kit={"sword_lunarplant","sword_lunarplant","sword_lunarplant","voidclothhat","armor_voidcloth","armor_voidcloth","voidclothhat","cane"}},
    -- Shadow resistance plus planar defense; carry a second weapon.
    abomination={chain={"shrouden"},finale=true,
        kit={"sword_lunarplant","sword_lunarplant","armor_voidcloth","voidclothhat","armor_voidcloth","voidclothhat","cane"}},
}
-- The Ancient Fuelweaver lives only beside the Atrium Gate it tracks
-- (stalkerbrain IsNearAtrium): placed as fossil_mound does, gate first.
BOSSES.fuelweaver={chain={"stalker_atrium"},
    kit={"nightsword","nightsword","nightsword","hambat","armorruins","ruinshat","armorruins","ruinshat","cane","green_cap"},
    make=function(origin,j)
        if cfg.arena=="atrium" then
            local gate=assert(TheWorld._wickerFixtureGate)
            local area=a.components.areaaware
            area:UpdatePosition(a.Transform:GetWorldPosition())
            assert(area:CurrentlyInTag("Atrium") and TheWorld.state.isnight,"not in the Atrium at night")
            assert(gate.components.trader:AcceptGift(a,SpawnPrefab("atrium_key")),"gate refused key")
            local mound=SpawnPrefab("fossil_stalker")
            mound.Transform:SetPosition((origin+Vector3(-3,0,0)):Get())
            local heart=SpawnPrefab("shadowheart")
            heart.Transform:SetPosition(mound.Transform:GetWorldPosition())
            for n=2,8 do
                assert(mound.components.repairable:Repair(a,SpawnPrefab("fossil_piece")),"fossil repair failed")
            end
            assert(mound.moundsize==8 and mound.form==1 and gate:IsWaitingForStalker(),"bad skeleton or inactive gate")
            assert(mound.components.trader:AcceptGift(a,heart),"mound refused heart")
            local v=assert(gate.components.entitytracker:GetEntity("stalker"),"gate did not bind")
            assert(v.prefab=="stalker_atrium" and gate:IsObjectInAtriumArena(v))
            j.atrium=true
            print("[Champion] ATRIUM_READY",gate.GUID,v.GUID,"sanity",a.components.sanity.current)
            return v
        end
        local gate=SpawnPrefab("atrium_gate")
        gate.entity:SetCanSleep(false)
        gate.Transform:SetPosition((origin+Vector3(-10,0,0)):Get())
        j.extra={gate}
        -- The stock post-kill hand needs three pillars to derive the
        -- missing corner. This is still a surface proxy, not a cave.
        for _,offset in ipairs({{12,-13},{-12,-13},{-12,12}}) do
            local pillar=SpawnPrefab("pillar_atrium")
            pillar.Transform:SetPosition((gate:GetPosition()+Vector3(offset[1],0,offset[2])):Get())
            table.insert(j.extra,pillar)
        end
        local v=SpawnPrefab("stalker_atrium")
        v.components.entitytracker:TrackEntity("stargate",gate)
        gate:TrackStalker(v)
        v.Transform:SetPosition((origin+Vector3(-3,0,0)):Get())
        v.sg:GoToState("resurrect")
        local function probe(tag)
            if not v:IsValid() then return end
            print("[Champion] ATRIUM",tag,"intense="..tostring(gate:HasTag("intense")),"inarena="..tostring(gate:IsObjectInAtriumArena(v)),
                "tracked="..tostring(v.components.entitytracker:GetEntity("stargate")==gate),"near="..tostring(v:IsNearAtrium()),
                "state="..v.sg.currentstate.name,"target="..tostring(v.components.combat.target and v.components.combat.target.prefab),
                "decay="..tostring(v.atriumdecay),"gatestate="..tostring(gate.sg and gate.sg.currentstate.name))
        end
        for t=0,8,.5 do v:DoTaskInTime(t,function() probe(string.format("t%.1f",t)) end) end
        v:ListenForEvent("death",function() probe("death") end)
        return v
    end}
local BOSS=BOSSES[cfg.boss or "champion"]
local members=cfg.members or {}
local group=#members>1 and not cfg.shadowChain
if not BOSS and #members>0 then
    local lamp=(cfg.phase=="night" or cfg.cycle or cfg.arena=="cave_proxy") and "minerhat" or "lantern"
    BOSS={chain={members[1]},kit={"hambat","nightsword","armorruins","ruinshat","armorruins","ruinshat","cane",lamp}}
end
assert(BOSS,"unknown boss")
if cfg.shadowChain then
    assert(cfg.boss=="charlie_boss" and cfg.arena=="shadow_arena" and cfg.checkFinale)
    BOSS.chain={"charlie_boss","shrouden"}
    BOSS.finale=true
end
-- Add utility items to the basic kit only. --kit remains a complete
-- override, including for missing-equipment and retreat tests.
local extras={
    alterguardian_phase1_lunarrift={"gestalt_cage"},
    dragonfly={"panflute"},beequeen={"beehat","beehat","panflute"},
    toadstool={"axe","axe"},
    toadstool_dark={"axe","axe"},crabking={"boatpatch","oar"},
    malbatross={"boatpatch","oar"},sharkboi={"heatrock"},scion={"minerhat"},
}
if cfg.fossils then
    extras[cfg.boss]={"fossil_piece","fossil_piece","fossil_piece","fossil_piece","fossil_piece","fossil_piece","fossil_piece","fossil_piece","shadowheart"}
end
for _,name in ipairs(extras[cfg.boss] or {}) do table.insert(BOSS.kit,name) end
if cfg.wagChain then BOSS.chain={"wagboss_robot","alterguardian_phase4_lunarrift"} end
local CHAIN={}
for i,name in ipairs(BOSS.chain) do CHAIN[name]=i end

for _,name in ipairs(members) do CHAIN[name]=CHAIN[name] or 1 end

local function out(...)
    local parts={}
    for i=1,select("#",...) do
        local v=select(i,...)
        parts[#parts+1]=type(v)=="number" and string.format("%.2f",v) or tostring(v)
    end
    print("[Champion] "..table.concat(parts," "))
end

-- No client is connected: everything near the fight would hibernate, and
-- a boss phase that spawns asleep never finishes its spawn animation
-- (phase 2 sat in "spawn" for 38 minutes). Keep them awake from birth.
-- Fuelweaver: only the boss and what it fights with. Matching "fossil" and
-- "stalker" also caught its spike effects; four fixture servers crashed
-- natively (SIGSEGV, no Lua error) in that fight.
local current,started
local AWAKE={bomb_lunarplant=true,wormlight_light=true,wormlight_light_fx=true,houndstooth_proj=true,voidcloth_boomerang_proj=true,stalker_minion=true,tornado=true,stalker_atrium=true,shadowchanneler=true,stalker_minion1=true,stalker_minion2=true}
for name in pairs(CHAIN) do AWAKE[name]=true end
if capTest then
    for _,name in ipairs({"gunpowder","toadstool","toadstool_dark","canary_poisoned","sporebomb","sporecloud","mushroomsprout",
        "mushroomsprout_dark","mushroombomb","mushroombomb_dark","mushroombomb_projectile","mushroombomb_dark_projectile",
        "healthregenbuff","cavein_debris","cavein_boulder"}) do AWAKE[name]=true end
end
if junk then AWAKE.junkball_fx,AWAKE.junkball_fall_fx=true,true end
if cfg.lavaField then AWAKE.lavae=true end
if cfg.boss=="mutatedwarg" then
    AWAKE.firehound,AWAKE.icehound,AWAKE.mutatedhound,AWAKE.blowdart_pipe=true,true,true,true
end
if cfg.fossils or cfg.raiseStalker or cfg.atriumRitual then AWAKE.fossil_stalker=true end
if cfg.raiseStalker then AWAKE.stalker_npc=true end
if vault then AWAKE.gunpowder=true end
if roost then
    AWAKE.bat,AWAKE.bat_boss,AWAKE.bat_boss_shadow,AWAKE.stalker_npc=true,true,true,true
end
if cfg.stash then
    for _,name in ipairs({"krampus","deer_fire_circle","deer_ice_circle","klaussackkey"}) do AWAKE[name]=true end
end
if garden then
    AWAKE.bigshadowtentacle=true
    AWAKE.ruins_cavein_obstacle=true
    AWAKE.minotaurchest=true
end
for _,name in ipairs({"deer_red","deer_blue","beeguard","honey_trail","lavae","hound","deer","worm_boss_head","worm_boss_tail",
    "worm_boss_shadow_head","worm_boss_shadow_tail","crabking_claw","crabking_mob","eyeofterror_mini","spider","spider_warrior"}) do AWAKE[name]=true end
if not rawget(_G,"_wickerChampionSpawn") then
    local spawn=SpawnPrefab
    rawset(_G,"_wickerChampionSpawn",spawn)
    rawset(_G,"SpawnPrefab",function(name,...)
        local e=spawn(name,...)
        if cfg.wagBundle and e and (name=="orangestaff" or name=="bomb_lunarplant") then
            if cfg.wagWrap then
                e:ListenForEvent("wrappeditem",function(_,data)
                    if not (current and data and data.doer==war.carrier and data.bundle.prefab=="bundle") then return end
                    war.parcel=war.parcel or data.bundle
                    if data.bundle~=war.parcel then return end
                    local n=e.components.stackable and e.components.stackable:StackSize() or e.components.finiteuses:GetUses()
                    out("WAR","packed",data.bundle.GUID,e.GUID,name,n,GetTime()-current.start)
                    war.packed=(war.packed or 0)+1
                end)
            end
            e:ListenForEvent("unwrappeditem",function(_,data)
                if not (current and data and data.bundle==war.parcel and data.doer==war.carrier) then return end
                war.loose[e]=true
                local n=e.components.stackable and e.components.stackable:StackSize() or e.components.finiteuses:GetUses()
                out("WAR","unpacked",data.bundle.GUID,e.GUID,name,n,GetTime()-current.start)
            end)
        end
        -- Activating a pillar assigns .trial AFTER ReplacePrefab returns.
        -- Check the native trial brain separately from its tracker.
        if e and type(name)=="string" and not (vault and name=="vault_pillar_guard")
            and (name:find("alterguardian",1,true) or name:find("shrouden",1,true)
            or moon and (name:find("^moon_device") or name:find("^wagstaff_npc_pstboss") or name=="moonrockseed")
            or reef and (name:find("^crabking") or name:find("^wave") or name=="boat_leak" or name=="mortarball"
                or name=="blowdart_pipe" or name=="moon_altar_crown" or name=="hermit_cracked_pearl" or name=="underwater_salvageable")
            or sea and (name=="malbatross" or name:find("^oceanfish") or name:find("^malbatross_")
                or name=="boat_leak" or name=="blowdart_pipe" or name:find("^wave"))
            or ice and (name:find("^oceanfish") or name:find("^sharkboi") or name=="bootleg" or name=="blowdart_pipe")
            or site and (name:find("^wag") or name=="healthregenbuff" or name:find("^gestalt_cage"))
            or vault and name:find("vault_",1,true) or cfg.checkQueen and (name:find("charlie_boss",1,true) or name:find("charliearena",1,true))
            or name:find("gestalt",1,true) or name:find("guard_alterguardian_projectile",1,true) or name:find("shadowthrall",1,true) or AWAKE[name]) then e.entity:SetCanSleep(false) end
        -- The factory takes "stalker_minion", then picks a numbered skin.
        -- Count the vanilla consumption event independently of health gains.
        local j=current
        if j and cfg.boss=="mutatedwarg" and e and (name=="hound" or name=="icehound"
            or name=="firehound" or name=="mutatedhound") then
            local function record(event,source,value)
                if current~=j then return end
                local leader=e.components.follower and e.components.follower.leader
                out("PACK",event,e.GUID,name,leader and leader.GUID,source and source.GUID,source and source.prefab,
                    value,e.components.health.currenthealth,GetTime()-j.start)
            end
            record("born")
            e:ListenForEvent("gotosleep",function() record("sleep") end)
            e:ListenForEvent("onwakeup",function() record("wake") end)
            e:ListenForEvent("newcombattarget",function(_,d) record("target",d and d.target) end)
            e:ListenForEvent("healthdelta",function(_,d)
                if d and d.amount and d.amount<0 then record("hit",d.afflicter,d.amount) end
            end)
            e:ListenForEvent("death",function(_,d) record("death",d and d.afflicter) end)
        end
        -- A headless shard has no player camera. Prevent sleep as the
        -- upgraded entity is created, before its SG can be suspended.
        if moon and j and e then
            if name=="moon_device" then
                j.device=e
                out("MOON","built",e.GUID,j.paid,GetTime()-j.start)
            elseif CHAIN[name] then
                local index=CHAIN[name]
                if j.born[index] or index~=j.fatalCount+1 or not j.device then j.badMoon=true end
                j.born[index]=e
                out("MOON","spawn",index,e.GUID,j.device and j.device.GUID,GetTime()-j.start)
            elseif name=="alterguardian_phase3deadorb" and j.killed then
                j.orb=e
                out("MOON","orb",e.GUID,GetTime()-j.start)
                e:ListenForEvent("orbtaken",function() out("MOON","taken",e.GUID,GetTime()-j.start) end)
            elseif name=="alterguardian_phase3dead" and j.orb then
                j.shell=e
                out("MOON","shell",e.GUID,j.orb.GUID,GetTime()-j.start)
                e:ListenForEvent("worked",function(_,d)
                    if d.worker~=a then j.badMoon=true end
                    j.moonMined=d.workleft<=0 and d.worker==a
                    out("MOON","mine",e.GUID,d.worker.prefab,d.workleft,GetTime()-j.start)
                end)
                e:ListenForEvent("loot_prefab_spawned",function(_,d)
                    if d.loot.prefab=="alterguardianhat" then
                        j.moonItems.crown=d.loot
                        out("MOON","drop",e.GUID,"crown",d.loot.GUID,GetTime()-j.start)
                    end
                end)
            elseif j.moonMined and name=="moonrockseed" then
                j.moonItems.seed=e
                out("MOON","drop",j.shell.GUID,"seed",e.GUID,GetTime()-j.start)
            elseif j.moonMined and name:find("^moon_altar_") then
                j.pieces[name]=e.GUID
                out("MOON","piece",j.shell.GUID,name,e.GUID,GetTime()-j.start)
            end
        end
        if reef and j and e and j.killedAt and GetTime()-j.killedAt<2 then
            if name=="moon_altar_crown" then
                j.crown=e
                out("REEF","crown",reef.king.GUID,e.GUID,GetTime()-j.start)
                e:ListenForEvent("on_submerge",function(_,d)
                    j.marker=d.underwater_object
                    out("REEF","sunk",e.GUID,j.marker.GUID,GetTime()-j.start)
                end)
                e:ListenForEvent("on_salvaged",function()
                    j.hoisted=e.components.inventoryitem.owner==reef.winch and j.marker~=nil
                    out("REEF","winched",reef.winch.GUID,e.GUID,j.hoisted,GetTime()-j.start)
                end)
            elseif name=="hermit_cracked_pearl" then
                j.pearl=e
                out("REEF","pearl",reef.king.GUID,e.GUID,GetTime()-j.start)
            end
        end
        if ice and j and e and name=="bootleg" and j.exchange and j.shark and j.shark.pendingreward then
            j.boots[e]=true
            out("ICE","boot",j.shark.GUID,e.GUID,GetTime()-j.start)
        end
        if site and e and name=="wagstaff_npc_wagpunk_arena" then
            e:ListenForEvent("trade",function(_,d)
                if current and d.giver==a and d.item and d.item:HasTag("gestalt_cage_filled") then
                    current.trades=(current.trades or 0)+1
                    if cfg.revenantSite and d.item==current.newCage and current.picked and e==site.m.wagstaff
                        and current.trades==7 then current.delivered=d.item.GUID end
                    out("WAR","trade",e.GUID,d.item.GUID,d.item.prefab,current.trades)
                end
            end)
        end
        if war and j and e and name=="wagboss_robot_leg" then
            e:DoTaskInTime(.2,function()
                local v=e.components.entitytracker:GetEntity("boss")
                if v and v==war.m.wagboss and v.prefab=="alterguardian_phase4_lunarrift" then
                    j.legs=(j.legs or 0)+1
                    out("WAR","leg",e.GUID,v.GUID,j.legs)
                end
            end)
        end
        if roost and j and e and name=="bat_boss_shadow" then
            if not j.successor and j.normal and j.normal:IsValid() and j.normal.prefab=="bat_boss" then
                j.converted=j.normal.sg.currentstate.name=="stalker_corruption_pre"
                    and j.normal.components.health.currenthealth==1500 and j.npc~=nil
                j.successor=e
                out("BAT","convert",j.normal.GUID,e.GUID,j.converted)
            end
        end
        if herd and e and name=="rocky_boss" then e.entity:SetCanSleep(false) end
        if herd and j and e and name=="rocky_boss_shadow" then
            j.converted=j.normal:IsValid() and j.normal.sg.currentstate.name=="stalker_corruption_pre"
                and j.normal.components.health.currenthealth==4000 and j.npc~=nil
            j.successor=e
            e.entity:SetCanSleep(false)
            out("ROCK","convert",j.normal.GUID,e.GUID,j.converted)
        end
        if wormTest and j and e and (name:find("worm_boss",1,true) or name=="stalker_npc" or name=="fused_shadeling_bomb" or name=="blowdart_pipe") then
            e.entity:SetCanSleep(false)
            if name=="worm_boss" then
                j.normal=e
                e:ListenForEvent("healthdelta",function(_,d)
                    if j.npc then out("WORM","before",e.GUID,d.afflicter and d.afflicter.prefab,d.amount) end
                end)
                j.full=e.components.health:GetPercent()==1
                out("WORM","spawn",e.GUID,e.components.health.currenthealth)
            elseif name=="worm_boss_shadow" then
                local head=j.normal and j.normal.head
                j.converted=head and head:IsValid() and head.sg.currentstate.name=="stalker_corruption_pre"
                    and j.normal.components.health:GetPercent()==1 and j.npc~=nil
                j.successor=e
                out("WORM","convert",j.normal and j.normal.GUID,e.GUID,j.converted,head and head.sg.currentstate.name,j.normal.components.health.currenthealth)
            end
        end
        if j and capTest and (name=="mushroombomb" or name=="mushroombomb_dark") then
            j.ringCount=(j.ringCount or 0)+1
        end
        if j and capTest and name=="sporecloud" then
            j.clouds=(j.clouds or 0)+1
            e:DoTaskInTime(0,function()
                out("TOAD","cloud",e.GUID,e:GetPosition():Dist(j.cap:GetPosition()),GetTime()-j.start)
            end)
        end
        if j and junk and name=="junkball_fall_fx" then
            -- Stock wall-update callbacks skip sleeping debris. Confirm the
            -- actual projectile reached the end of its half-second flight.
            e:ListenForEvent("onremove",function()
                if e.attacker==j.last and j.last and e.t and e.t>=.5 then
                    j.falls=(j.falls or 0)+1
                    out("SCRAP","landed",e.GUID,j.last.GUID,e.t,GetTime()-j.start)
                end
            end)
        end
        if j and prison and name=="shadow_leech" then
            e:ListenForEvent("death",function(_,d)
                local tracked=e.components.entitytracker:GetEntity("daywalker")
                if tracked==j.last and d and d.afflicter==a then j.leeches=(j.leeches or 0)+1 end
                out("PRISON","leech",e.GUID,tracked and tracked.GUID,d and d.afflicter==a,GetTime()-j.start)
            end)
        end
        if j and cfg.hive and name=="beeguard" then
            e:ListenForEvent("gotcommander",function(_,d)
                if current==j and d.commander==j.last and not j.bound[e] then
                    j.guardList=j.guardList or {}
                    if j.guardList[e] then return end
                    j.guardList[e]=true
                    j.guards=(j.guards or 0)+1
                    out("HIVE","guard",j.last.GUID,e.GUID,e:IsAsleep())
                    e:ListenForEvent("death",function(_,d)
                        if current==j then
                            if d and d.afflicter==a then j.guardKills=(j.guardKills or 0)+1 end
                            out("HIVE","guard_death",e.GUID,d and d.afflicter==a,GetTime()-j.start)
                        end
                    end)
                    e:ListenForEvent("gotosleep",function()
                        if current==j then
                            j.guardSleeps=(j.guardSleeps or 0)+1
                            out("HIVE","sleep",e.GUID,GetTime()-j.start)
                        end
                    end)
                end
            end)
        elseif j and cfg.hive and name=="honey_trail" then j.trails=(j.trails or 0)+1 end
        if j and (cfg.fossils or cfg.raiseStalker or cfg.atriumRitual) and name=="fossil_stalker" then
            j.mounds=(j.mounds or 0)+1
            j.mound=e
        end
        if j and cfg.stash and e and (name=="deer_fire_circle" or name=="deer_ice_circle" or name=="krampus") then
            j[name]=(j[name] or 0)+1
            out("SACK",name,e.GUID,GetTime()-j.start)
        end
        if j and garden and e then
            if name=="minotaurchestspawner" then
                j.spawner=e
                e:DoTaskInTime(0,function()
                    if e.minotaur==j.guardian then
                        j.site=e:GetPosition()
                        out("GARDEN","spawner",e.GUID,j.guardian.GUID,j.site.x,j.site.z)
                    end
                end)
            elseif name=="minotaurchest" and j.spawner and j.spawner:IsValid() and j.spawner.minotaur==j.guardian then
                j.chest=e
                e:ListenForEvent("itemget",function(_,d)
                    if d and d.item and d.item.prefab=="atrium_key" then
                        j.key=d.item
                        out("GARDEN","key",e.GUID,j.key.GUID,GetTime()-j.start)
                    end
                end)
                e:ListenForEvent("onopen",function(_,d)
                    if d and d.doer==a and j.key and j.site and e:GetPosition():Dist(j.site)<.5
                        and e.components.container:GetItemSlot(j.key) then
                        j.opened=true
                        out("GARDEN","opened",e.GUID,j.key.GUID,GetTime()-j.start)
                    end
                end)
            elseif name=="ruins_cavein_obstacle" or name=="bigshadowtentacle" then
                out("GARDEN","hazard",name,e.GUID,GetTime()-j.start)
            end
        end
        if j and cfg.boss=="fuelweaver" and e and e:HasTag("stalkerminion") then
            j.woven=j.woven+1
            if cfg.trace then out("WOVEN",e.GUID,"spawn",GetTime()-j.start) end
            e:ListenForEvent("stalkerconsumed",function()
                if current~=j then return end
                j.consumed=j.consumed+1
                if cfg.trace then out("WOVEN",e.GUID,"consumed",GetTime()-j.start) end
            end)
        end
        return e
    end)
end
local P=require("components/projectile")
if not P._wickerAwake then
    P._wickerAwake=true
    local throw=P.Throw
    P.Throw=function(self,...) self.inst.entity:SetCanSleep(false) return throw(self,...) end
end

-- Sample water on the generated map. Keep the first dodge and both
-- optional boulders on land. Never reshape the coast to suit the bot.
local shoreSample
local function open(p)
    if cavern or wormTest then
        if not TheWorld.Map:IsPassableAtPoint(p:Get()) or p:Dist(TheWorld._wickerFixtureGate:GetPosition())<60
            or #TheSim:FindEntities(p.x,0,p.z,18,nil,{"INLIMBO"},{"hostile","monster","epic","structure"})>0 then return end
        for i=0,7 do
            local t=i*math.pi/4
            local x,z=p.x+10*math.cos(t),p.z+10*math.sin(t)
            if not TheWorld.Map:IsPassableAtPoint(x,0,z) or not TheWorld.Pathfinder:IsClear(p.x,0,p.z,x,0,z,{ignorewalls=false}) then return end
        end
        return true
    end
    if not TheWorld.Map:IsAboveGroundAtPoint(p:Get()) or
        #TheSim:FindEntities(p.x,0,p.z,40,nil,{"INLIMBO"},{"hostile","monster","animal","epic","structure","pig","merm"})>0 then return end
    local radius=cfg.shore and 9 or 24
    for i=0,11 do
        local t=i*math.pi/6
        local x,z=p.x+radius*math.cos(t),p.z+radius*math.sin(t)
        if not TheWorld.Map:IsAboveGroundAtPoint(x,0,z) or not TheWorld.Pathfinder:IsClear(p.x,0,p.z,x,0,z,{ignorewalls=false}) then return end
    end
    if cfg.shore then
        for _,z in ipairs({-7,7}) do
            if not TheWorld.Map:IsAboveGroundAtPoint(p.x-4,0,p.z+z) then return end
        end
        for d=12,16,2 do
            for i=0,15 do
                local t=i*math.pi/8
                if TheWorld.Map:IsOceanAtPoint(p.x+d*math.cos(t),0,p.z+d*math.sin(t),false) then
                    shoreSample=d
                    return true
                end
            end
        end
        return false
    end
    return true
end
local origin,trialRoom
local ocean=reef or sea or cfg.arena=="ocean" or cfg.arena=="ice_proxy"
local guardian,gardenPillars,flank
local lavaHome,pondCount,dragon,birthDeadline,antHome,antTrader
local hive,base
local prisoner,posts,heap,cap
if site then
    local war=site
    local m=assert(TheWorld.components.wagpunk_arena_manager)
    assert(#AllPlayers==1 and AllPlayers[1]==a and m.appliedrotationtransformation and m:GetStateString()=="SPARKARK")
    -- A private projection of the island after Pearl moves. Nothing
    -- up to and including the floor is credited as Wickerbottom's work.
    war.m=m
    local move=assert(TheWorld.components.hermitcrab_relocation_manager)
    local home=assert(move:GetPearlsHouse())
    local old=home:GetPosition()
    m:SparkArkCompleted()
    m:CheckStateForChanges()
    m:PearlMapCompleted()
    m:CheckStateForChanges()
    assert(m.pearlmove and move:CanPearlMove() and home:IsValid() and move:GetPearlsHouse()==home
        and home:GetPosition():Dist(old)>40 and m:GetStateString()=="TURF","Pearl has not moved")
    out("WAR","relocated",home.GUID,home:GetPosition():Dist(old))
    m:DebugForceTurf()
    m:TurfCompleted()
    m:CheckStateForChanges()
    assert(m:GetStateString()=="CONSTRUCT" and m.wagboss and m.workstation and m.lever)
    war.robot=m.wagboss
    if not cfg.wagBuild and not cfg.revenantSite then
        local markers={}
        for v in pairs(m.arenaentities) do
            if v.prefab=="wagdrone_spot_marker" then markers[#markers+1]=v end
        end
        assert(#markers==6)
        for n,v in ipairs(markers) do
            local drone=ReplacePrefab(v,n%2==1 and "wagdrone_rolling" or "wagdrone_flying")
            m:TrackWagdrone(drone)
        end
        war.robot:SocketCage()
        assert(m:CheckConstructCompleted())
        m:CheckStateForChanges()
    end
    local focus=(cfg.wagBuild or cfg.revenantSite) and m.workstation or m.lever
    origin=focus:GetPosition()+(focus:GetPosition()-war.robot:GetPosition()):GetNormalized()*2.2
    assert(TheWorld.Map:IsPassableAtPoint(origin:Get()))
    out("WAR","site",m:GetStateString(),m.lever.GUID,m.workstation.GUID,war.robot.GUID,m:GetTotalDronePlacementCount(),war.robot:IsSocketed())
elseif roost then
    assert(TheWorld:HasTag("cave") and not Shard_IsMaster())
    local best
    for _,den in pairs(Ents) do
        if den.prefab=="batbosscave" and den.components.childspawner:NumChildren()==1 then
            local here=den:GetPosition()
            for k=0,31 do
                local theta=k*math.pi/16
                local pt=here+Vector3(math.cos(theta),0,math.sin(theta))*(cfg.raiseStalker and 24 or 9)
                local function land(x,z) return TheWorld.Map:IsPassableAtPoint(pt.x+x,0,pt.z+z) end
                if land(0,0) and (not cfg.rocks or land(-4,-7) and land(-4,7))
                    and require("wicker_combat_duel").ClearLeg(a,here,pt) then
                    local n=#TheSim:FindEntities(pt.x,0,pt.z,8,{"_combat"},{"INLIMBO"})
                    if not best or n<best then best,origin,roost.den=n,pt,den end
                end
            end
        end
    end
    assert(roost.den,"no full generated bat den with an approach")
    roost.den.entity:SetCanSleep(false)
    if cfg.cavePhase=="day" then assert(roost.den.components.childspawner.childreninside==1,"expected occupied day den") end
    for _,e in ipairs(TheSim:FindEntities(roost.den:GetPosition().x,0,roost.den:GetPosition().z,30)) do
        if e.prefab=="batcave" or e.prefab=="bat" then e.entity:SetCanSleep(false) end
    end
    out("BAT","den",roost.den.GUID,roost.den.components.childspawner.childreninside,origin:Dist(roost.den:GetPosition()))
elseif herd then
    origin=a:GetPosition()
    assert(TheWorld:HasTag("cave") and not Shard_IsMaster())
    local timer=TheWorld.components.worldsettingstimer
    local spawner=TheWorld.components.rockybossspawner
    local key="rockyboss_timetospawn"
    assert(spawner and not spawner:GetRockyBoss() and timer:ActiveTimerExists(key),"missing cave herd clock")
    local deadline=GetTime()+24
    local mature,here,group,nextScan
    function herd.ready()
        if herd.normal then return true end
        if not mature then
            -- HerdMember waits 8.1 seconds before it can form a new herd.
            -- A shard can already be accepting players at that point.
            if nextScan and GetTime()<nextScan then return end
            nextScan=GetTime()+1
            local count,total=0,0
            for _,e in pairs(Ents) do
                if e.prefab=="rocky" then
                    total=total+1
                    if e:IsAsleep() and e.components.herdmember:GetHerd() then
                        count=count+1
                        if not mature or e:GetDistanceSqToInst(a)>mature:GetDistanceSqToInst(a) then mature=e end
                    end
                end
            end
            out("ROCK","herd",count,timer:GetTimeLeft(key),timer:IsPaused(key),TheShard:GetShardId(),total)
            if not mature then
                assert(GetTime()<deadline,"no sleeping herd members")
                if total==0 and not herd.regrowth then
                    herd.regrowth=true
                    timer:SetTimeLeft(key,.15)
                end
                return
            end
            -- Advance one generated lobster's own growth. The stock
            -- spawner still selects a sleeping adult and replaces it.
            here=mature:GetPosition()
            group=mature.components.herdmember:GetHerd()
            mature:OnLongUpdate(6*TUNING.TOTAL_DAY_TIME)
            assert(mature:IsMaxSize() and mature:IsAsleep() and not timer:IsPaused(key),"growth or herd timer unavailable")
            out("ROCK","adult",mature.GUID,group.GUID,mature:IsMaxSize(),mature:IsAsleep(),here.x,here.z)
            timer:SetTimeLeft(key,.15)
            deadline=GetTime()+8
            return
        end
        local v=spawner:GetRockyBoss()
        if not v then assert(GetTime()<deadline,"rock upgrade missing") return end
        assert(not mature:IsValid() and v.prefab=="rocky_boss" and v:GetPosition():Dist(here)<1
            and v.components.herdmember:GetHerd()==group,"unmatched rock upgrade")
        assert(not v:IsAsleep(),"sleeping Rock Master")
        herd.normal=v
        out("ROCK","upgrade",mature.GUID,v.GUID,group.GUID,v.components.health.currenthealth)
        local best
        for k=0,31 do
            local theta=k*math.pi/16
            -- Test a longer escort in the obstacle and hound scenario.
            -- Still require the player to lead a freshly raised NPC into range.
            local radius=cfg.raiseStalker and (cfg.rocks and cfg.adds and 26 or 20) or 7
            local pt=here+Vector3(math.cos(theta),0,math.sin(theta))*radius
            local function land(x,z) return TheWorld.Map:IsPassableAtPoint(pt.x+x,0,pt.z+z) end
            if land(0,0) and (not cfg.rocks or land(-4,-7) and land(-4,7))
                and require("wicker_combat_duel").ClearLeg(a,here,pt) then
                local n=#TheSim:FindEntities(pt.x,0,pt.z,9,{"_combat"},{"INLIMBO"})
                if not best or n<best then best,origin=n,pt end
            end
        end
        assert(best,"no approach to herd")
        v.entity:SetCanSleep(false)
        if cfg.rocks then
            for _,z in ipairs({-7,7}) do
                local pt=origin+Vector3(-4,0,z)
                assert(TheWorld.Map:IsPassableAtPoint(pt:Get()),"rock obstacle off land")
                local obj=SpawnPrefab("rock1")
                obj.Transform:SetPosition(pt:Get())
            end
        end
        return true
    end
elseif capTest then
    assert(not Shard_IsMaster() and TheWorld.components.toadstoolspawner)
    for _,p in pairs(Ents) do
        if p.prefab=="toadstool_cap" and p:HasToadstool() then
            assert(not cap,"multiple active caps")
            cap=p
        end
    end
    assert(cap and not cap:IsAsleep() and cap.components.workable and cap.components.workable:GetWorkLeft()==3
        and not cap._dark:value() and not cap.components.entitytracker:GetEntity("toadstool"),"need a fresh generated cap")
    local center=cap:GetPosition()
    for i=0,15 do
        local dir=Vector3(math.cos(i*math.pi/8),0,math.sin(i*math.pi/8))
        local pt=center+dir*3
        if TheWorld.Map:IsPassableAtPoint(pt:Get()) and require("wicker_combat_duel").ClearLeg(a,pt,pt+dir*12) then
            origin=pt break
        end
    end
    assert(origin,"no path from cap")
    out("TOAD","generated",cap.GUID,cap.components.workable:GetWorkLeft(),TheShard:GetShardId())
elseif junk then
    assert(Shard_IsMaster() and not TheWorld:HasTag("cave"))
    heap=assert(TheWorld.components.wagpunk_manager:GetBigJunk())
    assert(TheWorld.components.forestdaywalkerspawner.bigjunk==heap and not heap.daywalker)
    if cfg.postChampion then
        TheWorld:PushEvent("ms_stopthemoonstorms")
        assert(TheWorld.components.moonstormmanager:GetCelestialChampionsKilled()>0)
    end
    heap.entity:SetCanSleep(false)
    local center=heap:GetPosition()
    for k=0,15 do
        local angle=k*math.pi/8
        local p=center+Vector3(7*math.cos(angle),0,7*math.sin(angle))
        local outward=Vector3(math.cos(angle),0,math.sin(angle))
        local duel=require("wicker_combat_duel")
        if TheWorld.Map:IsAboveGroundAtPoint(p:Get()) and not TheWorld.Map:IsGroundTargetBlocked(p)
            and duel.ClearLeg(a,p,p+outward*12) and duel.ClearLeg(a,p,p-outward*2.5) then
            origin=p break
        end
    end
    -- If no straight radial lane exists the normal gate can still
    -- accept a two-leg route. Never remove an obstacle to permit it.
    if not origin then
        for k=0,15 do
            local angle=k*math.pi/8
            local p=center+Vector3(7*math.cos(angle),0,7*math.sin(angle))
            if TheWorld.Map:IsAboveGroundAtPoint(p:Get()) and not TheWorld.Map:IsGroundTargetBlocked(p) then
                origin=p break
            end
        end
    end
    assert(origin,"no junkyard starting point")
    out("SCRAP","generated",heap.GUID,TheWorld.shard.components.shard_daywalkerspawner:GetLocationName(),cfg.rifts)
elseif prison then
    assert(TheWorld:HasTag("cave") and not Shard_IsMaster())
    prisoner=assert(TheWorld.components.daywalkerspawner.daywalker,"missing generated prisoner")
    posts={}
    for _,e in pairs(Ents) do
        if e.prefab=="daywalker_pillar" and e:GetPrisoner()==prisoner then
            assert(e.components.workable:GetWorkLeft()==10 and not e:IsAsleep(),"damaged or sleeping pillar")
            posts[#posts+1]=e
            out("PRISON","pillar",prisoner.GUID,e.GUID,e.components.workable:GetWorkLeft())
        end
    end
    assert(#posts==3 and prisoner.chained and not prisoner:IsAsleep(),"need three active pillars")
    origin=prisoner:GetPosition()+Vector3(3,0,0)
    out("PRISON","generated",prisoner.GUID,#posts,TheShard:GetShardId())
elseif cfg.hive then
    for _,e in pairs(Ents) do
        if e.prefab=="beequeenhive" then base=e break end
    end
    if not base then
        out("HIVE","missing_base")
        out("DONE")
        return
    end
    base.entity:SetCanSleep(false)
    birthDeadline=GetTime()+40
    for k=0,23 do
        local t=k*math.pi/12
        local p=base:GetPosition()+Vector3(math.cos(t),0,math.sin(t))*8
        if TheWorld.Map:IsPassableAtPoint(p:Get()) and not TheWorld.Map:IsGroundTargetBlocked(p) then origin=p break end
    end
    out("HIVE","base",base.GUID)
elseif cfg.antTribute then
    for _,e in pairs(Ents) do
        if e.prefab=="antlion_spawner" then antHome=e break end
    end
    assert(antHome,"no generated Antlion spawner")
    antHome.entity:SetCanSleep(false)
    birthDeadline=GetTime()+65
    for i=0,23 do
        local t=i*math.pi/12
        local p=antHome:GetPosition()+Vector3(math.cos(t),0,math.sin(t))*8
        if TheWorld.Map:IsPassableAtPoint(p:Get()) and not TheWorld.Map:IsGroundTargetBlocked(p) then origin=p break end
    end
elseif cfg.lavaField then
    for _,e in pairs(Ents) do
        if e.prefab=="dragonfly_spawner" then lavaHome=e break end
    end
    assert(lavaHome,"no generated Dragonfly spawner")
    birthDeadline=GetTime()+50
    lavaHome.entity:SetCanSleep(false)
    local center=lavaHome:GetPosition()
    pondCount=0
    for pond in pairs(lavaHome.ponds) do
        pondCount=pondCount+1
        pond.entity:SetCanSleep(false)
    end
    assert(pondCount>0,"missing lava ponds")
    for k=0,23 do
        local t=k*math.pi/12
        local p=center+Vector3(math.cos(t),0,math.sin(t))*10
        if TheWorld.Map:IsPassableAtPoint(p:Get()) and not TheWorld.Map:IsGroundTargetBlocked(p)
            and #TheSim:FindEntities(p.x,0,p.z,6,{"lava"})==0 then origin=p break end
    end
    out("LAVA","generated",lavaHome.GUID,pondCount,center.x,center.z)
elseif garden then
    assert(TheWorld:HasTag("cave") and not Shard_IsMaster() and cfg.boss=="minotaur")
    local marker
    for _,v in pairs(Ents) do
        if v.prefab=="minotaur" then guardian=v end
        if v.prefab=="minotaur_ruinsrespawner_inst" then marker=v end
    end
    assert(guardian and marker and guardian:IsNear(marker,30),"no native Ancient Guardian")
    gardenPillars=0
    local posts={}
    for _,e in ipairs(TheSim:FindEntities(marker:GetPosition().x,0,marker:GetPosition().z,26,{"quake_on_charge"})) do
        if e.prefab=="pillar_ruins" then
            gardenPillars=gardenPillars+1
            table.insert(posts,e)
            e:ListenForEvent("shake",function()
                if current and current.guardian==guardian and guardian:IsValid() and guardian:IsNear(e,6) then
                    current.shakes=(current.shakes or 0)+1
                    -- The pillar event can precede the SG state change
                    -- in this tick. Match either order, never a jump stun.
                    current.lastShake=GetTime()
                    if current.lastRamStun==current.lastShake then current.pillarStun=true end
                    out("GARDEN","pillar_hit",e.GUID,guardian.GUID,GetTime()-current.start)
                end
            end)
        end
    end
    assert(gardenPillars>=4,"missing garden pillars")
    local pt=guardian:GetPosition()
    if cfg.pillar then
        -- Start visibly off the ram line. Only the actor may move into
        -- cover; no fake obstacles, forced collisions or forced headings.
        for _,post in ipairs(posts) do
            local dir=(post:GetPosition()-pt):GetNormalized()
            for _,side in ipairs({1,-1}) do
                local p=post:GetPosition()+dir*3.6+Vector3(dir.z,0,-dir.x)*6*side
                if TheWorld.Map:IsPassableAtPoint(p:Get()) and not TheWorld.Map:IsGroundTargetBlocked(p) then
                    origin=p
                    flank=post
                    out("GARDEN","flank",post.GUID,p.x,p.z,post:IsAsleep(),post.Physics:IsActive())
                    break
                end
            end
            if origin then break end
        end
        assert(origin,"no pillar flank")
    end
    for k=0,15 do
        if origin then break end
        local angle=k*math.pi/8
        local p=pt+Vector3(math.cos(angle),0,math.sin(angle))*10
        if TheWorld.Map:IsPassableAtPoint(p:Get()) and not TheWorld.Map:IsGroundTargetBlocked(p) then origin=p break end
    end
    out("GARDEN","generated",guardian.GUID,marker.GUID,gardenPillars)
elseif vault then
    assert(cfg.boss=="towers" and TheWorld:HasTag("cave") and #members==4)
    local room=assert(TheWorld.components.virtualroommanager:GetVirtualRoomSet(VIRTUALROOMSETS.VAULT))
    room:SetRoom("key1")
    local x,_,z=room:GetOrigin()
    for _,v in pairs(Ents) do
        if v.prefab=="vault_key_trial" and v:GetDistanceSqToPoint(x,0,z)<1 then
            assert(not vault.t)
            vault.t=v
        end
    end
    vault.tr=assert(vault.t).components.entitytracker
    origin=Vector3(x+6,0,z+3)
    assert(TheWorld.Map:IsPointInVaultRoom(origin:Get()))
    room:TeleportEntities({a},origin.x,0,origin.z,0)
    out("TOWER","key1",vault.t.GUID,x,z)
elseif cfg.arena=="shadow_arena" then
    assert(TheWorld:HasTag("cave") and TheWorld._wickerFixtureGate)
    local room=assert(TheWorld.components.virtualroommanager:GetVirtualRoomSet(VIRTUALROOMSETS.ATRIUM))
    room:SetRoom("boss1")
    local x,z=TheWorld.Map:GetCharlieBossArenaCenterXZ()
    origin=Vector3(x+8,0,z)
    assert(TheWorld.Map:IsPointInCharlieBossArena(origin:Get()),"missing vanilla arena")
    for _,ent in pairs(Ents) do
        if ent.prefab=="charlie_boss_trial" then trialRoom=ent break end
    end
    local queen=assert(trialRoom and trialRoom.components.entitytracker:GetEntity("charlie_boss"))
    assert(queen:IsInArena())
    room:TeleportEntities({a},origin.x,0,origin.z,0)
    if cfg.boss=="abomination" then
        -- Phase isolation: use the original transition and trial tracker.
        -- This never counts as a queen kill.
        queen:DoTaskInTime(.5,function()
            queen.sg:GoToState("death_spawn_shrouden")
        end)
    end
elseif cfg.arena=="atrium" then
    origin=assert(TheWorld._wickerFixtureGate):GetPosition()+Vector3(10,0,0)
elseif reef then
    assert(#AllPlayers==1 and AllPlayers[1]==a)
    local sp=assert(TheSim:FindFirstEntityWithTag("crabking_spawner"),"world has no king spawner")
    for v in pairs(sp.components.childspawner.childrenoutside) do
        if v.prefab=="crabking" then reef.king=v break end
    end
    local king=assert(reef.king,"world spawner has no king")
    reef.sp=sp
    assert(not king:IsAsleep() and #king.socketed==0 and king.components.health.currenthealth==12000,"not an awake, untouched king")
    for n=0,15 do
        local dir=Vector3(math.cos(n*math.pi/8),0,math.sin(n*math.pi/8))
        local pt=king:GetPosition()+dir*23
        if TheWorld.Map:IsSurroundedByWater(pt.x,0,pt.z,4.5)
            and not next(TheSim:FindEntities(pt.x,0,pt.z,6,nil,nil,{"boat","seastack","blocker"})) then
            origin,reef.dir=pt,dir break
        end
    end
elseif sea then
    sea.m=assert(TheWorld.components.malbatrossspawner)
    assert(#AllPlayers==1 and AllPlayers[1]==a and not sea.m:OnSave().activeguid)
    -- Choose by physical clearance only. Never query the shuffled spawn list.
    for _,site in pairs(Ents) do
        if site.prefab=="oceanfish_shoalspawner" then
            local q=site:GetPosition()
            for n=0,7 do
                local dir=Vector3(math.cos(n*math.pi/4),0,math.sin(n*math.pi/4))
                local p=q+dir*24
                local clear=not next(TheSim:FindEntities(p.x,0,p.z,23,nil,nil,{"BLOCKER","seastack","boat"}))
                    and not next(TheSim:FindEntities(p.x,0,p.z,21,{"oceanshoalspawner"}))
                if clear then
                    for d=0,28,4 do
                        local pt=q+dir*d
                        for i=-2,2 do
                            if not TheWorld.Map:IsOceanAtPoint(pt.x+dir.z*4*i,0,pt.z-dir.x*4*i,false) then clear=false break end
                        end
                    end
                end
                if clear then origin,sea.site,sea.dir=p,site,dir break end
            end
            if origin then break end
        end
    end
    assert(sea.site,"no navigable natural shoal")
    assert(not sea.site:IsAsleep(),"dormant shoal in a clientless world")
elseif ice then
    ice.m=assert(TheWorld.components.sharkboimanager)
    -- Wait below for the world's own asynchronous site search.
    origin=Vector3(0,0,0)
elseif ocean then
    local map=TheWorld.Map
    local w,h=map:GetSize()
    for x=12,w-12,8 do
        for y=12,h-12,8 do
            local px,_,pz=map:GetTileCenterPoint(x,y)
            local ok=true
            for i=-5,5 do
                for k=-5,5 do
                    if not map:IsOceanAtPoint(px+i*4,0,pz+k*4,false) then ok=false break end
                end
                if not ok then break end
            end
            if ok then origin=Vector3(px,0,pz) break end
        end
        if origin then break end
    end
else
    for _,n in ipairs(TheWorld.topology.nodes) do
        local p=Vector3(n.x,0,n.y)
        if open(p) then origin=p break end
        if cfg.shore then
            for i=0,7 do
                local t=i*math.pi/4
                local pt=p+Vector3(math.cos(t),0,math.sin(t))*16
                if open(pt) then origin=pt break end
            end
            if origin then break end
        end
    end
end
assert(origin,"no open arena")
assert(not cfg.shore or shoreSample,"coast was not observed")
local function place(name,pt)
    local obj=assert(SpawnPrefab(name),"missing prefab "..name)
    obj.entity:SetCanSleep(false)
    obj.Transform:SetPosition(pt:Get())
    return obj
end
TheWorld:PushEvent("ms_setseason",cfg.season or "autumn")
local phase=cfg.cavePhase or cfg.phase or "day"
local nightSegs=cfg.nightSegs or 5
TheWorld:PushEvent("ms_setclocksegs",cfg.cycle and {day=15-nightSegs,dusk=1,night=nightSegs} or {[phase]=16})
TheWorld:PushEvent("ms_setphase",phase)
if cfg.newMoon then TheWorld:PushEvent("ms_setmoonphase",{moonphase="half",iswaxing=true}) end
TheWorld:PushEvent("ms_forceprecipitation",cfg.rain==true)
if cfg.arena=="ice_proxy" then
    local ice=assert(TheWorld.components.oceanicemanager)
    for i=-5,5 do for k=-5,5 do ice:CreateIceAtPoint(origin.x+4*i,0,origin.z+4*k) end end
elseif reef then
    reef.order=a:GetPosition()
    reef.boat=place("boat",origin)
    for i,name in ipairs({"anchor","winch","lightning_rod"}) do
        local t=i*2*math.pi/3
        local pt=origin+Vector3(math.cos(t),0,math.sin(t))*2.1
        assert(TheWorld.Map:CanDeployRecipeAtPoint(pt,AllRecipes[name],0,a),name.." cannot be installed")
        reef[name]=place(name,pt)
    end
    if cfg.rocks then
        for _,offset in ipairs({-8,8}) do
            local pt=origin+Vector3(reef.dir.z,0,-reef.dir.x)*offset
            assert(TheWorld.Map:IsOceanAtPoint(pt:Get()))
            place("seastack",pt)
        end
    end
elseif sea then
    sea.boat=place("boat",origin)
    sea.anchor=place("anchor",origin+Vector3(1.7,0,.6))
    sea.order=a:GetPosition()
    local point=origin+Vector3(-1.65,0,-.6)
    assert(TheWorld.Map:CanDeployRecipeAtPoint(point,AllRecipes.lightning_rod,0,a),"rod placement unavailable")
    sea.rod=place("lightning_rod",point)
    if cfg.rocks then
        for _,offset in ipairs({-9,9}) do
            place("seastack",origin-sea.dir*13+Vector3(sea.dir.z,0,-sea.dir.x)*offset)
        end
    end
elseif ocean then
    place("boat",origin)
elseif moon then
    local pt=origin+Vector3(-8,0,0)
    moon.link=place("moon_altar_link",pt)
    moon.site=place("moon_device_construction2",pt)
elseif cfg.boss=="champion" then
    place("moon_altar",origin+Vector3(-6,0,0))
end
if cfg.rocks and not reef and not sea and not herd and not ice then
    for _,z in ipairs({-7,7}) do
        place(cfg.arena=="ocean" and "seastack" or "rock1",origin+Vector3(-4,0,z))
    end
end
if phase=="night" and not moon and not reef and not sea and not ice and not site and not vault and not roost and not herd and not wormTest and not capTest and not junk and not prison and not cfg.hive and not cfg.lavaField and not cfg.fossils and not garden and cfg.arena~="atrium" and not trialRoom then
    local lamp=place("lantern",origin)
    if lamp.components.machine then lamp.components.machine:TurnOn() end
end

local inv=a.components.inventory
local KIT=cfg.kit or BOSS.kit or {"hambat","nightsword","nightsword","armorruins","armorruins","armorruins","armorruins",
    "ruinshat","ruinshat","ruinshat","ruinshat","cane","yellowamulet","minerhat"}
local FOOD=cfg.food or {perogies=30}
local BOOKS=cfg.books or ((cfg.boss=="champion" or reef) and {} or {"book_sleep"})
local function stock()
    assert(not (cfg.wagBundle or cfg.wagWrap or cfg.wagDarts),"retired arena supplies")
    local function allowed(name)
        if name=="houndstooth_blowpipe" then return (cfg.boss=="abomination" or cfg.boss=="charlie_boss") and cfg.pipeTeeth~=nil end
        if name=="voidcloth_boomerang" then return cfg.boss=="charlie_boss" end
        if name=="firestaff" then return cfg.boss=="mutateddeerclops" end
        return require("wicker_combat_gear").Allowed(name)
    end
    for _,items in ipairs({KIT,BOOKS,cfg.worn or {}}) do
        for _,name in ipairs(items) do assert(allowed(name),"forbidden item in kit: "..name) end
    end
    for name in pairs(FOOD) do assert(allowed(name),"forbidden consumable: "..name) end
    for _,slot in pairs(EQUIPSLOTS) do
        local old=inv:GetEquippedItem(slot)
        if old and slot~=EQUIPSLOTS.BEARD then inv:RemoveItem(old,true):Remove() end
    end
    for _,item in ipairs(inv:FindItems(function() return true end)) do
        inv:RemoveItem(item,true):Remove()
    end
    local loaded=false
    local function give(name)
        local item=SpawnPrefab(name)
        assert(item,"unknown item: "..name)
        if cfg.antTribute and name=="heatrock" then item.components.temperature:SetTemperature(-15) end
        if name=="houndstooth_blowpipe" then
            assert(not loaded and allowed(name) and cfg.pipeTeeth>0)
            local tooth=assert(SpawnPrefab("houndstooth"))
            assert(cfg.pipeTeeth<=tooth.components.stackable.maxsize)
            tooth.components.stackable:SetStackSize(cfg.pipeTeeth)
            local box=item.components.container
            box:GiveItem(tooth,1)
            assert(box:GetItemInSlot(1)==tooth and item.components.weapon.projectile=="houndstooth_proj")
            loaded=true
        end
        if sea and name=="oceanfishingrod" then
            local box=item.components.container
            box:GiveItem(assert(SpawnPrefab(cfg.bobber)),1)
            box:GiveItem(assert(SpawnPrefab(cfg.spinner)),2)
            assert(box.slots[1].prefab==cfg.bobber and box.slots[2].prefab==cfg.spinner)
        end
        local before=select(2,inv:Has(name,1))
        inv:GiveItem(item)
        assert(select(2,inv:Has(name,1))==before+1,"kit exceeds inventory: "..name)
    end
    -- Travel gear is already on when she enters the room. No extra
    -- inventory slots and no gear replacement after the clock starts.
    for _,name in ipairs(cfg.worn or {}) do
        local item=assert(SpawnPrefab(name))
        local eq=assert(item.components.equippable,"not wearable: "..name)
        assert(not inv:GetEquippedItem(eq.equipslot) and not eq:IsRestricted(a),"slot conflict: "..name)
        inv:Equip(item)
        assert(inv:GetEquippedItem(eq.equipslot)==item,"cannot equip "..name)
    end
    if cfg.wagWrap then war.carrier,war.loose=a,{} end
    local cages={}
    for _,name in ipairs(KIT) do
        if site and name:find("^gestalt_cage_filled") then cages[#cages+1]=name else give(name) end
    end
    assert((cfg.bombs or 0)==0,"unsupported combat supplies")
    assert((cfg.darts or 0)==0 and (not cfg.pipeTeeth or loaded),"invalid missile stock")
    for name,n in pairs(FOOD) do
        for _=1,n do give(name) end
    end
    for _,name in ipairs(BOOKS) do give(name) end
    for _,name in ipairs(cages) do give(name) end
end
local function supplies()
    local food,healing=0,0
    for _,item in ipairs(inv:FindItems(function(i) return i.components.edible~=nil end)) do
        local n=item.components.stackable and item.components.stackable:StackSize() or 1
        food=food+n
        healing=healing+n*math.max(0,item.components.edible.healthvalue or 0)
    end
    local books=0
    for _,book in ipairs(inv:FindItems(function(i) return i:HasTag("book") end)) do
        books=books+(book.components.finiteuses and book.components.finiteuses:GetUses() or 0)
    end
    return food,healing,books
end


-- Snapshot the actual inventory after the native handoff, not the
-- launcher's shopping list. FindItems includes equipped pieces and stacks.
local function remaining()
    local kit={charges=0,bombs=0,pies=0,drinks=0,salads=0,kits=0,berries=0,sword=0,head=0,body=0}
    local foods={leafymeatsouffle="salads",voidcloth_kit="kits",bomb_lunarplant="bombs",dragonpie="pies",vegstinger="drinks",wormlight="berries"}
    for _,i in ipairs(inv:FindItems(function() return true end)) do
        local c=i.components
        local key=foods[i.prefab]
        if key then
            kit[key]=kit[key]+(c.stackable and c.stackable:StackSize() or 1)
        elseif c.finiteuses and i.prefab=="orangestaff" then
            kit.charges=kit.charges+c.finiteuses:GetUses()
        elseif c.finiteuses and i.prefab=="sword_lunarplant" then
            kit.sword=kit.sword+c.finiteuses:GetUses()
        elseif c.equippable and c.armor then
            local slot=c.equippable.equipslot
            if slot==EQUIPSLOTS.HEAD then kit.head=kit.head+c.armor.condition end
            if slot==EQUIPSLOTS.BODY then kit.body=kit.body+c.armor.condition end
        end
    end
    local fields={}
    for _,key in ipairs({"charges","bombs","pies","drinks","salads","berries","kits","sword","head","body"}) do
        fields[#fields+1]="carry_"..key.."="..math.floor(kit[key])
    end
    return table.concat(fields," ")
end


local function boss()
    if current and current.targets then
        for _,v in ipairs(current.targets) do
            if v:IsValid() and v.components.health and not v.components.health:IsDead() then return v end
        end
        return
    end
    local best
    local c=a:GetPosition()
    for _,v in ipairs(TheSim:FindEntities(c.x,0,c.z,80,{"_combat"})) do
        local stage=CHAIN[v.prefab]
        if stage and not v.components.health:IsDead() and (not best or stage>CHAIN[best.prefab]) then best=v end
    end
    return best
end

-- A candidate can start and finish on an empty marked area between
-- two polls. Learning.OrderStarted stamps the same order at admission.
-- Retain that exact object, never infer promotion from an empty queue.
local function observeOrder(j)
    local o=j.deferredOrder
    if not o or o.id~=j.deferredID or a.components.health:IsDead() then return end
    local head=owner.playerOrder and owner.playerOrder.id==o.id
    if not head and not (o.startedAt and not j.alreadyStarted) then return end
    if owner.lastCommitment and owner.lastCommitment~=j.previousRelease and owner.lastCommitment.reason=="victory" then
        j.promoted=true
    else
        j.earlyOrder=true
    end
end

local twins=cfg.boss=="twins"
local function twinHP(j,n)
    local v=j.targets and j.targets[n]
    if not v then return -1 end
    if j.down[v] then return 0 end
    return v:IsValid() and v.components.health.currenthealth or -1
end

local function scionRewards(j)
    local d=j.scionLoot
    return d and d.lunar_seed==5 and d.chesspiece_wagboss_lunar_sketch==1
        and d.wagstaff_item_1==1 and d.wagstaff_item_2==1 or false
end

local function finish(j,outcome)
    if j.done then return end
    j.done=true
    if j.auditChest then j.auditChest() end
    observeOrder(j)
    if outcome=="win" then
        for target in pairs(j.bound) do
            if not j.hit[target] then outcome="unattributed" break end
        end
    end
    if outcome=="win" and cfg.cageProof then
        if not (j.coreFull and j.coreHits and not j.coreOther and j.picked and j.newCage and j.picked==j.newCage.GUID
            and j.commit=="lunar_revenant" and j.coreVictory) then outcome="missing_cage"
        elseif cfg.revenantSite and not (j.delivered==j.picked and j.installed and j.perimeter and j.trades==7
            and j.warPlaced==7 and j.warMission=="celestial_C098") then outcome="missing_installation" end
    end
    if cfg.guideBox then
        j.boxDone=j.switchOrder and j.switchOrder.summoned and not j.missedOrder or false
        if cfg.huntBox then
            local o=j.switchOrder
            local released=owner.playerOrder~=o
            j.huntDone=o.boxWon==true and released and o.boxNights==(j.returns or 0)+1
            out("BOX","hunt",o.id,o.boxNights or 0,o.boxWon or false,released)
            j.boxDone=j.boxDone and j.huntDone
        end
        j.boxSolo=(j.boxDeaths or 0)==(twins and 2 or 1) and not j.badEye
        out("BOX","end",j.box.GUID,j.boxDone,j.boxSolo,j.boxCooldown or false,j.dropped or false)
        if outcome=="win" and not (j.boxDone and j.boxSolo) then outcome="unconfirmed_box" end
    end
    if cfg.antTribute then
        j.antClear=j.tributeOK and j.angry and j.antTarget and antHome.killed and j.huntMarked and j.surface==antTrader
        out("SAND","end",antHome.GUID,antTrader.GUID,antHome.killed==true)
        if outcome=="win" and not j.antClear then outcome="unconfirmed_tribute" end
    end
    if outcome=="win" and cfg.hunt and not (j.hunt and j.huntMarked and (j.hunt.kills or 0)>0) then
        outcome="unconfirmed_hunt"
    end
    if outcome=="win" and cfg.pillar and not (j.shakes and j.ramStuns and j.pillarStun) then outcome="missing_pillar_stun" end
    if outcome=="win" and cfg.capChest and (not j.chest or j.badSupply or not j.visits) then outcome="unverified_supply" end
    if outcome=="win" and cfg.adds and (cfg.capGuard or cfg.guideBox or cfg.surfaceProof or site or cfg.boss=="mutatedwarg" or cfg.boss=="moose" or cfg.boss=="spiderqueen" or cfg.boss=="bearger" or cfg.boss=="deerclops")
        and not j.ownHound then outcome="unconfirmed_guard" end
    if outcome=="win" and cfg.bearCakes and (j.season=="winter" or j.season=="spring")
        and (not j.yawnMeals or j.yawnMiss or j.knocked) then outcome="unguarded_yawn" end
    if outcome=="win" and cfg.atriumRitual and not (j.socket and j.placed and j.mounds==1 and j.repairs==7
        and j.fed and j.raised and j.fatal and not j.foreign and not j.amulet and j.packed==3
        and j.atrium and j.missionKill and j.commit=="ancient_fuelweaver" and owner.lastCommitment
        and owner.lastCommitment.reason=="victory") then outcome="incomplete_atrium" end
    if outcome=="win" and cfg.raiseStalker and not (j.initial==8 and j.placed and j.mounds==1 and j.repairs==7
        and j.fed and j.raised and j.led and not inv:Has("fossil_piece",1)) then outcome="unconfirmed_ritual" end
    if outcome=="win" and moon and not (j.paid and j.device and j.orb and j.shell and j.moonMined and j.ownedCount==4
        and (not cfg.moonHound or j.ownHound)
        and j.pieceCount==6 and j.worldDelta==1 and j.bossEvent and not j.badMoon and j.fatalCount==3 and j.stage==3
        and j.commit=="celestial_champion" and owner.lastCommitment and owner.lastCommitment.reason=="victory") then
        outcome="incomplete_moon"
    end
    if outcome=="win" and reef and not (j.commit=="crabking" and j.nativeKing and j.trades==9 and j.armed and j.zero and j.deathState
        and j.fatal and not j.foreign and j.killed and j.rows>0 and j.pearlOwned and j.hoisted and j.stowed
        and j.aboard and not j.leaking and j.hull>0 and owner.lastCommitment and owner.lastCommitment.reason=="victory") then
        outcome="incomplete_reef"
    end
    if outcome=="win" and sea and not (j.commit=="malbatross" and j.nativeBird and j.ownBird and j.fatal and not j.foreign
        and j.rows>0 and j.crossed and j.killed and j.billOwned and j.aboard and not j.leaking and j.hull>0
        and (not cfg.leak or j.patched) and owner.lastCommitment and owner.lastCommitment.reason=="victory") then
        outcome="incomplete_shoal"
    end
    if outcome=="win" and ice and not (j.commit=="sharkboi" and j.fished==3 and j.iced==3 and j.spawned and j.fought
        and j.surrender and j.trader and not j.foreign and j.iceOwn and j.shark and j.shark:IsValid()
        and (not cfg.iceTrade or j.exchange and j.bootOwned) and owner.lastCommitment and owner.lastCommitment.reason=="victory")
        then outcome="incomplete_frostjaw" end
    if outcome=="win" and cfg.wagGuard and not j.guardDuring then outcome="unconfirmed_guard" end
    if outcome=="win" and war and not (j.activated and j.inArena and j.startRobot and j.core and j.perimeter
        and j.warDown and j.nextWar and j.legs==3 and j.dropped and not j.badWar and not j.foreign and j.commit=="wagboss_robot"
        and (not cfg.wagBuild or j.trades==7 and j.warPlaced==7 and j.warMission=="celestial_C101")
        and (not cfg.wagChain or j.scionDead and j.unlocked and j.endedWar and scionRewards(j)
            and owner.lastCommitment and owner.lastCommitment.reason=="victory")) then outcome="incomplete_robot" end
    if outcome=="win" and vault and not (j.charges==4 and j.count==4 and #j.targets==4 and j.towerHits
        and (j.counter or j.blastsTower==4) and not j.foreign and not j.badTower and j.dropped and j.commit=="towers"
        and owner.lastCommitment and owner.lastCommitment.key=="towers" and owner.lastCommitment.reason=="victory"
        and (not cfg.vaultKey or j.vaultKey and j.sockets==4)) then outcome="incomplete_towers" end
    if outcome=="win" and roost and not (j.resident and j.batFull and j.batHits and j.counter
        and not j.foreign and not j.badBat and j.batOwned and j.count==#j.targets and j.count>0
        and (cfg.boss=="bat_boss" and not j.converted or cfg.boss=="bat_boss_shadow" and j.converted)
        and j.commit==cfg.boss and owner.lastCommitment and owner.lastCommitment.reason=="victory") then outcome="incomplete_bat" end
    if outcome=="win" and herd and not (j.rockFull and j.own and j.fatal and not j.foreign and j.counter and j.rockOwned
        and (cfg.boss=="rocky_boss" and j.normal==j.last or j.converted and j.successor==j.last)
        and j.commit==cfg.boss and owner.lastCommitment and owner.lastCommitment.reason=="victory") then outcome="incomplete_rock" end
    if outcome=="win" and wormTest and not (j.wave and j.full and j.wormFull and j.redirect and j.fatal and not j.foreign
        and j.wormOwned and (cfg.boss=="worm_boss" and j.last==j.normal or j.converted and j.last==j.successor)
        and j.commit==cfg.boss and owner.lastCommitment and owner.lastCommitment.reason=="victory") then outcome="incomplete_worm" end
    if outcome=="win" and capTest and not (j.chopped and j.emerged and j.fatal and not j.foreign and j.capKilled
        and j.toadOwned and j.dropped and j.respawn and j.resisted and j.commit==cfg.boss and owner.lastCommitment
        and owner.lastCommitment.key==cfg.boss and owner.lastCommitment.reason=="victory"
        and (cfg.boss=="toadstool_dark")== (j.poisoned or false)) then outcome="unconfirmed_toad" end
    if outcome=="win" and junk and not (j.uncovered and j.picks==3 and j.counter and j.fatal and not j.foreign
        and j.dropped and j.scrapOwned and j.commit=="daywalker2" and owner.lastCommitment
        and owner.lastCommitment.key=="daywalker2" and owner.lastCommitment.reason=="victory") then
        outcome="unconfirmed_scrap"
    end
    if outcome=="win" and prison and not (not j.amulet and j.chain and j.mined==3 and j.leeches==3 and j.slams and j.shattered>=2
        and j.fatal and not j.foreign and j.resisted and j.dropped and j.prisonOwned and j.commit=="daywalker"
        and owner.lastCommitment and owner.lastCommitment.key=="daywalker" and owner.lastCommitment.reason=="victory") then
        outcome="unconfirmed_prison"
    end
    if outcome=="win" and cfg.hive and not (j.hammers and j.hiveSummon and j.guards and j.guards>=4 and j.safe and j.guardKills==j.guards
        and j.fatal and not j.foreign and j.dropped and j.hiveOwned and j.bossHealing==0 and j.commit=="beequeen"
        and owner.lastCommitment and owner.lastCommitment.key=="beequeen" and owner.lastCommitment.reason=="victory") then
        outcome="unconfirmed_hive"
    end
    if outcome=="win" and cfg.lavaField and not (j.fatal and j.dropped and not j.foreign and j.resisted
        and j.engaged and (j.larvae or 0)>=15 and (j.ends or 0)==j.larvae and j.bossHealing==0
        and (j.resets or 0)==0 and j.commit=="dragonfly" and owner.lastCommitment
        and owner.lastCommitment.key=="dragonfly" and owner.lastCommitment.reason=="victory") then
        outcome="unconfirmed_dragonfly"
    end
    if outcome=="win" and cfg.fossils and not (j.placed and j.mounds==1 and j.repairs==7 and j.fed and j.raised
        and j.fatal and j.deathNight and j.heartPicked and j.fossilsRecovered and j.dropped and not j.foreign
        and (not cavern or j.cavern and j.resisted) and j.commit==cfg.boss
        and owner.lastCommitment and owner.lastCommitment.key==cfg.boss and owner.lastCommitment.reason=="victory") then
        outcome="unconfirmed_fossils"
    end
    if outcome=="win" and cfg.stash and not (j.antler and j.wrong and not j.antler:IsValid()
        and j.firstDown and j.firstHit and j.secondHit and j.rez and j.deerOK and not j.deerHit and not j.enraged
        and j.keyPicked and j.unlock and j.dropped and j.commit=="klaus"
        and owner.lastCommitment and owner.lastCommitment.key=="klaus" and owner.lastCommitment.reason=="victory") then
        outcome="unconfirmed_stash"
    end
    if outcome=="win" and garden and not (j.guardian and j.guardianAwake and j.foughtBack and j.missionKill and j.site and j.hornPicked and j.opened and j.keyTaken
        and owner.lastCommitment and owner.lastCommitment.key=="minotaur" and owner.lastCommitment.reason=="victory"
        and j.commit=="minotaur" and j.guardianHit) then outcome="incomplete_guardian" end
    if outcome=="win" and cfg.newMoon and not (j.hammer and j.heartPicked and j.dropped and not j.badChain
        and table.concat(j.chessKills,",")=="shadow_knight:1,shadow_bishop:2,shadow_rook:3"
        and #j.targets==3 and j.commit=="chess" and owner.lastCommitment and owner.lastCommitment.key=="chess"
        and owner.lastCommitment.reason=="victory") then outcome="incomplete_chess" end
    if outcome=="win" and (cfg.returnNight or cfg.resumeBox and j.departHP) and not (j.returnTime and j.returnHit and not j.waitForNight) then outcome="no_return_clear" end
    if outcome=="win" and cfg.surfaceProof and not (j.surfaceFull and j.surfaceFatal and j.surfaceHits and not j.surfaceOther) then
        outcome="unverified_surface"
    end
    if outcome=="win" and cfg.mutantProof and not (j.mutantFull and j.mutantFatal and j.mutantHits and not j.mutantOther) then
        outcome="unverified_mutant"
    end
    if outcome=="win" and j.environmentMismatch then outcome="invalid_environment" end
    if outcome=="win" and cfg.checkQueen and not (j.queenDown and j.successor and j.nativeRoom
        and (not cfg.shadowChain or j.stage==2 and j.last==j.successor)) then outcome="incomplete_queen" end
    if outcome=="win" and BOSS.finale and ((j.ownStomps or 0)~=12 or (j.stomps or 0)~=12 or not j.finishedEye
        or not owner.lastCommitment or owner.lastCommitment.reason~="victory") then outcome="incomplete_eye" end
    if outcome=="win" and cfg.checkFinale and not j.event then outcome="missing_event" end
    if outcome=="win" and cfg.checkFinale and not (owner.missionEvents and owner.missionEvents.ms_defeated_shrouden) then outcome="missing_fact" end
    if outcome=="win" and cfg.startStage and cfg.startStage>1 then outcome="stage_clear" end
    -- The runner owns one fresh world per fight. Never remove a live
    -- opponent from within a death callback to tidy up a trial.
    local food,healing,books=supplies()
    -- Death drops inventory before healthdelta. Do not count drops as meals.
    if outcome=="dead" and j.beforeDrop then food,healing,books=unpack(j.beforeDrop) end
    local parts={}
    for name,n in pairs(j.byMove) do parts[#parts+1]=name..":"..string.format("%.0f",n) end
    table.sort(parts)
    local phases={}
    for stage=1,3 do
        local p=j.phase[stage]
        if p then phases[#phases+1]=string.format("p%d=%.0fs/hp%.0f/hits%d/given%d",stage,(p.until_ or GetTime())-p.at,p.lost,p.taken,p.given) end
    end
    local receipt={j.index,"boss="..cfg.boss,"arena="..tostring(cfg.arena),"scene="..tostring(cfg.scene),
        "hunt_marked="..tostring(j.huntMarked or false),"hunt_kills="..(j.hunt and j.hunt.kills or 0),
        "native_room="..tostring(j.nativeRoom or false),"own_stomps="..(j.ownStomps or 0),
        "queen_down="..tostring(j.queenDown~=nil),"successor="..tostring(j.successor~=nil),
        "queen_time="..(j.queenDown and string.format("%.1f",j.queenDown-j.start) or "-"),
        j.carry or "carry=none",
        "cover_entries="..(j.coverEntries or 0),"cover_recoveries="..(j.recoveries or 0),
        "order_promoted="..tostring(j.promoted or false),
        "order_early="..tostring(j.earlyOrder or false),
        "beam_count="..(j.beams or 0),"beam_sanity_min="..(j.minBeamSanity and math.floor(j.minBeamSanity) or "-"),
        "beam_no_charge="..(j.noStaff or 0),"beam_low_sanity="..(j.lowMind or 0),
        "last_beam_charges="..(j.lastCharges or "-"),"last_beam_drinks="..(j.lastDrinks or "-"),"last_beam_salads="..(j.lastSalads or "-"),
        "bombs="..(cfg.bombs or 0),"bomb_shots="..(j.bombShots or 0),"bomb_hits="..(j.bombHits or 0),
        "darts="..(cfg.darts or 0),"dart_shots="..(j.dartShots or 0),"pipe_shots="..(j.pipeShots or 0),"pipe_hits="..(j.pipeHits or 0),"boomerang_shots="..(j.boomerangShots or 0),
        "eye_final="..tostring(j.finishedEye or false),"shadow_event="..tostring(j.event or false),
        "mission_event="..tostring(j.event and owner.missionEvents and owner.missionEvents.ms_defeated_shrouden~=nil or false),
        "mission_kill="..tostring(j.missionKill or false),"loot_confirmed="..tostring(j.dropped or false),
        "kill_time="..(j.killedAt and string.format("%.1f",j.killedAt-j.start) or "-"),
        "shore_sample="..tostring(shoreSample or "-"),
        "dark_without_helm="..tostring(j.darkWithoutHelm or false),
        "helm_protection="..tostring(j.helm or false),"native_atrium="..tostring(j.atrium or false),"season="..j.season,"phase_start="..j.startPhase,"phase_end="..TheWorld.state.phase,
        "precipitation="..tostring(j.rain or false),"defeated="..(j.count or 0),"required="..math.max(1,#members),
        "resets="..(j.resets or 0),"adds="..tostring(j.added or false),"temp_min="..math.floor(j.cold),"temp_max="..math.ceil(j.hot),"outcome="..outcome,"phase="..j.stage,"time="..string.format("%.0f",GetTime()-j.start),
        "hp_lost="..string.format("%.0f",j.lost),"lowest="..string.format("%.0f",j.lowest),
        "temp_meals="..(j.thermal or 0),"food_used="..(j.meals or 0),"food_delta="..(j.food-food),"healed="..string.format("%.0f",j.recovered or 0),
        "book_uses_delta="..(j.books-books),"dark="..tostring(j.dark or false),
        cfg.adds and "guard_own="..tostring(j.ownHound or false) or "",
        cfg.bearCakes and table.concat({"bear_cakes="..(j.yawnMeals or 0),"bear_yawns="..(j.yawnHits or 0),
            "bear_missed="..tostring(j.yawnMiss or false),"bear_sleep="..tostring(j.knocked or false)}," ") or "",
        "worn="..table.concat(cfg.worn or {},","),"kit="..table.concat(KIT,","),"books="..table.concat(BOOKS,","),"start_stage="..(cfg.startStage or 1),
        "staff_shots="..(j.staffShots or 0),"woven="..j.woven,"consumed="..j.consumed,"woven_hits="..j.wovenHits,"boss_healed="..string.format("%.0f",j.bossHealing),
        "boss_hp="..string.format("%.0f",j.bossHp or -1),"phases="..table.concat(phases,";"),
        "crimson="..tostring(j.crimson or false),"twin_manager="..tostring(j.manager and j.manager.GUID or "-"),
        "twin1_hp="..(twins and math.ceil(twinHP(j,1)) or "-"),"twin2_hp="..(twins and math.ceil(twinHP(j,2)) or "-"),
        "twin1_hit="..tostring(twins and j.targets[1] and j.hit[j.targets[1]] or false),
        "twin2_hit="..tostring(twins and j.targets[2] and j.hit[j.targets[2]] or false),
        "first_down="..tostring(j.firstDown or "-"),"returns="..(j.returns or 0),
        "returns_hit="..(j.returnsHit or 0),
        "eye_dark="..tostring(j.eyeDark or false),
        "eye_depart_hp="..tostring(j.departHP or "-"),"eye_return_hp="..tostring(j.returnHP or "-"),
        "eye_return="..tostring(j.returnTime or "-"),"eye_return_hit="..tostring(j.returnHit or false),
        "guardian_awake="..tostring(j.guardianAwake or false),"guardian_fought="..tostring(j.foughtBack or false),
        "pillar_stun="..tostring(j.pillarStun or false),
        "pillar_hits="..(j.shakes or 0),
        "lava_ice="..(j.lavaIce or 0),"lava_frozen="..(j.frozen or 0),
        "ponds="..(pondCount or 0),"lava_engaged="..tostring(j.engaged or false),"lava_attack="..tostring(j.resisted or false),
        "pillars_mined="..(j.mined or 0),"chains_broken="..tostring(j.chain or false),"leeches="..(j.leeches or 0),
        "slams="..(j.slams or 0),"shattered="..(j.shattered or 0),"stone="..(j.stone or 0),"horrorfuel="..(j.fuel or 0),
        "scrap_falls="..(j.falls or 0),
        "heap_cannon="..tostring(j.hasCannon or false),"scrap_shots="..(j.shots or 0),
        "heap_picks="..(j.picks or 0),"uncovered="..tostring(j.uncovered or false),"scrap_counter="..tostring(j.counter or false),
        "scrap_owned="..tostring(j.scrapOwned or false),"scrap_bits="..(j.bits or 0),"scrap_prize="..(j.prizeName or "-"),
        "cap_store="..tostring(j.chest~=nil),"cap_balanced="..tostring(j.chest~=nil and not j.badSupply),
        "cap_visits="..(j.visits or 0),"cap_fetched="..(j.drawn.gunpowder or 0),
        "cap_tree_stock="..(j.drawn.bomb_lunarplant or 0),"cap_flutes="..(j.drawn.panflute or 0),
        cfg.capPack and "cap_ring="..(j.ringCount or 0) or "",
        cfg.capPack and "cap_glands="..(j.warmGlands or 0) or "",
        capTest and ("cap_hits="..(j.capHits or 0).." cap_felled="..(j.ownCuts or 0).." cap_resumed="..(j.resumedCuts or 0)) or "",
        cfg.capPack and "cap_pack="..tostring(j.packOK or false) or "",
        "cap_chopped="..tostring(j.chopped or false),"cap_dark="..tostring(j.poisoned or false),
        "cave_phase="..(j.cavePhase or "-"),"bat_den="..tostring(j.resident or false),"bat_full="..tostring(j.batFull or false),
        moon and table.concat({"moon_paid="..tostring(j.paid or false),"moon_built="..tostring(j.device~=nil),
            "moon_hound="..tostring(j.ownHound or false),"moon_deaths="..j.fatalCount,"moon_solo="..tostring(not j.badMoon),"moon_event="..tostring(j.bossEvent or false),
            "moon_mined="..tostring(j.moonMined or false),"moon_count="..(j.worldDelta or 0),
            "moon_items="..(j.ownedCount or 0),"moon_pieces="..(j.pieceCount or 0)}," ") or "",
        "reef_native="..tostring(j.nativeKing or false),"reef_trades="..(j.trades or 0),"reef_armed="..tostring(j.armed or false),
        "reef_zero="..tostring(j.zero or false),"reef_death="..tostring(j.deathState or false),
        "reef_own="..tostring(j.fatal and not j.foreign or false),"reef_rows="..(j.rows or 0),"reef_hull="..(j.hull or 0),
        "reef_aboard="..tostring(j.aboard or false),"reef_leaks="..tostring(j.leaking or false),"reef_walls="..(j.walls or 0),
        "reef_pearl="..tostring(j.pearlOwned or false),"reef_hoist="..tostring(j.hoisted or false),"reef_stowed="..tostring(j.stowed or false),
        "sea_native="..tostring(j.nativeBird or false),"sea_own="..tostring(j.ownBird and j.fatal and not j.foreign or false),
        "sea_rows="..(j.rows or 0),"sea_crossed="..tostring(j.crossed or false),"sea_hooks="..(j.hooks or 0),
        "sea_bill="..tostring(j.billOwned or false),"sea_aboard="..tostring(j.aboard or false),"sea_hull="..(j.hull or 0),
        "sea_leaks="..tostring(j.leaking or false),"sea_patched="..tostring(j.patched or false),
        "ice_fish="..(j.fished or 0),"ice_count="..(j.iced or 0),"ice_casts="..(j.casts or 0),
        "ice_spawn="..tostring(j.spawned or false),"ice_fight="..tostring(j.fought or false),
        "ice_solo="..tostring(j.iceOwn and not j.foreign or false),"ice_surrender="..tostring(j.surrender or false),
        "ice_trader="..tostring(j.trader or false),"ice_trade="..tostring(j.exchange or false),
        "ice_boot="..tostring(j.bootOwned or false),"ice_start="..(j.radius or 0),"ice_end="..(ice and ice.arena.radius or 0),
        "core_full="..tostring(j.coreFull or false),"core_hits="..(j.coreHits or 0),"core_other="..tostring(j.coreOther or false),
        "core_empty="..(j.emptyID or 0),"core_new="..(j.newCage and j.newCage.GUID or 0),"core_pick="..(j.picked or 0),
        "core_give="..(j.delivered or 0),"core_installed="..tostring(j.installed or false),"core_victory="..tostring(j.coreVictory or false),
        "war_mission="..tostring(j.warMission or "-"),"war_trades="..(j.trades or 0),"war_placed="..(j.warPlaced or 0),"war_core="..tostring(j.core or false),
        "war_perimeter="..tostring(j.perimeter or false),"war_lever="..tostring(j.activated or false),
        "war_full="..tostring(j.startRobot or false),"war_inside="..tostring(j.inArena and not j.badWar or false),
        "war_kill="..tostring(j.warDown and not j.robotForeign or false),"war_successor="..tostring(j.nextWar~=nil),
        "war_rewards="..tostring(scionRewards(j)),"war_world="..tostring(j.endedWar or false),
        "war_legs="..(j.legs or 0),"war_unlock="..tostring(j.unlocked or false),"war_scion="..tostring(j.scionDead and not j.scionForeign or false),
        "tower_blasts="..(j.blastsTower or 0),
        "tower_charges="..(j.charges or 0),"tower_hits="..(j.towerHits or 0),
        "tower_counter="..tostring(vault and j.counter or false),"tower_owned="..(j.ownedParts or 0),
        "tower_fatal="..tostring(vault and j.killed and not j.foreign and not j.badTower or false),
        "tower_sockets="..(j.sockets or 0),"vault_key="..tostring(j.vaultKey or false),
        "bat_converted="..tostring(roost and j.converted or false),"bat_hits="..(j.batHits or 0),
        "bat_counter="..tostring(roost and j.counter or false),"bat_clones="..(j.clones or 0),
        "bat_fatal="..tostring(roost and j.killed and not j.foreign and not j.badBat or false),
        "bat_owned="..tostring(j.batOwned or false),"bat_attached="..(j.attached or 0),
        "bat_removed="..(j.removed or 0),"bat_stuns="..(j.stunsBat or 0),
        "bat_raised="..tostring(roost and j.raised or false),"bat_led="..tostring(roost and j.led or false),
        "rock_led="..tostring(j.led or false),"rock_assembled="..tostring(cfg.raiseStalker and j.raised or false),
        "rock_herd="..tostring(herd and herd.normal~=nil or false),"rock_full="..tostring(j.rockFull or false),
        "rock_converted="..tostring(herd and j.converted or false),"rock_mines="..(j.mined or 0),
        "rock_open="..(j.opened or 0),"rock_stuns="..(j.stuns or 0),"rock_dashes="..(j.rockDash or 0),
        "rock_counter="..tostring(herd and j.counter or false),"rock_hits="..(j.own or 0),
        "rock_fatal="..tostring(herd and j.fatal and not j.foreign or false),"rock_owned="..tostring(j.rockOwned or false),
        "worm_wave="..tostring(j.wave or false),"worm_full="..tostring(j.full and j.wormFull or false),
        "worm_converted="..tostring(j.converted or false),"worm_redirects="..(j.redirect or 0),
        "worm_fatal="..tostring(wormTest and j.fatal and not j.foreign or false),"worm_owned="..tostring(j.wormOwned or false),
        "cap_emerged="..tostring(j.emerged or false),"cap_counter="..tostring(capTest and j.resisted or false),
        "cap_kill="..tostring(j.capKilled and j.fatal and not j.foreign or false),"cap_timer="..tostring(j.respawn or false),
        "cap_owned="..tostring(j.toadOwned or false),"cap_trees="..(j.trees or 0),"cap_clear="..(j.cut or 0),
        "cap_blasts="..(j.blasts or 0),"cap_burn="..math.floor(j.burnLoss or 0),
        "cap_powder_left="..(capTest and select(2,inv:Has("gunpowder",1)) or 0),
        "cap_bombs_left="..(capTest and select(2,inv:Has("bomb_lunarplant",1)) or 0),
        "cap_kits_left="..(capTest and select(2,inv:Has("lunarplant_kit",1)) or 0),
        "cap_pies_left="..(capTest and select(2,inv:Has("dragonpie",1)) or 0),
        "cap_bandages_left="..(capTest and select(2,inv:Has("bandage",1)) or 0),
        "cap_light_left="..(capTest and select(2,inv:Has("wormlight",1)) or 0),
        "cap_clouds="..(j.clouds or 0),"cap_skins="..(j.skins or 0),
        "scrap_surrender="..tostring(junk and j.fatal and not j.foreign or false),
        "prison_amulet="..tostring(prison and j.amulet or false),
        "surrender="..tostring(prison and j.fatal and not j.foreign or false),"prison_owned="..tostring(j.prisonOwned or false),
        "hive_hammers="..(j.hammers or 0),"hive_summon="..tostring(j.hiveSummon or false),
        "guard_kills="..(j.guardKills or 0),"swarm_clear="..tostring(j.safe or false),
        "guards="..(j.guards or 0),"guard_sleeps="..(j.guardSleeps or 0),"focuses="..(j.focuses or 0),
        "screeches="..(j.screeches or 0),"honey_trails="..(j.trails or 0),"hive_jelly="..(j.jelly or 0),
        "hive_last_hit="..tostring(cfg.hive and j.fatal or false),"hive_owned="..tostring(j.hiveOwned or false),
        "lavae="..(j.larvae or 0),"lavae_ended="..(j.ends or 0),"enrages="..(j.enrages or 0),
        "flute_plays="..(j.plays or 0),"fly_sleeps="..(j.sleeps or 0),"fly_last_hit="..tostring(cfg.lavaField and j.fatal or false),
        "fly_recovered="..tostring(j.flyOwned or false),
        cfg.atriumRitual and table.concat({"gate_socket="..tostring(j.socket or false),
            "gate_solo="..tostring(j.fatal and not j.foreign or false),"gate_amulet="..tostring(j.amulet or false),
            "gate_owned="..(j.packed or 0)}," ") or "",
        "fossil_deploy="..tostring(j.placed or false),"fossil_repairs="..(j.repairs or 0),
        "fossil_heart="..tostring(j.fed or false),"resurrect="..tostring(j.raised or false),
        "cave_fossil="..tostring(j.cavern or false),"stalker_attack="..tostring(j.resisted or false),
        "stalker_last_hit="..tostring(j.fatal or false),"night_kill="..tostring(j.deathNight or false),
        "fossil_drops="..(j.fossilDrops or 0),"fossil_recovered="..tostring(j.fossilsRecovered or false),
        "sack_summon="..tostring(j.wrong and not j.antler:IsValid() or false),
        "klaus_first="..tostring(j.firstDown and j.firstHit or false),"klaus_second="..tostring(j.rez and j.secondHit and j.killed or false),
        "deer_safe="..tostring(j.deerOK and not j.deerHit and not j.enraged or false),
        "fire_circles="..(j.deer_fire_circle or 0),"ice_circles="..(j.deer_ice_circle or 0),"krampus="..(j.krampus or 0),
        "sack_key="..tostring(j.keyPicked or false),"sack_open="..tostring(j.unlock or false),"bundles="..(j.bundles or 0),
        "garden_pillars="..(gardenPillars or 0),"guardian_hit="..tostring(j.guardianHit or false),
        "guardian_horn="..tostring(j.hornPicked or false),"guardian_chest="..tostring(garden and j.opened or false),
        "guardian_key="..tostring(j.keyTaken or false),"guardian_rams="..(j.rams or 0),
        "guardian_stuns="..(j.ramStuns or 0),"guardian_leaps="..(j.leaps or 0),"guardian_misses="..(j.misses or 0),
        "new_moon="..tostring(j.moon or false),"hammered="..tostring(j.hammer or false),
        "chess_order="..(j.chessKills and table.concat(j.chessKills,",") or "-"),"heart_picked="..tostring(j.heartPicked or false),
        "box_hunt="..tostring(j.huntDone or false),"guide_box="..tostring(j.boxOn or false),"box_done="..tostring(j.boxDone or false),"box_solo="..tostring(j.boxSolo or false),
        "terrarium_spawn="..tostring(j.boxSpawn or "-"),"box_cooldown="..tostring(j.boxCooldown or false),
        "eye_transform="..tostring(j.eyeTransform or "-"),"mouth_charges="..(j.eyeCharges or 0),"mini_hits="..(j.eyeHits or 0),
        "lost_by="..table.concat(parts,","),"commit="..tostring(j.commit),"commit_end="..tostring(owner.lastCommitment and owner.lastCommitment.reason),
        "insert="..tostring(j.insert),"stomps="..tostring(j.stomps or 0),"dealt="..(function()
            local parts={}
            for k,d in pairs(j.dealt or {}) do parts[#parts+1]=string.format("%s:%d/%.0f",k,d.n,d.dmg) end
            table.sort(parts)
            return table.concat(parts,",")
        end)(),"steps="..table.concat(j.steps,",")}
    -- Console lines truncate near 4 KiB. Exclude other arenas' counters
    -- from the island receipt and island counters elsewhere.
    if cfg.antTribute then
        table.insert(receipt,5,"ant_tribute="..tostring(j.antClear or false))
    end
    if cfg.cropSpawn then
        table.insert(receipt,5,"crop_spawn="..tostring(j.cropLord~=nil and j.cropLord==j.surface))
        table.insert(receipt,6,"crop_fruit="..tostring(j.cropProof or false))
    end
    if cfg.mooseNest then
        table.insert(receipt,5,"nest_bound="..tostring(j.nest and j.nest.link or false))
        table.insert(receipt,6,"nest_kills="..(j.nest and j.nest.kills or 0))
        table.insert(receipt,7,"spin_miss="..(j.nest and j.nest.miss or 0))
        table.insert(receipt,8,"spin_hit="..(j.nest and j.nest.hit or 0))
    end
    if cfg.surfaceProof then
        table.insert(receipt,5,"surface_full="..tostring(j.surfaceFull or false))
        table.insert(receipt,6,"surface_fatal="..tostring(j.surfaceFatal or false))
        table.insert(receipt,7,"surface_hits="..(j.surfaceHits or 0))
        table.insert(receipt,8,"surface_other="..(j.surfaceOther or 0))
    end
    if cfg.wagBundle then
        table.insert(receipt,5,"war_packed_bombs="..(war.packageBombs or 0))
        table.insert(receipt,6,"war_packed_casts="..(war.packageCasts or 0))
        table.insert(receipt,7,"war_sealed="..(war.packed or 0))
    end
    if cfg.wagGuard then
        if cfg.wagDelay then
            table.insert(receipt,5,"war_delay="..string.format("%.2f",j.guardDelay or -1))
        end
        if cfg.wagDarts then
            table.insert(receipt,5,"war_darts="..(j.guardDarts or 0))
        end
        table.insert(receipt,5,"war_guard="..(j.guardDuring and cfg.wagGuard or "missed"))
    end
    if cfg.wagDarts then
        table.insert(receipt,5,"war_last_casts="..(j.warCasts or 0))
        table.insert(receipt,5,"war_empty="..tostring(j.noCast or false))
    end
    if cfg.wagClimate then
        table.insert(receipt,5,"war_thermal="..(j.warThermal or 0))
        table.insert(receipt,6,"war_doses="..(j.warDoses or 0))
        table.insert(receipt,7,"war_last_casts="..(j.warCasts or 0))
        table.insert(receipt,8,"war_empty="..tostring(j.noCast or false))
    end
    if cfg.mutantProof then
        table.insert(receipt,5,"mutant_full="..tostring(j.mutantFull or false))
        table.insert(receipt,6,"mutant_fatal="..tostring(j.mutantFatal or false))
        table.insert(receipt,7,"mutant_hits="..(j.mutantHits or 0))
        table.insert(receipt,8,"mutant_other="..(j.mutantOther or 0))
        table.insert(receipt,9,"mutant_burn="..(j.mutantBurn or 0))
        table.insert(receipt,10,"mutant_glands="..(j.warmGlands or 0))
    end
    local filtered,other={},false
    for _,entry in ipairs(receipt) do
        local key=tostring(entry):match("^(%w+)")
        if key=="crimson" then other=true elseif key=="lost" then other=false end
        if key=="ice" and entry:find("^ice_circles=") then key="circles" end
        if cfg.boss=="charlie_boss" or cfg.boss=="abomination" then
            -- A long chain loadout pushed the tail of TRIAL past
            -- the console's 4 KiB limit. All shadow fields precede
            -- crimson. Keep the shared damage and commitment tail.
            if not other then filtered[#filtered+1]=entry end
        elseif cfg.capPack then
            if not other or key=="cap" then filtered[#filtered+1]=entry end
        elseif cfg.cageProof then
            if not other or key=="core" or key=="war" then filtered[#filtered+1]=entry end
        elseif key=="core" then
            -- Cage evidence belongs only to a Revenant trial.
        elseif cfg.surfaceProof or cfg.mutantProof or cfg.atriumRitual or cfg.bearCakes or cfg.boss=="moose" or cfg.boss=="spiderqueen" then
            -- Preserve the commitment and inventory evidence before the log line cap.
            if not other or key=="gate" or key=="fossil" or key=="resurrect" or key=="stalker" then
                filtered[#filtered+1]=entry
            end
        elseif key=="moon" and moon or key=="reef" and reef or key=="ice" and ice or key=="war" and war or key=="sea" and sea
            or key~="moon" and key~="reef" and key~="war" and key~="ice" and key~="sea"
                and (not (moon or reef or war or ice or sea) or not other) then
            filtered[#filtered+1]=entry
        end
    end
    -- Keep this outside TRIAL, which may reach the console line limit.
    -- Count attempted attacks separately from hit/redirect notifications.
    local attacks={}
    for key,n in pairs(j.attackWeapons or {}) do attacks[#attacks+1]=key..":"..n end
    table.sort(attacks)
    out("WEAPONS",#attacks>0 and table.concat(attacks,",") or "-")
    out("TRIAL",unpack(filtered))
    current=nil
    out("SUMMARY","trials=1",outcome=="win" and "wins=1" or "wins=0")
    if not cfg.watchJunk or outcome~="win" then TheSim:SetTimeScale(1) end
    out("DONE")
end

-- Reproduce the two bindings in moosespawner:DoHardSpawn. Advance the egg
-- timer and stage five prior calls for an already alert nest. SGmooseegg hatches the brood and binds its guardian.
local function hatchNest(j,mother)
    local egg=place("mooseegg",mother:GetPosition()+Vector3(4,0,0))
    mother.components.entitytracker:TrackEntity("egg",egg)
    egg.components.entitytracker:TrackEntity("mother",mother)
    j.nest={egg=egg,children={},count=0,kills=0}
    local n=j.nest
    if cfg.nestRod then
        -- Prepare one fixed rod along the retreat, before combat.
        for dx=44,4,-4 do
            local spot=origin+Vector3(dx,0,8)
            if TheWorld.Map:IsPassableAtPoint(spot:Get()) then
                local rod=place("lightning_rod",spot)
                n.rod=rod
                out("NEST","rod",rod.GUID,dx,8)
                rod:ListenForEvent("lightningstrike",function()
                    if current==j then out("NEST","lightning",rod.GUID,GetTime()-j.start) end
                end)
                break
            end
        end
    end
    egg.components.herd:SetAddMemberFn(function(_,child)
        if current~=j or n.children[child] then return end
        -- Match place(): keep their brains ticking outside Wilson's
        -- simulation radius. This leaves the native sleeper component intact.
        child.entity:SetCanSleep(false)
        n.children[child]=true
        n.count=n.count+1
        local hp=child.components.health
        if child.prefab~="mossling" or hp.currenthealth~=TUNING.MOSSLING_HEALTH then n.bad=true end
        out("NEST","hatch",egg.GUID,child.GUID,hp.currenthealth)
        local function observeSpin(event,d)
            if current~=j or not d or d.target~=a or child.sg.currentstate.name~="spin_loop" then return end
            local pos=child:GetPosition()
            local delta=a:GetPosition()-pos
            local angle=math.rad(child.Transform:GetRotation())
            local offset=math.abs(delta.x*math.sin(angle)+delta.z*math.cos(angle))
            local rod=n.rod and n.rod:IsValid() and pos:Dist(n.rod:GetPosition()) or -1
            n[event]=(n[event] or 0)+1
            out("SPIN",event,child.GUID,delta:Length(),offset,rod,GetTime()-j.start)
        end
        child:ListenForEvent("onmissother",function(_,d) observeSpin("miss",d) end)
        child:ListenForEvent("onhitother",function(_,d) observeSpin("hit",d) end)
        child:ListenForEvent("newstate",function(_,data)
            if current~=j then return end
            if data.statename=="spin_pre" or data.statename=="spin_pst_loop" then
                out("NEST",data.statename,child.GUID,child.mother_dead==true,GetTime()-j.start)
            end
        end)
        child:ListenForEvent("healthdelta",function(_,d)
            if current~=j or not d or d.newpercent>=d.oldpercent then return end
            if d.afflicter~=a or not child.mother_dead then
                n.bad=true
                out("NEST","outside",child.GUID,d.cause or "-",d.afflicter and d.afflicter.prefab or "-",
                    n.rod and child:GetPosition():Dist(n.rod:GetPosition()) or -1,GetTime()-j.start)
            end
            out("NEST","damage",child.GUID,d.afflicter==a,child.mother_dead==true,child.sg.currentstate.name,hp.currenthealth,GetTime()-j.start)
        end)
        child:ListenForEvent("death",function(_,d)
            if current~=j then return end
            local own=d and d.afflicter==a and child.mother_dead==true
            if own then n.kills=n.kills+1 else n.bad=true end
            out("NEST","death",child.GUID,own,GetTime()-j.start)
        end)
    end)
    egg:InitEgg()
    egg.components.timer:SetTimeLeft("HatchTimer",1)
    -- Guardian:OnGuardianDeath clears the pointer in the death event.
    -- Check the binding while alive, then observe the native reaction of
    -- every hatchling once all listeners have run.
    egg:ListenForEvent("summonsdelta",function(_,d)
        if current==j and d then out("NEST","calls",egg.GUID,d.new,GetTime()-j.start) end
        if current==j and not n.bound and egg.components.guardian.guardian==mother
            and egg.components.herd.membercount==TUNING.MOOSE_EGG_NUM_MOSSLINGS then
            n.bound=true
            out("NEST","bound",egg.GUID,mother.GUID,n.count,GetTime()-j.start)
            -- One prior call per chick. Allow natural decay and dismissal
            -- from here on, even if a slow fight loses the guardian.
            egg:DoTaskInTime(0,function()
                if current==j and egg.components.guardian.guardian==mother then
                    egg.components.guardian:Call(cfg.nestCalls)
                end
            end)
        end
    end)
end

local function enter(j,v)
    local stage=CHAIN[v.prefab]
    if j.bound[v] then return end
    j.bound[v]=true
    j.last=v
    if cfg.guideBox then
        local hp=v.components.health
        local expected=twins and (v.prefab=="twinofterror1" and TUNING.TWIN1_HEALTH or TUNING.TWIN2_HEALTH)
            or TUNING.EYEOFTERROR_HEALTH
        if hp.maxhealth~=expected or hp.currenthealth~=expected then j.badEye=true end
        out("BOX","target",v.GUID,v.prefab,hp.currenthealth,expected)
        local hits=0
        v:ListenForEvent("healthdelta",function(_,d)
            if current~=j or not d or d.newpercent>=d.oldpercent then return end
            if d.afflicter==a then hits=hits+1 else j.badEye=true end
            out("BOX","hit",v.GUID,d.afflicter and d.afflicter.prefab or "-",hp.currenthealth)
        end)
        v:ListenForEvent("death",function(_,d)
            if current~=j then return end
            local own=d and d.afflicter==a or false
            if not own or hits==0 then j.badEye=true end
            j.boxDeaths=(j.boxDeaths or 0)+1
            out("BOX","death",v.GUID,own,hits)
        end)
    end
    if cfg.cageProof then
        local hp=v.components.health
        j.coreFull=hp.currenthealth==hp.maxhealth and hp.maxhealth==TUNING.ALTERGUARDIAN_PHASE1_LUNARRIFT_HEALTH
        out("CORE","target",v.GUID,v.prefab,hp.currenthealth,j.coreFull,j.perimeter)
        v:ListenForEvent("healthdelta",function(_,d)
            if current~=j or not d or d.newpercent>=d.oldpercent then return end
            if d.afflicter==a then j.coreHits=(j.coreHits or 0)+1 else j.coreOther=true end
            out("CORE","damage",v.GUID,d.afflicter and d.afflicter.prefab,d.amount,hp.currenthealth,d.afflicter==a)
        end)
    end
    if cfg.surfaceProof then
        local hp=v.components.health
        local expected=({leif=TUNING.LEIF_HEALTH,leif_sparse=TUNING.LEIF_HEALTH,
            lordfruitfly=TUNING.LORDFRUITFLY_HEALTH,antlion=TUNING.ANTLION_HEALTH,
            deerclops=TUNING.DEERCLOPS_HEALTH,spiderqueen=TUNING.SPIDERQUEEN_HEALTH,
            bearger=TUNING.BEARGER_HEALTH,moose=TUNING.MOOSE_HEALTH,warg=TUNING.WARG_HEALTH})[cfg.boss]
        j.surfaceFull=not j.surface and cfg.boss==v.prefab and hp.currenthealth==expected and expected==hp.maxhealth
        j.surface=v
        out("FIELD","target",v.GUID,v.prefab,hp.currenthealth,j.surfaceFull)
        if cfg.trace and (v.prefab=="spiderqueen" or v.prefab=="warg") then
            local seen={}
            local spawnState=v.prefab=="warg" and "howl" or "poop_loop"
            v:ListenForEvent("newstate",function(_,d)
                if d.statename~=spawnState or current~=j then return end
                v:DoTaskInTime(11*FRAMES,function()
                    if current~=j or not v.components.leader then return end
                    for child in pairs(v.components.leader.followers) do
                        if not seen[child] and child:IsValid() then
                            seen[child]=true
                            out("BROOD","spawn",child.GUID,child.prefab,GetTime()-j.start)
                            child:ListenForEvent("death",function(_,death)
                                if current==j then
                                    out("BROOD","death",child.GUID,death and death.afflicter==a,GetTime()-j.start)
                                end
                            end)
                        end
                    end
                end)
            end)
        elseif cfg.trace and v.prefab=="moose" then
            v:ListenForEvent("newstate",function(_,d)
                if current~=j or d.statename~="disarm" then return end
                local function sample(frame)
                    if current==j and v.sg.currentstate.name=="disarm" then
                        local hand=a.components.inventory:GetEquippedItem(EQUIPSLOTS.HANDS)
                        out("HONK",frame,hand and hand.prefab or "empty",v.components.combat.target==a,GetTime()-j.start)
                    end
                end
                sample(0)
                v:DoTaskInTime(14*FRAMES,function() sample(14) end)
            end)
            v:ListenForEvent("dropitem",function(_,data)
                if current==j and v.sg.currentstate.name=="disarm" then
                    out("HONK","drop",data.item.prefab,GetTime()-j.start)
                end
            end,a)
        end
        v:ListenForEvent("healthdelta",function(_,d)
            if current~=j or not d or d.newpercent>=d.oldpercent then return end
            local own=d.afflicter==a
            if own then j.surfaceHits=(j.surfaceHits or 0)+1 else j.surfaceOther=(j.surfaceOther or 0)+1 end
            if cfg.trace and v.prefab=="spiderqueen" and own and v.sg.currentstate.name:match("^poop_") then
                out("BROOD","strike",v.sg.currentstate.name,GetTime()-j.start)
            end
            if not own then out("FIELD_CAUSE",v.GUID,d.cause,d.amount,GetTime()-j.start) end
            out("FIELD","damage",v.GUID,d.afflicter and d.afflicter.prefab,d.amount,hp.currenthealth,own,GetTime()-j.start)
        end)
        v:ListenForEvent("death",function(_,d)
            j.surfaceFatal=d and d.afflicter==a and v==j.surface and hp:IsDead()
            out("FIELD","death",v.GUID,j.surfaceFatal,GetTime()-j.start)
        end)
    end
    if cfg.mutantProof then
        local hp=v.components.health
        local max=({mutateddeerclops=TUNING.MUTATED_DEERCLOPS_HEALTH,
            mutatedwarg=TUNING.MUTATED_WARG_HEALTH,mutatedbearger=TUNING.MUTATED_BEARGER_HEALTH})[cfg.boss]
        j.mutantFull=not j.mutant and cfg.boss==v.prefab and max~=nil and hp.currenthealth==max
        j.mutant=v
        out("MUTANT","target",v.GUID,v.prefab,hp.currenthealth,j.mutantFull)
        -- staff_common passes the attacker as the ignition source.
        -- Lost attribution after extinguish is never inherited.
        local mine=false
        if v.prefab=="mutatedwarg" then
            v:ListenForEvent("newstate",function(_,d)
                if current==j and (d.statename=="howl" or d.statename=="flamethrower_pre"
                    or d.statename=="flamethrower_loop" or d.statename=="stagger_pre") then
                    out("PACK","state",v.GUID,d.statename,GetTime()-j.start)
                end
            end)
            v:ListenForEvent("newcombattarget",function(_,d)
                if current==j then out("PACK","focus",v.GUID,d.target and d.target.GUID,d.target and d.target.prefab,GetTime()-j.start) end
            end)
        end
        if v.prefab=="mutateddeerclops" then
            v:ListenForEvent("onignite",function(_,d)
                mine=d and d.source==a or false
                out("MUTANT","ignite",v.GUID,mine,GetTime()-j.start)
            end)
            v:ListenForEvent("onextinguish",function()
                mine=false
                out("MUTANT","extinguish",v.GUID,GetTime()-j.start)
            end)
        end
        v:ListenForEvent("healthdelta",function(_,d)
            if current~=j or not d or d.newpercent>=d.oldpercent then return end
            local own=attributed(a,d)
            if not own and mine and not d.afflicter and d.cause=="fire" and v.components.burnable:IsBurning() then
                own=true
                j.mutantBurn=(j.mutantBurn or 0)+1
            end
            if not own and v.prefab=="mutatedwarg" then
                out("PACK","foreign",v.GUID,d.afflicter and d.afflicter.GUID,d.amount,GetTime()-j.start)
            end
            if own then j.mutantHits=(j.mutantHits or 0)+1 else j.mutantOther=(j.mutantOther or 0)+1 end
            out("MUTANT","damage",v.GUID,d.afflicter and d.afflicter.prefab,d.cause,d.amount,
                hp.currenthealth,own,v.sg.currentstate.name,GetTime()-j.start)
        end)
        v:ListenForEvent("death",function(_,d)
            j.mutantFatal=attributed(a,d) and v==j.mutant and hp:IsDead()
            out("MUTANT","death",v.GUID,j.mutantFatal,GetTime()-j.start)
        end)
    end
    if moon then
        if j.born[stage]~=v or stage~=j.fatalCount+1 then j.badMoon=true end
        out("MOON","phase",stage,v.GUID,v.components.health.currenthealth,GetTime()-j.start)
        if cfg.moonHound and stage==3 then
            TheWorld:DoTaskInTime(12,function()
                if current~=j or not v:IsValid() or v.components.health:IsDead() or not a:IsValid() then return end
                local p=a:GetPosition()
                local delta=p-v:GetPosition()
                local angle=math.atan2(delta.z,delta.x)
                for i=0,7 do
                    local t=angle+i*math.pi/4
                    local pt=p+Vector3(math.cos(t),0,math.sin(t))*5
                    if TheWorld.Map:IsPassableAtPoint(pt:Get()) and not TheWorld.Map:IsGroundTargetBlocked(pt) then
                        local dog=place("hound",pt)
                        dog:ListenForEvent("attacked",function(_,d)
                            out("MOON","intercept",dog.GUID,d.attacker and d.attacker.prefab,GetTime()-j.start)
                        end)
                        dog:ListenForEvent("death",function(_,d)
                            j.ownHound=attributed(a,d)
                            out("MOON","hound_down",dog.GUID,d and d.afflicter and d.afflicter.prefab,GetTime()-j.start)
                        end)
                        dog.components.combat:SetTarget(a)
                        out("MOON","hound",dog.GUID,dog.components.combat.target==a,GetTime()-j.start)
                        return
                    end
                end
                out("MOON","no_hound_site",GetTime()-j.start)
            end)
        end
        v:ListenForEvent("healthdelta",function(_,d)
            if d.newpercent<d.oldpercent and not attributed(a,d) then
                j.badMoon=true
                out("MOON","foreign",stage,v.GUID,d.afflicter and d.afflicter.prefab,d.amount,d.cause)
            end
        end)
        v:ListenForEvent("death",function(_,d)
            if stage~=j.fatalCount+1 or not attributed(a,d) or not v.components.health:IsDead() then j.badMoon=true end
            j.fatalCount=j.fatalCount+1
            out("MOON","death",stage,v.GUID,d and d.afflicter and d.afflicter.prefab,v.components.health.currenthealth,GetTime()-j.start)
        end)
        if stage==3 then
            v:ListenForEvent("loot_prefab_spawned",function(_,d)
                local e=d.loot
                local name=e.GetSpecificSketchPrefab and e:GetSpecificSketchPrefab() or e.prefab
                local key=name=="alterguardianhatshard" and "shard" or name=="chesspiece_guardianphase3_sketch" and "sketch"
                if key then
                    j.moonItems[key]=e
                    out("MOON","drop",v.GUID,key,e.GUID,GetTime()-j.start)
                end
            end)
        end
    end
    if sea then
        local home=v.components.entitytracker:GetEntity("feedingshoal")
        j.nativeBird=home==sea.site and sea.m:OnSave().activeguid==v.GUID and v.components.health.currenthealth==5000
        out("SEA","bird",v.GUID,home and home.GUID,v.components.health.currenthealth,v.sg.currentstate.name,j.nativeBird,GetTime()-j.start)
        v:ListenForEvent("newstate",function(_,d) out("SEA","state",v.GUID,d.statename,GetTime()-j.start) end)
        v:ListenForEvent("healthdelta",function(_,d)
            if d.newpercent<d.oldpercent then
                if d.afflicter==a then j.ownBird=true else j.foreign=true end
                out("SEA","damage",v.GUID,d.afflicter and d.afflicter.prefab,d.amount,v.components.health.currenthealth)
            end
        end)
        v:ListenForEvent("death",function(_,d)
            j.fatal=d and d.afflicter==a
            out("SEA","death",v.GUID,j.fatal,GetTime()-j.start)
        end)
        v:ListenForEvent("loot_prefab_spawned",function(_,d)
            if d.loot.prefab=="malbatross_beak" then
                j.bill=d.loot
                out("SEA","bill",v.GUID,j.bill.GUID,GetTime()-j.start)
            end
        end)
    end
    if ice then
        j.shark=v
        j.spawned=ice.arena.sharkbois[v] and v.components.health.currenthealth==8000 and ice.arena.caughtfish==3
        out("ICE","spawn",v.GUID,v.components.health.currenthealth,ice.arena.caughtfish,GetTime()-j.start)
        v:ListenForEvent("healthdelta",function(_,d)
            if d and d.newpercent<d.oldpercent then
                if d.afflicter~=a then j.foreign=true else j.iceOwn=true end
                out("ICE","damage",v.GUID,d.afflicter and d.afflicter.prefab,d.amount,v.components.health.currenthealth)
            end
        end)
        v:ListenForEvent("newstate",function(_,d)
            if d.statename=="defeat" then j.surrender=v.components.health.currenthealth==1 end
            if d.statename~="idle" and d.statename~="hit" then out("ICE","state",v.GUID,d.statename,GetTime()-j.start) end
        end)
        v:ListenForEvent("trade",function(_,d)
            local i=d.item
            local w=i and i.components.weighable
            j.exchange=d.giver==a and j.surrender and w and w.owner_name==a.name and w.owner_userid==a.userid and j.catches[w:GetWeight()]==i.prefab and v.stock==5 and w:GetWeight()>=150
            out("ICE","give",v.GUID,i and i.GUID,i and i.prefab,w and w:GetWeight(),v.pendingreward,j.exchange,w and w:GetWeightPercent())
            out("ICE","approach",v.GUID,v:GetPosition():Dist(ice.arena.origin),a:GetPosition():Dist(ice.arena.origin),ice.arena.radius)
        end)
    end
    if war then
        local robot=v==war.robot
        if robot then j.startRobot=v.components.health.currenthealth==22500
        elseif v.components.health.currenthealth~=16000 then j.badWar=true end
        out("WAR","target",v.GUID,v.prefab,v.components.health.currenthealth,v.sg.currentstate.name)
        v:ListenForEvent("healthdelta",function(_,d)
            if not d or d.newpercent>=d.oldpercent then return end
            if attributed(a,d) then
                j.hit[v]=true
            else
                -- Preserve a solo robot checkpoint if wildlife hits the Scion later.
                j.foreign=true
                if robot then j.robotForeign=true else j.scionForeign=true end
            end
            out("WAR","damage",v.GUID,d.afflicter and d.afflicter.prefab,d.amount,v.components.health.currenthealth)
            if j.spawnGuard and j.hit[v] and cfg.wagGuard==(robot and "robot" or "scion") then
                local send=j.spawnGuard
                j.spawnGuard=nil
                out("WAR","guard_due",cfg.wagGuard,v.GUID,GetTime()-j.start)
                j.guardDue=GetTime()
                TheWorld:DoTaskInTime(cfg.wagDelay or 12,function()
                    if current==j and v:IsValid() and not v.components.health:IsDead() then send(v) end
                end)
            end
        end)
        v:ListenForEvent("newstate",function(_,d)
            if d.statename=="missiles" then
                out("WAR","launch",v.GUID,a:GetPosition():Dist(v:GetPosition()),v.sg:HasStateTag("missiles_target_fail"))
            end
            if d.statename~="idle" and d.statename~="walk" and d.statename~="hit" then
                out("WAR","state",v.GUID,d.statename,v.threatlevel,GetTime()-j.start)
            end
        end)
        v:ListenForEvent("death",function(_,d)
            local own=attributed(a,d)
            if robot then j.warDown=own else j.scionDead=own end
            out("WAR","death",v.GUID,own,GetTime()-j.start)
        end)
    end
    if vault then
        local n=assert(j.slot[v])
        if v.trial~=vault.t or v.components.health.currenthealth~=6000 then j.badTower=true end
        out("TOWER","guard",vault.t.GUID,n,v.GUID,v.components.health.currenthealth)
        v:DoTaskInTime(1,function()
            local tree=v.brain and v.brain.bt and v.brain.bt.root.children[1].children[2]
            local trialAI=tree and #tree.children==5 and tree.children[1].name=="Leash"
            out("TOWER","awake",v.GUID,v:IsAsleep(),a.entity:IsVisible(),trialAI,v.trial==vault.t,
                tree and #tree.children,tree and tree.children[1].name)
            if v:IsAsleep() or not trialAI or v.trial~=vault.t then j.badTower=true end
        end)
        v:ListenForEvent("healthdelta",function(_,d)
            if not d or d.newpercent>=d.oldpercent then return end
            local own=j.towerLit[d.afflicter]
            if own then
                j.blastsTower=(j.blastsTower or 0)+1
                j.hit[v]=true
                out("TOWER","blast",d.afflicter.GUID,v.GUID,d.amount)
            end
            if d.afflicter==a or own then j.towerHits=(j.towerHits or 0)+1 else j.foreign=true end
            out("TOWER","damage",v.GUID,d.afflicter==a or own or false,d.amount,v.components.health.currenthealth)
        end)
        v:ListenForEvent("newstate",function(_,d)
            if d.statename=="alert" and not j.alerted[v] then
                j.alerted[v]=true
                out("TOWER","alert",v.GUID,GetTime()-j.start)
            end
            if d.statename:find("^attack%d$") or d.statename=="spin_loop" then
                j.counter=true
                out("TOWER","counter",v.GUID,d.statename,GetTime()-j.start)
            end
        end)
    end
    if roost then
        if #j.targets==1 then
            j.batFull=v.components.health.currenthealth==(cfg.boss=="bat_boss" and 1500 or 3000)
        end
        out("BAT","target",v.GUID,v.prefab,v.components.health.currenthealth,v.sg.currentstate.name)
        v:ListenForEvent("healthdelta",function(_,d)
            if not d or d.newpercent>=d.oldpercent then return end
            if d.afflicter==a then j.batHits=(j.batHits or 0)+1 else j.foreign=true end
            out("BAT","hit",v.GUID,d.afflicter and d.afflicter.prefab,d.amount,v.components.health.currenthealth)
        end)
        v:ListenForEvent("newstate",function(_,d)
            local st=d.statename
            if st=="chomp_attack" or st=="attack" then j.counter=true end
            if st=="stun_pre" then j.stunsBat=(j.stunsBat or 0)+1 end
            if st=="chomp_attack" or st=="chomp_fail" or st=="attack" or st=="howl" or st=="stun_pre"
                or st=="clone" or st=="clone_pre" then out("BAT","state",v.GUID,st,GetTime()-j.start) end
        end)
    end
    if herd then
        j.rockFull=v.components.health.currenthealth==(cfg.boss=="rocky_boss" and 4000 or 5000)
        out("ROCK","target",v.GUID,v.prefab,v.components.health.currenthealth,v.sg.currentstate.name)
        v:ListenForEvent("healthdelta",function(_,d)
            if not d or d.newpercent>=d.oldpercent then return end
            if d.afflicter==a then j.own=(j.own or 0)+1 else j.foreign=true end
            out("ROCK","hit",v.GUID,d.afflicter and d.afflicter.prefab,d.amount,v.components.health.currenthealth,v.sg.currentstate.name)
        end)
        v:ListenForEvent("worked",function(_,d)
            if d and d.worker==a then
                local tool=inv:GetEquippedItem(EQUIPSLOTS.HANDS)
                j.mined=(j.mined or 0)+1
                if d.workleft<=0 then j.opened=(j.opened or 0)+1 end
                out("ROCK","mine",v.GUID,tool and tool.prefab,d.workleft,GetTime()-j.start)
            end
        end)
        v:ListenForEvent("newstate",function(_,d)
            local state=d and d.statename
            if state=="stun_pre" then j.stuns=(j.stuns or 0)+1 end
            if state=="dash_attack" then j.rockDash=(j.rockDash or 0)+1 end
            if state=="snip_attack" or state=="dash_attack" then j.counter=true end
            if state=="stun_pre" or state=="shield" or state=="dash_attack" or state=="snip_attack" or state=="stun_pst" then
                out("ROCK","state",v.GUID,state,GetTime()-j.start)
            end
        end)
    end
    if wormTest then
        j.wormFull=v.components.health.currenthealth==(cfg.boss=="worm_boss" and 5000 or 6000)
        v:ListenForEvent("healthdelta",function(_,d)
            if not d or d.newpercent>=d.oldpercent then return end
            local proxy=v.components.combat.redirected_from
            if d.afflicter==a and proxy and proxy.worm==v then
                j.hit[v]=true
                j.redirect=(j.redirect or 0)+1
            else j.foreign=true end
            out("WORM","damage",v.GUID,proxy and proxy.GUID,d.afflicter and d.afflicter.prefab,d.amount,v.components.health.currenthealth)
        end)
    end
    if capTest then
        v:ListenForEvent("healthdelta",function(_,d)
            if not d or d.newpercent>=d.oldpercent then return end
            if d.afflicter~=a then j.foreign=true return end
            j.capHits=(j.capHits or 0)+1
            if j.capHits==1 or j.resumeAfterCut then
                out("TOAD","strike",v.GUID,j.capHits,v._numlinks,v.components.health.currenthealth,GetTime()-j.start)
                if j.resumeAfterCut then j.resumedCuts=(j.resumedCuts or 0)+1 end
                j.resumeAfterCut=nil
            end
        end)
        v:ListenForEvent("gotosleep",function()
            out("TOAD","sleep",v.GUID,v._numlinks,GetTime()-j.start)
        end)
        v:ListenForEvent("newstate",function(_,d)
            if d and (d.statename=="sporebomb" or d.statename=="pound_pre" or d.statename=="mushroombomb")
                and v.components.combat.target==a then
                j.resisted=true
                out("TOAD","attack",v.GUID,d.statename,v.phase,v._numlinks,GetTime()-j.start)
            end
        end)
        v:ListenForEvent("linkmushroomsprout",function(_,tree)
            j.trees=(j.trees or 0)+1
            out("TOAD","link",v.GUID,tree.GUID,tree.components.workable:GetWorkLeft(),GetTime()-j.start)
            tree:ListenForEvent("worked",function(_,d)
                if d.worker==a and d.workleft<=0 then
                    j.ownCuts=(j.ownCuts or 0)+1
                    j.resumeAfterCut=true
                end
                out("TOAD","work",tree.GUID,d.worker and d.worker.prefab,d.workleft,GetTime()-j.start)
            end)
        end)
        v:ListenForEvent("unlinkmushroomsprout",function(_,tree)
            j.cut=(j.cut or 0)+1
            out("TOAD","unlink",v.GUID,tree.GUID,v._numlinks,GetTime()-j.start)
        end)
    end
    if junk then
        v:ListenForEvent("minhealth",function(_,d)
            j.fatal=d and d.afflicter==a
            out("SCRAP","minimum",v.GUID,j.fatal,GetTime()-j.start)
        end)
        v:ListenForEvent("healthdelta",function(_,d)
            if d and d.newpercent<d.oldpercent and d.afflicter~=a then j.foreign=true end
        end)
        v:ListenForEvent("newstate",function(_,d)
            if not d or current~=j then return end
            local st=d.statename
            if st=="cannon" then j.shots=(j.shots or 0)+1 end
            local attack=st=="tackle_loop" or st=="cannon" or st=="attack_swing" or st=="attack_pounce"
            if attack and v.hostile and v.components.combat.target==a then j.counter=true end
            if attack or st=="rummage" or st=="throw" or st=="defeat" then
                out("SCRAP",st,v.GUID,v.hostile,v.equipswing,v.equiptackle,v.equipcannon,GetTime()-j.start,v.components.health.currenthealth)
            end
        end)
    end
    if prison then
        j.mined,j.shattered,j.stone,j.fuel=0,0,0,0
        local amulet=require("wicker_amulet")
        j.amulet=amulet.Is(a.components.inventory:GetEquippedItem(EQUIPSLOTS.BODY))
        a:ListenForEvent("oneat",function(_,d)
            if current==j and d.food then
                out("PRISON","eat",d.food.prefab,a.components.sanity:GetRealPercent(),a.components.sanity:IsCrazy(),GetTime()-j.start)
            end
        end)
        a:ListenForEvent("equip",function(_,d)
            if current==j and d.item and (d.eslot==EQUIPSLOTS.HEAD or d.eslot==EQUIPSLOTS.BODY) then
                if amulet.Is(d.item) then j.amulet=true end
                out("PRISON","equip",d.item.prefab,d.item.GUID,d.eslot,GetTime()-j.start)
            end
        end)
        for _,post in ipairs(posts) do
            local mined=false
            post:ListenForEvent("worked",function(_,d)
                if current==j and d.worker==a then
                    if not mined then mined=true j.mined=j.mined+1 end
                    out("PRISON","mine",post.GUID,d.workleft,post:IsResonating(),GetTime()-j.start)
                end
            end)
            post:ListenForEvent("workfinished",function(_,d)
                if current==j and d and d.worker and d.worker.prefab=="daywalker_sinkhole" then
                    j.shattered=j.shattered+1
                    out("PRISON","shatter",post.GUID,d.worker.GUID,GetTime()-j.start)
                end
            end)
            post:ListenForEvent("loot_prefab_spawned",function(_,d)
                if current==j and d and d.loot and d.loot.prefab=="dreadstone" then
                    j.stone=j.stone+d.loot.components.stackable:StackSize()
                    out("PRISON","stone",post.GUID,d.loot.GUID,j.stone)
                end
            end)
        end
        v:ListenForEvent("daywalkerchainbreak",function()
            j.chain=j.mined==3
            out("PRISON","freed",v.GUID,j.mined,GetTime()-j.start)
        end)
        v:ListenForEvent("minhealth",function(_,d)
            j.fatal=d and d.afflicter==a
            out("PRISON","minimum",v.GUID,j.fatal,GetTime()-j.start)
        end)
        v:ListenForEvent("healthdelta",function(_,d)
            if d and d.newpercent<d.oldpercent and d.afflicter~=a and v.hostile then j.foreign=true end
        end)
        v:ListenForEvent("newstate",function(_,d)
            if not d or current~=j then return end
            local st=d.statename
            if st=="attack_slam" then j.slams=(j.slams or 0)+1 end
            if st=="attack_slam" or st=="attack_pounce" then
                if v.hostile and v.components.combat.target==a then j.resisted=true end
            end
            if st=="attack_slam" or st=="attack_pounce" or st=="defeat" or st=="tired" or st=="struggle" then
                out("PRISON",st,v.GUID,v.hostile,GetTime()-j.start,v.components.health.currenthealth)
            end
        end)
    end
    if cfg.lavaField then
        v:ListenForEvent("newstate",function(_,d)
            if current~=j or not d then return end
            local s=d.statename
            if s=="attack" and v.components.combat.target==a then j.resisted=true end
            if s=="transform_fire" then j.enrages=(j.enrages or 0)+1 end
            if s=="sleep" then j.sleeps=(j.sleeps or 0)+1 end
            if s=="sleep" or s=="pound" or s=="transform_fire" or s=="transform_normal" then
                out("LAVA",s,v.GUID,v.components.health.currenthealth,GetTime()-j.start)
            end
        end)
        v:ListenForEvent("rampingspawner_spawn",function(_,d)
            local kid=d.newent
            j.larvae=(j.larvae or 0)+1
            kid:ListenForEvent("attacked",function(_,d)
                if current==j and d and d.attacker==a and d.weapon and d.weapon:HasTag("icestaff") then
                    j.lavaIce=(j.lavaIce or 0)+1
                    out("LAVA","ice",v.GUID,kid.GUID,GetTime()-j.start)
                end
            end)
            kid:ListenForEvent("inevitabledeath",function()
                j.frozen=(j.frozen or 0)+1
                out("LAVA","frozen",v.GUID,kid.GUID,GetTime()-j.start)
            end)
            out("LAVA","spawn",v.GUID,kid.GUID,v.components.rampingspawner.wave_num,kid:IsAsleep(),GetTime()-j.start)
        end)
        v:ListenForEvent("rampingspawner_death",function(_,d)
            j.ends=(j.ends or 0)+1
            out("LAVA","ended",v.GUID,d.remaining_spawns,GetTime()-j.start)
        end)
        v:ListenForEvent("healthdelta",function(_,d)
            if d and d.newpercent<d.oldpercent and d.afflicter~=a then j.foreign=true end
        end)
    end
    if garden and v==guardian then
        j.guardian=v
        v:ListenForEvent("newstate",function(_,d)
            if not d or current~=j then return end
            if d.statename=="run_start" or d.statename=="leap_attack" or d.statename=="bite" then
                if v.components.combat.target==a then j.foughtBack=true end
                out("GARDEN","attack",d.statename,v.components.combat.target==a,GetTime()-j.start)
            end
            if cfg.pillar and d.statename=="run" and (j.rams or 0)<=2 then
                local p=flank:GetPosition()-v:GetPosition()
                local r=-v.Transform:GetRotation()*DEGREES
                out("GARDEN","aim",flank.GUID,p:Length(),math.abs(p.x*math.sin(r)-p.z*math.cos(r)),a:GetPosition():Dist(origin))
            end
            if d.statename=="run_start" then j.rams=(j.rams or 0)+1 end
            if d.statename=="leap_attack" then j.leaps=(j.leaps or 0)+1 end
            -- A missed jump can enter stun twice on one frame.
            if d.statename=="stun" and j.lastStun~=GetTime() then
                j.lastStun=GetTime()
                if v.sg.statemem.playlandsound then
                    j.ramStuns=(j.ramStuns or 0)+1
                    j.lastRamStun=GetTime()
                    if j.lastRamStun==j.lastShake then j.pillarStun=true end
                else j.misses=(j.misses or 0)+1 end
                out("GARDEN","stun",v.sg.statemem.playlandsound and "ram" or "leap",GetTime()-j.start)
            end
        end)
        v:ListenForEvent("attacked",function(_,d)
            if d and d.attacker==a and not d.redirected and (d.damageresolved or 0)>0 then j.guardianHit=true end
        end)
    end
    if v.prefab=="eyeofterror" or twins then
        v:ListenForEvent("newstate",function(_,data)
            if current~=j or not data then return end
            if data.statename=="transform" then j.eyeTransform=j.eyeTransform or GetTime()-j.start end
            if data.statename=="mouthcharge_loop" then j.eyeCharges=(j.eyeCharges or 0)+1 end
            if cfg.trace then out("EYE",v.GUID,data.statename,GetTime()-j.start,v.components.health.currenthealth) end
            -- Change only the clock. Let the vanilla stategraph decide
            -- whether this attack continues and when both Twins leave.
            if twins and cfg.dawnCharge and not j.dawnCharge and TheWorld.state.isnight
                and v.components.combat.target==a and a:IsNear(v,16)
                and ((cfg.dawnCharge=="normal" and data.statename=="charge_pre" and not v.sg.mem.transformed)
                    or (cfg.dawnCharge=="burst" and data.statename=="charge_pst" and v.sg.statemem.mouthcharge)) then
                j.dawnCharge=true
                TheWorld:DoTaskInTime(0,function()
                    if current~=j or not TheWorld.state.isnight then return end
                    out("DAWN",cfg.dawnCharge,v.GUID,GetTime()-j.start)
                    TheWorld:PushEvent("ms_setphase","day")
                end)
            end
        end)
    end
    if v.prefab=="charlie_boss" and cfg.checkQueen then
        v:ListenForEvent("death",function()
            if current==j and not j.queenDown then
                j.queenDown=GetTime()
                if cfg.shadowChain then j.count=1 end
                out("QUEEN",v.GUID,"death",j.queenDown-j.start,remaining())
            end
        end)
    end
    if v.prefab=="shrouden" or v.prefab=="charlie_boss" then
        v:ListenForEvent("attacked",function(_,data)
            if current~=j or not data or data.attacker~=a or data.redirected or not data.weapon
                or (data.damageresolved or 0)<=0 then return end
            if data.weapon.prefab=="voidcloth_boomerang_proj" then
                out("BOOM_HIT",v.GUID,v.prefab,data.damageresolved,v.components.health.currenthealth,GetTime()-j.start)
                return
            end
            if data.weapon.prefab~="houndstooth_proj" then return end
            j.pipeHits=(j.pipeHits or 0)+1
            out("PIPE_HIT",v.GUID,v.prefab,data.damageresolved,v.components.health.currenthealth,GetTime()-j.start)
        end)
    end
    if v.prefab=="shrouden" then
        -- Count actual charges on both carried and equipped staves at
        -- each beam, before a death drops inventory or sanity changes.
        v:ListenForEvent("newstate",function(_,data)
            if current~=j or not data or data.statename~="optic_blast_appear" then return end
            local charges=0
            for _,staff in ipairs(inv:FindItems(function(i) return i.prefab=="orangestaff" end)) do
                charges=charges+staff.components.finiteuses:GetUses()
            end
            local _,drinks=inv:Has("vegstinger",1)
            local _,salads=inv:Has("leafymeatsouffle",1)
            local sanity=a.components.sanity.current
            j.beams=(j.beams or 0)+1
            j.lastCharges,j.lastDrinks,j.lastSalads=charges,drinks,salads
            j.minBeamSanity=math.min(j.minBeamSanity or sanity,sanity)
            if charges==0 then j.noStaff=(j.noStaff or 0)+1 end
            if sanity<TUNING.SANITY_MED+35 then j.lowMind=(j.lowMind or 0)+1 end
            out("BEAM",GetTime()-j.start,"sanity="..math.floor(sanity),"charges="..charges,"drinks="..drinks,"salads="..salads)
        end)
    end
    if war or v.prefab=="shrouden" or v.prefab=="charlie_boss" then
        v:ListenForEvent("attacked",function(_,data)
            local attacker=data and data.attacker
            local e=attacker and attacker.prefab=="bomb_lunarplant" and attacker.components.explosive
            if current~=j or not e or (e.pvpattacker or e.attacker)~=a or data.redirected or (data.damageresolved or 0)<=0 then return end
            j.hit[v]=true
            j.bombHits=(j.bombHits or 0)+1
            j.phase[stage].given=j.phase[stage].given+1
            j.dealt=j.dealt or {}
            local d=j.dealt.bomb_lunarplant or {n=0,dmg=0}
            d.n,d.dmg=d.n+1,d.dmg+data.damageresolved
            j.dealt.bomb_lunarplant=d
            if cfg.trace then out("BLAST",attacker.GUID,data.damageresolved,GetTime()-j.start) end
        end)
    end
    j.bossHp=v.components.health.currenthealth
    if cfg.fossils then
        v:ListenForEvent("newstate",function(_,d)
            if d and (d.statename=="attack" or d.statename=="snare") and v.components.combat.target==a then
                j.resisted=true
                out("FOSSIL","counter",v.GUID,d.statename,GetTime()-j.start)
            end
        end)
        v:ListenForEvent("healthdelta",function(_,d)
            if d and d.newpercent<d.oldpercent and d.afflicter~=a then j.foreign=true end
        end)
    end
    if cfg.hive then
        v:ListenForEvent("newstate",function(_,d)
            if current~=j or not d then return end
            local s=d.statename
            if s=="focustarget" then j.focuses=(j.focuses or 0)+1 end
            if s=="screech" then j.screeches=(j.screeches or 0)+1 end
            if s=="focustarget" or s=="screech" or s=="spawnguards" then
                out("HIVE",s,v.GUID,v.components.health.currenthealth,GetTime()-j.start)
            end
        end)
        v:ListenForEvent("healthdelta",function(_,d)
            if d and d.newpercent<d.oldpercent and d.afflicter~=a then j.foreign=true end
        end)
    end
    if war or vault or roost or herd or wormTest or capTest or junk or prison or cfg.hive or cfg.lavaField or cfg.fossils or garden or cfg.newMoon or v.prefab=="stalker_atrium" or cfg.terrarium and (v.prefab=="eyeofterror" or twins) then
        j.loot=j.loot or {}
        v:ListenForEvent("loot_prefab_spawned",function(_,data)
            if current==j and data and data.loot then
                -- All statue drawings arrive as "sketch". Verify the specific
                -- drawing the original item exposes, never just its base prefab.
                local loot=data.loot
                local name=loot.prefab=="sketch" and loot.GetSpecificSketchPrefab
                    and loot:GetSpecificSketchPrefab() or loot.prefab
                j.loot[name]=true
                if cfg.atriumRitual and (name=="armorskeleton" or name=="skeletonhat" or name=="thurible") then
                    j.rewards[name]=loot
                    out("GATE","drop",v.GUID,name,loot.GUID,GetTime()-j.start)
                end
                if war and v==j.nextWar then
                    j.scionLoot=j.scionLoot or {}
                    if not j.scionLoot[loot.GUID] then
                        j.scionLoot[loot.GUID]=true
                        j.scionLoot[name]=(j.scionLoot[name] or 0)+1
                        out("WAR","scion_drop",v.GUID,loot.GUID,name)
                    end
                end
                if war and v==war.robot then
                    out("WAR","drop",v.GUID,loot.GUID,name)
                    if name=="chesspiece_wagboss_robot_sketch" then j.warSketch=true end
                    if name=="wagpunk_bits" then j.warBits=true end
                    j.dropped=j.warSketch and j.warBits
                end
                if vault then
                    local n=j.slot[v]
                    local k=name=="vault_pillar_guard_piece_"..({1,2,3,3})[n] and n
                        or name=="chesspiece_vault_pillar_guard_sketch" and j.finalTower==v and 5
                    if k and j.down[v] then
                        j.parts[k]=loot
                        out("TOWER","drop",v.GUID,loot.GUID,k,name)
                    end
                end
                if roost then
                    loot:DoTaskInTime(.7,function()
                        if current==j then out("BAT","landing",loot.GUID,loot:GetPosition():Dist(a:GetPosition()),TheWorld.Map:IsPassableAtPoint(loot.Transform:GetWorldPosition())) end
                    end)
                    j.batLoot[name]={item=loot,source=v}
                    out("BAT","drop",v.GUID,loot.GUID,name)
                end
                if herd then
                    j.rockLoot[name]=loot
                    out("ROCK","drop",v.GUID,loot.GUID,name)
                end
                if wormTest then
                    j.wormLoot[name]=loot
                    out("WORM","loot",v.GUID,loot.GUID,name)
                end
                if capTest then
                    if loot.recipetouse then j.toadPlans[loot.recipetouse]=loot end
                    if name=="shroom_skin" then j.skins=(j.skins or 0)+loot.components.stackable:StackSize() end
                    out("TOAD","drop",v.GUID,loot.GUID,name,loot.recipetouse)
                end
                if junk and j.killed then
                    if name=="wagpunk_bits" then j.bits=j.bits+loot.components.stackable:StackSize() end
                    if name=="scrap_monoclehat" then j.monocle=loot end
                    if cfg.rifts and loot.recipetouse then j.prize,j.prizeName=loot,loot.recipetouse.."_blueprint"
                    elseif not cfg.rifts and name=="wagpunkbits_kit" then j.prize,j.prizeName=loot,name end
                    out("SCRAP","reward",v.GUID,loot.GUID,name,loot.recipetouse)
                end
                if prison and j.killed then
                    if loot.recipetouse=="armordreadstone" then j.chestPlan=loot end
                    if loot.recipetouse=="dreadstonehat" then j.helmPlan=loot end
                    if name=="horrorfuel" then j.fuel=j.fuel+loot.components.stackable:StackSize() end
                    out("PRISON","reward",v.GUID,loot.GUID,name,loot.recipetouse)
                end
                if cfg.hive and j.killed then
                    if name=="hivehat" then j.hat=loot end
                    if loot.recipetouse=="bundlewrap" then j.plan=loot end
                    if name=="royal_jelly" then j.jelly=(j.jelly or 0)+loot.components.stackable:StackSize() end
                    if loot==j.hat or loot==j.plan or name=="royal_jelly" then
                        out("HIVE","reward",v.GUID,loot.GUID,name,loot.recipetouse)
                    end
                end
                if cfg.lavaField and j.killed then
                    if name=="dragon_scales" then j.scale=loot end
                    if loot.recipetouse=="dragonflyfurnace" then j.blueprint=loot end
                    if loot==j.scale or loot==j.blueprint then out("LAVA","reward",v.GUID,loot.GUID,name,loot.recipetouse) end
                end
                if cfg.fossils and (name=="shadowheart" or name=="fossil_piece") then
                    if name=="shadowheart" then j.heart=loot
                    else j.fossilDrops=(j.fossilDrops or 0)+1 end
                    out("FOSSIL","drop",v.GUID,loot.GUID,name)
                end
                if garden and v==guardian and name=="minotaurhorn" then
                    j.horn=loot
                    out("GARDEN","horn",v.GUID,loot.GUID,GetTime()-j.start)
                end
                if cfg.newMoon and name=="shadowheart" and v.prefab=="shadow_rook" and v.level==3 then
                    j.heart=loot
                    out("CHESS","drop",v.GUID,loot.GUID)
                end
                out("DROP",v.prefab,name,GetTime()-j.start)
            end
        end)
    end
    local function defeat(_,data)
        if current~=j or j.down[v] or not war and stage~=#BOSS.chain then return end
        if vault then
            local own=data and (data.afflicter==a or j.towerLit[data.afflicter]) or false
            if not own then j.badTower=true end
            j.finalTower=v
            out("TOWER","death",v.GUID,own,GetTime()-j.start)
        end
        if roost then
            if not data or data.afflicter~=a then j.badBat=true end
            j.finalBat=v
            out("BAT","death",v.GUID,data and data.afflicter==a,j.foreign or false,GetTime()-j.start)
        end
        if herd then
            j.fatal=data and data.afflicter==a or false
            out("ROCK","death",v.GUID,j.fatal,j.foreign or false,GetTime()-j.start)
        end
        if wormTest then
            j.fatal=data and data.afflicter==a or false
            out("WORM","death",v.GUID,j.fatal,j.foreign or false,GetTime()-j.start)
        end
        if capTest then
            local src=data and data.afflicter
            local exp=src and src.prefab=="bomb_lunarplant" and src.components.explosive
            j.fatal=src==a or exp and (exp.attacker==a or exp.pvpattacker==a) or false
            out("TOAD","death",v.GUID,j.fatal,j.foreign or false,GetTime()-j.start)
        end
        if cfg.hive then
            j.fatal=data and data.afflicter==a or false
            out("HIVE","death",v.GUID,j.fatal,j.foreign or false,GetTime()-j.start)
        end
        if cfg.lavaField then
            j.fatal=data and data.afflicter==a or false
            out("LAVA","death",v.GUID,j.fatal,j.foreign or false,GetTime()-j.start)
        end
        if cfg.fossils then
            j.fatal=data and data.afflicter==a or false
            j.deathNight=TheWorld.state.isnight
            out("FOSSIL","death",v.GUID,j.fatal,j.deathNight,GetTime()-j.start)
            if not j.fatal or not j.deathNight or v.cavedecay then j.decayed=true return end
        end
        if cfg.atriumRitual then
            j.fatal=attributed(a,data)
            out("GATE","death",v.GUID,j.fatal or false,j.foreign or false,GetTime()-j.start)
        end
        if v.atriumdecay or v.IsAtriumDecay and v:IsAtriumDecay() then j.decayed=true return end
        if v.prefab=="klaus" and not v:IsUnchained() then
            j.firstDown=true
            out("SACK","first_death",v.GUID,GetTime()-j.start)
            return
        end
        if cfg.stash then
            j.deerOK=#j.deer==2 and not v.enraged
            for _,deer in ipairs(j.deer) do
                j.deerOK=j.deerOK and deer:IsValid() and not deer.components.health:IsDead()
            end
            out("SACK","second_death",v.GUID,GetTime()-j.start,j.deerOK)
        end
        if twins then
            j.firstDown=j.firstDown or v.prefab
            out("TWIN_DOWN",v.prefab,v.GUID,GetTime()-j.start,j.hit[v])
        end
        if cfg.newMoon then
            table.insert(j.chessKills,v.prefab..":"..v.level)
            local sources=v.levelupsource or {}
            if #sources~=v.level-1 or v.level>=2 and not table.contains(sources,"shadow_knight")
                or v.level==3 and not table.contains(sources,"shadow_bishop") then j.badChain=true end
            out("CHESS","death",v.prefab,v.GUID,v.level,table.concat(sources,","),GetTime()-j.start)
        end
        j.down[v]=true
        j.count=(j.count or 0)+1
        j.killed=j.count>=math.max(1,roost and #j.targets or #members)
        if j.killed then j.killedAt=GetTime() end
    end
    if v.prefab=="alterguardian_phase1_lunarrift" or v.prefab=="daywalker" or v.prefab=="daywalker2" or v.prefab=="sharkboi" then
        local terminal=v.prefab=="alterguardian_phase1_lunarrift" and "captured" or "defeat"
        v:ListenForEvent("newstate",function(_,d) if d and d.statename==terminal then defeat() end end)
    else
        v:ListenForEvent("death",defeat)
    end
    if BOSS.finale and stage==#BOSS.chain then
        v:ListenForEvent("newstate",function(_,d)
            if current~=j or not d then return end
            if d.statename=="death_final" then j.finishedEye=true end
            if d.statename=="death_hit" then j.stomps=(j.stomps or 0)+1 end
            if d.statename=="death_loop" and not j.puddle then j.puddle=GetTime() out("PUDDLE",j.index,string.format("%.0f",GetTime()-j.start)) end
        end)
    end
    if j.phase[j.stage] and stage~=j.stage then j.phase[j.stage].until_=GetTime() end
    j.stage=stage
    j.phase[stage]=j.phase[stage] or {at=GetTime(),lost=0,taken=0,given=0}
    v.entity:SetCanSleep(false)
    if not cfg.cropSpawn and not cfg.atriumRitual and not moon and not reef and not sea and not ice and not site and not vault and not roost and not herd and not wormTest and not capTest and not junk and not prison and not cfg.hive and not cfg.lavaField and not garden and not cfg.fossils and not cfg.stash and not cfg.hunt and not cfg.terrarium and not cfg.newMoon then
        v:DoTaskInTime(0,function() if v:IsValid() then v.components.combat:SetTarget(a) end end)
    end
    v:ListenForEvent("resetboss",function()
        if current==j then
            j.resets=(j.resets or 0)+1
            out("RESET",v.prefab,GetTime()-j.start,v.components.health.currenthealth)
        end
    end)
    v:ListenForEvent("healthdelta",function(_,data)
        if current~=j then return end
        -- The finale can restore the Scion's health component after
        -- death. Keep the combat reading, not the cinematic state.
        if war and j.scionDead and v==j.nextWar then
            j.bossHp=0
            return
        end
        j.bossHp=v.components.health.currenthealth
        if cfg.atriumRitual and data.newpercent<data.oldpercent and not attributed(a,data) then
            j.foreign=true
            out("GATE","foreign",v.GUID,data.afflicter and data.afflicter.prefab,data.amount,data.cause)
        end
        if data and data.newpercent and data.oldpercent and data.newpercent>data.oldpercent then
            local gain=(data.newpercent-data.oldpercent)*v.components.health.maxhealth
            j.bossHealing=j.bossHealing+gain
            if cfg.trace then out("BOSS_HEAL",v.prefab,GetTime()-j.start,gain) end
        end
    end)
    out("PHASE",j.index,stage,v.prefab,string.format("%.0f",GetTime()-j.start),"hp="..string.format("%.0f",a.components.health.currenthealth))
end

-- Independent accounting around native container open/close. Stage only
-- before the clock starts. Every transfer must balance in both directions.
local function stageCapChest(j)
    local center=cap:GetPosition()
    local place
    for _,radius in ipairs({20,18,16}) do
        for k=0,31 do
            local dir=Vector3(math.cos(k*math.pi/16),0,math.sin(k*math.pi/16))
            local pt=center+dir*radius
            if TheWorld.Map:CanDeployRecipeAtPoint(pt,AllRecipes.dragonflychest,0,a)
                and require("wicker_combat_duel").ClearLeg(a,center+dir*3,pt) then place=pt break end
        end
        if place then break end
    end
    assert(place,"no buildable approach for cap chest")
    local chest=SpawnPrefab("dragonflychest")
    chest.Transform:SetPosition(place:Get())
    chest.entity:SetCanSleep(false)
    local upgrade=SpawnPrefab("chestupgrade_stacksize")
    assert(chest.components.upgradeable:CanUpgrade() and chest.components.upgradeable:Upgrade(upgrade,a))
    local box=chest.components.container
    assert(box.infinitestacksize)
    j.chest=chest
    local initial={moonglassaxe=3,panflute=2,wormlight=8,dragonpie=20}
    local function count(container,name)
        local _,n=container:Has(name,1)
        return n
    end
    for name,n in pairs(initial) do
        local left=n
        while left>0 do
            local item=assert(SpawnPrefab(name))
            local stack=item.components.stackable
            local quantity=math.min(stack and stack.maxsize or 1,left)
            if stack then stack:SetStackSize(quantity) end
            assert(box:GiveItem(item),"cap chest rejected "..name)
            left=left-quantity
        end
        assert(count(box,name)==n,"cap chest count "..name)
        out("TOAD","stock",chest.GUID,name,n)
    end
    out("TOAD","chest",chest.GUID,cap.GUID,place:Dist(center),box.infinitestacksize)
    j.auditChest=function()
        if not chest:IsValid() then j.badSupply=true return end
        for name,n in pairs(initial) do
            local left=count(box,name)
            local taken=j.drawn[name] or 0
            out("TOAD","balance",chest.GUID,name,n,taken,left,n-taken-left)
            if n-taken~=left then j.badSupply=true end
        end
    end
    local before
    chest:ListenForEvent("worked",function(_,d)
        out("TOAD","chest_hit",chest.GUID,d.worker and d.worker.prefab,d.workleft,GetTime()-j.start)
    end)
    chest:ListenForEvent("dropitem",function(_,d)
        out("TOAD","spill",chest.GUID,d.item.prefab,d.item.components.stackable and d.item.components.stackable:StackSize() or 1,GetTime()-j.start)
    end)
    for _,item in pairs(box.slots) do
        if item.components.stackable then
            item:ListenForEvent("stacksizechange",function(i,d)
                if not before then
                    out("TOAD","external",chest.GUID,i.prefab,d.oldstacksize,d.stacksize,GetTime()-j.start)
                end
            end)
        end
    end
    chest:ListenForEvent("onopen",function(_,d)
        if not j.start or not d or d.doer~=a or before then j.badSupply=true return end
        before={}
        for name in pairs(initial) do before[name]={count(box,name),count(inv,name)} end
    end)
    chest:ListenForEvent("onclose",function(_,d)
        if not before or not d or d.doer~=a then j.badSupply=true return end
        local moved=false
        for name,pair in pairs(before) do
            local loss=pair[1]-count(box,name)
            local gain=count(inv,name)-pair[2]
            if loss~=gain or loss<0 then j.badSupply=true end
            if loss>0 then
                moved=true
                j.drawn[name]=(j.drawn[name] or 0)+loss
                if j.drawn[name]>initial[name] then j.badSupply=true end
                out("TOAD","take",chest.GUID,name,loss,gain,count(box,name),GetTime()-j.start)
            end
        end
        if moved then j.visits=(j.visits or 0)+1 end
        before=nil
    end)
end
-- Use the stock farming manager, including its player proximity and
-- mature-plant checks. Advance only the initial world timer.
local cropTimer="lordfruitfly_spawntime"
if cfg.cropSpawn then
    local clock=TheWorld.components.worldsettingstimer
    out("CROP","timer",clock:GetTimeLeft(cropTimer),TUNING.LORDFRUITFLY_INITIALSPAWN_TIME)
    TheWorld:ListenForEvent("ms_fruitflytimerfinished",function() out("CROP","elapsed") end)
    clock:SetTimeLeft(cropTimer,.1)
end

local function growField(j,at)
    local clock=TheWorld.components.worldsettingstimer
    if clock:ActiveTimerExists(cropTimer) or TheSim:FindFirstEntityWithTag("lordfruitfly")
        or TheSim:FindFirstEntityWithTag("friendlyfruitfly") then return end
    local spots={}
    for x=-2,2 do for z=-1,1 do
        if x~=0 or z~=0 then spots[#spots+1]=at+Vector3(x*TILE_SCALE/3,0,z*TILE_SCALE/3) end
    end end
    spots[#spots+1]=at
    local map=TheWorld.Map
    for _,pt in ipairs(spots) do
        if not map:IsPassableAtPoint(pt:Get()) then return end
        if map:GetTileAtPoint(pt:Get())~=WORLD_TILES.FARMING_SOIL then
            local tx,tz=map:GetTileCoordsAtPoint(pt:Get())
            map:SetTile(tx,tz,WORLD_TILES.FARMING_SOIL)
        end
    end
    for i,pt in ipairs(spots) do
        local plant=place("farm_plant_carrot",pt)
        local grow=plant.components.growable
        for stage,def in ipairs(grow.stages) do
            if def.name=="full" then grow:SetStage(stage) break end
        end
        if not plant:HasTag("fruitflyspawner") or not plant:IsNearPlayer(15,true) then return end
        local n=#TheSim:FindEntities(at.x,0,at.z,TUNING.LORDFRUITFLY_SPAWNERRADIUS,{"fruitflyspawner"})
        local lord=TheSim:FindFirstEntityWithTag("lordfruitfly")
        out("CROP","plant",plant.GUID,n,lord and lord.GUID or "-")
        if n~=i or i<15 and lord then return end
        if i==15 and lord and lord.sg.currentstate.name=="land" then
            j.cropLord=lord
            lord:ListenForEvent("loot_prefab_spawned",function(_,d)
                if current==j and d.loot and d.loot.prefab=="fruitflyfruit" then
                    j.fruit=d.loot
                    out("CROP","fruit",lord.GUID,d.loot.GUID,d.loot:HasTag("fruitflyfruit"))
                end
            end)
            lord:ListenForEvent("ms_lordfruitflykilled",function()
                if current==j then j.cropEvent=true out("CROP","killed",lord.GUID) end
            end,TheWorld)
            return lord
        end
    end
end

local function orderBox(j)
    if j.switchOrder and not j.switchOrder.summoned then j.missedOrder=true end
    local p=j.box:GetPosition()
    local kind=twins and "summon_twins" or "summon_eye"
    if cfg.huntBox then
        assert(not j.switchOrder,"a hunt cannot be reissued")
        kind=twins and "hunt_twins" or "hunt_eye"
    end
    local ok,msg=require("wicker_player_orders").Scripted("ChampionFixture",kind,{x=p.x,z=p.z})
    j.switchOrder=owner.playerOrder
    assert(ok and j.switchOrder and j.switchOrder.kind==kind,tostring(msg))
    out("BOX","order",j.box.GUID,a.GUID,kind,j.switchOrder.id,j.box._iscrimson:value())
end

local function start()
    local j={drawn={},index=1,hit={},woven=0,consumed=0,wovenHits=0,bossHealing=0}
    a.components.locomotor:Stop()
    a:ClearBufferedAction()
    a.Physics:Teleport(origin:Get())
    stock()
    for _,name in ipairs({"gunpowder","mitegland","firegland","bomb_lunarplant"}) do
        assert(not inv:Has(name,1),"excluded combat supply "..name)
    end
    if reef then
        assert(not inv:GetActiveItem(),"overstocked boat kit leaves an item on the cursor")
        out("REEF","stock",inv:NumItems(),inv:GetNumSlots(),#BOOKS,select(2,inv:Has("blowdart_pipe",1)))
    end
    if cfg.capChest then stageCapChest(j) end
    if capTest and inv:GetOverflowContainer() then
        local pack=inv:GetOverflowContainer()
        if cfg.capPack then
            j.packOK=pack.inst.prefab=="krampus_sack" and pack:GetNumSlots()==14 and inv:GetNumSlots()==15
                and inv:Has("moonglassaxe",2) and inv:Has("panflute",1) and not cfg.capChest
            assert(j.packOK,"unconfirmed Toadstool pack")
        end
        out("TOAD","pack",pack.inst.prefab,inv:GetNumSlots(),pack:GetNumSlots(),
            select(2,inv:Has("gunpowder",1)),select(2,inv:Has("panflute",1)),select(2,inv:Has("bomb_lunarplant",1)))
    end
    local c=a.components
    if cfg.nativeVitals then
        out("VITALS","native",c.health.currenthealth,c.hunger.current,c.sanity.current,c.temperature.current)
    else
        c.health:SetCurrentHealth(c.health.maxhealth)
        c.hunger:SetPercent(1)
        c.sanity:SetPercent(1)
        c.temperature:SetTemperature(cfg.temperature or 25)
    end
    j.bound,j.down={},{}
    j.cold,j.hot=c.temperature.current,c.temperature.current
    j.startPhase,j.season=TheWorld.state.phase,TheWorld.state.season
    j.environmentMismatch=j.startPhase~=cfg.phase or j.season~=cfg.season
    if roost then
        j.cavePhase=TheWorld.state.cavephase
        if j.cavePhase~=cfg.cavePhase then j.environmentMismatch=true end
    end
    out("ARENA",cfg.boss,cfg.scene,cfg.arena,j.season,j.startPhase,origin.x,origin.z)
    j.food,j.healing,j.books=supplies()
    j.lowest=c.health.maxhealth j.lost=0 j.stage=0 j.phase={} j.byMove={} j.steps={}
    j.start=GetTime()
    current=j
    TheSim:SetTimeScale(cfg.timescale or 4)
    local v
    local at=origin+Vector3(cfg.spawn or -8,0,0)
    if cfg.antTribute then
        v=antTrader
        local rocks=inv:FindItems(function(i) return i.prefab=="heatrock" end)
        assert(#rocks==2 and rocks[1].currentTempRange==1 and rocks[2].currentTempRange==1,"stones not cold")
        out("SAND","trader",antHome.GUID,v.GUID,rocks[1].GUID,rocks[2].GUID,
            TheWorld.components.sandstorms:IsSandstormActive(),v.components.health==nil)
        v:ListenForEvent("onacceptfighttribute",function(_,d)
            if current~=j then return end
            j.coldOffer=d.tributer==a and d.trigger=="freeze"
            out("SAND","accept",v.GUID,d.tributer==a,d.trigger)
        end)
        v:ListenForEvent("trade",function(_,d)
            if current~=j then return end
            local i=d.item
            j.tributeOK=j.coldOffer and d.giver==a and (i==rocks[1] or i==rocks[2])
                and i.currentTempRange==1 and select(2,inv:Has("heatrock",1))==1
            out("SAND","give",v.GUID,i.GUID,d.giver==a,i.currentTempRange,select(2,inv:Has("heatrock",1)))
        end)
    elseif cfg.cropSpawn then
        v=growField(j,at)
        if not v then return finish(j,"missing_crop_spawn") end
    elseif cfg.atriumRitual then
        assert(#AllPlayers==1 and AllPlayers[1]==a and not inv:GetActiveItem())
        j.gate=assert(TheWorld._wickerFixtureGate)
        a.components.areaaware:UpdatePosition(a.Transform:GetWorldPosition())
        assert(not j.gate:IsWaitingForStalker() and not TheWorld.components.stalkermanager:StalkerExists())
        j.targets,j.repairs,j.rewards,j.saved={},0,{},{}
        j.original=assert(inv:FindItem(function(i) return i.prefab=="shadowheart" end))
        j.key=assert(inv:FindItem(function(i) return i.prefab=="atrium_key" end))
        local amulet=require("wicker_amulet")
        j.amulet=amulet.Is(inv:GetEquippedItem(EQUIPSLOTS.BODY))
        a:ListenForEvent("equip",function(_,d)
            if current==j and d and amulet.Is(d.item) then j.amulet=true end
        end)
        out("GATE","ready",j.gate.GUID,j.key.GUID,j.original.GUID,select(2,inv:Has("fossil_piece",1)),inv:NumItems())
        local ok,why=require("wicker_boss_commitment").OpenAtrium(a,j.gate)
        if not ok then out("GATE","refused",table.concat(why,",")) return finish(j,"refused") end
    elseif moon then
        assert(#AllPlayers==1 and AllPlayers[1]==a and not inv:GetActiveItem(),"need a single player with a free cursor")
        assert(not moon.link:IsValid() and moon.site:IsValid(),"construction site did not replace link")
        j.born,j.fatalCount,j.moonItems,j.pieces,j.picked={},0,{},{},{}
        local site=moon.site.components.constructionsite
        j.initial=TheWorld.components.moonstormmanager:GetCelestialChampionsKilled()
        out("MOON","site",moon.site.GUID,j.initial,inv:NumItems(),a.components.constructionbuilder~=nil)
        for _,m in ipairs(CONSTRUCTION_PLANS[moon.site.prefab]) do
            assert(site:GetMaterialCount(m.type)==0 and inv:Has(m.type,m.amount),"bad construction stock")
        end
        local onconstructed=site.onconstructedfn
        site:SetOnConstructedFn(function(inst,doer)
            if doer~=a then j.badMoon=true end
            j.paid=site:IsComplete() and doer==a
            out("MOON","pay",inst.GUID,doer.prefab,site:GetMaterialCount("moonstorm_static_item"),
                site:GetMaterialCount("moonglass_charged"),site:GetMaterialCount("moonrockseed"),GetTime()-j.start)
            return onconstructed(inst,doer)
        end)
        TheWorld:ListenForEvent("moonboss_defeated",function()
            if current==j and j.born[3] and j.born[3].components.health:IsDead() then
                j.bossEvent=true
                out("MOON","event",j.born[3].GUID,GetTime()-j.start)
            end
        end)
        local ok,why=require("wicker_boss_commitment").OpenMoonDevice(a,moon.site)
        if not ok then out("MOON","refused",table.concat(why,",")) return finish(j,"refused") end
    elseif reef then
        local b=reef.boat
        v=reef.king
        j.targets,j.rows,j.aboard,j.trades={v},0,true,0
        j.nativeKing=reef.sp.components.childspawner.childrenoutside[v]~=nil and #v.socketed==0
            and v.components.health.currenthealth==12000 and not v:IsAsleep()
        assert(j.nativeKing and not inv:Has("hermit_cracked_pearl",1) and not inv:Has("moon_altar_crown",1))
        out("REEF","site",reef.sp.GUID,v.GUID,b.GUID,reef.winch.GUID,#v.socketed,v.components.health.currenthealth,b:GetPosition():Dist(v:GetPosition()))
        b:ListenForEvent("rowed",function(_,who)
            if who==a then
                j.rows=j.rows+1
                out("REEF","row",b.GUID,j.rows,b:GetPosition():Dist(v:IsValid() and v:GetPosition() or origin),GetTime()-j.start)
            end
        end)
        TheWorld:ListenForEvent("CHEVO_seastack_mined",function(_,d)
            if d.doer==a then out("REEF","mined",d.target.GUID,b.GUID,GetTime()-j.start) end
        end)
        b:ListenForEvent("healthdelta",function(_,d) if d.amount~=0 then out("REEF","hull",b.GUID,d.amount,b.components.health.currenthealth,GetTime()-j.start) end end)
        v:ListenForEvent("trade",function(_,d)
            local n=#v.socketed
            local gem=v.socketed[n]
            if d.giver~=a or n~=j.trades+1 or not gem or gem.itemprefab~=d.item.prefab then j.foreign=true return end
            j.trades=n
            out("REEF","socket",v.GUID,d.giver.prefab,n,gem.itemprefab,gem.slot,GetTime()-j.start)
            if n==9 then
                j.armed=v.gemcount.pearl==1 and v:HasTag("epic") and v.components.health.currenthealth==12000
                out("REEF","active",v.GUID,j.armed,v.gemcount.pearl,v.gemcount.purple,v.gemcount.red,v.gemcount.orange)
            end
        end)
        v:ListenForEvent("healthdelta",function(_,d)
            if d.newpercent<d.oldpercent and (not j.armed or d.afflicter~=a) then j.foreign=true end
            out("REEF","damage",v.GUID,d.afflicter and d.afflicter.prefab,d.amount,v.components.health.currenthealth,GetTime()-j.start)
        end)
        v:ListenForEvent("newstate",function(_,d)
            if d.statename=="death" then j.deathState=true end
            if d.statename=="taunt" then j.walls=(j.walls or 0)+1 end
            out("REEF","state",v.GUID,d.statename,GetTime()-j.start)
        end)
        v:ListenForEvent("death",function(_,d)
            j.fatal=d and d.afflicter==a
            j.zero=v.components.health.currenthealth<=0
            out("REEF","death",v.GUID,j.fatal,GetTime()-j.start,v.components.health.currenthealth)
        end)
    elseif sea then
        j.targets,j.rows,j.aboard={},0,true
        local site,b=sea.site,sea.boat
        for _,event in ipairs({"anchor_lowered","anchor_raised"}) do
            sea.anchor:ListenForEvent(event,function(obj) out("SEA",event,obj.GUID,obj:GetCurrentPlatform()==b,GetTime()-j.start) end)
        end
        assert(not inv:Has("malbatross_beak",1) and a:GetPosition():Dist(site:GetPosition())>20)
        out("SEA","site",site.GUID,b.GUID,site:GetPosition():Dist(a:GetPosition()),cfg.bobber,cfg.spinner)
        assert(sea.rod:GetCurrentPlatform()==b and sea.rod:HasTag("lightningrod"))
        out("SEA","rig",b.GUID,sea.anchor.GUID,sea.rod.GUID)
        sea.rod:ListenForEvent("lightningstrike",function(v)
            out("SEA","lightning",v.GUID,v:GetCurrentPlatform()==b,GetTime()-j.start)
        end)
        b:ListenForEvent("rowed",function(_,doer)
            if doer==a then
                j.rows=j.rows+1
                out("SEA","row",b.GUID,j.rows,site:GetPosition():Dist(b:GetPosition()),GetTime()-j.start)
            end
        end)
        TheWorld:ListenForEvent("ms_shoalfishhooked_redux",function(_,d)
            if d.fisher==a and d.fish_shoal==site then
                j.hooks=(j.hooks or 0)+1
                out("SEA","hook",site.GUID,j.hooks,GetTime()-j.start)
            end
        end)
    elseif ice then
        local arena=ice.arena
        assert(arena.caughtfish==0 and ice.m:GetArenaStateString()=="CREATEDARENA" and arena.fishinghole)
        assert(TheWorld.Map:GetTileAtPoint(origin:Get())==WORLD_TILES.OCEAN_ICE)
        j.targets,j.boots,j.catches,j.radius={},{},{},arena.radius
        if cfg.iceTrade then assert(not inv:FindItem(function(i) return i.prefab=="bootleg" or i:HasTag("oceanfish") end)) end
        local hole=arena.fishinghole
        out("ICE","site",hole.GUID,arena.radius,ice.m:GetFishPrefab(),ice.m:GetArenaStateString())
        hole:ListenForEvent("startfishinginvirtualocean",function(_,d)
            if d.fisher==a and d.rod==inv:GetEquippedItem(EQUIPSLOTS.HANDS) then
                j.casts=(j.casts or 0)+1
                out("ICE","cast",hole.GUID,d.rod.GUID,j.casts,GetTime()-j.start)
            end
        end)
        a:ListenForEvent("fishcaught",function(_,d)
            local fish=d.fish
            local w=fish.components.weighable:GetWeight()
            j.catches[w]=fish.fish_def.prefab.."_inv"
            j.fished=(j.fished or 0)+1
            out("ICE","caught",hole.GUID,fish.GUID,fish.prefab,w,j.fished,GetTime()-j.start)
        end)
        a:ListenForEvent("itemget",function(_,d)
            local i=d and d.item
            local w=i and i.components.weighable
            if current==j and i and w and i:HasTag("oceanfish") then
                out("ICE","bag",i.GUID,i.prefab,w:GetWeight(),w:GetWeightPercent(),arena.caughtfish,GetTime()-j.start)
            end
        end)
        local ok,why=require("wicker_boss_commitment").OpenFrostjaw(a,cfg.iceTrade)
        if not ok then out("ICE","refused",table.concat(why,",")) return finish(j,"refused") end
    elseif cfg.revenantSite then
        j.targets,j.awaitMission={},true
        if phase=="night" then
            local head=inv:GetEquippedItem(EQUIPSLOTS.HEAD)
            out("CORE","night",head and head.prefab,"no fixture lantern")
        end
        TheWorld:ListenForEvent("ms_wagpunk_constructrobot",function()
            if current~=j then return end
            j.warPlaced=(j.warPlaced or 0)+1
            out("WAR","placed",j.warPlaced,site.m:GetTotalDronePlacementCount(),site.robot:IsSocketed())
        end)
    elseif war then
        j.targets={}
        local m=war.m
        TheWorld:ListenForEvent("ms_wagpunk_constructrobot",function()
            j.warPlaced=(j.warPlaced or 0)+1
            out("WAR","placed",j.warPlaced,m:GetTotalDronePlacementCount(),war.robot:IsSocketed())
        end)
        TheWorld:ListenForEvent("ms_wagpunk_lever_activated",function()
            local r,b=0,0
            for drone in pairs(m.wagdrones) do
                if drone.prefab=="wagdrone_rolling" then r=r+1 elseif drone.prefab=="wagdrone_flying" then b=b+1 end
            end
            j.perimeter=r+b==6 and r*b>0
            if cfg.wagBuild then
                local expected=0
                for _,name in ipairs(KIT) do
                    if name=="gestalt_cage_filled1" then expected=expected+1 end
                end
                j.perimeter=j.perimeter and r==expected
            end
            j.core=war.robot:IsSocketed()
            local body=inv:GetEquippedItem(EQUIPSLOTS.BODY)
            local head=inv:GetEquippedItem(EQUIPSLOTS.HEAD)
            out("WAR","ready",body and body.prefab,head and head.prefab,select(2,inv:Has("bomb_lunarplant",1)))
            j.activated=a:IsNear(m.lever,5) and #AllPlayers==1 and m.wagboss==war.robot
            out("WAR","lever",m.lever.GUID,a.GUID,r,b,j.core,j.activated)
        end)
        TheWorld:ListenForEvent("ms_wagboss_alter_defeated",function(_,ent)
            j.unlocked=ent==j.nextWar
            out("WAR","unlock",ent.GUID,j.unlocked)
        end)
        if cfg.wagBuild then
            -- No fixture call to OpenWag here. Wait for C101/C102 and
            -- the ordinary server brain to admit this job on its own.
            j.awaitMission=true
        else
            local ok,why=require("wicker_boss_commitment").OpenWag(a)
            if not ok then out("WAR","refused",table.concat(why,",")) return finish(j,"refused") end
        end
    elseif vault then
        assert(#AllPlayers==1 and AllPlayers[1]==a and not inv:Has("vault_key",1))
        j.targets,j.slot,j.parts,j.pulses,j.socketed={},{},{},{},{}
        j.charges,j.sockets=0,0
        j.towerLit,j.alerted={},{}
        a:ListenForEvent("picksomething",function(_,d)
            if current==j and j.sockets==4 and d and d.object==vault.tr:GetEntity("keypedestal").activator
                and d.loot and d.loot.prefab=="vault_key" then
                j.pickedKey=d.loot
                out("TOWER","pedestal",vault.t.GUID,d.object.GUID,d.loot.GUID)
            end
        end)
        local watching={}
        a:ListenForEvent("dropitem",function(_,d)
            local i=d and d.item
            if not i or i.prefab~="gunpowder" or watching[i] then return end
            watching[i]=true
            out("TOWER","stack",i.GUID,i.components.stackable:StackSize())
            i:ListenForEvent("onignite",function(_,evt)
                if evt and evt.doer==a and evt.source and evt.source.prefab=="torch" then
                    j.towerLit[i]=true
                    out("TOWER","lit",i.GUID,a.GUID,evt.source.GUID)
                end
            end)
        end)
        for n=1,4 do
            assert(not vault.tr:GetEntity("activator"..n):GotSpark() and vault.tr:GetEntity("pillar"..n))
        end
        local ok,why=require("wicker_boss_commitment").OpenTowers(a,vault.t,cfg.vaultKey)
        if not ok then out("TOWER","refused",table.concat(why,",")) return finish(j,"refused") end
    elseif roost then
        assert(#AllPlayers==1 and AllPlayers[1]==a)
        j.normal,j.targets,j.batLoot=roost.den,{},{}
        local dark=cfg.boss=="bat_boss_shadow"
        if cfg.raiseStalker then
            assert(not TheWorld.components.stalkermanager:StalkerExists())
            a.components.areaaware:UpdatePosition(a.Transform:GetWorldPosition())
            j.repairs=0
            j.initial=select(2,inv:Has("fossil_piece",1))
            j.original=inv:FindItem(function(i) return i.prefab=="shadowheart_infused" end)
            out("BAT","materials",j.initial,j.original and j.original.GUID,j.normal.GUID)
        elseif dark then j.npc=place("stalker_npc",origin) end
        a:ListenForEvent("equip",function(_,d)
            if d.eslot~=EQUIPSLOTS.HEAD then return end
            local i=d.item
            if i.prefab=="bat_boss" or i.prefab=="bat_boss_shadow" then
                j.attached=(j.attached or 0)+1
                out("BAT","attached",i.GUID,GetTime()-j.start)
            else out("BAT","helmet",i.GUID,i.prefab,GetTime()-j.start) end
        end)
        a:ListenForEvent("unequip",function(_,d)
            local i=d.item
            if i.prefab=="bat_boss" or i.prefab=="bat_boss_shadow" then
                j.removed=(j.removed or 0)+1
                out("BAT","removed",i.GUID,GetTime()-j.start)
            end
        end)
        local ok,why=require("wicker_boss_commitment").OpenBat(a,j.normal,dark)
        if not ok then out("BAT","refused",table.concat(why,",")) return finish(j,"refused") end
    elseif herd then
        assert(#AllPlayers==1 and AllPlayers[1]==a)
        j.normal,j.rockLoot=herd.normal,{}
        local dark=cfg.boss=="rocky_boss_shadow"
        if cfg.raiseStalker then
            assert(not TheWorld.components.stalkermanager:StalkerExists())
            a.components.areaaware:UpdatePosition(a.Transform:GetWorldPosition())
            j.targets,j.repairs={},0
            j.initial=select(2,inv:Has("fossil_piece",1))
            j.original=inv:FindItem(function(i) return i.prefab=="shadowheart_infused" end)
            out("ROCK","materials",j.initial,j.original and j.original.GUID,j.normal.GUID,a:GetPosition():Dist(j.normal:GetPosition()))
        elseif dark then
            j.npc=place("stalker_npc",origin)
            for _,obj in ipairs({j.npc,j.normal}) do
                obj:ListenForEvent("newstate",function(v,d)
                    if current==j and not j.successor then
                        out("ROCK","ritual",v.GUID,v.prefab,d.statename,GetTime()-j.start)
                    end
                end)
            end
            j.targets={}
        else j.targets={j.normal} end
        local ok,why=require("wicker_boss_commitment").OpenRock(a,j.normal,dark)
        if not ok then out("ROCK","refused",table.concat(why,",")) return finish(j,"refused") end
    elseif wormTest then
        local waves=TheWorld.components.hounded
        assert(waves and TheWorld:HasTag("cave") and not Shard_IsMaster() and #AllPlayers==1 and AllPlayers[1]==a)
        j.targets,j.wormLoot,j.entryRelease={},{},owner.lastCommitment
        if cfg.boss=="worm_boss_shadow" then j.npc=place("stalker_npc",origin+Vector3(2,0,0)) end
        TheWorld:PushEvent("hounds_worm_boss_setdifficulty","always")
        TheWorld:PushEvent("hounded_forceplannewattack")
        local plan=waves:OnSave()
        j.wave=plan.wave_pre_upgraded=="available" and not plan.wave_upgraded_record
        out("WORM","wave",j.wave,plan.wave_pre_upgraded,TheShard:GetShardId(),j.npc and j.npc.GUID)
        if not j.wave then return finish(j,"no_upgrade") end
        waves:ForceNextWave()
    elseif cfg.hive then
        assert(#AllPlayers==1 and AllPlayers[1]==a and not inv:Has("hivehat",1) and not inv:Has("royal_jelly",1)
            and not inv:Has("blueprint",1),"hive test requires solo player without rewards")
        j.targets={}
        hive:ListenForEvent("worked",function(_,d)
            if current==j and d and d.worker==a and inv:GetEquippedItem(EQUIPSLOTS.HANDS)
                and inv:GetEquippedItem(EQUIPSLOTS.HANDS).prefab=="hammer" then
                j.hammers=(j.hammers or 0)+1
                out("HIVE","hammer",hive.GUID,d.workleft,GetTime()-j.start)
            end
        end)
        local ok,why=require("wicker_boss_commitment").OpenHive(a,hive)
        if not ok then out("HIVE","refused",table.concat(why,",")) return finish(j,"refused") end
    elseif cfg.lavaField then
        assert(#AllPlayers==1 and AllPlayers[1]==a and dragon.components.homeseeker.home==lavaHome)
        assert(dragon.components.health:GetPercent()==1 and not inv:Has("dragon_scales",1))
        v=dragon
        j.targets={dragon}
        out("LAVA","ready",v.GUID,lavaHome.GUID,v.components.health.currenthealth,v:IsAsleep())
    elseif cfg.fossils then
        assert(#AllPlayers==1 and AllPlayers[1]==a and not TheWorld.components.stalkermanager:StalkerExists())
        a.components.areaaware:UpdatePosition(a.Transform:GetWorldPosition())
        assert(not a.components.areaaware:CurrentlyInTag("Atrium"))
        j.cavern=TheWorld:HasTag("cave") and not Shard_IsMaster()
        assert(cavern==j.cavern)
        j.targets,j.repairs={},0
        j.initial=select(2,inv:Has("fossil_piece",1))
        j.original=inv:FindItem(function(i) return i.prefab=="shadowheart" end)
        out("FOSSIL","ready",j.initial,j.original and j.original.GUID,j.cavern,TheWorld.net.components.clock:GetTimeUntilPhase("day"))
        local ok,why=require("wicker_boss_commitment").OpenFossil(a)
        if not ok then out("FOSSIL","refused",table.concat(why,",")) return finish(j,"refused") end
    elseif cfg.stash then
        assert(#AllPlayers==1 and AllPlayers[1]==a and not inv:Has("klaussackkey",1),"need one actor without a key")
        j.targets={}
        j.sack=place("klaus_sack",origin+Vector3(-4,0,0))
        j.bundles=0
        local drop=j.sack.components.lootdropper
        local fling=drop.FlingItem
        function drop:FlingItem(item,...)
            local result=fling(self,item,...)
            if current==j and j.unlock and item:IsValid() and (item.prefab=="bundle" or item.prefab=="gift")
                and item.components.unwrappable then
                j.bundles=j.bundles+1
                out("SACK","reward",j.sack.GUID,item.GUID,item.prefab)
            end
            return result
        end
        local ok,why=require("wicker_boss_commitment").OpenStash(a,j.sack)
        if not ok then out("SACK","refused",table.concat(why,",")) return finish(j,"refused") end
        out("SACK","assigned",j.sack.GUID)
    elseif capTest then
        assert(#AllPlayers==1 and AllPlayers[1]==a and not inv:Has("shroom_skin",1) and not inv:Has("blueprint",1))
        j.targets,j.cap,j.toadPlans={},cap,{}
        local bird=inv:FindItem(function(i) return i.prefab=="canary_poisoned" end)
        if bird then
            bird:ListenForEvent("loot_prefab_spawned",function(_,d)
                if j.birdDropped and d and d.loot and d.loot.prefab=="feather_canary" then
                    j.feathers=(j.feathers or 0)+1
                    out("TOAD","feather",bird.GUID,d.loot.GUID)
                end
            end)
            bird:ListenForEvent("ondropped",function() j.birdDropped=true out("TOAD","bird",bird.GUID) end)
        end
        cap:ListenForEvent("poisonburst",function(_,d)
            if bird and j.birdDropped and d and d.source==bird and cap._dark:value() then
                j.poisoned=true
                out("TOAD","burst",cap.GUID,bird.GUID,cap:GetPosition():Dist(bird:GetPosition()),GetTime()-j.start)
            end
        end)
        cap:ListenForEvent("worked",function(_,d)
            if not d or d.worker~=a or cap._dark:value()~=(cfg.boss=="toadstool_dark") then j.foreign=true return end
            if j.feathers and not j.featherChecked then
                j.featherChecked=true
                out("TOAD","gathered",cap.GUID,j.feathers,select(2,inv:Has("feather_canary",1)))
            end
            out("TOAD","chop",cap.GUID,d.workleft,cap._dark:value(),GetTime()-j.start)
            if d.workleft<=0 then j.chopped=true end
        end)
        cap:ListenForEvent("toadstoolstatechanged",function(_,state)
            local t=cap.components.entitytracker:GetEntity("toadstool")
            if state~=0 or not t then return end
            assert(not j.last and t.prefab==cfg.boss and t.components.health:GetPercent()==1)
            j.emerged=true
            j.targets={t}
            out("TOAD","emerge",cap.GUID,t.GUID,t.prefab,t.components.health.currenthealth,GetTime()-j.start)
            enter(j,t)
        end)
        TheWorld:ListenForEvent("toadstoolkilled",function(_,d)
            j.capKilled=d and d.spawner==cap and d.toadstool==j.last
            out("TOAD","cap_kill",cap.GUID,d.toadstool.GUID,j.capKilled)
        end)
        local powder=false
        local watching={}
        a:ListenForEvent("dropitem",function(_,d)
            local i=d and d.item
            if not i or i.prefab~="gunpowder" or a.components.health:IsDead() then return end
            out("TOAD","stack",i.GUID,i.components.stackable:StackSize(),GetTime()-j.start,j.last.components.sleeper:IsAsleep())
            if watching[i] then return end
            watching[i]=true
            i:ListenForEvent("onignite",function(_,evt)
                if evt and evt.doer==a and evt.source and evt.source.prefab=="torch" then
                    j.ignited=i
                    j.fireUntil=GetTime()+6.2
                    out("TOAD","lit",i.GUID,j.last.GUID,GetTime()-j.start)
                end
            end)
        end)
        local ok,why=require("wicker_boss_commitment").OpenCap(a,cap,cfg.boss=="toadstool_dark",powder,j.chest)
        if not ok then out("TOAD","refused",table.concat(why,",")) return finish(j,"refused") end
    elseif junk then
        assert(#AllPlayers==1 and AllPlayers[1]==a and not inv:Has("wagpunk_bits",1)
            and not inv:Has("scrap_monoclehat",1) and not inv:Has("wagpunkbits_kit",1) and not inv:Has("blueprint",1))
        -- With no client there may be no sleep/wake edge after supplying
        -- the earlier moonstorm event. Run the stock wake check explicitly
        -- in that case. Never set hascannon or the drawn weapon here.
        if cfg.postChampion and not heap.hascannon then
            out("SCRAP","wake",heap.GUID)
            heap:OnEntityWake()
        end
        j.hasCannon=heap.hascannon or false
        out("SCRAP","equipment",heap.GUID,j.hasCannon,TheWorld.components.moonstormmanager:GetCelestialChampionsKilled())
        assert(j.hasCannon==(cfg.postChampion or false),"cannon history mismatch")
        j.targets,j.picks,j.bits={},0,0
        heap:ListenForEvent("picked",function(_,d)
            if current~=j or j.uncovered then return end
            local monster=TheWorld.components.forestdaywalkerspawner.daywalker
            if not (d and d.picker==a and monster and monster.components.entitytracker:GetEntity("junk")==heap) then
                j.foreign=true return
            end
            local step=monster.buried and heap.daywalker_state or 3
            if step==j.picks and monster==j.last then
                out("SCRAP","unchanged",heap.GUID,monster.GUID,step,GetTime()-j.start)
                return
            end
            j.picks=j.picks+1
            if step~=j.picks or j.last and monster~=j.last then j.foreign=true end
            out("SCRAP","pick",heap.GUID,monster.GUID,step,monster.buried or false,GetTime()-j.start)
            if not j.last then
                j.targets={monster}
                enter(j,monster)
            end
            if not monster.buried and not heap.daywalker and monster.components.health:GetPercent()==1 then j.uncovered=true end
        end)
        local ok,why=require("wicker_boss_commitment").OpenHeap(a,heap)
        if not ok then out("SCRAP","refused",table.concat(why,",")) return finish(j,"refused") end
    elseif prison then
        assert(#AllPlayers==1 and AllPlayers[1]==a and prisoner.chained and not prisoner.hostile)
        assert(not inv:Has("dreadstone",1) and not inv:Has("horrorfuel",1) and not inv:Has("blueprint",1))
        v=prisoner
    elseif garden then
        assert(#AllPlayers==1 and AllPlayers[1]==a and guardian.components.health:GetPercent()==1,"need a fresh guardian")
        assert(not inv:Has("atrium_key",1) and not inv:Has("minotaurhorn",1),"preloaded reward")
        v=guardian
    elseif cfg.newMoon then
        assert(#AllPlayers==1 and AllPlayers[1]==a,"need one offline Wickerbottom")
        j.targets,j.sculptures,j.chessSeen,j.chessKills,j.chessPoints={},{},{},{},{}
        local offsets={Vector3(-3,0,0),Vector3(-6,0,4),Vector3(-6,0,-4)}
        for i,name in ipairs(members) do
            local pt=origin+offsets[i]
            local piece=place("chesspiece_"..name:sub(8).."_marble",pt)
            j.sculptures[i],j.chessPoints[name]=piece,pt
            piece:ListenForEvent("worked",function(_,data)
                if current==j and data and data.worker==a and TheWorld.state.isnewmoon then
                    j.hammer=true
                    out("CHESS","hammer",piece.prefab,piece.GUID,GetTime()-j.start)
                end
            end)
        end
        TheWorld:PushEvent("ms_setmoonphase",{moonphase="new",iswaxing=true})
    elseif cfg.terrarium then
        -- Setup activates the box only. Its timers, target selection,
        -- arrival, aggro and daytime removal all belong to the prefab.
        assert((cfg.boss=="eyeofterror" or twins) and #AllPlayers==1 and AllPlayers[1]==a,"need one offline Wickerbottom")
        j.box=place("terrarium",origin+Vector3(1,0,0))
        if cfg.guideBox then
            j.box:ListenForEvent("trade",function(box,d)
                if current==j then
                    j.crimson=d.giver==a and d.item.prefab=="nightmarefuel" and box._iscrimson:value()
                    out("BOX","trade",box.GUID,d.giver.GUID,d.item.prefab,j.crimson)
                end
            end)
            orderBox(j)
        else
            if twins then
                local fuel=assert(SpawnPrefab("nightmarefuel"))
                assert(j.box.components.trader:AcceptGift(a,fuel,1) and j.box._iscrimson:value(),"crimson trade failed")
                j.crimson=true
            end
            local switch=j.box.components.activatable
            assert(switch:CanActivate(a),"box unavailable")
            switch:DoActivate(a)
            assert(j.box.is_on,"failed to activate Terrarium")
            out("TERRARIUM",j.box.GUID,"on",j.startPhase)
        end
        j.targets={}
    elseif trialRoom then
        v=assert(trialRoom.components.entitytracker:GetEntity("charlie_boss"))
        assert(v.prefab==BOSS.chain[1],"unexpected stage "..v.prefab.."/"..v.sg.currentstate.name)
        assert(v:IsInArena(),"boss outside arena")
        assert(TheWorld.Map:IsPointInCharlieBossArena(a.Transform:GetWorldPosition()),"actor outside arena")
        j.nativeRoom=true
        out("ROOM",trialRoom.GUID,v.prefab,v.GUID)
        TheWorld:ListenForEvent("ms_defeated_shrouden",function()
            if current==j and j.finishedEye then j.event=true end
        end)
    elseif BOSS.make then v=BOSS.make(origin,j)
    elseif cfg.boss=="twins" then
        local manager=place("twinmanager",at)
        manager:PushEvent("arrive",a)
        j.targets={assert(manager.components.entitytracker:GetEntity("twin1")),assert(manager.components.entitytracker:GetEntity("twin2"))}
        v=j.targets[1]
    else
        v=place(BOSS.chain[cfg.startStage or 1],at)
        if BOSS.state then v.sg:GoToState(BOSS.state) end
        if group then
            j.targets={v}
            for n=2,#members do
                table.insert(j.targets,place(members[n],origin+Vector3(-8*math.cos(2*math.pi*(n-1)/#members),0,8*math.sin(2*math.pi*(n-1)/#members))))
            end
        end
        if cfg.mooseNest then hatchNest(j,v) end
        if cfg.boss=="klaus" then v:SpawnDeer()
        elseif cfg.boss=="antlion" then v:StartCombat(a)
        elseif cfg.boss=="daywalker" then v:MakeUnchained() v:MakeHostile()
        elseif cfg.boss=="eyeofterror" then v.sg:GoToState("arrive")
        elseif cfg.boss=="sharkboi" then v:StartAggro()
        elseif cfg.boss=="wagboss_robot" then v:BreakGlass() v.sg:GoToState("activate")
        elseif cfg.boss=="crabking" then
            v:SocketItem(SpawnPrefab("hermit_pearl"))
            for k=1,8 do v:SocketItem(SpawnPrefab("purplegem")) end
        end
    end
    if cfg.boss~="champion" and not j.targets then j.targets={v} end
    if cfg.boss=="scion" then
        j.extra={}
        for k=0,2 do
            local theta=k*2*math.pi/3
            local leg=SpawnPrefab("wagboss_robot_leg")
            leg.entity:SetCanSleep(false)
            leg:StartTrackingBoss(v)
            leg.Physics:Teleport(origin.x+10*math.cos(theta),0,origin.z+10*math.sin(theta))
            table.insert(j.extra,leg)
        end
    end
    if not cfg.antTribute then
        for _,target in ipairs(j.targets or {v}) do enter(j,target) end
    end
    if cfg.lavaField then
        local ok,why=require("wicker_boss_commitment").OpenDragonfly(a,dragon)
        if not ok then out("LAVA","refused",table.concat(why,",")) return finish(j,"refused") end
    end
    if prison then
        local ok,why=require("wicker_boss_commitment").OpenPrison(a,prisoner)
        if not ok then out("PRISON","refused",table.concat(why,",")) return finish(j,"refused") end
    end
    if garden then
        -- Give the same objective that a route reaching the Walled Garden
        -- would select. The boss still has to acquire its target naturally.
        out("GARDEN","ready",guardian:IsAsleep(),guardian.components.combat.retargettask~=nil,
            guardian.components.combat:CanTarget(a),a:HasTag("character"),a:HasTag("notarget"))
        if guardian:IsAsleep() or not guardian.components.combat.retargettask then
            return finish(j,"sleeping_guardian")
        end
        j.guardianAwake=true
        guardian:ListenForEvent("entitysleep",function()
            if current==j and not j.killed then j.guardianAwake=false end
        end)
        local ok,why=require("wicker_boss_commitment").Engage(a,guardian)
        if not ok then out("GARDEN","refused",table.concat(why,",")) return finish(j,"refused") end
    end
    if cfg.hunt then
        local pt=v:GetPosition()
        local ok,msg=require("wicker_player_orders").Scripted("ChampionFixture","hunt",{x=pt.x,z=pt.z})
        j.hunt=owner.playerOrder
        j.huntMarked=ok and j.hunt and j.hunt.kind=="hunt"
            and require("wicker_combat_targets").Current(j.hunt)==v
        out("HUNT",v.prefab,v.GUID,tostring(j.huntMarked),tostring(msg))
        if not j.huntMarked then return finish(j,"unconfirmed_hunt") end
    end
    if cfg.adds then
        local function addGuard(enemy)
            if current~=j then return end
            local point=a:GetPosition()+Vector3(5,0,0)
            if cfg.wagGuard then
                local map,util=TheWorld.Map,require("prefabs/wagboss_util")
                point=nil
                for i=0,15 do
                    local theta=i*math.pi/8
                    local q=a:GetPosition()+Vector3(math.cos(theta),0,math.sin(theta))*5
                    if map:IsPointInWagPunkArenaAndBarrierIsUp(q:Get()) and map:IsPassableAtPoint(q:Get())
                        and not map:IsGroundTargetBlocked(q) and q:DistSq(enemy:GetPosition())>4^2
                        and not util.HasFissure(util.TileCoordsToId(map:GetTileCoordsAtPoint(q:Get()))) then
                        point=q
                        break
                    end
                end
                if not point then return end
            end
            local extra=place(ocean and "killerbee" or "hound",point)
            if cfg.wagGuard then
                out("WAR","guard_enter",cfg.wagGuard,enemy.GUID,extra.GUID,GetTime()-j.start)
                j.arenaHound=extra
                j.guardDelay=GetTime()-j.guardDue
                if cfg.wagDarts then
                    out("WAR","hound_hp",extra.GUID,extra.components.health.currenthealth,enemy.sg.currentstate.name)
                    extra:ListenForEvent("healthdelta",function(_,d)
                        if current==j and d and d.newpercent<d.oldpercent then
                            out("WAR","hound_damage",extra.GUID,d.afflicter and d.afflicter.prefab,
                                d.amount,extra.components.health.currenthealth,GetTime()-j.start)
                        end
                    end)
                end
            end
            if ice then
                extra:ListenForEvent("death",function(_,d) out("ICE","hound",extra.GUID,d and d.afflicter==a,GetTime()-j.start) end)
            end
            if vault then
                extra:ListenForEvent("death",function(_,d)
                    out("TOWER","hound",extra.GUID,d and d.afflicter==a)
                end)
            end
            if roost then
                extra:ListenForEvent("death",function(_,d)
                    out("BAT","guard",extra.GUID,d and d.afflicter and d.afflicter.prefab,GetTime()-j.start)
                end)
            end
            if herd then
                extra:ListenForEvent("death",function(_,d)
                    out("ROCK","guard",extra.GUID,d and d.afflicter and d.afflicter.prefab,GetTime()-j.start)
                end)
            end
            if wormTest then
                extra:ListenForEvent("death",function(_,d)
                    out("WORM","guard",extra.GUID,d and d.afflicter and d.afflicter.prefab,GetTime()-j.start)
                end)
            end
            if cfg.capGuard or cfg.guideBox or cfg.surfaceProof or site or cfg.boss=="mutatedwarg" or cfg.boss=="moose" or cfg.boss=="spiderqueen" or cfg.boss=="bearger" or cfg.boss=="deerclops" then
                if cfg.trace then
                    extra:ListenForEvent("droppedtarget",function()
                        if current==j then out("GUARD","dropped",GetTime()-j.start,extra.sg.currentstate.name,extra.components.health.currenthealth) end
                    end)
                    extra:ListenForEvent("newcombattarget",function(_,d)
                        if current==j then out("GUARD","target",GetTime()-j.start,d and d.target and d.target.prefab) end
                    end)
                end
                extra:ListenForEvent("death",function(_,d)
                    if current~=j then return end
                    j.ownHound=d and d.afflicter==a
                    if cfg.wagGuard then
                        j.guardDuring=j.ownHound and enemy:IsValid() and not enemy.components.health:IsDead()
                            and war.m.wagboss==enemy and j.hit[enemy]
                        out("WAR","guard_finish",cfg.wagGuard,enemy.GUID,extra.GUID,j.guardDuring,GetTime()-j.start)
                    end
                    out("GUARD","hound",extra.GUID,j.ownHound,GetTime()-j.start,d and d.afflicter and d.afflicter.prefab)
                end)
            end
            extra.components.combat:SetTarget(a)
            j.added=true
        end
        if cfg.wagGuard then j.spawnGuard=addGuard
        else TheWorld:DoTaskInTime(12,function() addGuard() end) end
    end
    if cfg.insert and cfg.insert<0 then
        j.timer=TheWorld:DoTaskInTime(cfg.limit,function() if current==j then finish(j,"timeout") end end)
        return
    end
    -- E01: a Guide order mid-fight waits as a candidate.
    TheWorld:DoTaskInTime(cfg.insert or 60,function()
        if current~=j then return end
        local before=owner.playerOrder
        local point=reef and {x=reef.order.x,z=reef.order.z} or sea and {x=sea.order.x,z=sea.order.z} or {x=origin.x+10,z=origin.z+10}
        if not require("wicker_command_area").IsGround(point.x,point.z) then
            point={x=origin.x,z=origin.z}
        end
        local ok,msg=require("wicker_player_orders").Scripted("ChampionFixture","chop",point)
        local c2=owner.commitment
        if ok and c2 and #c2.waiting>0 then
            local o=c2.waiting[#c2.waiting]
            j.deferredOrder,j.deferredID,j.alreadyStarted=o,o.id,o.startedAt
            j.previousRelease=owner.lastCommitment
        end
        j.insert=string.format("%s/%s/head_kept=%s/candidates=%d",tostring(ok),c2 and "committed" or "free",
            tostring(owner.playerOrder==before),c2 and #c2.waiting or -1)
        out("INSERT",j.index,j.insert,tostring(msg))
    end)
    j.timer=TheWorld:DoTaskInTime(cfg.limit or 1800,function() if current==j then finish(j,"timeout") end end)
end

if moon and cfg.trace then
    a:ListenForEvent("feetslipped",function()
        if current then out("MOON","slip",GetTime()-current.start,a.components.locomotor:GetRunSpeed()) end
    end)
end
a:ListenForEvent("healthdelta",function(_,data)
    local j=current
    if not j then return end
    j.lowest=math.min(j.lowest,a.components.health.currenthealth)
    local amount=data and data.amount
    if data and data.oldpercent and data.newpercent then
        amount=(data.newpercent-data.oldpercent)*a.components.health.maxhealth
    end
    if amount and amount>0 then j.recovered=(j.recovered or 0)+amount end
    if amount and amount<0 then
        j.lost=j.lost-amount
        local p=j.phase[j.stage]
        if p then p.lost=p.lost-amount end
        local src=data.afflicter
        local key=src and src.prefab and (src.prefab..(src.sg and ("/"..src.sg.currentstate.name) or "")) or tostring(data.cause or "?")
        j.byMove[key]=(j.byMove[key] or 0)-amount
    end
end)
a:ListenForEvent("attacked",function(_,data)
    local p=current and current.phase[current.stage]
    if p then p.taken=p.taken+1 end
    if current and cfg.trace then
        local src=data and data.attacker
        local act=a:GetBufferedAction()
        local boss=src and CHAIN[src.prefab] and src or nil
        if cfg.newMoon then
            local armor,stock=0,0
            for _,item in ipairs(inv:FindItems(function(i) return i.components.armor~=nil end)) do
                local n=item.components.armor.condition or 0
                stock=stock+n
                if inv:GetEquippedItem(EQUIPSLOTS.BODY)==item then armor=n end
            end
            out("CHESS","wear",GetTime()-current.start,armor,stock)
        elseif moon then
            -- Sample equipped slots after damage. A spare in the bag cannot
            -- protect her from the next pulse of the same sweep.
            local function worn(slot)
                local item=inv:GetEquippedItem(slot)
                if not item then return "empty" end
                local armor=item.components.armor
                return item.prefab.."="..(armor and string.format("%.1f",armor.condition) or "unarmored")
            end
            out("MOON","wear",GetTime()-current.start,worn(EQUIPSLOTS.HEAD),worn(EQUIPSLOTS.BODY),
                a.components.temperature.current,a.components.sanity.current)
            out("MOON","motion",GetTime()-current.start,a.components.locomotor:GetRunSpeed(),
                a.components.grogginess:IsGroggy(),a:HasDebuff("shroomsleepimmunity"),
                a:HasDebuff("mitegland_debuff"),TheWorld.state.temperature)
        end
        out("HIT",string.format("t=%.2f",GetTime()-current.start),src and src.prefab or "?",
            src and src.sg and src.sg.currentstate.name or "-",
            src and src:IsValid() and string.format("d=%.1f",math.sqrt(a:GetDistanceSqToInst(src))) or "",
            boss and boss.sg and string.format("tis=%.2f",boss.sg:GetTimeInState()) or "",
            "her="..a.sg.currentstate.name,"act="..tostring(act and (act.wickerStep or act.action.id)),
            "weapon="..tostring(data.weapon and data.weapon.prefab),
            "hp="..string.format("%.0f",a.components.health.currenthealth))
    end
end)
a:ListenForEvent("onattackother",function(_,data)
    if not current or not data or data.projectile then return end
    local w=data.weapon
    local key=w and w.prefab or "hand"
    local counts=current.attackWeapons or {}
    current.attackWeapons=counts
    counts[key]=(counts[key] or 0)+1
    if not w then return end
    if not require("wicker_combat_gear").CanAttack(w,data.target) then
        out("FORBIDDEN",key,data.target and data.target.prefab)
        error("forbidden combat weapon "..key)
    end
    if data.target and data.target.prefab=="charlie_boss" then
        local v=data.target
        local mode=require("wicker_combat_gear").QueenMode(v)
        local ranged=key=="houndstooth_blowpipe" or key=="voidcloth_boomerang"
        local distance=math.sqrt(a:GetDistanceSqToInst(v))
        out("QUEEN_ATTACK",v.GUID,key,mode,distance,GetTime()-current.start)
        assert(mode~="switch" and ranged==(mode=="vine") and (not ranged or distance>5.5),"wrong Queen attack")
    end
    if w.prefab=="voidcloth_boomerang" then
        assert(cfg.boss=="charlie_boss" and data.target.prefab=="charlie_boss")
        current.boomerangShots=(current.boomerangShots or 0)+1
    elseif w.prefab=="houndstooth_blowpipe" then
        assert((cfg.boss=="charlie_boss" and (data.target.prefab=="charlie_boss"
            or cfg.shadowChain and data.target.prefab=="shrouden"))
            or data.target.prefab=="shrouden" and cfg.boss=="abomination")
        current.pipeShots=(current.pipeShots or 0)+1
        assert(current.pipeShots<=cfg.pipeTeeth,"shot beyond the prepared supply")
        out("PIPE_TARGET",data.target.GUID,data.target.prefab,GetTime()-current.start)
    end
end)
a:ListenForEvent("onhitother",function(_,data)
    if current and data and data.target and data.target.prefab=="alterguardian_phase4_lunarrift"
        and data.from_doattack and not data.redirected and (data.damageresolved or 0)>0
        and data.weapon and data.weapon.prefab=="sword_lunarplant" and data.target.sg.currentstate.name=="slam" then
        local v=data.target
        local delta=a:GetPosition()-v:GetPosition()
        local theta=-v.Transform:GetRotation()*DEGREES
        out("SCION_HIT",v.GUID,v.sg:GetTimeInState(),delta:Length(),delta:Dot(Vector3(math.cos(theta),0,math.sin(theta))),
            data.damageresolved,GetTime()-current.start)
    end
    if cfg.wagDarts and current and data and data.target and data.target==current.arenaHound
        and data.weapon and data.weapon.prefab=="blowdart_pipe" and data.from_doattack and not data.redirected
        and (data.damageresolved or 0)>0 then
        current.guardDarts=(current.guardDarts or 0)+1
        out("WAR","dart_hit",data.target.GUID,data.weapon.GUID,data.damageresolved,GetTime()-current.start)
    end
    local p=current and current.phase[current.stage]
    if p and data and data.target then
        local target=data.target.worm or data.target
        if (cfg.boss=="eyeofterror" or twins) and (target.prefab=="eyeofterror_mini" or target.prefab=="eyeofterror_mini_grounded")
            and (data.damageresolved or data.damage or 0)>0 then current.eyeHits=(current.eyeHits or 0)+1 end
        if target:HasTag("stalkerminion") and (data.damageresolved or data.damage or 0)>0 then
            current.wovenHits=current.wovenHits+1
            if cfg.trace then out("WOVEN",target.GUID,"hit",GetTime()-current.start,data.weapon and data.weapon.prefab or "hand") end
        end
        if not current.bound[target] then return end
        if (data.damageresolved or data.damage or 0)>0 then
            current.hit[target]=true
            if cfg.stash and target==current.last then
                if target:IsUnchained() then current.secondHit=true else current.firstHit=true end
            end
            if current.returnTime and not current.waitForNight and (twins or current.last==target) then
                if not current.returnHit then current.returnsHit=(current.returnsHit or 0)+1 end
                current.returnHit=true
            end
        end
        p.given=p.given+1
        local w=data.weapon and data.weapon.prefab or "hand"
        if war and cfg.trace and w=="sword_lunarplant" and current.lastBlade~=data.weapon then
            current.lastBlade=data.weapon
            out("WAR","blade",data.weapon.GUID,data.target.GUID,GetTime()-current.start)
        end
        local shield=data.target._is_shielding and "/shield" or ""
        local k=w..shield
        current.dealt=current.dealt or {}
        local d=current.dealt[k] or {n=0,dmg=0}
        current.dealt[k]=d
        d.n=d.n+1 d.dmg=d.dmg+(data.damageresolved or data.damage or 0)
    end
end)
if cfg.bearCakes then
    a:ListenForEvent("yawn",function()
        local j=current
        if not j then return end
        j.yawnHits=(j.yawnHits or 0)+1
        local immune=a:HasDebuff("shroomsleepimmunity")
        if not immune then j.yawnMiss=true end
        out("BEAR","yawn",GetTime()-j.start,immune)
    end)
    a:ListenForEvent("knockedout",function()
        if current then current.knocked=true out("BEAR","asleep",GetTime()-current.start) end
    end)
end
if cfg.wagBundle then
    local function count(name)
        local n=0
        for _,item in ipairs(inv:FindItems(function(i) return i.prefab==name end)) do
            n=n+(item.components.stackable and item.components.stackable:StackSize() or item.components.finiteuses:GetUses())
        end
        return n
    end
    a:ListenForEvent("onpickupitem",function(_,data)
        local i=data and data.item
        if not (current and war.loose and war.loose[i]) then return end
        local guid,name=i.GUID,i.prefab
        local before=count(name)
        a:DoTaskInTime(0,function()
            if not current or not war.loose[i] then return end
            local delta=count(name)-before
            out("WAR","collected",guid,name,delta,GetTime()-current.start)
            if delta==20 then
                war.loose[i]=nil
                local key=name=="orangestaff" and "packageCasts" or "packageBombs"
                war[key]=(war[key] or 0)+delta
            end
        end)
    end)
end
a:ListenForEvent("oneat",function(_,data)
    if not current then return end
    current.meals=(current.meals or 0)+1
    if cfg.guideBox and data and data.food and data.food.prefab=="jellybean" then
        local trial=current
        a:DoTaskInTime(FRAMES,function()
            if trial==current then out("BOX","regen",GetTime()-trial.start,a:HasDebuff("healthregenbuff")) end
        end)
    end
    if (cfg.shadowChain or cfg.boss=="abomination") and data and data.food then
        local food=data.food.prefab
        if food=="jellybean" or food=="dragonpie" then
            local fight,at=current,GetTime()-current.start
            a:DoTaskInTime(FRAMES,function()
                if current==fight then
                    out("SHADOW_MEAL",food,at,a:HasDebuff("healthregenbuff"),a.components.health.currenthealth)
                end
            end)
        end
    end
    if (capTest or cfg.boss=="deerclops" or cfg.boss=="mutateddeerclops" or cfg.boss=="mutatedwarg") and data and data.food and data.food.prefab=="mitegland" then
        local j=current
        a:DoTaskInTime(FRAMES,function()
            if current==j then
                local active=a:HasDebuff("mitegland_debuff")
                if active then j.warmGlands=(j.warmGlands or 0)+1 end
                out("TEMP_MEAL","mitegland",GetTime()-j.start,a.components.temperature.current,active)
            end
        end)
    end
    if cfg.bearCakes and data and data.food and data.food.prefab=="shroomcake" then
        local j=current
        a:DoTaskInTime(FRAMES,function()
            if current==j and a:HasDebuff("shroomsleepimmunity") then
                j.yawnMeals=(j.yawnMeals or 0)+1
                out("BEAR","protected",GetTime()-j.start)
            end
        end)
    end
    if cfg.atriumRitual and data and data.food then
        local dish=data.food.prefab
        local trial=current
        a:DoTaskInTime(FRAMES,function()
            if current==trial then
                out("GATE","ate",dish,a.components.sanity.current,a.components.sanity:IsCrazy() or false,GetTime()-trial.start)
            end
        end)
    end
    local dish=data and data.food
    if cfg.wagClimate and dish and dish.prefab==cfg.wagClimate then
        local trial,name=current,dish.prefab
        trial.warDoses=(trial.warDoses or 0)+1
        a:DoTaskInTime(FRAMES,function()
            if current~=trial or not a:IsValid() then return end
            local temp=a.components.temperature
            local active=name=="mitegland" and a:HasDebuff("mitegland_debuff") or
                name=="frozenbananadaiquiri" and (temp.bellytemperaturedelta or 0)<0
            if active then trial.warThermal=(trial.warThermal or 0)+1 end
            out("WAR","thermal",name,active,temp.current,trial.nextWar and "scion" or trial.activated and "robot" or "assembly",GetTime()-trial.start)
        end)
    end
    if cfg.boss=="antlion" and dish and dish.prefab=="frozenbananadaiquiri" then
        local trial=current
        a:DoTaskInTime(FRAMES,function()
            if current==trial and a:IsValid() then
                local temp=a.components.temperature
                out("COOLING",GetTime()-trial.start,(temp.bellytemperaturedelta or 0)<0,temp.current)
            end
        end)
    end
    if cfg.trace and dish and dish.prefab=="firenettles_dried" and (cfg.surfaceProof or cfg.mutantProof or cfg.guideBox) then
        local trial=current
        a:DoTaskInTime(FRAMES,function()
            if current==trial and a:IsValid() then
                out("WARMING",GetTime()-trial.start,a:HasDebuff("firenettle_toxin"),a.components.temperature.current)
            end
        end)
    end
    if moon and cfg.trace and dish and (dish.prefab=="shroomcake" or dish.prefab=="mitegland" or dish.prefab=="firenettles_dried") then
        local trial,name=current,dish.prefab
        a:DoTaskInTime(FRAMES,function()
            if current==trial and a:IsValid() then
                out("MOON","meal",name,GetTime()-trial.start,a.components.locomotor:GetRunSpeed(),
                    a.components.grogginess:IsGroggy(),a:HasDebuff("shroomsleepimmunity"),
                    a:HasDebuff(name=="firenettles_dried" and "firenettle_toxin" or "mitegland_debuff"),a.components.temperature.current)
            end
        end)
    end
    if cfg.trace and dish and dish.prefab=="wormlight" then
        a:DoTaskInTime(1,function()
            local light=a.wormlight
            local spell=light and light.components.spell
            out("LIGHT",light and light.prefab,spell and spell.lifetime,a:IsInLight(),TheSim:GetLightAtPoint(a.Transform:GetWorldPosition()))
        end)
    end
    local edible=dish and dish.components.edible
    if edible and (edible.temperaturedelta or 0)~=0 and (edible.chill or 0)<1 then
        current.thermal=(current.thermal or 0)+1
        out("TEMP_MEAL",dish.prefab,GetTime()-current.start,a.components.temperature.current,edible.chill)
    end
end)
a:ListenForEvent("death",function()
    local j=current
    if j then
        j.lowest=0
        TheWorld:DoTaskInTime(0,function() if current==j then finish(j,"dead") end end)
    end
end)
a:ListenForEvent("ms_stompshrouden",function(_,target)
    if current and target==current.last and target.prefab=="shrouden" then
        current.ownStomps=(current.ownStomps or 0)+1
        out("STOMP",current.ownStomps,GetTime()-current.start)
    end
end)
a:ListenForEvent("actionfailed",function(_,data)
    local j=current
    if j and cfg.stash and data and data.reason=="WRONGKEY" and data.action and data.action.target==j.sack
        and data.action.invobject==j.antler and j.sack.components.entitytracker:GetEntity("klaus") then
        j.wrong=true
        out("SACK","wrongkey",j.sack.GUID,GetTime()-j.start)
    end
end)
local lastStep
a:ListenForEvent("performaction",function()
    local j=current
    local act=a:GetBufferedAction()
    local step=act and (act.wickerStep or act.action.id)
    if j and cfg.cageProof and act then
        local t,i=act.target,act.invobject
        if act.action==ACTIONS.POUNCECAPTURE and t and t.PARENT and t.PARENT==j.last and i and i.prefab=="gestalt_cage" then
            local function cages()
                local p=a:GetPosition()
                return TheSim:FindEntities(p.x,0,p.z,2,{"gestalt_cage_filled"})
            end
            local old={}
            for _,e in ipairs(cages()) do old[e]=true end
            act:AddSuccessAction(function()
                if i:IsValid() or not j.killed then return end
                local item
                for _,e in ipairs(cages()) do
                    if e.prefab=="gestalt_cage_filled3" and not old[e] and e:GetTimeAlive()==0 then
                        if item then return end
                        item=e
                    end
                end
                if item then
                    j.newCage,j.emptyID=item,i.GUID
                    out("CORE","capture",j.last.GUID,t.GUID,i.GUID,item.GUID)
                end
            end)
        elseif act.action==ACTIONS.PICKUP and t and t==j.newCage then
            act:AddSuccessAction(function()
                if t:IsValid() and t.components.inventoryitem:GetGrandOwner()==a then
                    j.picked=t.GUID
                    out("CORE","pickup",t.GUID,a.GUID)
                end
            end)
        end
    end
    if sea and j and act and act.action==ACTIONS.REPAIR_LEAK and act.target==j.initialLeak and act.invobject then
        local leak,patch=act.target,act.invobject.prefab
        local before=select(2,inv:Has(patch,1))
        act:AddSuccessAction(function()
            -- BoatLeak:Repair changes state after the 0.4 second patch animation.
            local remaining=select(2,inv:Has(patch,1))
            TheWorld:DoTaskInTime(.5,function()
                j.patched=leak:IsValid() and not leak:HasTag("boat_leak") and leak:HasTag("boat_repaired_patch") and remaining==before-1
                out("SEA","patch",sea.boat.GUID,leak.GUID,patch,j.patched,before,remaining,GetTime()-j.start)
            end)
        end)
    end
    if j and cfg.lavaField and act and act.action==ACTIONS.PLAY and act.invobject and act.invobject.prefab=="panflute" then
        act:AddSuccessAction(function()
            j.plays=(j.plays or 0)+1
            out("LAVA","flute",dragon.GUID,act.invobject.GUID,dragon.enraged,GetTime()-j.start)
        end)
    end
    if j and cfg.atriumRitual and act and act.action==ACTIONS.GIVE and act.target==j.gate and act.invobject==j.key then
        act:AddSuccessAction(function()
            j.socket=j.gate:IsWaitingForStalker() and not inv:Has("atrium_key",1)
            out("GATE","key",j.gate.GUID,j.key.GUID,j.socket,GetTime()-j.start)
        end)
    end
    if j and (cfg.fossils or cfg.raiseStalker or cfg.atriumRitual) and act and act.invobject then
        if act.action==ACTIONS.DEPLOY and act.invobject.prefab=="fossil_piece" then
            act:AddSuccessAction(function()
                j.placed=j.mound and j.mound.moundsize==1
                out("FOSSIL","placed",j.mound and j.mound.GUID,j.placed)
            end)
        elseif act.action==ACTIONS.REPAIR and act.target==j.mound and act.invobject.prefab=="fossil_piece" then
            local n=j.mound.moundsize
            act:AddSuccessAction(function()
                if n==j.repairs+1 and j.mound.moundsize==n+1 then j.repairs=j.repairs+1 end
                out("FOSSIL","repair",j.mound.GUID,n,j.mound.moundsize,j.mound.form)
            end)
        elseif act.action==ACTIONS.GIVE and act.target==j.mound and act.invobject==j.original then
            local mound=j.mound
            local complete=mound.moundsize==8 and mound.form==1 and TheWorld.state.isnight
            local pt=mound:GetPosition()
            act:AddSuccessAction(function()
                j.fed=complete and not mound:IsValid() and not j.original:IsValid()
                local v=TheWorld.components.stalkermanager:GetStalker()
                if cfg.raiseStalker then
                    if not v or v.prefab~="stalker_npc" or v:GetPosition():Dist(pt)>1 then return end
                    j.npc=v
                    local dist=v:GetPosition():Dist(j.normal:GetPosition())
                    j.raised=v.sg.currentstate.name=="resurrect" and dist>16
                    out(roost and "BAT" or "ROCK","summon",mound.GUID,j.original.GUID,v.GUID,j.fed,j.raised,dist,v.sg.currentstate.name)
                    return
                end
                if cfg.atriumRitual then
                    j.atrium=v and v.prefab=="stalker_atrium" and j.gate.components.entitytracker:GetEntity("stalker")==v
                        and j.gate:IsObjectInAtriumArena(v) and a.components.areaaware:CurrentlyInTag("Atrium")
                    j.raised=j.atrium and v.sg.currentstate.name=="resurrect" and not inv:Has("fossil_piece",1)
                    out("GATE","summon",mound.GUID,j.original.GUID,v and v.GUID,j.fed,j.raised,GetTime()-j.start)
                    if j.atrium then j.targets={v} enter(j,v) end
                    return
                end
                if not v or v.prefab~=cfg.boss or v:GetPosition():Dist(pt)>1 then return end
                j.raised=v.sg.currentstate.name=="resurrect" and v.components.health:IsInvincible()
                    and (v.canfight==true)==cavern
                out("FOSSIL","summon",mound.GUID,j.original.GUID,v.GUID,j.fed,j.raised,GetTime()-j.start)
                j.targets={v}
                enter(j,v)
            end)
        end
    end
    if j and cfg.stash and act and act.target==j.sack and act.action==ACTIONS.USEKLAUSSACKKEY and act.invobject then
        if act.invobject==j.key and j.keyPicked then
            j.unlock=true
            out("SACK","unlock",j.sack.GUID,j.key.GUID,GetTime()-j.start)
        elseif act.invobject.components.klaussackkey and not act.invobject.components.klaussackkey.truekey then
            j.antler=act.invobject
            out("SACK","antler",j.sack.GUID,j.antler.GUID)
        end
    end
    if j and step and step~=lastStep then
        j.steps[#j.steps+1]=step
        if #j.steps>40 then table.remove(j.steps,1) end
    end
    lastStep=step
end)

TheWorld:DoPeriodicTask(.25,function()
    local j=current
    if j then
        for _,e in ipairs(TheSim:FindEntities(origin.x,0,origin.z,40,nil,{"INLIMBO"})) do
            if e.prefab and (e.prefab:find("alterguardian",1,true) or e.prefab:find("gestalt",1,true) or e.prefab:find("shadowthrall",1,true) or e.prefab:find("shrouden",1,true)) then e.entity:SetCanSleep(false) end
        end
        if not a.components.health:IsDead() then j.beforeDrop={supplies()} end
        if (TheWorld.state.isnight or TheWorld:HasTag("cave")) and not a:IsInLight() then
            j.dark=true
            if not (a.components.grue and a.components.grue.immunity.lunarplanthat) then j.darkWithoutHelm=true end
            if cfg.terrarium and owner.commitment and (owner.commitment.key=="eyeofterror" or owner.commitment.key=="twins") then j.eyeDark=true end
        end
        if a.components.grue and a.components.grue.immunity.lunarplanthat then j.helm=true end
        local temp=a.components.temperature.current
        j.cold,j.hot=math.min(temp,j.cold),math.max(temp,j.hot)
        if (cfg.wagClimate or cfg.wagDarts) and not a.components.health:IsDead() and not j.scionDead then
            local casts=0
            for _,staff in ipairs(a.components.inventory:FindItems(function(i) return i.prefab=="orangestaff" end)) do
                casts=casts+staff.components.finiteuses:GetUses()
            end
            if j.warCasts~=casts then
                out("WAR","charges",casts,j.nextWar and "scion" or j.activated and "robot" or "assembly",GetTime()-j.start)
                if casts==0 and j.activated then j.noCast=true end
                j.warCasts=casts
            end
        end
        if TheWorld.state.israining or TheWorld.state.issnowing then j.rain=true end
        if j.killed and ((cfg.rain and not j.rain) or (cfg.adds and not j.added)) then j.environmentMismatch=true end
        if cfg.lavaField then
            local action=a:GetBufferedAction()
            local step=action and action.wickerStep
            if (step=="LAVA_WARM" or step=="LAVA_COOL") and step~=j.thermalStep then
                local distance=math.huge
                for pond in pairs(lavaHome.ponds) do distance=math.min(distance,math.sqrt(a:GetDistanceSqToInst(pond))) end
                out("LAVA",step,temp,distance,GetTime()-j.start)
            end
            j.thermalStep=step
        end
        if cfg.lavaField and lavaHome.engageddfly==dragon and not j.engaged then
            j.engaged=true
            out("LAVA","engaged",dragon.GUID,lavaHome.GUID,GetTime()-j.start)
        end
        if reef then
            local b,w=reef.boat,reef.winch
            if not b:IsValid() or b.components.health:IsDead() then j.hull=0 return finish(j,"sunk") end
            j.hull=b.components.health.currenthealth
            if a:GetCurrentPlatform()~=b then
                if not j.atSea and GetTime()-j.start<2 then return end
                j.aboard=false
                return finish(j,a.components.health:IsDead() and "dead" or "overboard")
            end
            if not j.atSea then
                assert(reef.anchor:GetCurrentPlatform()==b and w:GetCurrentPlatform()==b and reef.lightning_rod:GetCurrentPlatform()==b)
                local ok,why=require("wicker_boss_commitment").OpenCrabKing(a,reef.king)
                if not ok then out("REEF","refused",table.concat(why,",")) return finish(j,"refused") end
                j.atSea=true
            end
            local hull=b.components.hullhealth
            j.leaking=false
            for _,list in ipairs({hull.leak_indicators,hull.leak_indicators_dynamic}) do
                for _,point in pairs(list) do
                    if point:IsValid() then
                        local state=point.components.boatleak and point.components.boatleak.current_state or "med_leak"
                        if state=="small_leak" or state=="med_leak" then j.leaking=true end
                    end
                end
            end
            if not j.pearlOwned and j.pearl and j.pearl:IsValid() and j.pearl.components.inventoryitem:GetGrandOwner()==a then
                j.pearlOwned=true
                out("REEF","owned",b.GUID,j.pearl.GUID,GetTime()-j.start)
            end
            if not j.stowed and j.hoisted and j.crown:IsValid() and not j.crown.components.inventoryitem.owner and j.crown:GetCurrentPlatform()==b then
                j.stowed=true
                out("REEF","stowed",b.GUID,j.crown.GUID,GetTime()-j.start)
            end
            if cfg.trace and (not j.nextDeck or GetTime()>=j.nextDeck) then
                local p=b:GetPosition()
                j.nextDeck=GetTime()+2
                local head=a.components.inventory:GetEquippedItem(EQUIPSLOTS.HEAD)
                if j.pearl and j.pearl:IsValid() and not j.pearlOwned then
                    out("REEF","gap",j.pearl.GUID,j.pearl:GetPosition():Dist(a:GetPosition()),GetTime()-j.start)
                end
                for _,mob in ipairs(TheSim:FindEntities(p.x,0,p.z,18,{"_combat"},{"INLIMBO","FX"})) do
                    if mob.prefab=="crabking_mob_knight" and mob.components.sleeper then
                        local sl=mob.components.sleeper
                        out("REEF","knight",mob.GUID,sl.resistance,sl.sleepiness,sl:IsAsleep(),mob.sg.currentstate.name,GetTime()-j.start)
                    end
                end
                out("REEF","helm",head and head.prefab,a:IsInLight(),a.wormlight and a.wormlight:IsValid(),GetTime()-j.start)
                out("REEF","deck",p:Dist(a:GetPosition()),b.components.boatphysics:GetVelocity(),j.hull,j.leaking,
                    reef.king:IsValid() and p:Dist(reef.king:GetPosition()),j.marker and j.marker:IsValid() and w:GetPosition():Dist(j.marker:GetPosition()),
                    j.pearl and j.pearl:IsValid() and p:Dist(j.pearl:GetPosition()),GetTime()-j.start)
            end
        elseif sea then
            local b,site=sea.boat,sea.site
            if not b:IsValid() or b.components.health:IsDead() then return finish(j,"sunk") end
            if a:GetCurrentPlatform()~=b then
                if not j.atSea and GetTime()-j.start<2 then return end
                j.aboard=false
                return finish(j,a.components.health:IsDead() and "dead" or "overboard")
            end
            if not j.atSea then
                if cfg.leak then
                    local hull=b.components.hullhealth
                    hull.leak_damage[1]=hull.small_leak_dmg
                    assert(hull:RefreshLeakIndicator(1))
                    j.initialLeak=hull.leak_indicators[1]
                    out("SEA","leak",b.GUID,j.initialLeak.GUID,j.initialLeak:HasTag("boat_leak"))
                end
                local ok,why=require("wicker_boss_commitment").OpenMalbatross(a)
                if not ok then out("SEA","refused",table.concat(why,",")) return finish(j,"refused") end
                j.atSea=true
            end
            j.hull=b.components.health.currenthealth
            -- Audit damage sources as hullhealth:UpdateHealth does, independently
            -- of the combat worker's boat_leak tag lookup.
            local hull=b.components.hullhealth
            j.leaking=false
            for _,list in ipairs({hull.leak_indicators,hull.leak_indicators_dynamic}) do
                for _,point in pairs(list) do
                    if point:IsValid() then
                        local state=point.components.boatleak and point.components.boatleak.current_state or "med_leak"
                        if state=="small_leak" or state=="med_leak" then j.leaking=true end
                    end
                end
            end
            local dist=site:GetPosition():Dist(a:GetPosition())
            if not j.crossed and j.rows>0 and dist<20 then
                j.crossed=true
                out("SEA","entered",site.GUID,b.GUID,dist,GetTime()-j.start)
            end
            if not j.last then
                local id=sea.m:OnSave().activeguid
                if id and Ents[id] then j.targets[1]=Ents[id] enter(j,Ents[id]) end
            end
            if not j.billOwned and j.bill and j.bill:IsValid() and j.bill.components.inventoryitem:GetGrandOwner()==a then
                j.billOwned=true
                out("SEA","owned",b.GUID,j.bill.GUID,j.hull,GetTime()-j.start)
            end
            if cfg.trace and (not j.nextDeck or GetTime()>=j.nextDeck) then
                j.nextDeck=GetTime()+2
                if not j.last then
                    local rod=inv:GetEquippedItem(EQUIPSLOTS.HANDS)
                    local c=rod and rod.components.oceanfishingrod
                    local fish,awake,near=0,0,1000
                    for child in pairs(site.components.childspawner.childrenoutside) do
                        fish=fish+1
                        if not child:IsAsleep() then awake=awake+1 end
                        if c and c.target then near=math.min(near,c.target:GetPosition():Dist(child:GetPosition())) end
                    end
                    out("SEA","shoal",fish,awake,c and c.target and c.target.prefab,c and c:GetLureData().style,near,
                        site.components.childspawner.childreninside,site:IsAsleep(),GetTime()-j.start)
                end
                out("SEA","deck",dist,b:GetPosition():Dist(a:GetPosition()),b.components.boatphysics:GetVelocity(),j.hull,
                    j.bill and j.bill:IsValid() and j.bill:GetPosition():Dist(b:GetPosition()),GetTime()-j.start)
            end
        end
        if ice then
            local arena=ice.arena
            if ice.m.arena~=arena then return finish(j,"lost") end
            j.iced=arena.caughtfish
            local shark=arena.sharkbois and next(arena.sharkbois)
            if shark and not j.shark then j.targets[1]=shark enter(j,shark) end
            if shark and shark==j.shark then
                if not j.fought and ice.m:GetArenaStateString()=="BOSSFIGHTING" and not arena.fishinghole then
                    local head=inv:GetEquippedItem(EQUIPSLOTS.HEAD)
                    out("ICE","gear",head and head.prefab,TheWorld.state.phase,a:IsInLight())
                    j.fought=true
                    out("ICE","fighting",shark.GUID,arena.radius,GetTime()-j.start)
                end
                if not j.trader and shark.components.trader and shark:HasTag("notarget") and shark.components.health.currenthealth==1 then
                    j.trader=shark.stock==5
                    out("ICE","trader",shark.GUID,shark.stock,arena.radius,GetTime()-j.start)
                end
                for i in pairs(j.boots) do
                    if j.boots[i]==true and i:IsValid() and not i.components.inventoryitem.owner and i.components.inventoryitem.is_landed then
                        j.boots[i]="landed"
                        out("ICE","landed",i.GUID,i:GetPosition():Dist(arena.origin),arena.radius,GetTime()-j.start)
                    end
                    if not j.bootOwned and i:IsValid() and i.components.inventoryitem:GetGrandOwner()==a and shark.stock==4 then
                        j.bootOwned=true
                        out("ICE","owned",shark.GUID,i.GUID,shark.stock,GetTime()-j.start)
                        out("ICE","slot",i.GUID,inv:GetEquippedItem(EQUIPSLOTS.HANDS)==i and "hands" or "pack",inv:Has("bootleg",1) and "counted" or "uncounted")
                    end
                end
            elseif j.shark then return finish(j,"lost") end
        end
        if war then
            local m=war.m
            if m.collision and m.playersdata then
                if m.playersdata.players[a] and TheWorld.Map:IsPointInWagPunkArenaAndBarrierIsUp(a.Transform:GetWorldPosition()) then j.inArena=true
                elseif j.inArena then j.badWar=true end
            end
            if not j.bound[war.robot] and war.robot:IsValid() and war.robot.hostile and war.robot.components.health then
                j.targets[1]=war.robot
                enter(j,war.robot)
            end
            if j.warDown and not j.nextWar and m.wagboss and m.wagboss.prefab=="alterguardian_phase4_lunarrift" then
                j.nextWar=m.wagboss
                for _,name in ipairs({"bomb_lunarplant","vegstinger","dragonpie","voidcloth_kit","orangestaff","sword_lunarplant","ruinshat","armor_voidcloth","voidclothhat","lunarplant_kit","armor_lunarplant","lunarplanthat","wormlight"}) do
                    local value=0
                    for _,i in ipairs(inv:FindItems(function(i) return i.prefab==name end)) do
                        local ic=i.components
                        value=value+(ic.armor and ic.armor.condition or ic.finiteuses and ic.finiteuses:GetUses()
                            or ic.stackable and ic.stackable:StackSize() or 1)
                    end
                    out("WAR","reserve",name,value)
                end
                out("WAR","transition",war.robot.GUID,j.nextWar.GUID,j.nextWar.components.health.currenthealth,a.components.health.currenthealth,GetTime()-j.start)
                if cfg.wagChain then
                    j.targets[2]=j.nextWar
                    enter(j,j.nextWar)
                end
            end
        end
        if vault then
            if not TheWorld.Map:IsPointInVaultRoom(a.Transform:GetWorldPosition()) then j.badTower=true end
            for n=1,4 do
                local p=vault.tr:GetEntity("activator"..n)
                if not j.pulses[n] and p:GotSpark() then
                    j.pulses[n]=true
                    j.charges=j.charges+1
                    out("TOWER","charged",vault.t.GUID,n,p.GUID,select(2,inv:Has("security_pulse_cage_full",1)))
                    if select(2,inv:Has("security_pulse_cage_full",1))~=4-j.charges then j.badTower=true end
                end
                local v=vault.tr:GetEntity("guard"..n)
                if v and not j.bound[v] then
                    j.targets[#j.targets+1]=v
                    j.slot[v]=n
                    enter(j,v)
                end
                local ball=vault.tr:GetEntity("crawler"..n)
                if ball and ball.socket and ball.socket:IsSocketed() and ball.trial==vault.t and not j.socketed[ball.socket] then
                    j.socketed[ball.socket]=ball
                    j.sockets=j.sockets+1
                    out("TOWER","socket",ball.GUID,ball.socket.GUID,j.sockets)
                end
            end
        end
        if cfg.revenantSite and not j.last then
            local v=TheWorld.components.lunaralterguardianspawner:GetGuardian()
            if v and v:IsValid() and v.prefab==cfg.boss then
                local r,b=require("wicker_combat_wag").Drones(site.m)
                j.perimeter=j.trades==6 and j.warPlaced==6 and r==1 and b==5 and not site.robot:IsSocketed()
                j.targets={v}
                enter(j,v)
            end
        end
        if j.awaitMission then
            if not owner.commitment then
                if GetTime()-j.start>14 then
                    out("WAR","refusal",owner.missionStage and owner.missionStage.node,
                        a:GetPosition():Dist(site.m.workstation:GetPosition()),require("wicker_combat_wag").Prepared(a,site.m))
                    finish(j,"refused")
                end
                return
            end
            j.awaitMission=nil
            j.warMission=owner.missionStage and owner.missionStage.node
            out("WAR","mission",j.warMission,owner.commitment.key,GetTime()-j.start)
        end
        if owner.commitment and not j.commit then j.commit=owner.commitment.key or true end
        local c=owner.commitment
        if c and c.seekingCover and not j.cover then
            j.cover=c
            j.coverEntries=(j.coverEntries or 0)+1
        elseif j.cover and (j.cover~=c or not c.seekingCover) then
            if j.cover==c and not c.finale then j.recoveries=(j.recoveries or 0)+1 end
            j.cover=nil
        end
        observeOrder(j)
        -- Only the trial's own tracker can certify the successor.
        -- Do not restock, reset health, or create the second boss.
        if cfg.checkQueen and j.queenDown and not j.successor then
            local nextBoss=trialRoom.components.entitytracker:GetEntity("charlie_boss")
            if nextBoss and nextBoss:IsValid() and nextBoss.prefab=="shrouden" and nextBoss:IsInArena() then
                j.successor=nextBoss
                j.carry=remaining()
                local food,healing=supplies()
                out("SUCCESSOR",nextBoss.GUID,GetTime()-j.start,"hp="..a.components.health.currenthealth,
                    "food="..food,"healing="..healing,j.carry)
                if cfg.shadowChain then
                    j.targets={nextBoss}
                    enter(j,nextBoss)
                end
            end
        end
        if roost then
            if not j.last and (not j.batNext or GetTime()>j.batNext) then
                local den=roost.den
                local sp=den.components.childspawner
                j.batNext=GetTime()+4
                out("BAT","check",den:IsAsleep(),sp.childreninside,sp.numchildrenoutside,sp.spawning,
                    den.components.playerprox:IsPlayerClose(),TheWorld.state.iscaveday,j.normal.prefab,
                    j.npc and j.npc:IsValid() and j.npc.sg.currentstate.name,GetTime()-j.start)
            end
            if not j.resident then
                for child in pairs(roost.den.components.childspawner.childrenoutside) do
                    if child:IsValid() and child.prefab=="bat_boss" then
                        j.normal=child
                        j.resident=child.components.health.currenthealth==1500
                        out("BAT","resident",roost.den.GUID,child.GUID,child.components.health.currenthealth,GetTime()-j.start)
                    end
                end
            end
            local parent=cfg.boss=="bat_boss" and j.resident and j.normal or j.successor
            if parent and parent:IsValid() and not j.bound[parent] then
                j.targets[#j.targets+1]=parent
                enter(j,parent)
            end
            for _,source in ipairs(j.targets) do
                local tr=source:IsValid() and source.components.entitytracker
                local peer=tr and tr:GetEntity("clone")
                if peer and peer:IsValid() and not j.bound[peer] then
                    if peer.components.entitytracker:GetEntity("clone")~=source then j.badBat=true end
                    j.clones=(j.clones or 0)+1
                    out("BAT","pair",source.GUID,peer.GUID,GetTime()-j.start)
                    j.targets[#j.targets+1]=peer
                    enter(j,peer)
                end
            end
        end
        if cfg.raiseStalker and j.npc and not j.led and j.npc:IsValid() and j.normal:IsValid() then
            local held=inv:GetEquippedItem(EQUIPSLOTS.HANDS)
            if held and held.prefab=="thurible" and not held.components.fueled:IsEmpty()
                and j.npc.components.follower:GetLeader()==a and j.npc:IsNear(j.normal,16) then
                j.led=true
                out(roost and "BAT" or "ROCK","lead",j.npc.GUID,j.normal.GUID,held.GUID,j.npc:GetPosition():Dist(j.normal:GetPosition()))
            end
        end
        if herd and j.npc and not j.last and not j.successor and (not j.nextRitual or GetTime()>j.nextRitual) then
            j.nextRitual=GetTime()+4
            local v,n=j.normal,j.npc
            local held=inv:GetEquippedItem(EQUIPSLOTS.HANDS)
            if v:IsValid() and n:IsValid() then
                out("ROCK","check",v.sg.currentstate.name,n.sg.currentstate.name,held and held.prefab,
                    IsStalkerCorruptable(v,n),v:IsAsleep(),n:IsAsleep(),n:GetPosition():Dist(v:GetPosition()),
                    n.brain.ritualboss and n.brain.ritualboss.prefab,GetTime()-j.start)
            end
        end
        if herd and not j.last and j.successor and j.successor:IsValid() then
            j.targets={j.successor}
            enter(j,j.successor)
        end
        if wormTest and not j.last then
            local target=cfg.boss=="worm_boss" and j.normal or j.successor
            if target and target:IsValid() then
                j.targets={target}
                enter(j,target)
            end
        end
        if cfg.hive and not j.last then
            local queen=base.components.entitytracker:GetEntity("queen")
            if queen then
                j.hiveSummon=not hive:IsValid() and queen.hivebase==base and queen.components.combat.target==a
                    and queen.components.health:GetPercent()==1 and not queen:IsAsleep()
                out("HIVE","summoned",base.GUID,queen.GUID,j.hiveSummon,queen.sg.currentstate.name)
                if not j.hiveSummon then return finish(j,"bad_summon") end
                j.targets={queen}
                enter(j,queen)
            end
        end
        if cfg.stash then
            if not j.last and j.sack:IsValid() then
                local klaus=j.sack.components.entitytracker:GetEntity("klaus")
                if klaus then
                    j.deer=klaus.components.commander:GetAllSoldiers()
                    local seen={}
                    for _,deer in ipairs(j.deer) do
                        seen[deer.prefab]=true
                        deer:ListenForEvent("attacked",function(_,d)
                            if d and d.attacker==a then j.deerHit=true end
                        end)
                    end
                    if not seen.deer_red or not seen.deer_blue or klaus:IsUnchained() then return finish(j,"bad_summon") end
                    j.targets={klaus}
                    out("SACK","summoned",j.sack.GUID,klaus.GUID,j.deer[1].GUID,j.deer[2].GUID)
                    klaus:ListenForEvent("dropkey",function(_,key)
                        if current==j and j.killed and key.prefab=="klaussackkey" then
                            j.key=key
                            out("SACK","dropkey",klaus.GUID,key.GUID)
                        end
                    end)
                    enter(j,klaus)
                end
            end
            if j.last and j.last:IsValid() then
                j.enraged=j.enraged or j.last.enraged
                if j.firstDown and not j.rez and j.last:IsUnchained() and not j.last.components.health:IsDead() then
                    j.rez=true
                    out("SACK","returned",j.last.GUID,j.last.components.health.currenthealth,GetTime()-j.start)
                end
            end
            if j.key and j.key:IsValid() and not j.keyPicked and j.key.components.inventoryitem:GetGrandOwner()==a
                and j.sack:IsValid() and j.sack.components.entitytracker:GetEntity("key")==j.key then
                j.keyPicked=true
                out("SACK","picked",j.key.GUID,GetTime()-j.start)
            end
            if not owner.commitment and not j.killed and not a.components.health:IsDead() then return finish(j,"withdrawn") end
        end
        if cfg.newMoon and #j.targets<3 then
            if not j.opened and TheWorld.state.isnewmoon and j.sculptures[1]._task and j.sculptures[2]._task and j.sculptures[3]._task then
                j.moon=true
                local ok,why=require("wicker_boss_commitment").OpenChess(a,j.sculptures)
                if not ok then out("CHESS","refused",table.concat(why,",")) return finish(j,"refused") end
                j.opened=true
            end
            for _,piece in ipairs(TheSim:FindEntities(origin.x,0,origin.z,18,{"shadowchesspiece"})) do
                if not j.bound[piece] then
                    local pt=j.chessPoints[piece.prefab]
                    if not pt or j.chessSeen[piece.prefab] or piece.level~=1 or piece:GetPosition():Dist(pt)>1 then
                        return finish(j,"unexpected_piece")
                    end
                    j.chessSeen[piece.prefab]=true
                    table.insert(j.targets,piece)
                    out("CHESS","spawn",piece.prefab,piece.GUID,piece.level,GetTime()-j.start)
                    enter(j,piece)
                end
            end
            if #j.targets<3 and GetTime()-j.start>20 then return finish(j,"activation_failed") end
        end
        if j.waitForNight then
            if not j.box:IsValid() or j.box:IsInLimbo() then return finish(j,"box_lost") end
            local source=j.box.eyeofterror
            if source~=(j.manager or j.last) or not source:IsValid() then return finish(j,"lost_original_eye") end
            if source:IsInLimbo() then
                local night=TheWorld.state.isnight
                local early=cfg.guideBox and cfg.duskRecall and TheWorld.state.isdusk
                if (night or early) and not j.reactivated then
                    if cfg.guideBox then
                        if not j.askedAgain then
                            if cfg.huntBox then
                                if owner.playerOrder~=j.switchOrder then return finish(j,"lost_box_order") end
                                out("BOX","resume",j.box.GUID,a.GUID,j.switchOrder.id)
                            else
                                orderBox(j)
                            end
                            j.askedAgain=GetTime()
                        end
                        if not j.box.is_on or not j.switchOrder.switched then
                            if GetTime()-j.askedAgain>45 then return finish(j,"box_unavailable") end
                            return
                        end
                        j.askedAgain=nil
                        out("BOX","on",j.box.GUID,a.GUID,j.switchOrder.id,j.box._iscrimson:value())
                        if cfg.duskRecall then out("BOX","phase",j.box.GUID,TheWorld.state.phase,GetTime()-j.start) end
                    else
                        local switch=j.box.components.activatable
                        if not switch:CanActivate(a) then return finish(j,"box_unavailable") end
                        switch:DoActivate(a)
                    end
                    j.reactivated=GetTime()
                    out("TERRARIUM",j.box.GUID,"reactivated",GetTime()-j.start)
                elseif j.reactivated and night then
                    -- Vanilla starts its delay at night even if the switch was
                    -- flipped at dusk. Do not count the wait through dusk.
                    j.returnWait=j.returnWait or GetTime()
                    if GetTime()-j.returnWait>35 then return finish(j,"no_return") end
                elseif j.reactivated and TheWorld.state.isday then
                    return finish(j,"no_return")
                end
                return
            end
            if not j.reactivated then return finish(j,"unexpected_return") end
            local hp=0
            for n,target in ipairs(j.targets) do
                if not j.down[target] then
                    if not target:IsValid() or target:IsInLimbo() or not target.sg
                        or not (target.sg.currentstate.name=="flyback" or target.sg.currentstate.name=="flyback_delay")
                        or twins and source.components.entitytracker:GetEntity("twin"..n)~=target then
                        return finish(j,"unexpected_return")
                    end
                    hp=hp+target.components.health.currenthealth
                end
            end
            j.waitForNight,j.reactivated,j.returnWait=nil,nil,nil
            j.returns=(j.returns or 0)+1
            j.returnTime,j.returnHP=GetTime()-j.start,hp
            out("TERRARIUM",j.box.GUID,"returned",source.GUID,j.returnTime,hp)
        end
        if j.box and not j.boxSpawn then
            if not j.box:IsValid() or j.box:IsInLimbo() then return finish(j,"box_lost") end
            if cfg.guideBox and not j.boxOn and j.box.is_on and j.switchOrder.switched then
                j.boxOn=true
                out("BOX","on",j.box.GUID,a.GUID,j.switchOrder.id,j.box._iscrimson:value())
            end
            local eye=j.box.eyeofterror
            if not eye then
                if GetTime()-j.start>70 then finish(j,"no_summon") end
                return
            end
            if not eye:IsValid() or eye.prefab~=(twins and "twinmanager" or "eyeofterror") or not TheWorld.state.isnight then
                return finish(j,"wrong_summon")
            end
            if cfg.guideBox and not j.boxOn then return finish(j,"box_unconfirmed") end
            j.boxSpawn=GetTime()-j.start
            if twins then
                local tracker=eye.components.entitytracker
                j.manager=eye
                j.targets={tracker:GetEntity("twin1"),tracker:GetEntity("twin2")}
                for n=1,2 do
                    local twin=j.targets[n]
                    if not twin or twin.prefab~="twinofterror"..n then return finish(j,"wrong_summon") end
                    enter(j,twin)
                end
                out("TERRARIUM",j.box.GUID,"twins",eye.GUID,j.targets[1].GUID,j.targets[2].GUID,j.boxSpawn)
            else
                j.targets={eye}
                out("TERRARIUM",j.box.GUID,"summoned",eye.GUID,j.boxSpawn,eye.sg.currentstate.name)
                enter(j,eye)
            end
        end
        local v=boss()
        if cfg.trace then
            j.tick=(j.tick or 0)+1
            if j.tick%8==1 then
                if twins then
                    local pt=a:GetPosition()
                    local awake,sleep,close=0,0,0
                    for _,o in ipairs(TheSim:FindEntities(pt.x,0,pt.z,15,{"_combat"},{"INLIMBO","FX"})) do
                        if o.prefab=="eyeofterror_mini" and not o.components.health:IsDead() then
                            if o.components.sleeper:IsAsleep() then sleep=sleep+1
                            else
                                awake=awake+1
                                if o:IsNear(a,3) then close=close+1 end
                            end
                        end
                    end
                    local head=inv:GetEquippedItem(EQUIPSLOTS.HEAD)
                    out("SWARM",string.format("t=%.1f awake=%d asleep=%d close=%d helm=%.0f",GetTime()-j.start,awake,sleep,close,
                        head and head.components.armor and head.components.armor.condition or 0))
                end
                if cfg.atriumRitual and v then
                    local g=j.gate:GetPosition()
                    local hero,boss=a:GetPosition()-g,v:GetPosition()-g
                    if math.max(math.abs(hero.x),math.abs(hero.z),math.abs(boss.x),math.abs(boss.z))>=13 then
                        out("GATE","edge",GetTime()-j.start,hero.x,hero.z,boss.x,boss.z,v.sg.currentstate.name)
                    end
                end
                out("POS",string.format("t=%.1f",GetTime()-j.start),"her="..string.format("%.1f,%.1f",a:GetPosition().x-origin.x,a:GetPosition().z-origin.z),
                    "boss="..(v and string.format("%s/%s/d=%.1f/hp=%.0f",v.prefab,v.sg and v.sg.currentstate.name or "-",math.sqrt(a:GetDistanceSqToInst(v)),v.components.health.currenthealth) or "none"),
                    "hp="..string.format("%.0f",a.components.health.currenthealth),"act="..tostring(a:GetBufferedAction() and (a:GetBufferedAction().wickerStep or a:GetBufferedAction().action.id)))
            end
        end
        if v then
            j.seen=GetTime()
            if cfg.antTribute and TheWorld.state.isnight and GetTime()>(j.nextSight or 0) then
                j.nextSight=GetTime()+4
                local head=inv:GetEquippedItem(EQUIPSLOTS.HEAD)
                local spell=a.wormlight and a.wormlight.components.spell
                out("SIGHT",GetTime()-j.start,head and head.prefab or "-",spell and spell.active or false,
                    a:IsInLight(),a.components.locomotor:GetRunSpeed(),TheWorld.components.sandstorms:IsInSandstorm(a))
            end
            if cfg.antTribute and not j.bound[v] then
                j.angry=v==antTrader and v.components.freezable:IsFrozen()
                out("SAND","angry",v.GUID,v.components.combat.target==a,v.components.freezable:IsFrozen())
            end
            if cfg.antTribute and not j.antTarget and not v.components.freezable:IsFrozen()
                and v.components.combat.target==a then
                j.antTarget=true
                out("SAND","target",v.GUID,a.prefab,GetTime()-j.start)
            end
            if not j.bound[v] and CHAIN[v.prefab]==j.stage+1 then enter(j,v) end
            if not cfg.atriumRitual and not moon and not site and BOSS.keep and v.components.combat.target~=a and not v.sg:HasStateTag("busy") then v.components.combat:SetTarget(a) end
        end
        if a.components.health:IsDead() then j.lowest=0 finish(j,"dead")
        elseif BOSS.finale and j.stage==#BOSS.chain and j.last and not j.last:IsValid() then finish(j,j.killed and j.finishedEye and "win" or "lost")
        elseif BOSS.finale and j.puddle and j.last and j.last:IsValid() then
            if GetTime()-j.puddle>240 then finish(j,"finale_timeout") end
        elseif j.decayed then finish(j,"decayed")
        elseif cfg.atriumRitual then
            if j.killed then
                j.packed=0
                for k,i in pairs(j.rewards) do
                    if i:IsValid() and i.components.inventoryitem:GetGrandOwner()==a then
                        j.packed=j.packed+1
                        if not j.saved[k] then
                            j.saved[k]=true
                            out("GATE","owned",k,i.GUID,GetTime()-j.start)
                        end
                    end
                end
                j.dropped=j.loot and j.loot.thurible and j.loot.armorskeleton and j.loot.skeletonhat
                local facts=require("wicker_mission_facts").Store()
                j.missionKill=facts and facts.killed.stalker_atrium~=nil
            end
            if not owner.commitment then
                out("GATE","end",owner.lastCommitment and owner.lastCommitment.reason,j.packed or 0,GetTime()-j.start)
                finish(j,j.killed and "win" or "withdrawn")
            end
        elseif moon then
            if cfg.trace and (not j.nextHeat or GetTime()>=j.nextHeat) then
                j.nextHeat=GetTime()+30
                local gland=inv:FindItem(function(i) return i.prefab=="mitegland" end)
                local function number(k) local _,n=inv:Has(k,1) return n or 0 end
                out("MOON","heat",GetTime()-j.start,a.components.temperature.current,TheWorld.state.temperature,
                    number("mitegland"),gland and gland.components.perishable:GetPercent() or -1,
                    gland and a.components.eater:CanEat(gland) or false,number("firenettles_dried"),
                    a:HasDebuff("mitegland_debuff"),a:HasDebuff("firenettle_toxin"),
                    gland and a.components.eater:PrefersToEat(gland) or false)
            end
            j.worldDelta=TheWorld.components.moonstormmanager:GetCelestialChampionsKilled()-j.initial
            if cfg.trace and j.fatalCount==3 and j.lastSlots~=inv:NumItems() then
                j.lastSlots=inv:NumItems()
                out("MOON","slots",GetTime()-j.start,j.lastSlots,inv.maxslots,inv:GetActiveItem()~=nil)
            end
            j.ownedCount=0
            for key,item in pairs(j.moonItems) do
                if item:IsValid() and item.components.inventoryitem:GetGrandOwner()==a and (key~="seed" or item._upgraded) then
                    j.ownedCount=j.ownedCount+1
                    if not j.picked[key] then
                        j.picked[key]=true
                        out("MOON","owned",key,item.GUID,GetTime()-j.start)
                    end
                end
            end
            j.pieceCount=0
            for _,key in ipairs({"crown","glass","icon","idol","seed","ward"}) do
                if j.pieces["moon_altar_"..key] then j.pieceCount=j.pieceCount+1 end
            end
            if not owner.commitment then
                out("MOON","end",owner.lastCommitment and owner.lastCommitment.reason,j.worldDelta,j.fatalCount,j.ownedCount,j.pieceCount,GetTime()-j.start)
                finish(j,j.killed and "win" or "withdrawn")
            end
        elseif reef then
            if j.atSea and not owner.commitment then
                out("REEF","end",owner.lastCommitment and owner.lastCommitment.reason,j.rows,j.hull,GetTime()-j.start)
                finish(j,j.stowed and (j.pearlOwned and "win" or "missing_pearl") or j.killed and "missing_tribute" or "withdrawn")
            end
        elseif sea then
            if j.atSea and not owner.commitment then
                local rod=inv:GetEquippedItem(EQUIPSLOTS.HANDS)
                local line=rod and rod.components.oceanfishingrod
                out("SEA","line",line and line.fisher~=nil or false,line and line.target~=nil or false)
                out("SEA","end",owner.lastCommitment and owner.lastCommitment.reason,j.rows,j.hull,GetTime()-j.start)
                finish(j,j.billOwned and "win" or j.killed and "missing_bill" or "withdrawn")
            end
        elseif ice then
            if not owner.commitment then
                out("ICE","end",owner.lastCommitment and owner.lastCommitment.reason,j.iced,ice.arena.radius)
                finish(j,j.trader and (not cfg.iceTrade or j.bootOwned) and "win" or "withdrawn")
            end
        elseif war then
            if not cfg.wagChain and j.nextWar and j.legs==3 and j.dropped then finish(j,"win")
            elseif not owner.commitment then
                j.endedWar=TheWorld.components.wagboss_tracker:IsWagbossDefeated() and not war.m.collision
                    and not war.m.collision_oneway and not war.m.playersdata and war.m:GetStateString()=="CONSTRUCT"
                out("WAR","end",owner.lastCommitment and owner.lastCommitment.reason,war.m:GetStateString(),j.endedWar)
                finish(j,j.killed and "win" or "withdrawn")
            end
        elseif vault then
            if not owner.commitment then
                j.ownedParts=0
                for k=1,5 do
                    local i=j.parts[k]
                    if i and i:IsValid() and i.components.inventoryitem:GetGrandOwner()==a then
                        j.ownedParts=j.ownedParts+1
                        out("TOWER","pickup",i.GUID,k)
                    end
                end
                j.dropped=j.ownedParts==5
                j.vaultKey=j.pickedKey and j.pickedKey:IsValid() and j.pickedKey.components.inventoryitem:GetGrandOwner()==a or false
                if j.vaultKey then out("TOWER","key",j.pickedKey.GUID,a.GUID) end
                out("TOWER","end",j.ownedParts,j.sockets,j.vaultKey,owner.lastCommitment and owner.lastCommitment.reason)
                finish(j,j.killed and "win" or "withdrawn")
            end
        elseif roost then
            if j.killed then
                if not owner.commitment or GetTime()-j.killedAt>50 then
                    local function owned(key)
                        local row=j.batLoot[key]
                        local i=row and row.item
                        if i and row.source==j.finalBat and i:IsValid() and i.components.inventoryitem:GetGrandOwner()==a then
                            out("BAT","pickup",row.source.GUID,i.GUID,key)
                            return true
                        end
                    end
                    j.batOwned=cfg.boss=="bat_boss" and owned("bat_bosscorpsehat") or cfg.boss=="bat_boss_shadow"
                        and owned("atrium_ritual_organ_bat") and owned("chesspiece_batboss_shadow_sketch")
                    j.dropped=j.batOwned
                    finish(j,j.batOwned and "win" or "missing_bat_loot")
                end
            elseif not owner.commitment then finish(j,"withdrawn") end
        elseif herd then
            if j.killed then
                local function owned(key)
                    local i=j.rockLoot[key]
                    return i and i:IsValid() and i.components.inventoryitem and i.components.inventoryitem:GetGrandOwner()==a
                end
                j.rockOwned=cfg.boss=="rocky_boss" and owned("armor_rocky") or cfg.boss=="rocky_boss_shadow"
                    and owned("atrium_ritual_organ_rocky") and owned("chesspiece_rockyboss_shadow_sketch")
                if not owner.commitment or GetTime()-j.killedAt>40 then
                    for key,i in pairs(j.rockLoot) do
                        if owned(key) then out("ROCK","pickup",j.last.GUID,i.GUID,key) end
                    end
                    j.dropped=j.rockOwned
                    finish(j,j.rockOwned and "win" or "missing_rock_loot")
                end
            elseif not owner.commitment then finish(j,"withdrawn") end
        elseif wormTest then
            if j.killed then
                local function owned(name)
                    local i=j.wormLoot[name]
                    return i and i:IsValid() and i.components.inventoryitem and i.components.inventoryitem:GetGrandOwner()==a
                end
                j.wormOwned=cfg.boss=="worm_boss" and owned("chesspiece_wormboss_sketch")
                    or cfg.boss=="worm_boss_shadow" and owned("atrium_ritual_organ_worm") and owned("chesspiece_wormboss_shadow_sketch")
                if not owner.commitment or GetTime()-j.killedAt>50 then
                    for name,i in pairs(j.wormLoot) do
                        if owned(name) then out("WORM","pickup",j.last.GUID,i.GUID,name) end
                    end
                    j.dropped=j.wormOwned
                    out("WORM","owned",j.wormOwned or false,j.redirect)
                    finish(j,j.wormOwned and "win" or "missing_worm_loot")
                end
            elseif j.commit and (not owner.commitment or owner.lastCommitment and owner.lastCommitment~=j.entryRelease) then finish(j,"withdrawn")
            elseif not j.commit and GetTime()-j.start>40 then finish(j,"missed_wave") end
        elseif capTest and j.killed then
            local dark=cfg.boss=="toadstool_dark"
            local function owned(k)
                local i=j.toadPlans[k]
                return i and i:IsValid() and i.components.inventoryitem:GetGrandOwner()==a
            end
            local hats=0
            for _,k in ipairs({"red_mushroomhat","blue_mushroomhat","green_mushroomhat"}) do
                if owned(k) then hats=hats+1 end
            end
            j.respawn=TheWorld.components.worldsettingstimer:ActiveTimerExists("toadstool_respawntask")
            j.dropped=j.loot.chesspiece_toadstool_sketch and j.skins==(dark and 2 or 1) or false
            j.toadOwned=j.dropped and inv:Has("shroom_skin",j.skins) and hats==(dark and 2 or 1)
                and (dark and owned("sleepbomb") and owned("mushroom_light2")
                or not dark and (owned("mushroom_light") or owned("mushroom_light2"))) or false
            if not owner.commitment and j.toadOwned then
                out("TOAD","owned",j.last.GUID,hats,j.skins,j.respawn,GetTime()-j.start)
                finish(j,"win")
            elseif not owner.commitment or GetTime()-j.killedAt>105 then finish(j,"missing_toad_loot") end
        elseif capTest and not owner.commitment then finish(j,"withdrawn")
        elseif junk and j.killed then
            local function owned(i) return i and i:IsValid() and i.components.inventoryitem:GetGrandOwner()==a end
            j.scrapOwned=owned(j.monocle) and owned(j.prize) and j.bits>=4 and inv:Has("wagpunk_bits",j.bits)
            j.dropped=j.last:IsValid() and j.last.defeated and j.last.looted and j.last.components.health.currenthealth==1
                and j.loot.chesspiece_daywalker2_sketch or false
            if not owner.commitment and j.scrapOwned and j.dropped then
                out("SCRAP","owned",j.monocle.GUID,j.prize.GUID,j.bits,j.prizeName,GetTime()-j.start)
                finish(j,"win")
            elseif not owner.commitment or GetTime()-j.killedAt>75 then finish(j,"missing_scrap_loot") end
        elseif junk and not owner.commitment then finish(j,"withdrawn")
        elseif prison and j.killed then
            local function owned(i) return i and i:IsValid() and i.components.inventoryitem:GetGrandOwner()==a end
            j.prisonOwned=owned(j.chestPlan) and owned(j.helmPlan) and j.stone>=5 and j.fuel>=4
                and inv:Has("dreadstone",j.stone) and inv:Has("horrorfuel",j.fuel)
            j.dropped=prisoner:IsValid() and prisoner.defeated and prisoner.looted and prisoner.components.health.currenthealth==1
                and j.loot.chesspiece_daywalker_sketch or false
            if not owner.commitment and j.prisonOwned and j.dropped then
                out("PRISON","owned",j.chestPlan.GUID,j.helmPlan.GUID,j.stone,j.fuel,GetTime()-j.start)
                finish(j,"win")
            elseif not owner.commitment or GetTime()-j.killedAt>95 then finish(j,"missing_prison_loot") end
        elseif prison and not owner.commitment then finish(j,"withdrawn")
        elseif cfg.hive and j.killed then
            j.hiveOwned=j.hat and j.hat:IsValid() and j.hat.components.inventoryitem:GetGrandOwner()==a
                and j.plan and j.plan:IsValid() and j.plan.components.inventoryitem:GetGrandOwner()==a
                and (j.jelly or 0)>=6 and inv:Has("royal_jelly",j.jelly)
            -- StartHiveGrowthTimer consumes the transient queenkilled
            -- flag when the corpse is removed. Require the long timer.
            j.dropped=j.hiveOwned and base.components.timer:TimerExists("hivegrowth1")
                and j.loot.chesspiece_beequeen_sketch or false
            if j.dropped and not owner.commitment then
                if not j.collected then
                    j.collected=GetTime()
                    out("HIVE","owned",j.hat.GUID,j.plan.GUID,j.jelly,GetTime()-j.start)
                elseif GetTime()-j.collected>=6 then
                    j.safe=true
                    for e in pairs(j.guardList or {}) do
                        if e:IsValid() and not e.components.health:IsDead() then j.safe=false end
                    end
                    out("HIVE","clear",j.safe,j.guardKills or 0,GetTime()-j.start)
                    finish(j,j.safe and "win" or "guards_remain")
                end
            elseif GetTime()-j.killedAt>160 then finish(j,"missing_hive_loot") end
        elseif cfg.hive and not owner.commitment then finish(j,"withdrawn")
        elseif cfg.lavaField and j.killed then
            j.flyOwned=j.scale and j.blueprint and j.scale:IsValid() and j.blueprint:IsValid()
                and j.scale.components.inventoryitem:GetGrandOwner()==a and j.blueprint.components.inventoryitem:GetGrandOwner()==a
            j.dropped=j.flyOwned and j.loot.chesspiece_dragonfly_sketch or false
            if j.blueprint and not j.capacity then
                j.capacity=0
                for n=1,inv:GetNumSlots() do if not inv:GetItemInSlot(n) then j.capacity=j.capacity+1 end end
                out("LAVA","free",j.capacity,GetTime()-j.start)
            end
            if j.dropped and not owner.commitment then
                out("LAVA","owned",j.scale.GUID,j.blueprint.GUID,GetTime()-j.start)
                finish(j,"win")
            elseif GetTime()-j.killedAt>39 then finish(j,"missing_dragonfly_loot") end
        elseif cfg.lavaField and not owner.commitment then finish(j,"withdrawn")
        elseif j.killed and cfg.fossils then
            j.dropped=j.fossilDrops==8 and j.heart~=nil and j.heart~=j.original
            j.heartPicked=j.heart and j.heart:IsValid() and j.heart.components.inventoryitem:GetGrandOwner()==a
            j.fossilsRecovered=inv:Has("fossil_piece",j.initial)
            if not j.done and j.dropped and j.fossilsRecovered and j.heartPicked and not owner.commitment then
                out("FOSSIL","owned",j.heart.GUID,select(2,inv:Has("fossil_piece",1)),GetTime()-j.start)
                finish(j,"win")
            elseif GetTime()-j.killedAt>40 then finish(j,"missing_fossils") end
        elseif cfg.fossils and not owner.commitment then finish(j,"withdrawn")
        elseif j.killed and cfg.stash then
            j.dropped=(j.bundles==4 or j.bundles==6) and j.key~=nil and not j.key:IsValid() and (not j.sack:IsValid() or not j.sack.components.klaussacklock)
            if j.dropped and not owner.commitment then finish(j,"win")
            elseif GetTime()-j.killedAt>45 then finish(j,"missing_stash_loot") end
        elseif j.killed and garden then
            j.hornPicked=j.horn and j.horn:IsValid() and j.horn.components.inventoryitem:GetGrandOwner()==a
            j.keyTaken=j.key and j.key:IsValid() and j.key.components.inventoryitem:GetGrandOwner()==a
            j.dropped=j.horn~=nil and j.key~=nil
            local facts=require("wicker_mission_facts").Store()
            j.missionKill=facts and facts.killed.minotaur~=nil
            if j.hornPicked and j.keyTaken and not owner.commitment then
                out("GARDEN","owned",j.horn.GUID,j.key.GUID,GetTime()-j.start)
                finish(j,"win")
            elseif GetTime()-j.killedAt>78 then finish(j,"missing_guardian_loot") end
        elseif j.killed and cfg.newMoon then
            j.dropped=j.heart~=nil
            if j.heart and j.heart:IsValid() and j.heart.components.inventoryitem:GetGrandOwner()==a then
                if not j.heartPicked then out("CHESS","picked",j.heart.GUID,GetTime()-j.start) end
                j.heartPicked=true
                if not owner.commitment then finish(j,"win") end
            elseif GetTime()-j.killedAt>22 then finish(j,j.dropped and "missing_pickup" or "missing_loot") end
        elseif j.killed and j.box then
            j.dropped=j.loot and (twins and j.loot.shieldofterror and j.loot.chesspiece_twinsofterror_sketch
                or not twins and j.loot.eyemaskhat)
            j.boxCooldown=j.box:IsValid() and j.box.components.worldsettingstimer:ActiveTimerExists("cooldown")
            if j.dropped and j.boxCooldown then finish(j,"win")
            elseif GetTime()-j.killedAt>20 then finish(j,j.dropped and "missing_cooldown" or "missing_loot") end
        elseif j.box and v and v:IsInLimbo() then
            if j.manager and j.manager:IsValid() and not j.manager:IsInLimbo() then return end
            if (cfg.resumeBox or cfg.returnNight and (twins or not j.departHP)) and not TheWorld.state.isnight then
                j.departHP=twins and twinHP(j,1)+twinHP(j,2) or v.components.health.currenthealth
                j.waitForNight,j.returnHit,j.sunrise=true,false,nil
                out("TERRARIUM",j.box.GUID,"departed",(j.manager or v).GUID,GetTime()-j.start,j.departHP)
            else finish(j,"departed") end
        elseif cfg.cageProof and j.commit and not owner.commitment then
            j.coreVictory=owner.lastCommitment and owner.lastCommitment.reason=="victory"
            j.installed=site and site.m.wagboss==site.robot and site.robot:IsSocketed()
                and site.m:GetStateString()=="LEVER" and site.m.lever.extended and not site.m.lever:HasTag("NOCLICK")
            out("CORE","end",owner.lastCommitment and owner.lastCommitment.reason,j.installed,j.delivered)
            finish(j,j.killed and j.coreVictory and "win" or "withdrawn")
        elseif cfg.cageProof and j.killed then
            if GetTime()-j.killedAt>92 then finish(j,"missing_cage") end
        elseif j.killed and j.loot then
            -- The death animation releases its drops at frame 304.
            -- A gate reset has different loot and cannot pass this test.
            j.dropped=j.loot.thurible and j.loot.armorskeleton and j.loot.skeletonhat
            local facts=require("wicker_mission_facts").Store()
            j.missionKill=facts and facts.killed.stalker_atrium~=nil
            if j.dropped and j.missionKill then finish(j,"win")
            elseif GetTime()-j.killedAt>20 then finish(j,j.dropped and "missing_fact" or "missing_loot") end
        elseif cfg.checkQueen and j.queenDown and not j.successor then
            if GetTime()-j.queenDown>30 then finish(j,"missing_successor") end
        elseif j.killed and cfg.cropSpawn then
            local left=TheWorld.components.worldsettingstimer:GetTimeLeft(cropTimer)
            if j.cropEvent and left and left>0 and j.fruit and j.fruit:IsValid() and j.fruit:HasTag("fruitflyfruit") then
                out("CROP","reset",left,TUNING.LORDFRUITFLY_RESPAWN_TIME)
                j.cropProof=true
                finish(j,"win")
            elseif GetTime()-j.killedAt>8 then finish(j,"missing_fruit") end
        elseif j.killed and cfg.mooseNest then
            local n=j.nest
            if n.link==nil then
                local reacted=0
                for child in pairs(n.children) do
                    if child:IsValid() and child.mother_dead then
                        reacted=reacted+1
                        out("NEST","pursuit",child.GUID,child.components.combat.target==a,child:IsAsleep(),math.sqrt(a:GetDistanceSqToInst(child)))
                    end
                end
                n.link=n.bound==true and reacted==TUNING.MOOSE_EGG_NUM_MOSSLINGS
                out("NEST","guardian",n.egg.GUID,j.surface.GUID,n.link,reacted,GetTime()-j.start)
            end
            if not n.link or n.count~=TUNING.MOOSE_EGG_NUM_MOSSLINGS then finish(j,"unverified_nest")
            elseif n.kills==n.count then finish(j,n.bad and "unverified_nest" or "win")
            elseif GetTime()-j.killedAt>330 then finish(j,"uncleared_nest") end
        elseif j.killed and not BOSS.finale then finish(j,"win")
        elseif not v and not ((capTest or cfg.hive or cfg.revenantSite) and not j.last) and GetTime()-(j.seen or j.start)>30 then finish(j,"lost")
        elseif v and (cfg.returnNight or cfg.resumeBox) and j.box and not TheWorld.state.isnight then
            -- A sleeping eye finishes waking before it can fly away.
            -- At dawn the player can be 40 units away before that happens.
            -- Require actual limbo on the same manager, bounded in time.
            j.sunrise=j.sunrise or GetTime()
            if GetTime()-j.sunrise>45 then finish(j,"no_departure") end
        elseif v and not a:IsNear(v,40) and not owner.commitment then finish(j,"fled") end
        return
    end
    if ice and not started and not ice.arena then
        local arena=ice.m.arena
        if not arena or ice.m:GetArenaStateString()~="CREATEDARENA" or not arena.fishinghole
            or cfg.season=="winter" and arena.radius<ice.m.MAX_ARENA_SIZE then return end
        ice.arena=arena
        arena.fishinghole.entity:SetCanSleep(false)
        origin=nil
        for n=0,15 do
            local r=n*math.pi/8
            local q=arena.origin+Vector3(math.cos(r),0,math.sin(r))*3.7
            if TheWorld.Map:IsPassableAtPoint(q:Get()) and not next(TheSim:FindEntities(q.x,0,q.z,1.5,nil,{"FX","INLIMBO"})) then origin=q break end
        end
        assert(origin,"ice hole obstructed")
        if cfg.rocks then for _,z in ipairs({-5,5}) do place("rock1",arena.origin+Vector3(-2,0,z)) end end
    end
    if herd and not started and not herd.ready() then return end
    if cfg.hive and not started and not hive then
        local candidate=base.components.entitytracker:GetEntity("hive")
        if candidate and candidate.hivebase==base and candidate.prefab=="beequeenhivegrown" then
            candidate.entity:SetCanSleep(false)
            if candidate.components.workable:CanBeWorked() then
                hive=candidate
                out("HIVE","generated",base.GUID,hive.GUID,hive.components.workable:GetWorkLeft())
            end
        end
        if not hive then
            if GetTime()>birthDeadline then
                started=true
                out("HIVE","growth_timeout",base.GUID)
                out("DONE")
            end
            return
        end
    end
    if cfg.antTribute and not started then
        assert(GetTime()<birthDeadline,"no Antlion during summer sandstorm")
        antTrader=antHome.components.entitytracker:GetEntity("antlion")
        if not antTrader then return end
        antTrader.entity:SetCanSleep(false)
        if antTrader.sg:HasStateTag("busy") then return end
    end
    if cfg.lavaField and not started then
        assert(GetTime()<birthDeadline,"generated Dragonfly did not land")
        for _,e in pairs(Ents) do
            if e.prefab=="dragonfly" and e.components.homeseeker and e.components.homeseeker.home==lavaHome then
                e.entity:SetCanSleep(false)
                dragon=e
                break
            end
        end
        if not dragon or dragon.sg.currentstate.name=="land" then return end
    end
    if started or a.sg:HasStateTag("busy") then return end
    started=true
    TheWorld:DoTaskInTime(1,start)
end)
