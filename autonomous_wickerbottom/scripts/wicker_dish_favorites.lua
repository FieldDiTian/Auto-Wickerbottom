-- Client-local preferences. Keep one ordered write stream per player even
-- when several stars are clicked before the first disk write finishes.
local Favorites={}
local profiles={}

local function save(profile)
    if profile.saving or not profile.dirty then return end
    local names={}
    for id in pairs(profile.ids) do names[#names+1]=id end
    table.sort(names)
    profile.dirty,profile.saving=false,true
    TheSim:SetPersistentString(profile.key,table.concat(names,","),false,function(ok)
        profile.saving=false
        if ok==false then
            profile.dirty=true
            ChatHistory:OnSystemMessage(LOC.GetLocaleCode():sub(1,2)=="zh"
                and "料理收藏未能写入本机存档。" or "Could not save dish favorites to this device.")
        else
            save(profile)
        end
    end)
end

function Favorites.Open(player, ready)
    local user=player.userid
    if not user or user=="" then user=TheNet:GetUserID() end
    local key="wicker_dish_favorites_"..((user and user~="" and user or "offline"):gsub("[^%w_%-]","_"))
    local profile=profiles[key]
    local function deliver(p)
        local initial={}
        for id in pairs(p.ids) do initial[id]=true end
        ready(initial,function(id,enabled)
            p.ids[id]=enabled or nil
            p.dirty=true
            save(p)
        end)
    end
    if profile then
        if profile.waiting then table.insert(profile.waiting,deliver) else deliver(profile) end
        return
    end
    profile={key=key,ids={},waiting={deliver}}
    profiles[key]=profile
    TheSim:GetPersistentString(key,function(ok,data)
        if ok and type(data)=="string" then
            for id in data:gmatch("[^,]+") do profile.ids[id]=true end
        end
        local waiting=profile.waiting
        profile.waiting=nil
        for _,callback in ipairs(waiting) do callback(profile) end
    end)
end

return Favorites
