-- One corpse, two gestalts: the second one's possession adds the flash
-- (prefabs/corpses.lua StartLunarRiftMutation) a second time. The first of the
-- pair to finish clears inst._flash, the other compares it with a number, and
-- the server goes down. It did beside a slain Deerclops (SV1, round 24). While
-- the corpse still flashes from the first, a second possession is dropped.
local Guard={}

Guard.CORPSES={"deerclops","bearger","warg","bird","buzzard","hound","penguin","spider","koalefant_summer","koalefant_winter"}

function Guard.Install(inst)
    local start=inst.StartLunarRiftMutation
    if not start then return end
    inst.StartLunarRiftMutation=function(corpse,...)
        if corpse._flash~=nil then
            print("[Wickerbot] CORPSE_FLASH second gestalt ignored",tostring(corpse))
            return
        end
        return start(corpse,...)
    end
end

return Guard
