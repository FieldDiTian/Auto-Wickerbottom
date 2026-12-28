-- A fire hound bursts into three flames where it dies, and they light whatever
-- burns within eight of them. One died in the grass by the pots in autumn, one
-- in a fenced field past the reach of every machine: seven tufts went up, and
-- she with them, from 121 health (SV1). A player leads it onto bare ground and
-- kills it there.
local Tinder={}
-- Flames land up to two from the body and reach six to eight.
Tinder.NEAR,Tinder.CLEAR=9,11
-- The nearest bare ground lay 39 from the cook pots of one home (SV1).
Tinder.RANGE,Tinder.STEP=56,4
-- Between planted tufts and a fence every step of four was shut. She gave up
-- the lead for the whole fight, killed it in the grass, and seven tufts,
-- three bushes and a chest burned (SV1). Then look again in steps of two.
Tinder.FINE,Tinder.FINE_RANGE,Tinder.AGAIN=2,24,2
-- Seconds spent looking for such a place before she fights where she stands.
Tinder.PATIENCE=20
local OUT={"INLIMBO","FX","NOCLICK","burnt","fire","_combat","player"}
local PATH={ignorewalls=false,ignorecreep=true,allowocean=false}

local function tinder(p,r) return #TheSim:FindEntities(p.x,0,p.z,r,{"canlight"},OUT) end
function Tinder.Bare(p,r) return tinder(p,r or Tinder.NEAR)==0 end

-- A running machine is no reason to stay: it put them out, but two pots had
-- burned by then (SV1).
local function lit(q)
    return not TheWorld.state.isnight or TheSim:GetLightAtPoint(q.x,0,q.z,.075)>=.075
end

-- The way there over the ground: fences and pens stand around a field, so the
-- nearest bare spot in a straight line is often behind one. At night only the
-- lit yard is open to her, and none of it is bare: the emptiest corner will do.
function Tinder.Route(actor,fine)
    local here=actor:GetPosition()
    local Land=require("wicker_land_navigation")
    local step,range=fine and Tinder.FINE or Tinder.STEP,fine and Tinder.FINE_RANGE or Tinder.RANGE
    local nodes={{p=here,i=0,j=0}}
    local seen={["0,0"]=true}
    local at=1
    local function path(n)
        local list={}
        while n.from do table.insert(list,1,n.p);n=n.from end
        return list
    end
    local thin,least=nil,tinder(here,Tinder.CLEAR)/2
    while nodes[at] do
        local n=nodes[at];at=at+1
        local count=n.from and tinder(n.p,Tinder.CLEAR)
        if count==0 then return path(n) end
        if count and count<least then thin,least=n,count end
        for _,d in ipairs({{1,0},{-1,0},{0,1},{0,-1},{1,1},{1,-1},{-1,1},{-1,-1}}) do
            local i,j=n.i+d[1],n.j+d[2]
            local k=i..","..j
            local q=Vector3(here.x+i*step,0,here.z+j*step)
            if not seen[k] and q:DistSq(here)<=range^2 and lit(q)
                and TheWorld.Pathfinder:IsClear(n.p.x,0,n.p.z,q.x,0,q.z,PATH) and Land.Leg(actor,n.p,q) then
                seen[k]=true
                nodes[#nodes+1]={p=q,i=i,j=j,from=n}
            end
        end
    end
    return thin and path(thin)
end

-- The next leg toward bare ground while a fire hound is among them, or nil
-- when she may fight here.
function Tinder.Lead(h,list)
    local fire
    for _,e in ipairs(list) do if e.p.deathFire then fire=e break end end
    if not fire then return end
    local actor,now=h.actor,GetTime()
    local here=actor:GetPosition()
    local lead=h.tinderLead
    if not lead or now-lead.seen>8 then lead={since=now,seen=now};h.tinderLead=lead end
    lead.seen=now
    if lead.refused and now<lead.refused or now-lead.since>Tinder.PATIENCE then return end
    if Tinder.Bare(here,Tinder.CLEAR-1)
        or Tinder.Bare(here) and (fire.d>=6 or Tinder.Bare(fire.pos,Tinder.NEAR-1)) then
        lead.path,lead.since=nil,now
        return
    end
    if not lead.path or now-lead.at>4 then
        lead.path,lead.at=Tinder.Route(actor) or Tinder.Route(actor,true),now
        if not lead.path then
            lead.refused=now+Tinder.AGAIN
            print(string.format("[Wickerbot] TINDER no way to bare ground from %.1f,%.1f tinder=%d",here.x,here.z,tinder(here,Tinder.CLEAR)))
            return
        end
        local goal=lead.path[#lead.path]
        print(string.format("[Wickerbot] TINDER lead the fire hound to %.0f,%.0f from %.0f,%.0f",goal.x,goal.z,here.x,here.z))
    end
    while lead.path[2] and here:DistSq(lead.path[1])<1.5^2 do table.remove(lead.path,1) end
    if #lead.path==1 and here:DistSq(lead.path[1])<1 then lead.path=nil return end
    return lead.path[1]
end
return Tinder
