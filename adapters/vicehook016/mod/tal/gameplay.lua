-- Original MIT Lua gameplay implementation; the JavaScript core is not required.
local M={}
local Reactions=require("tal.reactions")
local function finite(v) return type(v)=="number" and v==v and v>=0 and v<math.huge end
local function id(v) return type(v)=="string" and #v>0 and #v<=128 and not v:find("[%c]") end
local function pos(v)
  return type(v)=="table" and type(v.x)=="number" and type(v.y)=="number" and type(v.z)=="number" and
    v.x==v.x and v.y==v.y and v.z==v.z and math.abs(v.x)<1e8 and math.abs(v.y)<1e8 and math.abs(v.z)<1e8
end
local function distance(a,b) return math.sqrt((a.x-b.x)^2+(a.y-b.y)^2+(a.z-b.z)^2) end
M.position=pos
function M.blocked(w)
  if type(w)~="table" or w.mode~="offline_single_player" then return "offline_single_player_required" end
  if w.ready~=true or not id(w.worldId) then return "world_unavailable" end
  for _,k in ipairs({"paused","cutscene","missionLocked","menuOpen","typing"}) do
    if w[k]~=false then return k.."_or_unknown" end
  end
  if w.controlsAvailable~=true or w.focused~=true then return "controls_unavailable" end
  local p=w.player
  if type(p)~="table" or not id(p.id) or p.entity==nil or not pos(p.position) then return "player_unavailable" end
  if p.character~="jason" or p.alive~=true or p.onFoot~=true then return "safe_jason_on_foot_required" end
  for _,k in ipairs({"inVehicle","ragdoll","falling","swimming","climbing","inCombat","aiming","sprinting","arrested"}) do
    if p[k]~=false then return k.."_or_unknown" end
  end
  if p.taskSafe~=true then return "task_handoff_unsafe" end
  return nil
end

local defaults={warmupMs=250,endingMs=250,cooldownMs=3000,debounceMs=200,loadTimeoutMs=2500,
  maxGapMs=750,radius=12,scanMs=200,npcCooldownMs=15000,maxNpcs=6,memoryLimit=512,
  traceMs=100,contactMs=250,targetMs=500,contactLifetimeMs=1200,contactBudget=24,
  witnessHostilityProbability=0.30,victimHostilityProbability=0.60,maxHostileReactions=1,reactionSeed=1337}
local ranges={warmupMs={1,3000},endingMs={1,2000},cooldownMs={200,60000},debounceMs={1,2000},
  loadTimeoutMs={100,10000},maxGapMs={50,2000},radius={1,100},scanMs={100,10000},
  npcCooldownMs={1000,120000},maxNpcs={1,16},memoryLimit={1,4096},traceMs={50,2000},
  contactMs={100,5000},targetMs={100,10000},contactLifetimeMs={100,3000},contactBudget={1,64},
  witnessHostilityProbability={0,1},victimHostilityProbability={0,1},maxHostileReactions={0,3},reactionSeed={0,2147483646}}
function M.new(api, settings, random)
  local cfg={}
  for k,v in pairs(defaults) do cfg[k]=v end
  for k,v in pairs(settings or {}) do
    local r=ranges[k]
    assert(r and finite(v) and v>=r[1] and v<=r[2] and
      (k=="radius" or k=="witnessHostilityProbability" or k=="victimHostilityProbability" or v%1==0),"invalid setting: "..tostring(k))
    cfg[k]=v
  end
  random=random or math.random
  assert(type(random)=="function","random function required")
  local state,reason,last,phaseAt,cooldown="idle","ready",nil,0,0
  local session,sequence,lastEdge,disposeRequested=nil,0,-math.huge,false
  local duration,errorText,optionalError=nil,nil,nil
  local history,historyCount={},0
  local object={}
  local function optional(fn)
    local ok,a,b=pcall(fn)
    if not ok then optionalError=tostring(a); return nil end
    return a,b
  end
  local function finish(why,now,fault)
    reason=why
    if session then
      local ok,err=pcall(api.cleanup,session)
      if not ok then state="faulted"; errorText=tostring(err); return end
      session=nil
    end
    if disposeRequested then state="disposed"
    elseif fault then state="faulted"
    else state="cooldown"; cooldown=now+cfg.cooldownMs end
  end
  local function animate(phase,ms,now)
    assert(api.animate(session,phase,ms+cfg.maxGapMs*2,now)==true,"animation rejected:"..phase)
  end
  local function validNpc(n,w,needSight)
    return type(n)=="table" and id(n.id) and n.entity~=nil and n.id~=w.player.id and
      n.alive==true and n.human==true and n.isPlayer==false and n.missionProtected==false and
      pos(n.position) and distance(n.position,w.player.position)<=cfg.radius and
      (not needSight or (n.canSeePlayer==true and n.witnessedAct==true)) and
      (n.role=="bystander" or n.role=="hostile" or n.role=="police")
  end
  local function civilian(n,w,now,event)
    local caps=session.caps
    local choices={hostile=caps.agency and caps.hostility,flee=caps.agency and caps.flee,
      record=event=="witness" and caps.recording,
      disgust=event=="contact" and caps.contactReaction or event=="witness" and caps.offense}
    local plan=session.encounter:resolve(n,event,now,choices,caps.agency,true)
    if not plan then return end
    if not session.chatter[n.id] and session.chatterCount<cfg.memoryLimit then
      session.chatter[n.id]=true; session.chatterCount=session.chatterCount+1
      local spoken=false
      if caps.speech and n.taskAvailable==true and n.reactionAllowed==true then
        spoken=optional(function() return api.speak(session,n,"What the fuck!?",2000,now) end)==true
      end
      if not spoken and caps.captions then optional(function() api.caption(session,n,"What the fuck!?",2000,now) end) end
    end
    if plan.action=="hostile" then optional(function() api.hostile(session,n,w,3000,now) end)
    elseif plan.action=="flee" then optional(function() api.flee(session,n,w,3000,now) end)
    elseif plan.action=="record" then
      local accepted=optional(function() return api.record(session,n,w,3000,now) end)
      if accepted==false and choices.disgust then optional(function() api.offend(session,n,w,3000,now) end) end
    elseif plan.action=="disgust" then
      if event=="contact" then optional(function() api.contactReaction(session,n,w,1500,now) end)
      else optional(function() api.offend(session,n,w,3000,now) end) end
    end
  end
  local function witnesses(w,now)
    if now<session.nextScan then return end
    session.nextScan=now+cfg.scanMs
    local candidates=optional(function() return api.nearby(w,cfg.radius,64) end)
    if type(candidates)~="table" then return end
    local eligible,seen={},{}
    for i=1,math.min(#candidates,64) do
      local n=candidates[i]
      if validNpc(n,w,true) and not seen[n.id] then
        seen[n.id]=true; eligible[#eligible+1]=n
      end
    end
    table.sort(eligible,function(a,b)
      local da,db=distance(a.position,w.player.position),distance(b.position,w.player.position)
      return da==db and a.id<b.id or da<db
    end)
    -- Police are processed before any civilian budget/history throttling.
    if session.caps.wanted and not session.wantedAttempted then
      for _,n in ipairs(eligible) do if n.role=="police" then
        session.wantedAttempted=true
        optional(function() return api.wantedAtLeast(session,w,1,n) end)
        break
      end end
    end
    for k,untilAt in pairs(history) do if now>=untilAt then history[k]=nil; historyCount=historyCount-1 end end
    local count=0
    for _,n in ipairs(eligible) do
      local k=w.worldId.."\0"..n.id
      if not session.witnesses[n.id] and not session.contacts[n.id] and not history[k] and
        historyCount<cfg.memoryLimit and session.witnessCount<cfg.memoryLimit then
        -- Mark before optional dispatch so a partial failure is never replayed.
        session.witnesses[n.id]=true; session.witnessCount=session.witnessCount+1
        history[k]=now+cfg.npcCooldownMs; historyCount=historyCount+1; count=count+1
        if n.role=="bystander" then civilian(n,w,now,"witness") end
        if count>=cfg.maxNpcs then break end
      end
    end
  end
  local function contacts(w,now)
    if not session.caps.trace or now<session.nextTrace then return end
    session.nextTrace=now+cfg.traceMs
    local hit=optional(function() return api.trace(session,w,1.5) end)
    if type(hit)~="table" or hit.complete~=true or hit.sessionId~=session.id or hit.worldId~=session.worldId or
      hit.matchesVisibleStream~=true or not pos(hit.position) or not pos(hit.normal) or
      distance(hit.position,pos(w.player.streamOrigin) and w.player.streamOrigin or w.player.position)>1.5 then return end
    local normalLength=math.sqrt(hit.normal.x^2+hit.normal.y^2+hit.normal.z^2)
    if normalLength<0.5 or normalLength>1.5 then return end
    local key="ground"
    if hit.kind=="npc" then
      if not validNpc(hit.npc,w,false) or hit.visibleClothing~=true then return end
      key="npc:"..hit.npc.id
      local n=hit.npc
      local canReact=session.caps.contactReaction or (session.caps.agency and (session.caps.hostility or session.caps.flee))
      local known=session.encounter:has(n.id)
      local historyKey=w.worldId.."\0"..n.id
      local identified=n.canSeePlayer==true or n.canIdentifySource==true
      if canReact and n.role=="bystander" and identified and n.perceivedContact==true and
        (known or (not history[historyKey] and historyCount<cfg.memoryLimit)) and
        (session.contacts[n.id] or session.contactCount<8) then
        if not session.contacts[n.id] then
          session.contacts[n.id]=true; session.contactCount=session.contactCount+1
          if not known then history[historyKey]=now+cfg.npcCooldownMs; historyCount=historyCount+1 end
        end
        civilian(n,w,now,"contact")
      end
    elseif hit.kind~="ground" then return end
    if session.contactUsed>=cfg.contactBudget or now<session.nextContact or
      now<(session.contactAt[key] or 0) or (not session.contactAt[key] and session.contactKeys>=8) then return end
    if not session.contactAt[key] then session.contactKeys=session.contactKeys+1 end
    session.contactUsed=session.contactUsed+1; session.contactAt[key]=now+cfg.targetMs
    session.nextContact=now+cfg.contactMs
    if (hit.kind=="ground" and session.caps.groundContact) or
      (hit.kind=="npc" and session.caps.clothingContact) then
      optional(function() api.contact(session,hit,math.min(cfg.contactLifetimeMs,session.loopEnd-now),now) end)
    end
    if session.caps.splash then optional(function() api.splash(session,hit,math.min(800,session.loopEnd-now),now) end) end
  end
  function object:status()
    return {state=state,reason=reason,sessionId=session and session.id or nil,streamDurationMs=duration,
      cooldownRemainingMs=math.max(0,cooldown-(last or 0)),lastError=errorText,optionalError=optionalError,
      gameplayImplemented=true,runtimeValidated=false,hostileReactions=session and session.encounter:hostileCount() or 0}
  end
  function object:tick(now,w,input)
    if state=="disposed" then return self:status() end
    if not finite(now) or (last and now<last) then finish("invalid_clock",last or 0,true); return self:status() end
    local gap=last and now-last or 0; last=now
    if state=="faulted" then if session then finish(reason,now,true) end; return self:status() end
    if disposeRequested then finish("disposed",now); return self:status() end
    local ok,err=pcall(function()
      api.expire(now)
      if state=="cooldown" then
        if now<cooldown then return end
        state,reason="idle","ready"
      end
      local blocked=M.blocked(w)
      if session then
        if blocked then finish(blocked,now); return end
        if w.worldId~=session.worldId or w.player.id~=session.playerId or w.player.entity~=session.entity then
          finish("actor_or_world_changed",now); return
        end
        if type(input)~="table" or input.available~=true then finish("input_unavailable",now); return end
        if input.cancel or input.activate then finish("cancelled",now); return end
        if gap>cfg.maxGapMs then finish("frame_gap",now); return end
        if state=="loading" then
          if now-phaseAt>=cfg.loadTimeoutMs then finish("asset_timeout",now)
          elseif api.ready(session)==true then
            if w.player.taskIdle~=true then finish("task_handoff_unsafe",now); return end
            animate("start",cfg.warmupMs,now); state="start"; phaseAt=now; reason="native_start"
            optional(function() api.sound(session,"start",cfg.warmupMs,now) end)
          end
          return
        end
        -- Phase deadlines win over an engine clip that ended on this exact frame.
        if state=="ending" and now-phaseAt>=cfg.endingMs then finish("completed",now); return end
        if state=="loop" and now>=session.loopEnd then
          api.stopStream(session); optional(function() api.clearContact(session) end)
          animate("ending",cfg.endingMs,now); optional(function() api.sound(session,"ending",cfg.endingMs,now) end)
          state="ending"; phaseAt=now; reason="native_end"; return
        end
        if api.playing(session)~=true then finish("animation_interrupted",now); return end
        if state=="start" and now-phaseAt>=cfg.warmupMs then
          animate("loop",session.duration,now)
          session.loopEnd=now+session.duration
          assert(api.startStream(session,w,now,session.duration)==true,"stream rejected")
          optional(function() api.sound(session,"loop",session.duration,now) end)
          state="loop"; phaseAt=now; reason="stylized_stream"
        end
        if state=="loop" then
          assert(api.render(session,w,now)==true,"stream renderer failed")
          contacts(w,now); witnesses(w,now)
        end
      elseif type(input)=="table" and input.available==true and input.activate and not input.cancel then
        if now-lastEdge<cfg.debounceMs then return end
        lastEdge=now
        if blocked then reason=blocked; return end
        if w.player.taskIdle~=true then reason="task_handoff_unsafe"; return end
        local caps=api.capabilities()
        if caps.animation~=true or caps.visibleStream~=true or caps.safety~=true then reason="required_capability_missing"; return end
        local sample=random()
        assert(finite(sample) and sample<1,"random must return [0,1)")
        duration=5500+math.floor(sample*2501)
        sequence=sequence+1
        session={id="tal-lua-"..sequence,worldId=w.worldId,playerId=w.player.id,entity=w.player.entity,
          duration=duration,caps=caps,witnesses={},witnessCount=0,wantedAttempted=false,nextScan=now,
          contacts={},contactCount=0,nextTrace=now,nextContact=now,contactAt={},contactKeys=0,contactUsed=0}
        session.chatter={}; session.chatterCount=0
        session.encounter=Reactions.new({seed=cfg.reactionSeed,encounterId=sequence,worldId=w.worldId,playerId=w.player.id,
          witnessProbability=cfg.witnessHostilityProbability,victimProbability=cfg.victimHostilityProbability,
          maxHostile=cfg.maxHostileReactions,limit=cfg.memoryLimit})
        phaseAt=now; state="loading"; reason="loading_animation"
        api.prepare(session,w,now)
      end
    end)
    if not ok then errorText=tostring(err); finish("adapter_error",now) end
    return self:status()
  end
  function object:dispose(now)
    disposeRequested=true
    finish("disposed",finite(now) and now or last or 0)
    return self:status()
  end
  return object
end
return M
