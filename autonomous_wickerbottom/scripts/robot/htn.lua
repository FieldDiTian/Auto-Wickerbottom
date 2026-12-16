-- Compound tasks expand into alternative methods. Shared facts are expanded
-- once, but every recipe keeps its own multiset of consumable preconditions.
local Rule=require("robot/rule")
local Transition=require("robot/transition")
local HTN={}
HTN.__index=HTN

function HTN.New(origin,state,goal,claims)
    assert(origin and origin.source and origin.exit,"a task needs a source and exit")
    return setmetatable({origin=origin,state=state,goal=goal,claims=claims or {},
        producers={},rules={},unknown={},steps={},byID={}},HTN)
end
function HTN:Add(rule,step)
    assert(not self.byID[rule.id],"duplicate method "..rule.id)
    rule.origin=self.origin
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
function HTN:Move(from,to,name,n,action,seconds,step,id)
    local a,b=from..":"..name,to..":"..name
    local key=id or action.."/"..name.."/"..n
    if self.byID[key] then return self.byID[key] end
    local r=Rule.New(key,name,action,{consume={[a]=n},produce={[b]=n},seconds=seconds,moveFrom=a,
        verify="source lost and destination gained units"})
    if to=="bag" and not self.state.q[b] then r.slots=1 end
    return self:Add(r,step)
end
function HTN:Acquire(name,n,step)
    for _,from in ipairs({"store","ground"}) do
        local key=from..":"..name
        if self.state.q[key]==nil and self.unknown[key] then self.observe=key end
        local amount=math.min(n,self.state.q[key] or 0)
        if amount>0 then
            self:Move(from,"bag",name,amount,from=="store" and "FETCH" or "PICKUP",2,step)
        end
    end
end
function HTN:Exchange(meat,step)
    self:Acquire(meat,1,step)
    self:Add(Rule.Egg(meat),step)
    self:Move("ground","bag","bird_egg",1,"PICKUP",1,step)
end
function HTN:Cook(dish,recipe,seconds,step,id)
    local consume={}
    for name,n in pairs(recipe) do
        consume["bag:"..name]=n
        self:Acquire(name,n,step)
    end
    local k="pot:"..dish
    self:Add(Rule.New(id or "cook/"..dish,dish,"COOK",{seconds=seconds,consume=consume,
        reuse={["facility:pot"]=1},produce={[k]=1},verify="pot receipt and finished product"}),step)
    if not self.byID["harvest/"..dish] then
        self:Add(Rule.New("harvest/"..dish,dish,"HARVEST",{seconds=1,
            consume={[k]=1},produce={["bag:"..dish]=1}}),step)
    end
end
function HTN:Deliver(name,n,step)
    self:Acquire(name,n,step)
    return self:Move("bag","store",name,n,"STORE",2,step)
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
    table.sort(rules,function(a,b) return a.id<b.id end)
    self.methods,self.demands,self.relevant=methods,want,rules
    return rules
end

function HTN:Current(origin)
    return origin and origin.source==self.origin.source and origin.order==self.origin.order
        and origin.reason==self.origin.reason and not Transition.Meets(self.state,self.goal)
end
return HTN
