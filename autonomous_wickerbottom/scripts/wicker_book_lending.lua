-- Players who stand near Wickerbottom share her bookcraft. The stock builder,
-- recipe list and crafting menu unlock her exclusive recipes (every spellbook
-- and the bookcase) for anyone tagged "bookbuilder". A nearby player borrows
-- that tag and returns it on walking away. A borrower knows every bookbuilder
-- recipe without a crafting station. A bookcase paid for near her stays
-- placeable after walking away, because the stock builder checks the recipe
-- again when the placement is clicked.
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

local function isBookRecipe(recipe)
    if type(recipe)=="string" then recipe=GetValidRecipe(recipe) end
    return recipe~=nil and recipe.builder_tag=="bookbuilder"
end

-- Book recipes this player paid for and has not placed yet.
local function bufferedBooks(player)
    local b=player.components.builder
    local names={}
    for name in pairs(b and b.buffered_builds or {}) do
        if isBookRecipe(name) then names[#names+1]=name end
    end
    return names
end

-- A borrower who cannot place a paid bookcase any more (a ghost) gets the
-- materials back on the ground instead of losing them in the build buffer.
local function refundBuffered(player)
    local names=bufferedBooks(player)
    if #names==0 then return end
    local b=player.components.builder
    local x,y,z=player.Transform:GetWorldPosition()
    for _,name in ipairs(names) do
        local recipe=GetValidRecipe(name)
        b:SetBuildBuffered(name,false)
        for _,ing in ipairs(recipe.ingredients) do
            local left=math.max(1,RoundBiasedUp(ing.amount*(b.ingredientmod or 1)))
            while left>0 do
                local item=SpawnPrefab(ing.type)
                if not item then break end
                local stack=item.components.stackable
                local n=stack and math.min(left,stack.maxsize) or 1
                if stack then stack:SetStackSize(n) end
                item.Transform:SetPosition(x,y,z)
                left=left-n
            end
        end
        print(string.format("[Wickerbot] BOOKCRAFT_REFUND %s %s",name,tostring(player.userid or player.prefab)))
    end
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
        -- While she is offline only a player still holding borrowed
        -- bookcraft needs a look (to hand it back).
        if player~=actor and player:IsValid() and (here or player._wickerBorrowedBookcraft) then
            local ghost=player:HasTag("playerghost")
            local near=false
            if here and not ghost then
                local r=player._wickerBorrowedBookcraft and Lending.KEEP or Lending.GRANT
                near=player:GetDistanceSqToInst(actor)<=r*r
            end
            if player._wickerBorrowedBookcraft and not near then
                -- Keep the tag until a paid bookcase is placed.
                if ghost then refundBuffered(player)
                elseif #bufferedBooks(player)>0 then near=true end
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

-- Borrowers know every bookbuilder recipe without a station. Real
-- Wickerbottoms keep the stock tech rules. The server builder answers for
-- the host and the server checks; the replica answers for a remote client's menu.
function Lending.PatchBuilders(Builder,Replica)
    if Builder and not Builder._wickerBookcraft then
        Builder._wickerBookcraft=true
        local knows=Builder.KnowsRecipe
        Builder.KnowsRecipe=function(self,recipe,...)
            if self.inst._wickerBorrowedBookcraft and self.inst:HasTag("bookbuilder") and isBookRecipe(recipe) then return true end
            return knows(self,recipe,...)
        end
    end
    if Replica and not Replica._wickerBookcraft then
        Replica._wickerBookcraft=true
        local knows=Replica.KnowsRecipe
        Replica.KnowsRecipe=function(self,recipe,...)
            local net=self.inst.components.builder==nil and self.inst._wickerBookcraftNet
            if net and net:value() and self.inst:HasTag("bookbuilder") and isBookRecipe(recipe) then return true end
            return knows(self,recipe,...)
        end
    end
end

function Lending.Install(world)
    if world.ismastersim then world:DoPeriodicTask(.5,Lending.Update) end
end

return Lending
