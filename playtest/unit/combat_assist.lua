-- Fighting beside the Guide holder: which creature she joins in on, and
-- the swings aimed at the player that she need not dodge.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
FRAMES=1/30
local now=0
function GetTime() return now end
EQUIPSLOTS={HANDS="hands"}
local function pos(x,z) return {x=x,z=z,Get=function(p) return p.x,0,p.z end} end
local function mob(name,x,z,target,tags)
    local v={prefab=name,p=pos(x,z),tags=tags or {},components={combat={target=target}}}
    function v:HasTag(t) return self.tags[t]==true end
    function v:GetDistanceSqToPoint(px,_,pz) return (self.p.x-px)^2+(self.p.z-pz)^2 end
    return v
end
local player={userid="KU_1",components={combat={},health={IsDead=function() return false end}}}
function player:IsValid() return true end
function player:HasTag() return false end
function player:IsInLimbo() return false end
AllPlayers={player}
local her={}
local world={}
TheSim={FindEntities=function(_,_,_,r) local out={} for _,v in ipairs(world) do out[#out+1]=v end return out end}
package.loaded.wicker_combat={Huntable=function(_,v) return not v.protected end}
local Assist=require("wicker_combat_assist")
local Targets=require("wicker_combat_targets")
assert(Assist.Player("KU_1")==player and Assist.Player("KU_2")==nil)
local spider=mob("spider",2,0,player)
local idle=mob("spider",1,0,nil)
local df=mob("dragonfly",6,0,player,{epic=true})
world={spider,idle,df}
assert(Assist.Foe(her,player,pos(0,0))==df,"a boss on the player comes first")
world={spider,idle}
assert(Assist.Foe(her,player,pos(0,0))==spider,"an idle creature is left alone")
player.components.combat.target=idle
assert(Assist.Foe(her,player,pos(0,0))==idle,"the one the player hits counts")
player.components.combat.target=nil
-- A boss the player is fighting is joined within 25 of her post; a boss
-- that is not in their fight, and other creatures, keep the leash of 12.
local far=mob("mutatedwarg",22,0,player,{epic=true})
world={far}
assert(Assist.Foe(her,player,pos(0,0))==far,"a boss on the player 22 from her post is joined")
far.components.combat.target=nil
assert(Assist.Foe(her,player,pos(0,0))==nil,"a boss out of their fight is not")
player.components.combat.target=far
assert(Assist.Foe(her,player,pos(0,0))==far,"a boss the player hits is")
far.p=pos(27,0)
assert(Assist.Foe(her,player,pos(0,0))==nil,"not past 25")
player.components.combat.target=nil
world={mob("spider",16,0,player)}
assert(Assist.Foe(her,player,pos(0,0))==nil,"a spider 16 out stays on the leash")
local pet=mob("spider",1,0,player); pet.protected=true
world={pet}
assert(Assist.Foe(her,player,pos(0,0))==nil,"never a protected creature")
Targets.Assist(spider,2)
assert(Targets.Assisted(spider)); now=3; assert(not Targets.Assisted(spider),"a joined fight lapses without a new look")

package.loaded.wicker_combat=nil
local Profiles=require("wicker_combat_profiles")
local p=Profiles.Get({prefab="dragonfly"})
local swing={prefab="dragonfly",sg={currentstate={name="attack"},statemem={target=player}},components={combat={target=player}}}
assert(Profiles.AimedAway(her,swing,p),"its swing at the player is not hers to dodge")
swing.sg.statemem.target=her
assert(not Profiles.AimedAway(her,swing,p),"its swing at her is")
swing.sg.currentstate.name="pound"
swing.sg.statemem.target=player
assert(not Profiles.AimedAway(her,swing,p),"the pound rings hit everyone")
assert(not Profiles.OnHer(her,swing,p) and Profiles.OnHer(her,swing,Profiles.Get({prefab="bearger"})),"bearger swipes hit all around")

-- Arc moves: the armored bearger's combo covers 90 degrees each side.
local function at(x,z)
    return {Transform={GetWorldPosition=function() return x,0,z end},
        IsNear=function(self,o,r) local ox,_,oz=o.Transform:GetWorldPosition() return (ox-x)^2+(oz-z)^2<=r*r end}
end
local bear={prefab="mutatedbearger",Transform={GetRotation=function() return 0 end,GetWorldPosition=function() return 0,0,0 end},
    sg={currentstate={name="attack_combo2"},statemem={target=player},GetTimeInState=function() return 0.5 end},components={combat={target=player}}}
function bear:GetAngleToPoint(x,y,z) return math.deg(math.atan2(-z,x)) end
local bp=Profiles.Get(bear)
local behind,front,close=at(-4,0),at(4,1),at(-.5,0)
assert(Profiles.AimedAway(behind,bear,bp),"behind the combo arc she is safe")
assert(not Profiles.AimedAway(front,bear,bp),"in front she dodges")
assert(not Profiles.AimedAway(close,bear,bp),"right against it she is not")
bear.sg.currentstate.name="pound"
assert(not Profiles.AimedAway(behind,bear,bp),"the pound rings reach behind")
-- The ice lance lands at its target's distance (6..14) along its facing.
local deer={prefab="mutateddeerclops",Transform={GetRotation=function() return 0 end,GetWorldPosition=function() return 0,0,0 end},
    sg={currentstate={name="icelance"},statemem={},GetTimeInState=function() return 1.5 end},components={combat={}}}
function deer:GetAngleToPoint(x,y,z) return math.deg(math.atan2(-z,x)) end
local tank=at(10,0); function tank:IsValid() return true end
deer.components.combat.target=tank
local dp=Profiles.Get(deer)
assert(not Profiles.AimedAway(at(12,3),deer,dp),"beside the player it lands on, she is hit")
assert(Profiles.AimedAway(at(2,-9),deer,dp),"well to the side she is not")
assert(Profiles.AimedAway(at(-5,0),deer,dp),"nor behind it")
assert(Profiles.Impact(deer,dp)==60*FRAMES and Profiles.HitFrames(deer,dp)==62)
deer.sg.statemem.targetpos={x=8,z=3}
deer.sg.GetTimeInState=function() return 61*FRAMES end
local lx,lz=Profiles.LancePoint(tank,deer,dp.moves.icelance)
assert(lx==8 and lz==3,"the last two lance frames keep the original marker")
print("PASS arc moves of the mutated bosses")

local Gear=require("wicker_combat_gear")
local staff={prefab="icestaff3",icestaff_coldness=3,components={finiteuses={GetUses=function() return 4 end}}}
function staff:HasTag(t) return t=="icestaff" end
local h={actor={components={inventory={GetEquippedItem=function() return nil end,FindItems=function(_,fn) return fn(staff) and {staff} or {} end}}}}
local s,cold=Gear.IceStaff(h)
assert(s==staff and cold==3,"identify a protected Brightshade without casting")
assert(not Gear.CanAttack(staff,{prefab="dragonfly"}),"do not use the observed ice staff")
print("PASS assist target choice, aimed swings and ice staff exclusion")

-- Planar rules (planarentity, spdamageutil, inventory ApplyDamage).
assert(math.abs(Gear.PlanarTaken({components={planarentity={}}},34)-24.57)<.05,"a 34 spear does 24.6 to a planar creature")
assert(Gear.PlanarTaken({components={}},34)==34,"and 34 to anything else")
local function piece(slot,absorb,def)
    local i={components={equippable={equipslot=slot,IsEquipped=function() return false end,IsRestricted=function() return false end},
        armor={GetAbsorption=function() return absorb end,indestructible=true}}}
    if def then i.components.planardefense={GetDefense=function() return def end} end
    return i
end
local wood=piece("body",.8)
local brightshade=piece("body",.8,10)
local bare={components={inventory={equipslots={},GetEquippedItem=function() return nil end}}}
local worn,best,pick=Gear.BestArmor(bare,nil,{wood,brightshade},150,nil,30)
assert(worn==0 and math.abs(best-(120+10))<1e-6 and pick==brightshade,"armor stops 80% of the physical part; planar defense 10 of the 30 planar")
print("PASS planar damage taken and planar armor")

-- Winter raid: battle helmet and wood armor stop the same share. The tie
-- once cost her the winter hat, and she froze to death mid-fight.
do
    local prior=TheWorld
    TheWorld={state={iswinter=true},HasTag=function() return false end}
    local function warm(slot)
        local i=piece(slot,0)
        i.components.armor=nil
        i.components.equippable.IsEquipped=function() return true end
        i.components.equippable.ShouldPreventUnequipping=function() return false end
        i.components.insulator={GetInsulation=function() return 120,"winter" end}
        return i
    end
    local helm,hat,vest=piece("head",.8),warm("head"),warm("body")
    local slots={head=hat}
    local cold={components={inventory={equipslots=slots,GetEquippedItem=function(_,s) return slots[s] end}}}
    EQUIPSLOTS.HEAD,EQUIPSLOTS.BODY=EQUIPSLOTS.HEAD or "head",EQUIPSLOTS.BODY or "body"
    local _,_,pick=Gear.BestArmor(cold,nil,{helm,wood},150)
    assert(pick==wood,"wear the armor that leaves the winter hat on")
    local by=Gear.ArmorBySlot(cold,nil,{helm,wood},150)
    assert(not by.head and by.body.item==wood,"slot by slot too")
    slots.body=vest
    _,_,pick=Gear.BestArmor(cold,nil,{wood},150)
    assert(pick==wood,"a coat may go while the hat stays")
    slots.head=nil
    _,_,pick=Gear.BestArmor(cold,nil,{wood},150)
    assert(pick==nil,"never her last warm piece")
    TheWorld.state.iswinter=false
    _,_,pick=Gear.BestArmor(cold,nil,{wood},150)
    assert(pick==wood,"outside winter it is free to go")
    TheWorld=prior
end
print("PASS warm clothing outlasts a fight")

-- A brightshade sword (38 + 30 planar, hit sparks on attack) beats the
-- walking cane (17) in a duel with a planar boss: its planar damage once
-- ruled it out and she fought the moon bosses with the cane.
do
    local Gear=require("wicker_combat_gear")
    local function weapon(prefab,damage,planar,onattack)
        local w={prefab=prefab,GUID=#prefab,HasOneOfTags=function() return false end,components={
            weapon={damage=damage,onattack=onattack,attackwearmultipliers={Get=function() return 1 end}},
            equippable={equipslot=EQUIPSLOTS.HANDS,IsRestricted=function() return false end}}}
        w.planar=planar
        return w
    end
    local sword=weapon("sword_lunarplant",38,30,function() end)
    local cane=weapon("cane",17,nil)
    local actor={components={combat={attackrange=2,GetWeapon=function() return nil end,
        CalcDamage=function(_,_,w) return w.components.weapon.damage,w.planar and {planar=w.planar} or nil end},
        inventory={GetEquippedItem=function() return nil end}},
        GetDistanceSqToInst=function() return 4 end}
    local deer={components={planarentity={},health={currenthealth=6000,externalabsorbmodifiers={Get=function() return 0 end},
        externalreductionmodifiers={Get=function() return 0 end}},combat={externaldamagetakenmultipliers={Get=function() return 1 end}}},
        GetPhysicsRadius=function() return 1.5 end}
    local kit=Gear.Weapon(actor,deer,{cane,sword},true,true,true,20,40)
    assert(kit and kit.weapon==sword and math.abs(kit.damage-(26.8+30))<.2,"the brightshade sword, about 57 a hit, not the cane")
    print("PASS planar weapons are chosen against planar bosses")
end
