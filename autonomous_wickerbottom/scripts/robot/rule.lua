-- Declarative facts. Quantities are keyed by location and prefab, never by a
-- live entity. A possible outcome must be observed before it can become stock.
local Rule={version=1}
local certainty={certain=true,possible=true,unknown=true,conflict=true}
local locations={bag=true,store=true,ground=true,tool=true,facility=true,actor=true,
    site=true,flag=true,transit=true,pot=true,source=true}
local function number(v)
    return type(v)=="number" and v>=0 and v<math.huge
end
local function name(v) return type(v)=="string" and v~="" end
local function quantities(map)
    if type(map)~="table" then return false end
    for k,v in pairs(map) do
        local place=name(k) and k:match("^([a-z]+):.+$")
        if not locations[place] or not number(v) or v==0 then return false end
    end
    return true
end
function Rule.Validate(r)
    if type(r)~="table" or r.version~=Rule.version then return false,"version" end
    for _,k in ipairs({"id","entity","action","spatial","event","invalidate","verify","source","revision"}) do
        if not name(r[k]) then return false,k end
    end
    for _,k in ipairs({"requires","consume","reuse","produce"}) do
        if not quantities(r[k]) then return false,k end
    end
    if not number(r.seconds) then return false,"seconds" end
    if not certainty[r.certainty] then return false,"certainty" end
    if r.probability~=nil and (not number(r.probability) or r.probability>1) then return false,"probability" end
    if r.certainty=="certain" and r.probability~=1 then return false,"probability" end
    for k in pairs(r.consume) do if r.reuse[k] then return false,"consumed facility" end end
    for _,k in ipairs({"slots","release","busy"}) do
        if r[k]~=nil and not number(r[k]) then return false,k end
    end
    return true
end

-- Defaults for measured native operations. These are data, never callbacks.
function Rule.New(id,entity,action,fields)
    local r=fields or {}
    r.version,r.id,r.entity,r.action=Rule.version,id,entity,action
    r.requires,r.consume,r.reuse,r.produce=r.requires or {},r.consume or {},r.reuse or {},r.produce or {}
    r.spatial=r.spatial or "interaction range"
    r.event=r.event or action
    r.invalidate=r.invalidate or "subject, stock or action changed"
    r.verify=r.verify or "native effect and observed delta"
    r.source=r.source or "server components"
    r.revision=r.revision or "0.4.0"
    r.certainty=r.certainty or "certain"
    if r.certainty=="certain" and r.probability==nil then r.probability=1 end
    local ok,why=Rule.Validate(r)
    if not ok then error(id.." invalid field "..why) end
    return r
end

function Rule.Egg(meat)
    return Rule.New("feed/"..meat,"birdcage","GIVE",{
        requires={["flag:ordinary_bird"]=1,["flag:accepts_meat"]=1},
        consume={["bag:"..meat]=1},reuse={["facility:birdcage"]=1},
        produce={["ground:bird_egg"]=1},seconds=3,spatial="by occupied cage",
        event="trade then loot",invalidate="occupant, food, trader or cage changed",
        verify="one meat spent and new egg at cage, PICKUP verified separately",
        source="side_play_w_bird + birdcage"})
end

function Rule.Examples()
    return {
        Rule.Egg("monstermeat"),
        Rule.New("thermal/sample","dragonflyfurnace","OBSERVE",{
            requires={["site:walkable"]=1},reuse={["facility:dragonflyfurnace"]=1},
            produce={["flag:temperature_sample"]=1},seconds=1,certainty="possible",
            spatial="same walkable cell, distance to heat source recorded",
            event="temperaturedelta",invalidate="weather, heat source or equipment changed",
            verify="sample actual temperature and moisture on the actor",
            source="side_item_w_dragonflyfurnace + temperature"}),
        Rule.New("atrium/set","atrium_gate","INDEX",{
            requires={["flag:gate_active"]=1,["site:atrium_ritual_organ_bat"]=1,
                ["site:atrium_ritual_organ_worm"]=1,["site:atrium_ritual_organ_rocky"]=1},
            reuse={["facility:atrium_gate"]=1},produce={["flag:offering_set_present"]=1},
            seconds=0,certainty="unknown",spatial="three distinct offerings at same gate",
            event="offering observation",invalidate="gate closed or any offering moved",
            verify="recheck all three identities and gate, never infer a victory",
            source="shadow_S093"}),
    }
end
return Rule
