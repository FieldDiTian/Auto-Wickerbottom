-- The ordinary Codex Umbra spell uses SGshadowwaxwell.spawn. Wickerbottom can
-- play that animation on the shared Wilson bank and retain her player graph.
local Shadow = {}
local ARRIVAL = "wicker_shadow_arrival"

local function splash(actor, size)
    local x,y,z = actor.Transform:GetWorldPosition()
    if TheWorld.Map:IsOceanAtPoint(x,0,z) then
        SpawnPrefab("ocean_splash_"..(size or "med")..math.random(2)).Transform:SetPosition(x,0,z)
    end
end

function Shadow.Register(env)
    env.AddStategraphState("wilson",State{
        name=ARRIVAL,
        tags={"busy","nopredict"},
        onenter=function(actor)
            actor.Physics:Stop()
            actor.AnimState:AddOverrideBuild("waxwell_minion_spawn")
            actor.AnimState:OverrideSymbol("fx_wipe","wilson_fx","fx_wipe")
            actor.AnimState:PlayAnimation("minion_spawn")
            actor.AnimState:SetMultColour(0,0,0,.5)
            local speed=.8+math.random()*.2
            actor.AnimState:SetDeltaTimeMultiplier(speed)
            actor.SoundEmitter:PlaySound("maxwell_rework/shadow_worker/spawn")
            splash(actor)
            local tasks={
                actor:DoTaskInTime(20*FRAMES/speed,splash),
                actor:DoTaskInTime(44*FRAMES/speed,splash,"small"),
                -- SpawnAtLocation shows the stock player and starts a colour
                -- tween after six static frames. Finish that specific tween
                -- and its controller callback before applying the shadow tint.
                actor:DoStaticTaskInTime(7*FRAMES,function(inst)
                    local tween=inst.components.colourtweener
                    if tween:IsTweening() then tween:EndTween() end
                    inst.AnimState:SetMultColour(0,0,0,.5)
                end),
            }
            actor.sg.statemem.tasks=tasks
            actor.sg:SetTimeout(70*FRAMES/speed)
        end,
        ontimeout=function(actor)
            actor.AnimState:SetDeltaTimeMultiplier(1)
        end,
        events={EventHandler("animover",function(actor)
            if actor.AnimState:AnimDone() then actor.sg:GoToState("idle") end
        end)},
        onexit=function(actor)
            for _,task in ipairs(actor.sg.statemem.tasks) do task:Cancel() end
            actor.AnimState:SetDeltaTimeMultiplier(1)
            actor.AnimState:ClearOverrideBuild("waxwell_minion_spawn")
            actor.AnimState:ClearOverrideSymbol("fx_wipe")
            actor.AnimState:SetMultColour(1,1,1,1)
        end,
    })
end

function Shadow.Appear(actor)
    -- SpawnAtLocation already attached its own portal puff to this new actor.
    local x,y,z=actor.Transform:GetWorldPosition()
    for _,fx in ipairs(TheSim:FindEntities(x,y,z,2,{"FX"})) do
        if fx.prefab=="spawn_fx_medium_static" and fx.entity:GetParent()==actor then fx:Remove() end
    end
    actor:Show()
    actor.sg:GoToState(ARRIVAL)
end

function Shadow.Depart(actor)
    local x,y,z=actor.Transform:GetWorldPosition()
    local air=SpawnPrefab("shadow_despawn")
    local ground=SpawnPrefab("shadow_glob_fx")
    ground.AnimState:SetScale(math.random()<.5 and -1.3 or 1.3,1.3,1.3)
    local platform=actor:GetCurrentPlatform()
    if platform then
        air.entity:SetParent(platform.entity)
        ground.entity:SetParent(platform.entity)
        air:ListenForEvent("onremove",function()
            air.Transform:SetPosition(air.Transform:GetWorldPosition())
            air.entity:SetParent(nil)
        end,platform)
        x,y,z=platform.entity:WorldToLocalSpace(x,y,z)
    end
    air.Transform:SetPosition(x,y,z)
    ground.Transform:SetPosition(x,y,z)
    splash(actor)
end

function Shadow.WatchDeath(actor)
    local dying=false
    local function finish()
        if dying then
            dying=false
            Shadow.Depart(actor)
        end
    end
    actor:ListenForEvent("death",function() dying=true end)
    -- SGwilson emits these when the mortal animation has actually settled,
    -- including mounted deaths that first play a dismount animation.
    actor:ListenForEvent("makeplayerghost",finish)
    actor:ListenForEvent("playerdied",finish)
    actor:ListenForEvent("ms_becameghost",finish)
    actor:ListenForEvent("newstate",function(_,data)
        if data.statename=="corpse" then finish() end
    end)
    actor:ListenForEvent("ms_respawnedfromghost",function() dying=false end)
end

return Shadow
