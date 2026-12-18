-- Body armour takes precedence even with the shield up. A Revenant exposes a
-- separate core and the command cannot be redirected to a second Revenant.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local function yes() return true end
local function no() return false end
local function none() end
local shield,mind,real=1,false,.8
local boss={prefab="stalker_atrium",IsValid=yes,components={
    health={IsDead=no},combat={CalcDamage=function() return 100 end,GetWeapon=none},
    commander={GetNumSoldiers=function()return shield end}},
    sg={HasStateTag=function(_,tag) return tag=="mindcontrol" and mind end}}
local worn={prefab="purpleamulet"}
local armor={prefab="armorruins"}
local cage={prefab="gestalt_cage"}
ACTIONS={EQUIP="EQUIP",POUNCECAPTURE="POUNCECAPTURE"}
TheWorld={HasTag=no,state={isnight=false}}
EQUIPSLOTS={HEAD="head",BODY="body",HANDS="hands"}
local profile={commit={}}
package.loaded.wicker_combat={Work=function() return true end}
package.loaded.wicker_retreat={}
package.loaded.wicker_commitment_live={Boss=function()return boss end,Finale=none,SeekingCover=no}
package.loaded.wicker_combat_duel={Profile=function()return profile end,Guard=no}
package.loaded.wicker_combat_profiles={Move=none}
package.loaded.wicker_combat_gear={Items=none,Absorbs=function()return 0 end,
    ArmorBySlot=function()return {body={item=armor,n=80}} end}
local submitted
local actor={IsInLight=no,sg={HasStateTag=no},components={
    inventory={GetEquippedItem=function(_,slot)return slot=="hands" and cage or worn end},
    sanity={GetPercent=function()return 0 end,GetRealPercent=function()return real end},
    playeractionpicker={GetInventoryActions=function()return {{action=ACTIONS.EQUIP}} end,
    GetEquippedItemActions=function(_,target,item)
        assert(item==cage and target.PARENT==boss)
        return {{action=ACTIONS.POUNCECAPTURE,target=target}} end}}}
local h={actor=actor,submit=function(a)submitted=a end,findAction=function(list,id)
    assert(list[1].action==id) return list[1] end}
local Response=require("wicker_combat_response")
assert(Response.Committed(h) and submitted.wickerStep=="BOSS_ARMOR")
submitted=nil
local gear=package.loaded.wicker_combat_gear
local helm={prefab="lunarplanthat"}
gear.Items=function() return {helm} end
gear.DarkHelm=function(_,item) return item==helm end
TheWorld.HasTag=yes
assert(Response.Committed(h) and submitted.wickerStep=="BOSS_HELM")
submitted=nil
assert(Response.Boss(h,boss,boss) and submitted.wickerStep=="BOSS_HELM")
TheWorld.HasTag=no
submitted=nil
local oldWorn=worn
worn=armor
package.loaded.wicker_combat.Work=no
package.loaded.wicker_combat_duel.Guard=yes
assert(Response.Boss(h,boss,boss) and not submitted,"dodge even when retreat checks prevent engagement")
package.loaded.wicker_combat.Work=yes
package.loaded.wicker_combat_duel.Guard=no
worn=oldWorn
mind=true
assert(Response.Committed(h) and submitted.wickerStep=="BOSS_ARMOR")
mind=false shield=0 submitted=nil
assert(Response.Committed(h) and submitted.wickerStep=="BOSS_ARMOR")
shield=1 real=.2 submitted=nil
assert(Response.Committed(h) and submitted.wickerStep=="BOSS_ARMOR")
TheWorld.components={wicker_survivor={commitment={key="lunar_revenant"}}}
package.loaded.wicker_commitment_live.Bound=function(v) return v==boss end
package.loaded.wicker_combat_revenant={Arm=function(c,a,v,i,act)
    assert(c==TheWorld.components.wicker_survivor.commitment and a==actor and v==boss and i==cage)
end}
gear.CanSpend=yes
profile.commit.capture=true
boss.prefab="alterguardian_phase1_lunarrift"
boss.sg.currentstate={name="death_lunar_loop"}
local core={PARENT=boss,IsValid=yes,HasTag=yes}
boss.sg.statemem={gestalt=core}
assert(Response.Committed(h) and submitted.wickerStep=="DUEL_CAPTURE" and submitted.validfn())
gear.CanSpend=no
assert(not submitted.validfn())
gear.CanSpend=yes
core.PARENT={}
assert(not submitted.validfn())
assert(not Response.Committed(h))

-- A damaged set piece must not start a helmet swap loop. Protect
-- against darkness as soon as the moving light can no longer be trusted.
boss.prefab="shrouden"
boss.IsInArena=yes
profile.commit.capture=nil
TheWorld.HasTag=yes
local hat={prefab="voidclothhat",components={armor={condition=2}}}
worn=helm
actor.IsInLight=yes
local spell={active=true,lifetime=12,duration=240}
actor.wormlight={IsValid=yes,components={spell=spell}}
gear.Items=function() return {helm,hat} end
gear.Swappable=yes
gear.Absorbs=function(i) return i==hat and math.min(80,hat.components.armor.condition) or 80 end
gear.ArmorBySlot=function()return {head={item=helm,n=80}} end
submitted=nil
assert(Response.Committed(h) and not submitted,"keep the sound helmet")
hat.components.armor.condition=300
assert(Response.Committed(h) and submitted.wickerStep=="BOSS_HELM")
worn=hat
submitted=nil
assert(Response.Committed(h) and not submitted,"keep the set while lit")
spell.lifetime=235
assert(Response.Committed(h) and submitted.wickerStep=="BOSS_HELM","light about to expire")

-- Even with a released order waiting, the raid worker must not turn a
-- pursuit into a new attack. A successful defensive action owns this tick.
package.loaded.wicker_commitment_live.Bound=no
package.loaded.wicker_combat.Work=function() error("unexpected second engagement") end
package.loaded.wicker_combat_duel.ShadowRetreat=function(house,v)
    assert(house==h and v==boss)
    return true
end
assert(Response.Boss(h,boss,boss))
assert(Response.Boss(h,{prefab="shadowthrall_mouth"},boss))
package.loaded.wicker_commitment_live.SeekingCover=yes
assert(Response.Committed(h),"defend without attacking during the recovery window")

-- A Glow Berry casts light without occupying the body slot. Replacing
-- broken body armor while the spell is active must remain possible.
spell.lifetime=1
worn=nil
gear.Absorbs=function() return 0 end
gear.ArmorBySlot=function()return {body={item=armor,n=80}} end
for _,name in ipairs({"daywalker","beequeen","beeguard"}) do
    boss.prefab=name
    submitted=nil
    assert(Response.BossGuard(h,boss) and submitted.wickerStep=="BOSS_ARMOR",name)
end
