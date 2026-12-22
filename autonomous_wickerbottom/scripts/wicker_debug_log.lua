-- The bot's own debug log. Every "[Wickerbot]" line the mod prints is kept,
-- stamped with the game day and clock, in a rolling window of the most
-- recent lines. It is written with the world to
--   <cluster>/<shard>/save/wickerbot_debug.txt
-- on every world save and once a minute, so a session played on any device
-- can be sent back for debugging. Old lines roll off; the file never grows
-- past the window.
local Log={MAX_LINES=3000,FLUSH_SECONDS=60,MAX_LINE=400,FILE="wickerbot_debug.txt"}

local lines,pos,count={},1,0
local dirty=false
local installed=false
local version="?"
local enabled=true

local function stamp()
    local w=rawget(_G,"TheWorld")
    local s=w and w.state
    if not s then return "" end
    return string.format("D%d %s%02d ",(s.cycles or 0)+1,string.sub(s.phase or "?",1,1),math.floor((s.time or 0)*100))
end

function Log.Add(text)
    if not enabled then return end
    text=tostring(text)
    if #text>Log.MAX_LINE then text=text:sub(1,Log.MAX_LINE).."..." end
    lines[pos]=stamp()..text
    pos=pos%Log.MAX_LINES+1
    count=math.min(count+1,Log.MAX_LINES)
    dirty=true
end

function Log.Lines()
    local out={}
    local start=count<Log.MAX_LINES and 1 or pos
    for i=0,count-1 do out[#out+1]=lines[(start-1+i)%Log.MAX_LINES+1] end
    return out
end

local function inventory(actor)
    local inv=actor.components.inventory
    if not inv then return "-" end
    local n,parts={},{}
    local function add(item)
        local k=item.prefab
        n[k]=(n[k] or 0)+(item.components.stackable and item.components.stackable:StackSize() or 1)
    end
    for i=1,inv:GetNumSlots() do local v=inv:GetItemInSlot(i) if v then add(v) end end
    local bag=inv:GetOverflowContainer()
    if bag then for i=1,bag:GetNumSlots() do local v=bag:GetItemInSlot(i) if v then add(v) end end end
    for k,v in pairs(n) do parts[#parts+1]=k.."x"..v end
    table.sort(parts)
    local eq={}
    for slot,item in pairs(inv.equipslots or {}) do eq[#eq+1]=tostring(slot).."="..item.prefab end
    table.sort(eq)
    return "equip["..table.concat(eq,",").."] pack["..table.concat(parts," ").."]"
end

-- One line describing her state at the moment of saving.
function Log.Snapshot()
    local w=rawget(_G,"TheWorld")
    local survivor=w and w.components.wicker_survivor
    local actor=survivor and survivor.actor
    if not actor or not actor:IsValid() then return "SNAPSHOT no resident" end
    local c=actor.components
    local x,_,z=actor.Transform:GetWorldPosition()
    local st=survivor:GetStatus()
    local function pct(comp,fn) return comp and math.floor(comp[fn](comp)*100+.5) or -1 end
    local home=w.components.wicker_hearth and w.components.wicker_hearth:GetHome()
    local on=survivor.robotBrain and survivor.robotBrain.waitingOn -- kept by wicker_stuck
    local wait=on and on.task..": "..on.reason or nil
    return string.format("SNAPSHOT task=%s phase=%s action=%s waiting=%s hp=%d hunger=%d sanity=%d temp=%.0f pos=%.0f,%.0f home=%s season=%s %s",
        tostring(st.task),tostring(st.phase),tostring(st.action),tostring(wait),
        pct(c.health,"GetPercent"),pct(c.hunger,"GetPercent"),pct(c.sanity,"GetPercent"),
        c.temperature and c.temperature:GetCurrent() or 0,x,z,
        home and string.format("%.0f,%.0f",home.x,home.z) or "-",tostring(w.state.season),inventory(actor))
end

function Log.Text()
    local w=rawget(_G,"TheWorld")
    local shard=w and (w:HasTag("cave") and "Caves" or "Forest") or "?"
    local head={"Autonomous Wickerbottom "..version.." debug log ("..shard..")",
        "Lines: D<day> <phase><clock%> message. Newest last; the oldest roll off after "..Log.MAX_LINES.." lines.",
        stamp()..(select(2,pcall(Log.Snapshot)) or "SNAPSHOT failed"),""}
    return table.concat(head,"\n")..table.concat(Log.Lines(),"\n").."\n"
end

function Log.Flush()
    require("wicker_recorder").Flush()
    if not enabled or not dirty then return end
    local sim=rawget(_G,"TheSim")
    if not sim or not sim.SetPersistentString then return end
    dirty=false
    local ok,text=pcall(Log.Text)
    if ok then sim:SetPersistentString(Log.FILE,text,false) end
end

-- Install once per process: mirror "[Wickerbot]" prints into the window.
function Log.Install(world,modVersion,on)
    version=modVersion or version
    enabled=on~=false
    require("wicker_recorder").Install(world,version,enabled)
    if not enabled then return end
    if not installed then
        installed=true
        local raw=print
        local concat=table.concat
        _G.print=function(...)
            raw(...)
            local first=...
            if type(first)=="string" and first:sub(1,11)=="[Wickerbot]" then
                local n=select("#",...)
                if n==1 then Log.Add(first:sub(13))
                else
                    local parts={}
                    for i=1,n do parts[i]=tostring((select(i,...))) end
                    Log.Add(concat(parts,"\t"):sub(13))
                end
            end
        end
    end
    if world and world.DoPeriodicTask then
        world:DoPeriodicTask(Log.FLUSH_SECONDS,Log.Flush,Log.FLUSH_SECONDS)
    end
end

return Log
