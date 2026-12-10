-- The robot kernel: one place where the layers meet.
--
--   Guide (book, ring, paper)  ── RPC ──►  Command layer   wicker_player_orders (queue)
--                                               │
--   Perception  ── vitals, danger, home ──►  Planner         wicker_decision (utility rank)
--        ▲                                      │            + robot/governor (when to plan)
--        │          Homeostasis ◄── vitals ─────┤            + robot/homeostasis (drives, envelope)
--        │               │                      ▼
--        └──── outcomes ─┴──────────────►  Executive       wicker_brain (native BufferedActions)
--                                               │
--                                          Learning         robot/learning (+ wicker_experience)
--
-- Brain:Tick calls Kernel.Sense once per second. Everything here is cheap; the
-- expensive home observation stays in the planner and is gated by the governor.
local Vitals=require("robot/vitals")
local Homeostasis=require("robot/homeostasis")
local Governor=require("robot/governor")
local Learning=require("robot/learning")
local Kernel={}

function Kernel.Attach(brain)
    local actor=brain.actor
    brain.vitalState={}
    brain.governor=Governor.new(actor)
    Learning.Attach(actor)
    if TheWorld.ListenForEvent and not TheWorld._wickerTerrainWatch then
        TheWorld._wickerTerrainWatch=true
        local Perception=require("robot/perception")
        TheWorld:ListenForEvent("onterraform",Perception.TerrainChanged)
        TheWorld:ListenForEvent("onsinkholesstarted",Perception.TerrainChanged)
    end
    local survivor=TheWorld.components.wicker_survivor
    if survivor then survivor.robotBrain=brain end
end

-- Proprioception and the lower controller. `ctx` carries perception results
-- the brain already computed this tick (danger, threat, home distance).
function Kernel.Sense(brain,ctx)
    brain.vitalState=brain.vitalState or {}
    local v=Vitals.Read(brain.actor,brain.vitalState)
    local drives=Homeostasis.Evaluate(v,ctx)
    brain.vitals,brain.drives=v,drives
    return v,drives
end

-- One line for the Guide's status page and the activity label.
function Kernel.Describe(brain)
    if not brain or not brain.vitals then return "" end
    local text=Vitals.Describe(brain.vitals)
    local drive=Homeostasis.Describe(brain.drives)
    if drive~="" and drive~="stable" then text=text.." · "..drive end
    return text
end

function Kernel.Status()
    local survivor=TheWorld.components.wicker_survivor
    local brain=survivor and survivor.robotBrain
    if not brain or not survivor.actor or brain.actor~=survivor.actor or not brain.actor:IsValid() then return nil end
    return Kernel.Describe(brain)
end

return Kernel
