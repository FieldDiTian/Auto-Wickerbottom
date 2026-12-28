-- Loaded only by the isolated trial harness. Use the existing settlement
-- record without creating one or changing the bot's choice of site.
assert(TheNet:IsDedicatedOfflineCluster() and #GetPlayerClientTable()==0)
local range=require("wicker_home_range")
local imported=rawget(_G,"WICKER_EXISTING_HOME")
if imported then assert(WICKER_SV_TEMPLATE==false,"imported homes must not be supplemented") end
local radius=TUNING.FIRE_DETECTOR_RANGE
local facilities={firepit=true,coldfirepit=true,cookpot=true,icebox=true,
    treasurechest=true, researchlab=true,researchlab2=true,researchlab3=true,
    researchlab4=true,bookstation=true,meatrack=true,saltbox=true,birdcage=true,
    beebox=true,firesuppressor=true}
local fixed={dragonflyfurnace=true,mushroom_light=true,mushroom_light2=true}
local placements, watched, events={}, {}, {}
-- Any building at home smashed, or any building or crop on fire, fails the
-- trial (user, 2026-12-26). What she takes down herself does not count, nor
-- does a fire in a pit.
local harm, guarded={}, {}
local function guard(v)
    if guarded[v.GUID] then return end
    guarded[v.GUID]=true
    local hit
    local function note(cause,by)
        local p=v:GetPosition()
        local row={sim=GetTime(),guid=v.GUID,name=v.prefab,cause=cause,x=p.x,z=p.z,by=by and by.prefab}
        harm[#harm+1]=row
        print("[Training] HOME_HARM "..json.encode(row))
    end
    v:ListenForEvent("worked",function(_,data)
        local by=data and data.worker
        if by and by:HasTag("player") or not v:HasTag("structure") then return end
        if data and data.workleft and data.workleft<=0 then note("smashed",by)
        elseif not hit then hit=true;note("hit",by) end
    end)
    if not v:HasTag("campfire") then
        v:ListenForEvent("onignite",function(_,data) note("fire",data and (data.doer or data.source)) end)
    end
end
local function monitor(v)
    if watched[v.GUID] then return end
    watched[v.GUID]=true
    local lost=false
    local function loss(cause,source)
        if lost then return end
        lost=true
        local row={sim=GetTime(),guid=v.GUID,name=v.prefab,cause=cause,source=source and source.prefab}
        events[#events+1]=row
        print("[Training] HOME_LOSS "..json.encode(row))
    end
    v:ListenForEvent("onburnt",function() loss("burnt") end)
    v:ListenForEvent("worked",function(_,data)
        if data and data.workleft and data.workleft<=0 then loss("worked",data.worker) end
    end)
    v:ListenForEvent("onremove",function() loss("removed") end)
end

-- Who lit it. A winter fire took 33 tufts and 17 bushes on spring's day 234
-- and nothing on record said where it began. The first of each outbreak keeps
-- the call that lit it.
local Burnable=require("components/burnable")
local last={}
-- The engine's own traceback also prints itself, in the words the runner
-- takes for a crash: two worlds of round 23 were stopped by a lit lureplant.
local function callers()
    local out={}
    for level=4,16 do
        local i=debug.getinfo(level,"Sl")
        if not i then break end
        out[#out+1]=string.format("%s:%d",(i.short_src or "?"):gsub("%[string \"",""):gsub("\"%]",""),i.currentline or 0)
    end
    return table.concat(out," < "):sub(1,700)
end
local function record(kind,v,source,doer)
    local home=TheWorld and TheWorld.components.wicker_hearth and TheWorld.components.wicker_hearth:GetHome()
    if not home or not v:IsValid() or v:HasTag("campfire") or v:HasTag("INLIMBO")
        or not v.Transform or v:GetPosition():DistSq(home)>=90*90 then return end
    local p,now=v:GetPosition(),GetTime()
    local by
    if now-(last[kind] or -math.huge)>30 then by=callers() end
    -- Smoke has no source of its own. What burns within reach is the suspect.
    local near={}
    if by then
        for _,f in ipairs(TheSim:FindEntities(p.x,0,p.z,12,{"fire"},{"INLIMBO"})) do
            if f~=v and #near<12 then
                local q=f:GetPosition()
                near[#near+1]=string.format("%s@%.0f,%.0f",tostring(f.prefab),q.x,q.z)
            end
        end
    end
    last[kind]=now
    print("[Training] "..kind.." "..json.encode({sim=now,name=v.prefab,guid=v.GUID,x=p.x,z=p.z,
        source=source and source.prefab,doer=doer and doer.prefab,by=by,near=table.concat(near," ")}))
end
local ignite,smoke=Burnable.Ignite,Burnable.StartWildfire
function Burnable:Ignite(immediate,source,doer,...)
    local was=self.burning
    ignite(self,immediate,source,doer,...)
    if not was and self.burning then record("IGNITE",self.inst,source,doer) end
end
function Burnable:StartWildfire(...)
    local was=self.smoldering
    smoke(self,...)
    if not was and self.smoldering then record("SMOLDER",self.inst) end
end

-- Place on clear land only. Remember even destroyed machines so the test
-- never replaces a lost structure, refills fuel or runs a switch for her.
local function covered(points,pt)
    for _,p in ipairs(points) do if pt:DistSq(p)<radius*radius then return true end end
end
local function place(pt)
    if covered(placements,pt) then return end
    for distance=6,12,2 do
        for i=0,15 do
            local a=i*math.pi/8
            local p=pt+Vector3(distance*math.cos(a),0,distance*math.sin(a))
            if TheWorld.Map:IsPassableAtPoint(p.x,0,p.z) and not TheWorld.Map:IsPointNearHole(p)
                and #TheSim:FindEntities(p.x,0,p.z,2,nil,{"INLIMBO","NOBLOCK","FX","player"})==0 then
                local v=assert(SpawnPrefab("firesuppressor"))
                v.Transform:SetPosition(p.x,0,p.z)
                v.components.machine:TurnOff()
                placements[#placements+1]=p
                print("[Training] TEMPLATE_FLINGER "..json.encode({sim=GetTime(),x=p.x,z=p.z,guid=v.GUID}))
                return v
            end
        end
    end
end

function WICKER_SV_HOME()
    local atlas=TheWorld.components.wicker_survivor.atlas
    local st=atlas and atlas.settle
    local home=TheWorld.components.wicker_hearth:GetHome()
    if not home or not st and not imported or st and st.stage=="scout" then
        return {settled=false,losses=0,events={}}
    end
    local sites, machines, points = {}, {}, {}
    local row={settled=true,counts={},burning=0,burnt=0,uncovered=0,flingers={},events=events,losses=#events,harm=harm}
    if imported then
        row.x,row.z=home.x,home.z
        row.stores,row.ripe={},0
        row.lights={}
    end
    local function add(v)
        local pos=v:GetPosition()
        monitor(v)
        if v:HasTag("burnt") then row.burnt=row.burnt+1;return end
        if v:HasTag("fire") or v:HasTag("smolder") then row.burning=row.burning+1 end
        row.counts[v.prefab]=(row.counts[v.prefab] or 0)+1
        if imported and fixed[v.prefab] then
            local on=v.Light and v.Light:IsEnabled() and not v:IsAsleep()
            row.lights[#row.lights+1]={id=v.GUID,name=v.prefab,x=pos.x,z=pos.z,
                on=on==true,radius=on and v.Light:GetCalculatedRadius() or 0}
        end
        if v.prefab=="firesuppressor" then
            machines[#machines+1]=pos
            row.flingers[#row.flingers+1]={id=v.GUID,on=v.components.machine:IsOn(),
                fuel=v.components.fueled:GetPercent()}
        else
            sites[#sites+1]=pos
        end
    end
    for _,v in ipairs(range.Entities(home,range.StorageRadius,{"INLIMBO","FX"})) do
        if imported and v:HasTag("structure") and v.components.container then
            local container=v.components.container
            for i=1,container:GetNumSlots() do
                local item=container:GetItemInSlot(i)
                if item then
                    local n=item.components.stackable and item.components.stackable:StackSize() or 1
                    row.stores[item.prefab]=(row.stores[item.prefab] or 0)+n
                end
            end
        end
        if v:HasTag("structure") or v:HasTag("farm_plant") or v.components.pickable and v.components.pickable.transplanted then guard(v) end
        if facilities[v.prefab] or imported and (fixed[v.prefab] or v:HasTag("structure") and v:HasTag("chest"))
            or (v.components.pickable and v.components.pickable.transplanted) then
            add(v)
        elseif v:HasTag("farm_plant") then
            if imported and v.components.pickable and v.components.pickable:CanBePicked() then
                row.ripe=row.ripe+1
            end
            row.counts.crops=(row.counts.crops or 0)+1
            sites[#sites+1]=v:GetPosition()
        end
    end
    local fields=range.FieldTiles(home)
    row.counts.fields=#fields
    for _,p in ipairs(fields) do sites[#sites+1]=p end
    points[1]=home
    for _,p in ipairs(sites) do points[#points+1]=p end
    if WICKER_SV_TEMPLATE then
        for _,pt in ipairs(points) do
            if not covered(machines,pt) then
                local v=place(pt)
                if v then add(v) end
            end
        end
    end
    for _,pt in ipairs(points) do
        if not covered(machines,pt) then row.uncovered=row.uncovered+1 end
    end
    return row
end
