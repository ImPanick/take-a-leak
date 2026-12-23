-- Original non-security seeded game randomness; behavior matches encounter-reactions.mjs.
local M={}
local MOD=2147483647
function M.actorRoll(seed,encounterId,worldId,actorId)
  local state=(seed+2166136261)&0xFFFFFFFF
  for _,value in ipairs({tostring(encounterId),worldId,actorId}) do
    local data=tostring(#value)..":"..value
    for i=1,#data do state=((state~data:byte(i))*16777619)&0xFFFFFFFF end
    state=((state~255)*16777619)&0xFFFFFFFF
  end
  state=(state~(state<<13))&0xFFFFFFFF
  state=(state~(state>>17))&0xFFFFFFFF
  state=(state~(state<<5))&0xFFFFFFFF
  return state/4294967296
end
function M.new(config)
  local seed=config.seed or 1337
  local witness=config.witnessProbability or 0.30
  local victim=config.victimProbability or 0.60
  local cap=config.maxHostile or 1
  local limit=config.limit or 512
  assert(type(seed)=="number" and seed%1==0 and seed>=0 and seed<MOD,"invalid reaction seed")
  for _,p in ipairs({witness,victim}) do assert(type(p)=="number" and p>=0 and p<=1,"invalid hostility probability") end
  assert(type(cap)=="number" and cap%1==0 and cap>=0 and cap<=3,"invalid hostility cap")
  assert(type(limit)=="number" and limit%1==0 and limit>=1 and limit<=4096,"invalid reaction memory limit")
  local records,count,hostileCount={},0,0
  local object={}
  function object:has(id) return records[id]~=nil end
  function object:snapshot(id)
    local r=records[id]; if not r then return nil end
    local out={}; for k,v in pairs(r) do out[k]=v end; return out
  end
  function object:hostileCount() return hostileCount end
  function object:resolve(n,event,now,supported,varied,verified)
    if verified~=true or (event~="witness" and event~="contact") or type(now)~="number" or now<0 or now~=now or now==math.huge or
      type(n)~="table" or type(n.id)~="string" or #n.id==0 or #n.id>128 or n.id==config.playerId or
      n.alive~=true or n.human~=true or n.isPlayer~=false or n.missionProtected~=false or n.role~="bystander" or
      (event=="witness" and (n.canSeePlayer~=true or n.witnessedAct~=true)) or
      (event=="contact" and (n.perceivedContact~=true or (n.canSeePlayer~=true and n.canIdentifySource~=true))) then return nil end
    local r=records[n.id]; local first=r==nil
    if not r then
      if count>=limit then return nil end
      r={roll=M.actorRoll(seed,config.encounterId,config.worldId,n.id),direct=false,
        primaryAttempted=false,hostileAttempted=false,resolvedRevision=-1,busyUntil=0}
      records[n.id]=r; count=count+1
    end
    r.direct=r.direct or event=="contact"
    local result={first=first,roll=r.roll,direct=r.direct}
    if r.hostileAttempted or now<r.busyUntil or n.taskAvailable~=true or n.reactionAllowed~=true then return result end
    local revision=r.direct and 1 or 0
    if r.resolvedRevision>=revision then return result end
    r.resolvedRevision=revision
    local probability=r.direct and victim or witness
    if r.roll<probability and supported.hostile==true and n.hostilityAllowed==true and hostileCount<cap then
      r.hostileAttempted=true; r.primaryAttempted=true; r.busyUntil=now+3000; hostileCount=hostileCount+1
      result.action="hostile"; return result
    end
    if r.primaryAttempted then return result end
    r.primaryAttempted=true
    local order=r.direct and {"disgust","flee"} or {"record","disgust","flee"}; local choices={}
    for _,k in ipairs(order) do if supported[k]==true and (k~="flee" or n.fleeAllowed==true) then choices[#choices+1]=k end end
    if #choices>0 then
      local u=r.roll<probability and r.roll/probability or (r.roll-probability)/(1-probability)
      local index=varied and math.min(#choices,math.floor(u*#choices)+1) or 1
      result.action=choices[index]; r.busyUntil=now+3000
    end
    return result
  end
  return object
end
return M
