-- LuaPrint truncates at 4096 bytes. Preserve the original logger; send a
-- lossless copy of oversized records through the same private shard log.
assert(TheNet:IsDedicatedOfflineCluster() and #GetPlayerClientTable()==0)
AddPrintLogger(function(line)
    if #line<=3600 or not (line:find("[WickerTrace] ",1,true)==1
        or line:find("[Training] SAMPLE ",1,true)==1) then return end
    local body=line:gsub("\t$","")
    if #body<=3600 then return end
    local count=math.ceil(#body/3000)
    for i=1,count do
        TheSim:LuaPrint("[WickerLong] "..i.."/"..count.." "..body:sub(1+(i-1)*3000,i*3000).."\t")
    end
end)
