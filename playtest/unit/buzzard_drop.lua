-- lua playtest/unit/buzzard_drop.lua [unpacked DST scripts directory]
-- Runs the installed migrationmanager, mutatedbuzzardmanager and
-- mutatedbuzzardcircler against a one-node fake map. With no client near
-- Wickerbottom the engine puts a new circling shadow to sleep inside
-- circler:Start()'s SetPosition; OnEntitySleep removes it and vanilla
-- TryDropBuzzard indexes a nil ent.shadow. The guard must fall back to
-- vanilla's own ent:Remove() path and leave every other outcome alone.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local native=assert(arg[1] or os.getenv("DST_SCRIPTS"),"supply the installed DST scripts directory")
dofile(native.."/class.lua");package.loaded.class=true
dofile(native.."/vector3.lua")
dofile(native.."/util/sourcemodifierlist.lua")

PI,TWOPI=math.pi,2*math.pi
AllPlayers={}
MIGRATION_TYPES={MUTATED_BUZZARD_GESTALT="mutatedbuzzard_gestalt"}
TUNING={RIFT_BIRD_MIGRATE_TIME_MOONPHASE_FACTOR={full=1},RIFT_BIRD_MIGRATE_TIME_NON_NIGHT_FACTOR=1,
    MUTATEDBUZZARD_MIGRATE_TIME_BASE=100,MUTATEDBUZZARD_MIGRATE_TIME_VAR=0,MUTATEDBUZZARD_CORPSE_RANGE=20,
    TOTAL_DAY_TIME=480}
package.loaded["prefabs/rift_portal_defs"]={RIFTPORTAL_CONST={AFFINITY={LUNAR="lunar"}}}
function shuffleArray(t) return t end
function table.contains(t,v) for _,x in pairs(t) do if x==v then return true end end return false end
function table.removearrayvalue(t,v) for i,x in ipairs(t) do if x==v then return table.remove(t,i) end end end
function ConvertTopologyIdToData(id)
    if id==nil then return {} end
    local task=id:match("^([^:]+)")
    return {task_id=task}
end
function GetTime() return 0 end
EntityScript={is_instance=function() return false end}

local unwatched=false -- no client near her: new entities sleep on placement
-- Minimal entities: positions, tags, validity and the event bus vanilla uses.
local function entity(x,tags)
    local e={pos={x=x or 0,z=0},tags=tags or {},valid=true,listeners={},components={}}
    e.Transform={
        GetWorldPosition=function() return e.pos.x,0,e.pos.z end,
        SetPosition=function(_,px,_,pz)
            e.pos.x,e.pos.z=px,pz
            if unwatched and not e.asleep then
                e.asleep=true
                for _,c in pairs(e.components) do if c.OnEntitySleep then c:OnEntitySleep() end end
            end
        end,
        SetRotation=function() end,
    }
    function e:IsValid() return self.valid end
    function e:IsAsleep() return self.asleep==true end
    function e:HasTag(t) return self.tags[t]==true end
    function e:GetPosition() return Vector3(self.pos.x,0,self.pos.z) end
    function e:GetAngleToPoint() return 0 end
    function e:StartUpdatingComponent() end
    function e:StopUpdatingComponent() end
    function e:RemoveFromScene() self.inscene=false end
    function e:ReturnToScene() self.inscene=true end
    function e:ListenForEvent(ev,fn,src)
        src=src or self
        src.listeners[ev]=src.listeners[ev] or {}
        table.insert(src.listeners[ev],{fn=fn,owner=self})
    end
    function e:RemoveEventCallback(ev,fn,src)
        src=src or self
        for i,l in ipairs(src.listeners[ev] or {}) do
            if l.fn==fn then table.remove(src.listeners[ev],i) return end
        end
    end
    function e:PushEvent(ev,data)
        local list={}
        for _,l in ipairs(self.listeners[ev] or {}) do list[#list+1]=l end
        for _,l in ipairs(list) do l.fn(self,data) end
    end
    function e:Remove()
        if not self.valid then return end
        self:PushEvent("onremove")
        self.valid=false
    end
    return e
end

-- Land west of x=100 is the "Forest" node; east of it is ocean with no node.
TheWorld=entity(0)
TheWorld.ismastersim=true
TheWorld.state={isnight=false,moonphase="full"}
TheWorld.topology={ids={"Forest:0:Clearing"},nodes={{neighbours={}}}}
TheWorld.Map={FindNodeAtPoint=function(_,x)
    if x<100 then return TheWorld.topology.nodes[1],1 end
    return nil,0
end}

local Circler=dofile(native.."/components/mutatedbuzzardcircler.lua")
local spawned={}
function SpawnPrefab(name)
    local e=entity(0)
    spawned[#spawned+1]={name=name,inst=e}
    if name=="circlingbuzzard_lunar" then
        e.KillShadow=function(inst) inst._killed=true inst:Remove() end
        e.components.mutatedbuzzardcircler=Circler(e)
    elseif name=="buzzardcorpse" then
        e.sg={GoToState=function() end}
        e.StartFadeTimer=function() end
        e.AnimState={SetBuild=function() end}
    end
    return e
end

local function build(guarded)
    for k in pairs(TheWorld.listeners) do TheWorld.listeners[k]=nil end
    TheWorld.components={}
    local Migration=dofile(native.."/components/migrationmanager.lua")
    local migration=Migration(TheWorld)
    TheWorld.components.migrationmanager=migration
    if guarded then
        package.loaded.wicker_buzzard_guard=nil
        require("wicker_buzzard_guard").Install(migration)
    end
    local Buzzards=dofile(native.."/components/mutatedbuzzardmanager.lua")
    local buzzards=Buzzards(TheWorld)
    TheWorld.components.mutatedbuzzardmanager=buzzards
    return migration,buzzards
end

local resident={wicker_autonomous_survivor=true}

-- She stands in Forest with one gestalt population there and drops are on.
local function scenario(guarded,opts)
    opts=opts or {}
    local migration,buzzards=build(guarded)
    local actor=entity(0,resident)
    TheWorld:PushEvent("ms_playerjoined",actor)
    migration:OnUpdate(1)
    assert(migration:GetPlayerMigrationData()[actor].migration_node=="Forest")
    local gestalt=entity(0)
    gestalt.AnimState={GetBuild=function() return "buzzard_lunar_build" end}
    migration:EnterMigrationInNode(MIGRATION_TYPES.MUTATED_BUZZARD_GESTALT,gestalt,"Forest")
    assert(gestalt.migrationmanager_groupuid)
    if opts.offnode then actor.pos.x=150 end
    unwatched=opts.unwatched or false
    spawned={}
    buzzards:SetDropBuzzardsSource("test",true)
    local ok,err=pcall(buzzards.OnUpdate,buzzards,3)
    unwatched=false
    local corpse=false
    for _,v in ipairs(spawned) do if v.name=="buzzardcorpse" then corpse=true end end
    return ok,err,gestalt,corpse
end

local crash="attempt to index field 'shadow'"

-- 1. No client near her: the installed scripts reproduce the reported crash.
local ok,err,gestalt,corpse=scenario(false,{unwatched=true})
assert(not ok and tostring(err):find(crash,1,true),"expected vanilla nil-shadow crash, got "..tostring(err))

-- 2. With the guard vanilla's own fallback removes the buzzard instead.
ok,err,gestalt,corpse=scenario(true,{unwatched=true})
assert(ok,err)
assert(not gestalt:IsValid() and not corpse,"buzzard should be removed without a drop")

-- 3. A stale cached node (she just stepped off the topology) ends the same way.
ok,err=scenario(false,{offnode=true})
assert(not ok and tostring(err):find(crash,1,true))
ok,err,gestalt,corpse=scenario(true,{offnode=true})
assert(ok,err)
assert(not gestalt:IsValid() and not corpse)

-- 4. With a client nearby the drop is untouched: it circles her and lands a corpse.
ok,err,gestalt,corpse=scenario(true,{})
assert(ok,err)
assert(corpse and not gestalt:IsValid(),"buzzard should drop as a corpse near her")

-- 5. Other errors in the drop still surface.
do
    local m=build(true)
    local g=entity(0)
    m:EnterMigrationInNode(MIGRATION_TYPES.MUTATED_BUZZARD_GESTALT,g,"Forest")
    local ok2,err2=pcall(m.ForEachEntityInMigration,m,MIGRATION_TYPES.MUTATED_BUZZARD_GESTALT,function() error("unrelated") end)
    assert(not ok2 and tostring(err2):find("unrelated") and g:IsValid())
end

print("buzzard_drop ok")
