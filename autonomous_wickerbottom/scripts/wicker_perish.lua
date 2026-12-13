local Rations={}
-- Use the holder and the weather the food will encounter after withdrawal.
-- A refrigerated chest never extends the life of rations already on the road.
function Rations.PerishRate(actor,item,owner)
    local p=item and item.components.perishable
    local holder=owner or actor
    local mult=1
    local preserver=holder.components.preserver
    if preserver and item then mult=preserver:GetPerishRateMultiplier(item) or 1
    elseif holder:HasTag("fridge") then
        mult=item and item:HasTag("frozen") and not holder:HasAnyTag("nocool","lowcool")
            and TUNING.PERISH_COLD_FROZEN_MULT or TUNING.PERISH_FRIDGE_MULT
    elseif holder:HasTag("foodpreserver") then mult=TUNING.PERISH_FOOD_PRESERVER_MULT
    elseif item and holder:HasTag("cage") and item:HasTag("small_livestock") then mult=TUNING.PERISH_CAGE_MULT end
    if holder:HasTag("spoiler") then mult=mult*TUNING.PERISH_GROUND_MULT end
    if p and not p.ignorewentness and item:GetIsWet() then mult=mult*TUNING.PERISH_WET_MULT end
    local pos=holder:GetPosition()
    local temp=not holder:HasTag("pocketdimension_container") and GetTemperatureAtXZ and GetTemperatureAtXZ(pos.x,pos.z)
        or TheWorld.state.temperature
    if temp and temp<0 then
        if item and item:HasTag("frozen") and not (p and p.frozenfiremult) then mult=TUNING.PERISH_COLD_FROZEN_MULT
        else mult=mult*TUNING.PERISH_WINTER_MULT end
    end
    if p and p.frozenfiremult then mult=mult*TUNING.PERISH_FROZEN_FIRE_MULT end
    if temp and temp>TUNING.OVERHEAT_TEMP then mult=mult*TUNING.PERISH_SUMMER_MULT end
    return mult*(p and p:GetLocalMultiplier() or 1)*TUNING.PERISH_GLOBAL_MULT
end

return Rations
