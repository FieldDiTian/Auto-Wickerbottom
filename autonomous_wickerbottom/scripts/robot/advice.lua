-- Advice from an outside deliberator (docs/design/AGENT_INTERFACE.md).
-- Pure: the tool catalogue, the validation of each call, the bounded
-- store, and the overlay that lays live advice on the strategy agenda.
--
-- Authority. Advice is a new input to the agenda (wicker_strategy), and
-- the agenda already reaches the planners as stock targets, craft goals
-- and a pantry level. So advised work is admitted, ranked, interrupted
-- and verified exactly like the core's own agenda items: below Guide
-- orders, survival and the mission stage, never as a second executor.
-- Advice only adds. It can raise a target, add a goal, raise the pantry
-- or switch hunting on; it cannot lower or remove anything the core put
-- on the agenda itself. Every record carries who asked, why, and the day
-- it lapses, and an unanswered question changes nothing.
local Advice={VERSION=1}
Advice.LIMIT=12       -- live advice records
Advice.NOTES=16       -- notes the adviser keeps for itself
Advice.NOTE=240       -- characters per note
Advice.DAYS=1         -- default life of a record, in game days
Advice.MAX_DAYS=3
Advice.COUNT=40       -- the largest stock target, one stack
Advice.PANTRY=5       -- the largest pantry, in days of hunger
Advice.CALLS=8        -- calls accepted from one message
Advice.HANDLED=64     -- attention ids remembered as dealt with
Advice.SAY=120        -- characters she will speak
Advice.EXPLORE=480    -- seconds one exploration request may stand
Advice.MEAT=6         -- monster meat kept while hunting (as robot/investment)

local REASON={type="string",minLength=3,maxLength=160,
    description="Why, in one sentence. Kept with the record and shown in the decision trace."}
local DAYS={type="number",minimum=.1,maximum=Advice.MAX_DAYS,
    description="Game days the advice stays live (default 1, at most 3). It lapses on its own."}

-- name, description and input_schema follow the tool-use convention of
-- current chat-model APIs, so the list can be handed to a model as is.
local TOOLS={
    {name="set_stock_target",overlay=true,
        description="Ask her to keep at least `count` of a raw material or food at home, on top of what her own agenda wants. "
            .."Her ordinary gathering chores collect it when nothing more urgent is due. Can only raise a target.",
        input_schema={type="object",required={"item","count","reason"},properties={
            item={type="string",minLength=1,maxLength=48,description="Prefab name, e.g. log, rocks, cutgrass, goldnugget."},
            count={type="integer",minimum=1,maximum=Advice.COUNT},days=DAYS,reason=REASON}}},
    {name="add_craft_goal",overlay=true,
        description="Ask her to own one of a craftable item. She gathers the recipe's raw materials, keeps them from the fire, "
            .."and crafts it once they are in hand (crafting still asks the Guide holder's permission where the mod requires it).",
        input_schema={type="object",required={"item","reason"},properties={
            item={type="string",minLength=1,maxLength=48,description="Prefab name of a recipe product, e.g. spear, armorwood, heatrock."},
            days=DAYS,reason=REASON}}},
    {name="set_pantry_days",overlay=true,
        description="Raise how many days of food she stocks ahead of hunger. Foraging fills the pantry while she is not hungry. "
            .."Cannot lower the level her own forecast chose.",
        input_schema={type="object",required={"pantry_days","reason"},properties={
            pantry_days={type="number",minimum=.5,maximum=Advice.PANTRY},days=DAYS,reason=REASON}}},
    {name="hunt_spiders",overlay=true,
        description="Switch on hunting lone spiders for monster meat (with a spear and log suit as craft goals). "
            .."Her combat rules still decide whether a given fight is taken.",
        input_schema={type="object",required={"reason"},properties={days=DAYS,reason=REASON}}},
    {name="request_exploration",
        description="Ask her to walk to unseen ground when she has daylight and food to spare. "
            .."The frontier rule picks where; the request lapses after `seconds`.",
        input_schema={type="object",required={"reason"},properties={
            seconds={type="number",minimum=30,maximum=Advice.EXPLORE},reason=REASON}}},
    {name="issue_order",
        description="Issue a Guide order on behalf of a player, exactly as if that player had used the Wickerbottom Guide. "
            .."It is refused unless that player is in the world holding the Guide; it joins the same queue (one active, six waiting).",
        input_schema={type="object",required={"user","kind"},properties={
            user={type="string",minLength=1,maxLength=64,description="The player's user id, as given in an utterance event."},
            kind={type="string",minLength=1,maxLength=32,
                description="Order kind, e.g. chop, mine, dig, harvest, tend, water, plant, till, cook, read, battle, hold, hunt, move, standby, follow, cancel, status."},
            args={type="object",description="Order arguments: x and z for a place, quantity, item, book.",properties={
                x={type="number"},z={type="number"},quantity={type="integer",minimum=1,maximum=999},
                item={type="string",maxLength=48},book={type="string",maxLength=48}}}}}},
    {name="say",
        description="Have her say one short line aloud in the world. Use it to answer a player or to explain what she is doing.",
        input_schema={type="object",required={"text"},properties={
            text={type="string",minLength=1,maxLength=Advice.SAY},
            reply_to={type="string",maxLength=64,description="Attention id of the utterance this answers; it is then marked handled."}}}},
    {name="write_note",
        description="Keep a short note for yourself with the world save (at most 16). Empty text deletes the note.",
        input_schema={type="object",required={"key","text"},properties={
            key={type="string",minLength=1,maxLength=32},text={type="string",maxLength=Advice.NOTE}}}},
    {name="retract_advice",
        description="Withdraw one of your live advice records by id.",
        input_schema={type="object",required={"id"},properties={id={type="string",minLength=1,maxLength=16}}}},
    {name="acknowledge",
        description="Mark an attention item as dealt with so it is not raised again.",
        input_schema={type="object",required={"id"},properties={id={type="string",minLength=1,maxLength=96}}}},
}
local byName={}
for _,t in ipairs(TOOLS) do byName[t.name]=t end

-- The catalogue as plain data (a copy: callers may serialise or edit it).
function Advice.Tools()
    local function copy(v)
        if type(v)~="table" then return v end
        local t={}
        for k,x in pairs(v) do t[k]=copy(x) end
        return t
    end
    local out={}
    for i,t in ipairs(TOOLS) do
        out[i]={name=t.name,description=t.description,input_schema=copy(t.input_schema)}
    end
    return out
end

local function conforms(value,schema,path)
    local kind=schema.type
    if kind=="object" then
        if type(value)~="table" then return false,path.." must be an object" end
        for k,v in pairs(value) do
            local sub=type(k)=="string" and schema.properties and schema.properties[k]
            if not sub then return false,path.."."..tostring(k).." is not a known field" end
            local ok,why=conforms(v,sub,path.."."..k)
            if not ok then return false,why end
        end
        for _,k in ipairs(schema.required or {}) do
            if value[k]==nil then return false,path.."."..k.." is required" end
        end
        return true
    elseif kind=="string" then
        if type(value)~="string" then return false,path.." must be text" end
        if #value<(schema.minLength or 0) then return false,path.." is too short" end
        if schema.maxLength and #value>schema.maxLength then return false,path.." is too long" end
        if value:find("%c") then return false,path.." has control characters" end
        return true
    elseif kind=="number" or kind=="integer" then
        if type(value)~="number" or value~=value or value==math.huge or value==-math.huge then return false,path.." must be a number" end
        if kind=="integer" and value~=math.floor(value) then return false,path.." must be a whole number" end
        if schema.minimum and value<schema.minimum then return false,path.." is below "..schema.minimum end
        if schema.maximum and value>schema.maximum then return false,path.." is above "..schema.maximum end
        return true
    elseif kind=="boolean" then
        return type(value)=="boolean",path.." must be true or false"
    end
    return false,path.." has an unsupported type"
end

-- Shape first, then what only the game can say (ctx.known, ctx.craftable).
function Advice.Check(call,ctx)
    if type(call)~="table" or type(call.tool)~="string" then return false,"a call needs a tool name" end
    local tool=byName[call.tool]
    if not tool then return false,"unknown tool "..call.tool end
    local args=call.args==nil and {} or call.args
    local ok,why=conforms(args,tool.input_schema,"args")
    if not ok then return false,why end
    ctx=ctx or {}
    if call.tool=="set_stock_target" and ctx.known and not ctx.known(args.item) then
        return false,args.item.." is not a known prefab"
    end
    if call.tool=="add_craft_goal" and ctx.craftable and not ctx.craftable(args.item) then
        return false,args.item.." has no recipe she can use"
    end
    return true,tool,args
end

function Advice.New()
    return {version=Advice.VERSION,serial=0,advice={},notes={},handled={}}
end

-- A saved store back, dropping anything malformed. Advice is a lead, so
-- a store from another version starts empty.
function Advice.Load(data)
    if type(data)~="table" or data.version~=Advice.VERSION then return Advice.New() end
    local s=Advice.New()
    s.serial=type(data.serial)=="number" and data.serial or 0
    s.lastMessage=type(data.lastMessage)=="string" and data.lastMessage or nil
    for _,r in ipairs(type(data.advice)=="table" and data.advice or {}) do
        if type(r)=="table" and type(r.id)=="string" and byName[r.kind] and byName[r.kind].overlay
            and type(r.args)=="table" and type(r.expires)=="number" and #s.advice<Advice.LIMIT then
            s.advice[#s.advice+1]={id=r.id,kind=r.kind,args=r.args,reason=tostring(r.reason or ""),
                author=tostring(r.author or "adviser"),day=tonumber(r.day) or 0,expires=r.expires}
        end
    end
    local n=0
    for k,v in pairs(type(data.notes)=="table" and data.notes or {}) do
        if type(k)=="string" and type(v)=="string" and n<Advice.NOTES then s.notes[k]=v:sub(1,Advice.NOTE);n=n+1 end
    end
    for k,v in pairs(type(data.handled)=="table" and data.handled or {}) do
        if type(k)=="string" and type(v)=="number" then s.handled[k]=v end
    end
    return s
end

-- One counter numbers advice records and the bridge's events, and is
-- saved, so an id is never reused after a restart.
function Advice.Serial(store)
    store.serial=store.serial+1
    return store.serial
end

-- Drop lapsed records; return the live ones, oldest first, and how many
-- lapsed just now.
function Advice.Active(store,day)
    local lapsed=0
    for i=#store.advice,1,-1 do
        if store.advice[i].expires<=day then table.remove(store.advice,i);lapsed=lapsed+1 end
    end
    return store.advice,lapsed
end

local function slot(kind,args)
    return kind..":"..tostring(args.item or "")
end

-- Store one overlay call that Advice.Check has passed. A later call for
-- the same thing replaces the earlier one. Returns the record.
function Advice.Accept(store,kind,args,day,author)
    local tool=byName[kind]
    if not tool or not tool.overlay then return nil,"not an advice tool" end
    local key=slot(kind,args)
    for i=#store.advice,1,-1 do
        if slot(store.advice[i].kind,store.advice[i].args)==key then table.remove(store.advice,i) end
    end
    if #store.advice>=Advice.LIMIT then return nil,"too much live advice ("..Advice.LIMIT.."); retract some first" end
    local serial=Advice.Serial(store)
    local kept={}
    for k,v in pairs(args) do if k~="reason" and k~="days" then kept[k]=v end end
    local r={id="a"..serial,kind=kind,args=kept,reason=args.reason,author=author or "adviser",
        day=day,expires=day+(args.days or Advice.DAYS)}
    store.advice[#store.advice+1]=r
    return r
end

function Advice.Retract(store,id)
    for i,r in ipairs(store.advice) do
        if r.id==id then table.remove(store.advice,i);return r end
    end
    return nil,"no live advice "..tostring(id)
end

function Advice.Note(store,key,text)
    if text=="" then store.notes[key]=nil;return true end
    if store.notes[key]==nil then
        local n=0
        for _ in pairs(store.notes) do n=n+1 end
        if n>=Advice.NOTES then return false,"all "..Advice.NOTES.." notes are in use" end
    end
    store.notes[key]=text
    return true
end

-- Remember an attention id as handled; the oldest make room.
function Advice.Handle(store,id,day)
    store.handled[id]=day
    local ids={}
    for k in pairs(store.handled) do ids[#ids+1]=k end
    if #ids>Advice.HANDLED then
        table.sort(ids,function(a,b)
            if store.handled[a]~=store.handled[b] then return store.handled[a]<store.handled[b] end
            return a<b
        end)
        for i=1,#ids-Advice.HANDLED do store.handled[ids[i]]=nil end
    end
end

local function has(list,name)
    for _,v in ipairs(list) do if v==name then return true end end
    return false
end

-- The agenda with live advice laid on top: a new table, the base is
-- left as the core made it. ctx.hungerPerDay sizes the pantry.
function Advice.Overlay(base,active,ctx)
    ctx=type(ctx)=="table" and ctx or {}
    base=base or {}
    local a={targets={},craft={},items={},goals={}}
    for k,v in pairs(base) do
        if k~="targets" and k~="craft" and k~="items" and k~="goals" then a[k]=v end
    end
    for k,v in pairs(base.targets or {}) do a.targets[k]=v end
    for k,v in pairs(base.craft or {}) do a.craft[k]=v end
    for i,v in ipairs(base.items or {}) do a.items[i]=v end
    for i,v in ipairs(base.goals or {}) do a.goals[i]=v end
    for _,r in ipairs(active or {}) do
        local args=r.args
        local account
        if r.kind=="set_stock_target" then
            a.targets[args.item]=math.max(a.targets[args.item] or 0,args.count)
            account="materials"
        elseif r.kind=="add_craft_goal" then
            if not has(a.goals,args.item) then a.goals[#a.goals+1]=args.item end
            account="gear"
        elseif r.kind=="set_pantry_days" then
            if ctx.hungerPerDay then a.pantry=math.max(a.pantry or 0,ctx.hungerPerDay*args.pantry_days) end
            account="food"
        elseif r.kind=="hunt_spiders" then
            a.hunt=true
            a.targets.monstermeat=math.max(a.targets.monstermeat or 0,Advice.MEAT)
            for _,name in ipairs({"spear","armorwood"}) do
                if not has(a.goals,name) then a.goals[#a.goals+1]=name end
            end
            account="food"
        end
        if account then
            a.items[#a.items+1]={id="advice/"..r.id,account=account,due=r.expires,source="adviser",reason=r.reason}
        end
    end
    return a
end

return Advice
