-- Players who stand near Wickerbottom share her bookcraft. The stock builder,
-- recipe list and crafting menu unlock her exclusive recipes (every spellbook
-- and the bookcase) for anyone tagged "bookbuilder". A nearby player borrows
-- that tag and returns it on walking away. Tech levels still come from the
-- player's own stations, as for Wickerbottom herself.
local Lending={}
Lending.GRANT=8   -- two turf tiles
Lending.KEEP=10   -- a little slack so the menu does not flicker at the edge

local function refresh(player)
    -- A hosted player's HUD runs on this sim; remote clients refresh on the netvar.
    player:PushEvent("refreshcrafting")
    local net=player._wickerBookcraftNet
    if net then net:set(player:HasTag("bookbuilder")) end
end

function Lending.Set(player,on)
    if on==(player._wickerBorrowedBookcraft==true) then return end
    if on then
        -- A real Wickerbottom already owns the tag; never lend or take it back.
        if player:HasTag("bookbuilder") then return end
        player._wickerBorrowedBookcraft=true
        player:AddTag("bookbuilder")
    else
        player._wickerBorrowedBookcraft=nil
        player:RemoveTag("bookbuilder")
    end
    refresh(player)
    print(string.format("[Wickerbot] BOOKCRAFT_%s %s",on and "LENT" or "RETURNED",tostring(player.userid or player.prefab)))
end

local function present(actor)
    return actor and actor:IsValid() and not actor:HasTag("playerghost")
        and actor.components.health and not actor.components.health:IsDead()
end

function Lending.Update(world)
    local survivor=world.components.wicker_survivor
    local actor=survivor and survivor.actor
    local here=present(actor)
    for _,player in ipairs(AllPlayers) do
        if player~=actor and player:IsValid() then
            local near=false
            if here and not player:HasTag("playerghost") then
                local r=player._wickerBorrowedBookcraft and Lending.KEEP or Lending.GRANT
                near=player:GetDistanceSqToInst(actor)<=r*r
            end
            Lending.Set(player,near)
        end
    end
end

-- Every player carries a netvar so remote crafting menus re-check the tag.
function Lending.Player(inst)
    inst._wickerBookcraftNet=net_bool(inst.GUID,"wicker.bookcraft","wickerbookcraftdirty")
    if not TheNet:IsDedicated() then
        inst:ListenForEvent("wickerbookcraftdirty",function()
            -- The tag and the netvar can land a frame apart.
            inst:PushEvent("refreshcrafting")
            inst:DoTaskInTime(.3,function() inst:PushEvent("refreshcrafting") end)
        end)
    end
end

function Lending.Install(world)
    if world.ismastersim then world:DoPeriodicTask(.5,Lending.Update) end
end

return Lending
