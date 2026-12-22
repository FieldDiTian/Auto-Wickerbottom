-- A gate reset and a real kill both emit entity_death. Only the latter
-- provides the world fact consumed by shadow_S038.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local atlas={}
package.loaded["robot/atlas"]={Local=function() return atlas end}
local death
TheWorld={Map={},state={cycles=5},HasTag=function() return false end,
    ListenForEvent=function(_,name,fn) if name=="entity_death" then death=fn end end}
local Facts=require("wicker_mission_facts")
Facts.Attach({})
assert(death,"first observation may be dangerous")
Facts.Store()
local v={prefab="stalker_atrium",HasTag=function() return true end,atriumdecay=true}
death(nil,{inst=v})
assert(not atlas.facts.killed.stalker_atrium)
v.atriumdecay=nil
v.IsAtriumDecay=function() return true end
death(nil,{inst=v})
assert(not atlas.facts.killed.stalker_atrium)
v.IsAtriumDecay=function() return false end
death(nil,{inst=v})
assert(atlas.facts.killed.stalker_atrium==5)

local first=death
Facts.Observe({}, {}, {x=0,z=0})
assert(death==first,"a later safe survey must not subscribe twice")
