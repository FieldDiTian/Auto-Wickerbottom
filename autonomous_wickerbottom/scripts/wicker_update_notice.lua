-- While a server runs an older copy than the Workshop, the engine keeps calling
-- Networking_ModOutOfDateAnnouncement, which pops a banner on every player's
-- screen. Mute that banner for this mod only. Other mods keep their warnings,
-- and the log still records ours once per session so a host can restart.
local Notice={}

function Notice.Install(global,name)
    -- The game's strict mode rejects reads of undeclared globals.
    local stock=rawget(global,"Networking_ModOutOfDateAnnouncement")
    if type(stock)~="function" or rawget(global,"_wickerUpdateNotice") then return end
    rawset(global,"_wickerUpdateNotice",true)
    local logged=false
    rawset(global,"Networking_ModOutOfDateAnnouncement",function(mod,...)
        if mod==name then
            if not logged then
                logged=true
                print("[Wickerbot] MOD_OUT_OF_DATE "..tostring(mod).." · restart the server to load the Workshop version")
            end
            return
        end
        return stock(mod,...)
    end)
end

return Notice
