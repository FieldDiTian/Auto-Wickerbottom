-- Compound tasks expand into alternative methods. Shared facts are expanded
-- once, but every recipe keeps its own multiset of consumable preconditions.
local Rule=require("robot/rule")
local Transition=require("robot/transition")
local HTN={}
HTN.__index=HTN

function HTN.New(origin,state,goal,claims)
    assert(origin and origin.source and origin.exit,"a task needs a source and exit")
    return setmetatable({origin=origin,state=state,goal=goal,claims=claims or {},
        producers={},rules={},unknown=state.unknown or {},steps={},byID={}},HTN)
end
function HTN:Add(rule,step,origin)
    assert(not self.byID[rule.id],"duplicate method "..rule.id)
    rule.origin=origin or self.origin
    rule.claims=self.claims
    self.byID[rule.id]=rule
    self.steps[rule.id]=step
    self.rules[#self.rules+1]=rule
    for k in pairs(rule.produce) do
        local group=self.producers[k] or {}
        group[#group+1]=rule
        self.producers[k]=group
    end
    return rule
end
-- An actor can commit to one mutually exclusive route at a time. Each
-- edge also retains its own stock, spatial and temporal preconditions.
-- Only facts flow through this route, never retained action callbacks.
function HTN:Route(id,edges,origin)
    local at="actor:route"
    self.state.q[at]=1
    for i,edge in ipairs(edges) do
        local r=edge.rule
        r.routeFrom=at
        r.consume[at]=1
        if i<#edges then
            at="site:route/"..id.."/"..i
            r.routeTo=at
            r.produce[at]=1
        end
        self:Add(r,edge.step,origin)
    end
end

function HTN:Move(from,to,name,n,action,seconds,step,id)
    local a,b=from..":"..name,to..":"..name
    local key=id or action.."/"..name.."/"..n
    if self.byID[key] then return self.byID[key] end
    local r=Rule.New(key,name,action,{consume={[a]=n},produce={[b]=n},seconds=seconds,moveFrom=a,
        verify="source lost and destination gained units"})
    if to=="bag" and not self.state.q[b] then r.slots=1 end
    return self:Add(r,step)
end
function HTN:Acquire(name,n,step,renew)
    for _,from in ipairs({"store","ground"}) do
        local key=from..":"..name
        if self.unknown[key] and (self.state.q["bag:"..name] or 0)<n then self.observe=key end
        local held=renew and 0 or (self.state.q["bag:"..name] or 0)
        local amount=math.min(math.max(0,n-held),self.state.q[key] or 0)
        if amount>0 then
            self:Move(from,"bag",name,amount,from=="store" and "FETCH" or "PICKUP",2,step)
        end
    end
end
-- A capability belongs to a particular tool. Preparing it is shared by
-- eligible targets; work on one target cannot spend another tool's uses.
function HTN:Tool(site,step)
    local name=site.tool
    local tool="tool:"..name
    local equipped="flag:equipped/"..name
    local uses=site.uses or 1
    if site.held then self.state.q[tool]=uses
    elseif site.obtain then
        if not self.byID["build/"..name] then
            local materials,ready={},{}
            for id,n in pairs(site.obtain) do
                materials["bag:"..id]=n
                self:Acquire(id,n,step)
            end
            local prep=site.prepare
            if prep and prep.kind=="station" then
                local access="site:station/"..name
                self:Add(Rule.New("station/"..name,prep.station.prefab,"WALKTO",{
                    seconds=2,requires=materials,produce={[access]=1},once=access,
                    verify="builder can prototype here"}),step)
                ready[access]=1
            end
            self:Add(Rule.New("build/"..name,name,"BUILD",{seconds=3,once=tool,
                consume=materials,requires=ready,produce={[tool]=uses},verify="builder produced usable tool"}),step)
        end
    elseif site.from then
        local stock=site.from..":"..name
        if not self.byID["get/"..name] then
            self:Add(Rule.New("get/"..name,name,site.from=="ground" and "PICKUP" or "FETCH",
                {seconds=2,once=tool,consume={[stock]=1},produce={[tool]=uses},slots=1}),step)
        end
    else self.unknown[tool]=true end
    if site.hand==nil then return tool end
    if site.hand then self.state.q[equipped]=1
    elseif not self.byID["equip/"..name] then
        self:Add(Rule.New("equip/"..name,name,"EQUIP",{requires={[tool]=1},seconds=1,
            once=equipped,produce={[equipped]=1},verify="selected tool in hand"}),step)
    end
    return tool,equipped
end

-- The bird and a specific lot stay bound to this branch. A potential egg
-- enters the pack only after separate payment and collection transitions.
function HTN:Exchange(edges,step,key)
    local rule=Rule.Egg(step.item.prefab)
    local cage=step.entity
    if cage and cage.GUID then
        rule.id=rule.id.."/"..cage.GUID
        rule.seconds=math.max(1,step.eta or 3)
        local site="facility:birdcage/"..cage.GUID
        self.state.q[site]=1
        rule.reuse={[site]=1}
    end
    rule.id=rule.id.."/"..key
    edges[#edges+1]={rule=rule,step=step}
    edges[#edges+1]={rule=Rule.New("PICKUP/bird_egg/"..key,"bird_egg","PICKUP",{
        seconds=1,consume={["ground:bird_egg"]=1},produce={["bag:bird_egg"]=1},
        verify="new egg at cage transferred to inventory"}),step=step}
end

-- Ground one complete bill. Acquisitions from competing recipes may not
-- mix into an arbitrary subset of pantry items or start two meals at once.
function HTN:Cook(b,key,payments)
    local q,held,edges=self.state.q,{},{}
    local function acquire(name,n)
        local bag,store="bag:"..name,"store:"..name
        local have=held[name] or q[bag] or 0
        local take=n-have
        if take>0 then
            if (q[store] or 0)<take then
                if self.unknown[store] then self.observe=store end
                return false
            end
            local id="FETCH/"..name.."/"..take.."/"..key.."/"..(#edges+1)
            edges[#edges+1]={rule=Rule.New(id,name,"FETCH",{seconds=2,consume={[store]=take},
                produce={[bag]=take},moveFrom=store,verify="matching unreserved ingredient withdrawn"}),step={}}
        end
        held[name]=math.max(0,have-n)
        return true
    end
    for i,v in ipairs(payments) do
        if not acquire(v.item.prefab,1) then return end
        self:Exchange(edges,v,key.."/"..i)
        held.bird_egg=(held.bird_egg or q["bag:bird_egg"] or 0)+1
    end
    local names,bill={},{}
    for name,n in pairs(b.need) do
        names[#names+1]=name
        bill["bag:"..name]=n
    end
    table.sort(names)
    for _,name in ipairs(names) do if not acquire(name,b.need[name]) then return end end
    local dish=b.product
    local id="cook/"..dish.."/"..key
    local inProgress,ready="transit:"..id,"pot:"..dish
    local wait=math.max(0,b.seconds-1)
    edges[#edges+1]={rule=Rule.New(id,dish,"COOK",{seconds=b.seconds-wait,consume=bill,
        reuse={["facility:pot"]=1},busy=wait,produce={[inProgress]=1},
        penalty=math.floor((b.price or 0)*10+.5)/100,verify="receipt matched to pot and ingredients"}),step=b}
    edges[#edges+1]={rule=Rule.New("wait/"..id,dish,"WAIT",{seconds=wait,consume={[inProgress]=1},
        produce={[ready]=1},verify="stewer done, actual product still eligible"}),step=b}
    edges[#edges+1]={rule=Rule.New("harvest/"..dish.."/"..key,dish,"HARVEST",{seconds=1,
        consume={[ready]=1},produce={["bag:"..dish]=1}}),step=b}
    edges[#edges+1]={rule=Rule.New("eat/"..dish.."/"..key,dish,"EAT",{seconds=1,
        consume={["bag:"..dish]=1},produce=self.goal,verify="meal consumed and requested stat improved"}),step={}}
    self:Route("meal/"..key,edges)
end
function HTN:Deliver(name,n,step,opts)
    if not opts then
        self:Acquire(name,n,step)
        return self:Move("bag","store",name,n,"STORE",2,step)
    end
    local cargo="bag:"..name
    local arrived="flag:home"
    self:Add(Rule.New("return/"..name,name,"WALKTO",{seconds=opts.seconds or 1,once=arrived,
        requires={[cargo]=n},produce={[arrived]=1},verify="within home storage radius"}),opts.travel)
    return self:Add(Rule.New("deposit/"..name,name,"RUMMAGE",{seconds=1,
        consume={[cargo]=n},requires={[arrived]=1},reuse={["facility:storage"]=1},
        produce={["store:"..name]=n},moveFrom=cargo,verify="pack loss and matching storage increase"}),step)
end

-- The output is a method DAG, not a fixed script. Include acquisition
-- methods even if the first recipe can consume all of a shared ingredient.
function HTN:Expand()
    local want,seen,rules,methods={},{},{},{}
    local function need(key,n)
        local node=want[key]
        if node then
            node.quantity=math.max(node.quantity,n)
            node.satisfied=(self.state.q[key] or 0)>=node.quantity
            if self.unknown[key] and not node.satisfied then self.observe=key end
            return node
        end
        node={key=key,quantity=n,alternatives={},satisfied=(self.state.q[key] or 0)>=n}
        want[key]=node
        if self.unknown[key] and not node.satisfied then self.observe=key end
        for _,r in ipairs(self.producers[key] or {}) do
            node.alternatives[#node.alternatives+1]=r.id
            if not seen[r.id] then
                seen[r.id]=true
                if r.certainty=="certain" and r.action~="INDEX" then
                    rules[#rules+1]=r
                    local children={}
                    methods[r.id]=children
                    for _,set in ipairs({r.requires,r.consume,r.reuse}) do
                        for k,amount in pairs(set) do children[k]=need(k,amount) end
                    end
                elseif not node.satisfied then self.observe=key end
            end
        end
        return node
    end
    for k,n in pairs(self.goal) do need(k,n) end
    if self.observe then
        local missing={}
        for k,node in pairs(want) do
            if not node.satisfied and self.unknown[k] then missing[#missing+1]=k end
        end
        table.sort(missing)
        self.observe=missing[1] or self.observe
    end
    table.sort(rules,function(a,b) return a.id<b.id end)
    self.methods,self.demands,self.relevant=methods,want,rules
    return rules
end

function HTN:Current(origin)
    return origin and origin.source==self.origin.source and origin.order==self.origin.order
        and origin.reason==self.origin.reason and not Transition.Meets(self.state,self.goal)
end
return HTN
