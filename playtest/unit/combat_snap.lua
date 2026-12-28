-- A heavy suit goes on for the frames that hurt and comes off for the walk.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
FRAMES=1/30
EQUIPSLOTS={HANDS="hands",BODY="body",HEAD="head"}
ACTIONS={EQUIP={id="EQUIP"},UNEQUIP={id="UNEQUIP"}}
function BufferedAction(actor,_,action,item) return {action=action,item=item} end
local Movement=require("wicker_combat_movement")
local worn,pack,full=nil,{},false
local actor
local function piece(speed,armor)
    local i={}
    i.IsValid=function() return true end
    i.components={equippable={equipslot="body",GetWalkSpeedMult=function() return speed end,IsRestricted=function() return false end,
        ShouldPreventUnequipping=function() return false end},armor=armor and {} or nil,inventoryitem={}}
    return i
end
local near,state=true,{danger=false,t=0,hit=40,away=false}
actor={components={inventory={GetEquippedItem=function() return worn end,IsFull=function() return full end,
    FindItems=function(_,f) local o={} for _,i in ipairs(pack) do if f(i) then o[#o+1]=i end end return o end}},
    IsNear=function() return near end,
    PushBufferedAction=function(_,a)
        for n=#pack,1,-1 do if pack[n]==a.item then table.remove(pack,n) end end
        if worn then pack[#pack+1]=worn end
        worn=a.action==ACTIONS.EQUIP and a.item or nil
    end}
local rock,coat=piece(.7,true),piece(1)
for _,i in ipairs({rock,coat}) do i.components.inventoryitem.owner=actor end
local Profiles={Danger=function() return state.danger end,TimeInState=function() return state.t end,Impact=function() return 34*FRAMES end,
    HitFrames=function() return state.hit end,ThreatRadius=function() return 9.5 end,AimedAway=function() return state.away end}
local v,p,run={},{snap=true},{}
run.v=v
local h={actor=actor,duel=run}
local function tick() Movement.Snap(h,v,p,run,Profiles) end
worn=rock
tick(); assert(worn==nil and pack[1]==rock,"off for the walk")
assert(Movement.Snaps(h,v,rock) and not Movement.Snaps(h,v,coat) and not Movement.Snaps(h,{},rock))
state.danger=true; state.t=20*FRAMES; tick(); assert(worn==nil,"early in the windup she still runs")
state.t=31*FRAMES; near=false; tick(); assert(worn==nil,"out of reach")
near=true; state.away=true; tick(); assert(worn==nil,"aimed elsewhere"); state.away=false
tick(); assert(worn==rock,"on for the blow")
state.t=41*FRAMES; tick(); assert(worn==rock)
state.t=43*FRAMES; tick(); assert(worn==nil,"off after the last hit")
state.hit=999; state.t=0; tick(); assert(worn==rock,"a charge hurts throughout")
-- With a coat on it is a straight swap, pack full or not.
state.danger=false; state.hit=40; tick(); pack[#pack+1]=coat; full=true
worn=coat; pack={rock}
state.danger=true; state.t=32*FRAMES; tick(); assert(worn==rock and pack[1]==coat)
state.danger=false; tick(); assert(worn==coat and pack[1]==rock)
-- Nowhere to put it: she keeps it on, and the ordinary armor rules apply.
worn=rock; pack={}; run.coat=nil; tick(); assert(worn==rock and not Movement.Snaps(h,v,rock))
print("PASS heavy armor only for the hitting frames")

-- Three blows of 75 with two light suits in the pack: dodging came first.
local grass,ruins,bag=piece(1,true),piece(1,true),piece(1)
grass.components.armor.absorb_percent,ruins.components.armor.absorb_percent=.6,.9
bag.components.container={}
for _,i in ipairs({grass,ruins,bag}) do i.components.inventoryitem.owner=actor end
worn=nil; pack={grass,ruins}; full=false; run.coat=nil; near=true
state.danger=false; state.hit=40; tick(); assert(worn==nil,"no blow is coming")
state.danger=true; state.t=32*FRAMES; tick(); assert(worn==ruins,"the best light suit goes on for the blow")
state.danger=false; tick(); assert(worn==ruins and not run.snapping,"and stays on")
worn=bag; pack={ruins}; state.danger=true; tick(); assert(worn==bag,"a worn pack is not traded away mid-fight")
print("PASS light armor goes on before the first blow")

-- Without goggles in a moonstorm she ran at 3 and never reached the giant.
do
    local storm,head,held,danger,wore=true,nil,{},false,nil
    package.loaded.wicker_season_gear={InStorm=function() return storm end}
    package.loaded.wicker_dark={NeedsEquippedLight=function(_,i) return i.lamp or false end}
    local function hat(tag) return {HasTag=function(_,t) return t==tag end,components={equippable={equipslot="head",
        IsRestricted=function() return false end,ShouldPreventUnequipping=function() return false end}}} end
    local warm,glasses=hat("warm"),hat("goggles")
    local a={components={inventory={GetEquippedItem=function() return head end,FindItems=function(_,f)
        local o={} for _,i in ipairs(held) do if f(i) then o[#o+1]=i end end return o end}},
        PushBufferedAction=function(_,act) wore=act.item end}
    local function see() wore=nil;Movement.Sight({actor=a},v,p,{Danger=function() return danger end});return wore end
    head,held=warm,{glasses}
    assert(see()==glasses,"goggles over the warm hat")
    danger=true;assert(not see(),"not in the middle of its blow");danger=false
    warm.lamp=true;assert(not see(),"the light she needs stays");warm.lamp=nil
    storm=false;assert(not see(),"clear air");storm=true
    head=glasses;held={hat("goggles")};assert(not see(),"already on")
    head,held=warm,{};assert(not see())
    print("PASS goggles go on in a storm fight")
end
