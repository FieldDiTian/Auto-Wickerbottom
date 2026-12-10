-- lua playtest/unit/ghost_state.lua from the project root. No game process required.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local Ghost=require("wicker_ghost")
local Survival=require("wicker_survival")
ACTIONS={HAUNT={id="HAUNT"}, REMOTERESURRECT={id="REMOTERESURRECT"}, WALKTO={id="WALKTO"}}
TUNING={HAUNT_INSTANT_REZ=50,PORTAL_HEALTH_PENALTY=.25,TOTAL_DAY_TIME=480}
local now=0
GetTime=function() return now end
local function eq(actual,expected) assert(actual==expected,tostring(actual).." ~= "..tostring(expected)) end
local entities={}
local openLand=false
function Vector3(x,y,z)
    return {x=x,y=y,z=z,Get=function(p)return p.x,p.y,p.z end,
        DistSq=function(p,q)return (p.x-q.x)^2+(p.z-q.z)^2 end}
end
TheWorld={components={wicker_survivor={}},state={cycles=0,time=0},
    Map={IsAboveGroundAtPoint=function()return openLand end,IsPassableAtPoint=function()return openLand end,
        IsPointNearHole=function()return false end},Pathfinder={IsClear=function()return openLand end}}
TheSim={FindEntities=function(_,x,y,z,r)
    local result={}
    for _,v in ipairs(entities) do
        if not v.removed and (x-v.x)^2+(z-v.z)^2<=r^2 and (v.tags.resurrector or v.tags.multiplayer_portal) then
            result[#result+1]=v
        end
    end
    return result
end}
function BufferedAction(_,target,action)
    return {target=target,action=action,AddFailAction=function(self,fn)self.failure=fn end,
        AddSuccessAction=function(self,fn)self.success=fn end}
end
local function source(name,x)
    local v={prefab=name,x=x,z=0,GUID=#entities+1,tags={resurrector=true},components={}}
    function v:IsValid() return not self.removed end
    function v:IsInLimbo() return self.limbo end
    function v:HasTag(tag) return self.tags[tag] end
    function v:HasOneOfTags(...) for _,t in ipairs({...}) do if self:HasTag(t) then return true end end end
    v.Transform={GetWorldPosition=function()return v.x,0,v.z end}
    v.components.hauntable={hauntvalue=TUNING.HAUNT_INSTANT_REZ}
    v.AnimState={IsCurrentAnimation=function(_,anim)return anim==(v.anim or "idle_activate") end}
    entities[#entities+1]=v
    return v
end
local actor={x=0,tags={},events={},components={}}
function actor:HasTag(t) return self.tags[t] end
function actor:ListenForEvent(name,fn) self.events[name]=fn end
function actor:event(name,data) self.events[name](self,data) end
function actor:CanUseTouchStone(v) return not v.used end
function actor:GetDistanceSqToInst(v) return (self.x-v.x)^2+v.z^2 end
function actor:GetPosition()return Vector3(self.x,0,0) end
actor.Transform={GetWorldPosition=function()return actor.x,0,0 end}
actor.components.health={IsDead=function()return actor.dead end}
actor.components.locomotor={pathcaps={}}
actor.components.playercontroller={IsEnabled=function()return not actor.disabled end,IsBusy=function()return actor.busy end}
actor.components.attuner={GetAttunedTarget=function(_,t)return actor[t] end}
actor.components.playeractionpicker={GetSceneActions=function(_,v)return {BufferedAction(actor,v,ACTIONS.HAUNT)} end}
actor.sg={HasStateTag=function(_,tag)return tag=="busy" and actor.busy end}
local submitted,onTimeout=nil,nil
local h={actor=actor,available=function()return true end,
    findAction=function(a)return a[1] end,submit=function(a,t) submitted,onTimeout=a,t end}
local function haunt()
    submitted=nil
    TheWorld.state.time=now/TUNING.TOTAL_DAY_TIME
    local acted,reason,delay,signal=Ghost.Work(h)
    return acted,reason,delay,signal
end
local home=Vector3(180,0,0)
h.currentHome=function()return home end
h.homeward=function(_,base,submit)
    local action=BufferedAction(actor,nil,ACTIONS.WALKTO)
    action.point=base
    submit(action)
    return true
end
local far=source("resurrectionstone",9)
local used=source("resurrectionstone",229);used.used=true
local cooling=source("resurrectionstone",228);cooling.anim="idle_off"
source("amulet",230)
source("multiplayer_portal",231)
actor.x=230;actor.dead=true
eq(Survival.Danger(actor),"ghost")
local a,why,delay,signal=haunt()
eq(a,false);eq(signal,"ghost_recovery");eq(submitted,nil)
actor.tags.playerghost=true;actor.dead=false;actor:event("ms_becameghost")
eq(Ghost.Status(actor),"seeking")
-- A previous save can contain an arbitrarily long scouting trail and a distant stone.
TheWorld.components.wicker_survivor.ghostSearch={trail={{i=8,j=35}}}
TheWorld.components.wicker_survivor.rezSites={far={prefab=far.prefab,x=far.x,z=far.z}}
eq(haunt(),true);eq(submitted.wickerStep,"RETURN_HOME_FOR_RESCUE");eq(submitted.point,home)
local walk=submitted
assert(walk.validfn());home=Vector3(183,0,0);assert(not walk.validfn())
actor.x=183
for i=1,6 do
    now=now+10
    a,why,delay,signal=haunt()
    eq(a,false);eq(signal,"ghost_recovery");eq(submitted,nil);assert(why:find("at home",1,true))
end
local near=source("resurrectionstone",actor.x+40)
eq(haunt(),true);eq(submitted.target,near)
near.used=true;assert(not submitted.validfn());near.used=false
onTimeout();eq(haunt(),false) -- inaccessible stone cannot lead her repeatedly away
local other=source("resurrectionstone",actor.x+5)
eq(haunt(),true);eq(submitted.target,other)
local action=submitted
actor:event("respawnfromghost",{source=other});actor.tags.reviving=true;actor.disabled=true
action.success();eq(action.wickerEffect,true)
eq(Ghost.Status(actor),"reviving");eq(haunt(),false)
other.removed=true;now=now+9;eq(Ghost.Status(actor),"reviving")
actor.disabled=false;eq(Ghost.Status(actor),"seeking");eq(haunt(),false)
local before=Ghost.Signal(actor)
actor:event("respawnfromghost",{source=actor});actor.disabled=true
assert(Ghost.Signal(actor)~=before)
actor.tags.playerghost=nil;actor.tags.reviving=nil;actor.busy=true
actor:event("ms_respawnedfromghost")
eq(Ghost.Status(actor),"reviving");eq(haunt(),false)
actor.busy=false;actor.disabled=false
eq(haunt(),"completed");eq(Ghost.Status(actor),nil)
print("PASS ghost ignores stale scouting, returns to base, holds position, uses nearby eligible stone and accepts teammate revival")
