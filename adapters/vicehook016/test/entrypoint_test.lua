-- Original fake SDK and contract tests. All test clip/native/audio names are synthetic.
-- Loads the exact packaged main.lua in a restricted Lua environment, never a game.
local root=assert(arg[1], 'mod root required')
local passed,failed=0,0
local function eq(a,b) assert(a==b,tostring(a)..' ~= '..tostring(b)) end
local function test(name,fn)
  local ok,err=pcall(fn)
  if ok then passed=passed+1; print('PASS '..name)
  else failed=failed+1; print('FAIL '..name..': '..tostring(err)) end
end
local function clone(v) if type(v)~='table' then return v end; local out={}; for k,x in pairs(v) do out[k]=clone(x) end; return out end
local function world()
  return {mode='offline_single_player',worldId='mock-world-1',ready=true,paused=false,cutscene=false,
    missionLocked=false,controlsAvailable=true,focused=true,menuOpen=false,typing=false,
    player={id='mock-jason-1',entity=101,character='jason',position={x=0,y=0,z=0},alive=true,onFoot=true,
      inVehicle=false,ragdoll=false,falling=false,swimming=false,climbing=false,inCombat=false,aiming=false,
      sprinting=false,arrested=false,taskIdle=true,taskSafe=true,
      streamOrigin={x=0.3,y=0,z=0.8},streamForward={x=1,y=0,z=0}}}
end
local function npc(id,changes)
  local n={id=id,entity=id,position={x=1,y=0,z=0},alive=true,human=true,isPlayer=false,
    missionProtected=false,canSeePlayer=true,role='bystander',taskAvailable=true,reactionAllowed=true,
    hostilityAllowed=true,fleeAllowed=true,canIdentifySource=true,witnessedAct=true,perceivedContact=true}
  for k,v in pairs(changes or {}) do n[k]=v end; return n
end
local function boot(options)
  options=options or {}
  local f={clock=0,world=world(),keys={},pad=nil,frames={},unloads={},calls={},blocks={},resources={},
    nextId=0,animation=nil,loaded=true,npcs={},wanted=options.wanted or 0,validActor=true,validNpc=true,
    drawCount=0,inputPolls=0,fail={},nativeCalls=0,profileLoads=0,authorization={authorized=true,storyMode=true,capability=true,transitioning=false,cleanup=true},agency={},tasks={},dispositions={},dispositionOwners={}}
  local function call(kind,...)
    f.calls[#f.calls+1]={kind=kind,args={...},at=f.clock}
    if f.fail[kind] then error('injected '..kind..' failure') end
  end
  local function token(kind,ttl)
    call(kind); f.nextId=f.nextId+1; local id=kind..'-'..f.nextId
    f.resources[id]={kind=kind,expires=f.clock+ttl}; return id
  end
  local function stop(id)
    call('stopResource',id)
    f.resources[id]=nil; return true
  end
  local vh={api=options.api==nil and 2 or options.api,exports=options.exports or {}}
  vh.version=function() if options.versionError then error('version error') end; return options.version or '0.16.0' end
  vh.log=function() if options.logError then error('log error') end end
  vh.on_frame=function(fn) if options.frameError then error('frame registration') end; f.frames[#f.frames+1]=fn end
  vh.on_unload=function(fn) if options.unloadError then error('unload registration') end; f.unloads[#f.unloads+1]=fn end
  vh.ticks=function() return f.clock end
  vh.key_down=function(key) f.inputPolls=f.inputPolls+1; if options.keyError then error('key error') end; return f.keys[key]==true end
  vh.pad=function() f.inputPolls=f.inputPolls+1; return f.pad end
  vh.block_input=function(key) f.blocks[#f.blocks+1]=key; call('block',key) end
  vh.anim={
    exists=function(dict) call('exists',dict); return not options.noDictionary end,
    request=function(dict) call('request',dict); return f.loaded end,
    loaded=function() return f.loaded end,
    release=function(dict) call('release',dict) end,
    play=function(ped,dict,clip,opts)
      call('animate',ped,dict,clip,clone(opts)); if options.playRejected then return false,'rejected' end
      assert(ped==f.world.player.entity and opts.duration>0 and opts.duration<12000)
      f.animation={dict=dict,clip=clip,expires=f.clock+opts.duration}; return true
    end,
    playing=function(ped,dict,clip) return f.animation~=nil and f.animation.dict==dict and f.animation.clip==clip end,
    stop=function(ped,dict,clip) assert(dict and clip,'clear-all tasks forbidden'); call('stopAnimation',ped,dict,clip)
      if f.animation and f.animation.dict==dict and f.animation.clip==clip then f.animation=nil end
    end,
  }
  vh.audio={
    play_at=function(name,at,range,opts)
      call('fileAudio',name,clone(opts)); if options.audioUnsupported then return nil,'unsupported' end
      return token('sound',20000)
    end,
    stop=stop,move=function(id,at) call('moveSound',id); return true end,
  }
  vh.draw={line=function(...) call('draw',...); f.drawCount=f.drawCount+1 end}
  vh.hud={subtitle=function(line,seconds) call('caption',line); return token('captionToken',seconds*1000) end,
    clear=function(id,kind) eq(kind,'subtitle'); return stop(id) end}
  vh.page=function() return {info=function() end} end
  vh.native_id=function(name) if name=='TEST::KNOWN' then return 1 end; return nil end
  vh.native=function(name,...) f.nativeCalls=f.nativeCalls+1; call('native',name,...); return true end
  vh.has=function(path)
    if options.hasFalse==path then return false end
    local value=vh
    for part in path:gmatch('[^.]+') do if type(value)~='table' then return false end; value=value[part] end
    return value~=nil
  end
  if options.missing then
    local group,leaf=options.missing:match('^(.-)%.(.*)$')
    if group then vh[group][leaf]=nil else vh[options.missing]=nil end
  end
  local function agencyToken(kind,s,n,ms,spec)
    call(kind,n.id,spec)
    if f.tasks[n.id] then return nil end
    local id=token(kind..'Token',ms)
    f.agency[id]={npcId=n.id,kind=kind,previous=f.dispositions[n.id],sessionId=s.id}; f.tasks[n.id]=id
    if kind=='hostile' then f.dispositions[n.id]='hostile';f.dispositionOwners[n.id]=id end
    return id
  end
  local function stopAgency(id)
    stop(id)
    local lease=f.agency[id]
    if lease then
      if f.tasks[lease.npcId]==id then f.tasks[lease.npcId]=nil end
      if f.dispositionOwners[lease.npcId]==id then
        if f.dispositions[lease.npcId]=='hostile' then f.dispositions[lease.npcId]=lease.previous end
        f.dispositionOwners[lease.npcId]=nil
      end
    end
    f.agency[id]=nil
  end
  local providers={
    world=function() if options.worldError then error('world read') end; return f.world end,
    sameActor=function(_,entity,id,epoch)
      return f.validActor and entity==f.world.player.entity and id==f.world.player.id and epoch==f.world.worldId
    end,
    project=function(pos) if options.badProjection then return 0/0,0/0 end; return .4+pos.x/10,.6-pos.z/10 end,
    visible=function() return not options.occluded end,
    nearby=function() call('nearby'); return f.npcs end,
    sameNpc=function() return f.validNpc end,
    hostile=function(s,n,w,ms,at,spec) return agencyToken('hostile',s,n,ms,spec) end,stopHostile=stopAgency,
    flee=function(s,n,w,ms,at,spec) return agencyToken('flee',s,n,ms,spec) end,stopFlee=stopAgency,
    clearAgency=function(sessionId)
      local failed=false
      for id,lease in pairs(f.agency) do if lease.sessionId==sessionId then
        local ok=pcall(stopAgency,id); if not ok then failed=true end
      end end
      if failed then error('partial agency cleanup') end
    end,
    record=function(s,n,w,ms) call('record',n.id); if options.recordUnsupported then return nil end; return token('recordToken',ms) end,
    stopRecord=stop,
    offend=function(s,n,w,ms) call('offend',n.id); return token('offenseToken',ms) end, stopOffense=stop,
    speak=function(s,n,line,ms) call('speech',n.id,line); if options.speechUnsupported then return nil end; return token('speechToken',ms) end,stopSpeech=stop,
    getWanted=function() return f.wanted end,
    raiseWanted=function(_,amount) call('wanted',amount); f.wanted=math.max(f.wanted,f.wanted+amount) end,
    trace=function(s) call('trace'); if not f.hit then return nil end; local h=clone(f.hit)
      h.sessionId=h.sessionId or s.id; h.worldId=h.worldId or s.worldId; return h
    end,
    contact=function(s,h,ms) call('contact',h.kind,ms); return token('contactToken',ms) end,stopContact=stop,
    splash=function(s,h,ms) call('splash',ms); return token('splashToken',ms) end,stopSplash=stop,
    contactReaction=function(s,n,w,ms) call('contactReaction',n.id); return token('reactionToken',ms) end,stopContactReaction=stop,
    startEmitter=function(s,w,ms) call('emitter',ms); return token('emitterToken',ms) end,
    updateEmitter=function() call('updateEmitter'); return true end,stopEmitter=stop,
    sound=function(s,phase,w,ms) call('nativeSound',phase); return token('nativeSoundToken',ms) end,stopSound=stop,
  }
  local profile={enabled=true,mappingSource='https://example.invalid/original-mock-contract',reviewedClothedAnimation=true,
    idleTaskHandoff=true,input={key='P',cancel='0x1B',controller={modifier='lb',button='rs'}},
    animation={start={dict='test-only-dict',clip='test-only-start'},loop={dict='test-only-dict',clip='test-only-loop'},
      ending={dict='test-only-dict',clip='test-only-end'}},stream={kind=options.emitter and 'native_emitter' or 'projected_arc'},
    sound={start='test-start.wav',loop='test-loop.wav',ending='test-end.wav'},providers=providers,
    finiteEmitterReviewed=true,npcTasksReviewed=true,originalSpeechReviewed=true,raiseOnlyWantedReviewed=true,
    finiteOwnedContactReviewed=true,localizedClothingReviewed=true,preservesExistingWetness=true,nativeSplashReviewed=true,
    nativeSoundReviewed=options.nativeSound==true}
  if options.change then options.change(profile,f,vh) end
  local mathCopy=clone(math); mathCopy.random=function() return options.sample or 0.5 end
  if options.smallIntegers then mathCopy.maxinteger=2147483647 end
  local env={_VERSION=options.luaVersion or 'Lua 5.4',math=mathCopy,string=string,table=table,type=type,pairs=pairs,
    ipairs=ipairs,pcall=pcall,tostring=tostring,error=error,assert=assert,tonumber=tonumber,select=select,next=next,vh=vh}
  if options.noHost then env.vh=false end
  local modules={}
  env.require=function(name)
    assert(name=='profile' or name:match('^tal%.[%w_]+$'),'module outside mod sandbox')
    if modules[name]==nil then
      if name=='profile' then f.profileLoads=f.profileLoads+1 end
      if name=='tal.authorization' and not options.productionAuthorization then
        modules[name]={read=function(host)
          local a=f.authorization
          return {allowed=host==vh and a.authorized==true and a.storyMode==true and a.capability==true and
            a.transitioning==false and f.world.mode=='offline_single_player',
            worldId=f.world.worldId,cleanup=host==vh and a.cleanup==true}
        end}
      elseif name=='profile' and not options.defaultProfile then modules[name]=profile
      else modules[name]=assert(loadfile(root..'/'..name:gsub('%.','/')..'.lua','t',env))(name) end
    end
    return modules[name]
  end
  setmetatable(env,{__index=function(_,key) error('unavailable sandbox global: '..tostring(key)) end,
    __newindex=function(_,key) error('unexpected global write: '..tostring(key)) end})
  local mod=assert(loadfile(root..'/main.lua','t',env))()
  f.nativeSweep=function(now)
    f.clock=now
    if type(now)=='number' then
      for id,item in pairs(f.resources) do if now>=item.expires then
        if f.agency[id] then stopAgency(id) else f.resources[id]=nil end
      end end
      if f.animation and now>=f.animation.expires then f.animation=nil end
    end
  end
  f.frame=function(now)
    f.nativeSweep(now)
    for _,fn in ipairs(f.frames) do fn() end
  end
  f.unload=function() for _,fn in ipairs(f.unloads) do fn('reload') end end
  f.count=function(kind) local n=0; for _,c in ipairs(f.calls) do if c.kind==kind then n=n+1 end end; return n end
  f.first=function(kind) for _,c in ipairs(f.calls) do if c.kind==kind then return c end end end
  f.resourcesLeft=function() local n=0; for _ in pairs(f.resources) do n=n+1 end; return n end
  f.begin=function()
    f.frame(0); f.keys.P=true; f.frame(16); f.keys.P=false; f.frame(32); f.frame(282)
    eq(mod.status().gameplay.state,'loop')
  end
  f.to=function(t)
    local at=f.clock
    while at<t do at=math.min(t,at+100); f.frame(at) end
  end
  f.host,f.profile,f.require=vh,profile,env.require
  return mod,f
end

if arg[2]=='--demo' then
  print('Take a Leak: offline Lua gameplay demo (original fake host, no game)')
  local m,f=boot({speechUnsupported=true,change=function(p)
    p.npcAgencyReviewed=true; p.hostilityReviewed=true; p.fleeReviewed=true
  end})
  f.npcs={npc('a'),npc('victim-1'),npc('b'),npc('cop',{role='police'})}
  f.begin()
  print('P press simulated -> animated start -> loop + clothed stylized arc')
  print('Stream duration: '..m.status().gameplay.streamDurationMs..' ms')
  f.to(7600)
  eq(m.status().gameplay.reason,'completed'); eq(f.resourcesLeft(),0)
  print('Animated phases: '..f.count('animate')..'; sound phases: '..f.count('fileAudio'))
  print('Civilian recordings: '..f.count('record')..'; caption fallback: '..f.count('caption'))
  print('Mock hostile reactions: '..f.count('hostile')..'; fleeing: '..f.count('flee')..'; disgust: '..f.count('offend'))
  print('Mock wanted level: '..f.wanted..'; wanted increases: '..f.count('wanted'))
  print('Completed; resources remaining: '..f.resourcesLeft())
  return
end

test('shipped default profile executes Lua core but cannot mutate a game',function()
  local m,f=boot({defaultProfile=true}); f.frame(0); f.keys.P=true; f.frame(16)
  eq(m.status().compatible,true); eq(m.status().coreExecuted,true); eq(m.status().configured,false)
  eq(f.count('animate'),0); eq(f.count('block'),0); eq(f.nativeCalls,0)
end)
test('configured main entrypoint performs all three animated phases and finite stream',function()
  local m,f=boot(); f.begin(); local duration=m.status().gameplay.streamDurationMs; eq(duration,6750)
  eq(f.drawCount,14); eq(f.count('animate'),2)
  f.to(282+duration); eq(m.status().gameplay.state,'ending')
  f.to(282+duration+250); eq(m.status().gameplay.reason,'completed'); eq(f.count('animate'),3)
  eq(f.resourcesLeft(),0); eq(f.animation,nil); eq(f.count('release'),1)
  eq(m.status().runtimeValidated,false); eq(m.status().playable,false)
end)
test('uniform duration covers every 5500..8000 ms bucket exactly',function()
  for i=0,2500 do
    local m,f=boot({sample=(i+0.25)/2501}); f.frame(0); f.keys.P=true; f.frame(16)
    eq(m.status().gameplay.streamDurationMs,5500+i); f.unload()
  end
end)
for _,sample in ipairs({-0.1,1,math.huge,0/0}) do test('invalid random sample cannot start presentation '..tostring(sample),function()
  local m,f=boot({sample=sample}); f.frame(0); f.keys.P=true; f.frame(16)
  eq(f.count('animate'),0); eq(m.status().gameplay.reason,'adapter_error')
end) end
for _,version in ipairs({'0.15.0','0.16.1','0.31.0','v0.16.0','unknown'}) do test('unchecked version remains inert '..version,function()
  local m,f=boot({version=version}); eq(m.status().compatible,false); eq(#f.frames,0)
  eq(f.profileLoads,0)
end) end
for _,api in ipairs({0,1,3,'2'}) do test('wrong Lua API remains inert '..tostring(api),function()
  local m,f=boot({api=api}); eq(m.status().compatible,false); eq(#f.frames,0)
end) end
for _,name in ipairs({'version','has','log','on_frame','on_unload','ticks'}) do test('missing host function '..name,function()
  local m,f=boot({missing=name}); eq(m.status().compatible,false); eq(#f.frames,0)
end) end
for _,options in ipairs({{noHost=true},{smallIntegers=true},{luaVersion='Lua 5.3'},{hasFalse='on_frame'},
  {versionError=true},{frameError=true},{unloadError=true}}) do test('invalid host environment is stopped '..tostring(passed),function()
    local m,f=boot(options); eq(m.status().compatible,false); eq(f.count('animate'),0)
end) end
for _,field in ipairs({'paused','cutscene','missionLocked','menuOpen','typing'}) do
  for _,value in ipairs({true,'unknown'}) do test('world guard '..field..'='..tostring(value),function()
    local m,f=boot(); f.world[field]=value; f.frame(0); f.keys.P=true; f.frame(16); eq(f.count('animate'),0); eq(f.count('block'),0)
  end) end
end
for _,field in ipairs({'inVehicle','ragdoll','falling','swimming','climbing','inCombat','aiming','sprinting','arrested'}) do
  test('active interaction cancels for '..field,function()
    local m,f=boot(); f.begin(); f.world.player[field]=true; f.frame(300)
    eq(m.status().gameplay.state,'cooldown'); eq(f.resourcesLeft(),0); eq(f.animation,nil)
  end)
  test('missing safety fact blocks '..field,function()
    local m,f=boot(); f.world.player[field]=nil; f.frame(0); f.keys.P=true; f.frame(16); eq(f.count('request'),0)
  end)
end
for _,field in ipairs({'ready','controlsAvailable','focused'}) do test('missing positive world fact '..field,function()
  local m,f=boot(); f.world[field]=nil; f.frame(0); f.keys.P=true; f.frame(16); eq(f.count('request'),0)
end) end
for _,change in ipairs({function(w) w.mode='online' end,function(w) w.player.character='lucia' end,
  function(w) w.player.alive=false end,function(w) w.player.onFoot=false end,
  function(w) w.player.taskIdle=false end,function(w) w.player.taskSafe=nil end,
  function(w) w.player.position.x=0/0 end}) do test('protected state cannot acquire player '..tostring(passed),function()
  local m,f=boot(); change(f.world); f.frame(0); f.keys.P=true; f.frame(16); eq(f.count('request'),0)
end) end
test('world provider failure produces unknown safety, no input consumption',function()
  local m,f=boot({worldError=true}); f.frame(0); f.keys.P=true; f.frame(16); eq(f.count('block'),0)
end)
test('initial held key, releases and held input never auto-repeat',function()
  local m,f=boot(); f.keys.P=true; f.frame(0); f.frame(16); eq(f.count('request'),0)
  f.keys.P=false; f.frame(32); eq(f.count('request'),0); f.keys.P=true; f.frame(48)
  f.frame(64); f.frame(320); eq(f.count('request'),1); eq(m.status().gameplay.state,'loop')
end)
test('P toggles cancellation and Escape cancels with full cleanup',function()
  for _,key in ipairs({'P','0x1B'}) do
    local m,f=boot(); f.begin(); f.keys[key]=true; f.frame(300)
    eq(m.status().gameplay.reason,'cancelled'); eq(f.resourcesLeft(),0); eq(f.animation,nil)
  end
end)
test('cooldown and debounce prevent repeated acquisition',function()
  local m,f=boot(); f.begin(); f.keys.P=true; f.frame(300); f.keys.P=false; f.frame(316)
  f.keys.P=true; f.to(3200); eq(f.count('request'),1)
  f.frame(3400); eq(f.count('request'),1); f.keys.P=false; f.frame(3420); f.keys.P=true; f.frame(3440)
  eq(f.count('request'),2)
end)
test('keyboard configuration uses its actual selected keys',function()
  local m,f=boot({change=function(p) p.input.key='G'; p.input.cancel='H' end})
  f.frame(0); f.keys.P=true; f.frame(16); eq(f.count('request'),0); f.keys.G=true; f.frame(32)
  eq(f.count('request'),1); eq(f.blocks[#f.blocks],'G')
end)
test('failed input consumption prevents all activation',function()
  local m,f=boot(); f.frame(0); f.fail.block=true; f.keys.P=true; f.frame(16)
  eq(f.count('request'),0); eq(m.readInput().activate,false)
end)
test('missing block API and key read failure cannot activate',function()
  for _,options in ipairs({{missing='block_input'},{keyError=true}}) do
    local m,f=boot(options); f.frame(0); f.keys.P=true; f.frame(16); eq(f.count('request'),0)
  end
end)
test('LB/R3 is recognized as unsupported and never consumed',function()
  local m,f=boot(); f.pad={lb=false,rs=false}; f.frame(0); f.pad.lb=true; f.frame(16); f.pad.rs=true; f.frame(32)
  eq(m.status().capabilities.controllerCandidateConsume,false); eq(f.count('request'),0); eq(f.count('block'),0)
end)
test('documentably blockable controller chord requires modifier then button',function()
  local m,f=boot({change=function(p) p.input.controller={modifier='up',button='a'} end})
  f.pad={up=false,a=false}; f.frame(0); f.pad.up=true; f.frame(16); eq(f.count('request'),0)
  f.pad.a=true; f.frame(32); eq(f.count('request'),1); f.frame(48); eq(f.count('request'),1)
  eq(f.blocks[#f.blocks],'pad'); f.pad.up=false; f.pad.a=false; f.frame(64); eq(f.count('request'),1)
end)
test('controller simultaneous chord, button-first and reconnect-held do not start',function()
  for _,order in ipairs({'simultaneous','button-first','reconnect'}) do
    local m,f=boot({change=function(p) p.input.controller={modifier='up',button='a'} end})
    f.pad={up=false,a=false}; f.frame(0)
    if order=='button-first' then f.pad.a=true; f.frame(16); f.pad.up=true
    elseif order=='reconnect' then f.pad=nil; f.frame(16); f.pad={up=true,a=true}
    else f.pad={up=true,a=true} end
    f.frame(32); f.frame(48); eq(f.count('request'),0)
  end
end)
test('context loss requires release before reactivation',function()
  local m,f=boot(); f.frame(0); f.world.menuOpen=true; f.keys.P=true; f.frame(16)
  f.world.menuOpen=false; f.frame(32); eq(f.count('request'),0)
  f.keys.P=false; f.frame(48); f.keys.P=true; f.frame(64); eq(f.count('request'),1)
end)
test('asset timeout and missing dictionary leave no resources',function()
  local m,f=boot(); f.loaded=false; f.frame(0); f.keys.P=true; f.frame(16); f.keys.P=false; f.to(2600)
  eq(m.status().gameplay.reason,'asset_timeout'); eq(f.resourcesLeft(),0); eq(f.count('release'),1)
  local m2,f2=boot({noDictionary=true}); f2.frame(0); f2.keys.P=true; f2.frame(16); eq(f2.count('animate'),0)
end)
test('task acquisition is checked again after asynchronous loading',function()
  local m,f=boot(); f.loaded=false; f.frame(0); f.keys.P=true; f.frame(16); f.keys.P=false
  f.world.player.taskIdle=false; f.loaded=true; f.frame(32); eq(f.count('animate'),0)
end)
test('interrupted own animation does not clear a replacement task',function()
  local m,f=boot(); f.begin(); f.animation={dict='other-mod',clip='other-task',expires=99999}; f.frame(300)
  eq(m.status().gameplay.reason,'animation_interrupted'); eq(f.animation.clip,'other-task'); eq(f.count('animate'),2)
end)
test('interruption on loop deadline never clears replacement tasks',function()
  local m,f=boot(); f.begin(); f.to(6900); f.animation={dict='other',clip='other',expires=99999}; f.frame(7032)
  eq(f.count('animate'),2); eq(f.animation.clip,'other'); eq(f.resourcesLeft(),0)
end)
test('world/actor generation changes never mutate a reused ped',function()
  for _,change in ipairs({function(w) w.worldId='world-2' end,function(w) w.player.id='jason-2' end,
    function(w) w.player.entity=202 end}) do
    local m,f=boot(); f.begin(); local before=f.count('stopAnimation'); change(f.world); f.frame(300)
    eq(m.status().gameplay.reason,'actor_or_world_changed'); eq(f.count('stopAnimation'),before); eq(f.resourcesLeft(),0)
  end
end)
for _,clock in ipairs({-1,math.huge,'16',0/0}) do test('invalid clock stops owned resources '..tostring(clock),function()
  local m,f=boot(); f.begin(); f.frame(clock); eq(m.status().disposed,true); eq(f.resourcesLeft(),0)
end) end
test('regressing clock and long frame gap clean up',function()
  local m,f=boot(); f.begin(); f.frame(281); eq(m.status().disposed,true); eq(f.resourcesLeft(),0)
  local m2,f2=boot(); f2.begin(); f2.frame(1500); eq(m2.status().gameplay.reason,'frame_gap'); eq(f2.resourcesLeft(),0)
end)
test('scoped cleanup tries every owner and retries failed stops',function()
  local m,f=boot(); f.begin(); f.fail.stopResource=true; f.keys.P=true; f.frame(300)
  eq(m.status().gameplay.state,'faulted'); eq(f.animation,nil); eq(f.count('release'),1)
  f.fail.stopResource=false; f.frame(316); eq(f.resourcesLeft(),0); eq(m.status().gameplay.state,'faulted')
end)
test('unload is idempotent and retained callbacks remain inert',function()
  local m,f=boot(); f.begin(); f.unload(); f.unload(); f.frame(300)
  eq(m.status().disposed,true); eq(f.resourcesLeft(),0); eq(f.animation,nil); eq(f.host.exports.take_a_leak_status,nil)
end)
test('foreign/replaced status exports are preserved',function()
  local foreign=function() end; local m,f=boot({exports={take_a_leak_status=foreign}}); f.unload(); eq(f.host.exports.take_a_leak_status,foreign)
  local m2,f2=boot(); f2.host.exports.take_a_leak_status=foreign; f2.unload(); eq(f2.host.exports.take_a_leak_status,foreign)
end)
test('status snapshots cannot change profile capability gates',function()
  local m,f=boot({defaultProfile=true}); local s=m.status(); s.configured=true; s.capabilities.safety=true
  eq(m.status().configured,false); eq(m.getCapabilities().safety,false)
end)
test('civilian recording, speech and witnesses are distinct and deduplicated',function()
  local m,f=boot(); f.npcs={npc('a'),npc('b'),npc('a')}; f.begin(); f.to(1600)
  eq(f.count('record'),2); eq(f.count('speech'),2); eq(f.count('caption'),0)
  f.unload(); eq(f.resourcesLeft(),0)
end)
test('unsupported recording/speech falls back to owned caption and offense',function()
  local m,f=boot({recordUnsupported=true,speechUnsupported=true}); f.npcs={npc('a')}; f.begin(); f.to(900)
  eq(f.count('record'),1); eq(f.count('speech'),1); eq(f.count('caption'),1); eq(f.count('offend'),1)
  f.unload(); eq(f.resourcesLeft(),0)
end)
for _,changes in ipairs({{canSeePlayer=false},{missionProtected=true},{alive=false},{human=false},{isPlayer=true},
  {position={x=13,y=0,z=0}},{role='unknown'}}) do test('invalid bystander is ignored '..tostring(passed),function()
  local m,f=boot(); f.npcs={npc('invalid',changes)}; f.begin(); eq(f.count('record'),0); eq(f.count('wanted'),0)
end) end
test('configured radius and civilian budget apply independently of cop witness',function()
  local m,f=boot({change=function(p) p.settings={radius=2,maxNpcs=1} end})
  f.npcs={npc('a'),npc('b'),npc('cop',{role='police'})}; f.begin()
  eq(f.count('record'),1); eq(f.wanted,1); eq(f.count('wanted'),1)
end)
test('cop visibility/distance gate and never lower an existing wanted rating',function()
  for _,rating in ipairs({0,1,3,5}) do
    local m,f=boot({wanted=rating}); f.npcs={npc('cop',{role='police'})}; f.begin(); f.to(2000)
    eq(f.wanted,math.max(1,rating)); eq(f.count('wanted'),rating==0 and 1 or 0)
  end
  local m,f=boot(); f.npcs={npc('cop',{role='police',canSeePlayer=false})}; f.begin(); eq(f.wanted,0)
end)
test('partial optional reaction failures are attempted only once',function()
  local m,f=boot(); f.npcs={npc('a'),npc('cop',{role='police'})}; f.fail.record=true; f.fail.wanted=true
  f.begin(); f.to(2000); eq(f.count('record'),1); eq(f.count('wanted'),1); eq(m.status().gameplay.state,'loop')
end)
test('stale NPC generation prevents task mutations',function()
  local m,f=boot(); f.npcs={npc('a')}; f.validNpc=false; f.begin(); eq(f.count('record'),0); eq(f.count('speech'),0)
end)
test('stale officer generation cannot raise wanted level',function()
  local m,f=boot(); f.npcs={npc('cop',{role='police'})}; f.validNpc=false; f.begin(); eq(f.wanted,0)
end)
test('audio phases use local file SDK, never claim native sound',function()
  local m,f=boot(); f.begin(); eq(m.getCapabilities().nativeStreamSound,false); eq(m.getCapabilities().fileAudio,true)
  f.to(7600); eq(f.count('fileAudio'),3); eq(f.resourcesLeft(),0)
  for _,c in ipairs(f.calls) do if c.kind=='fileAudio' then eq(c.args[2].loop,false) end end
end)
test('configured native sound lifecycle supersedes file playback',function()
  local m,f=boot({nativeSound=true}); f.begin(); f.to(7600); eq(f.count('nativeSound'),3); eq(f.count('fileAudio'),0); eq(f.resourcesLeft(),0)
end)
test('missing sound is optional and path traversal is never passed to file SDK',function()
  local m,f=boot({audioUnsupported=true}); f.begin(); eq(m.status().gameplay.state,'loop')
  local m2,f2=boot({change=function(p) p.sound={start='../escape.wav',loop='CON.wav',ending='LPT1.wav'} end})
  f2.begin(); f2.to(7300); eq(f2.count('fileAudio'),0)
end)
test('occluded/invalid projection does not draw through walls',function()
  for _,options in ipairs({{occluded=true},{badProjection=true}}) do local m,f=boot(options); f.begin(); eq(f.drawCount,0) end
end)
test('configured finite native emitter starts once and stops on cancel',function()
  local m,f=boot({emitter=true}); f.begin(); f.to(1000); eq(f.count('emitter'),1); eq(f.drawCount,0)
  f.keys.P=true; f.frame(1016); eq(f.resourcesLeft(),0); eq(m.getCapabilities().nativeParticles,true)
end)
test('unreviewed emitters and animation mappings cannot enable gameplay',function()
  for _,mutate in ipairs({function(p) p.finiteEmitterReviewed=false end,function(p) p.reviewedClothedAnimation=false end,
    function(p) p.animation.loop.clip=nil end,function(p) p.idleTaskHandoff=false end}) do
    local m,f=boot({emitter=true,change=mutate}); f.frame(0); f.keys.P=true; f.frame(16); eq(f.count('request'),0)
  end
end)
local function hit(kind)
  return {complete=true,matchesVisibleStream=true,kind=kind or 'ground',position={x=1,y=0,z=0},normal={x=0,y=0,z=1}}
end
test('ground contact is rate limited, finite and cleared on cancel',function()
  local m,f=boot(); f.hit=hit(); f.begin(); f.to(2282)
  assert(f.count('trace')<=22); assert(f.count('contact')<=5); eq(f.count('contact'),f.count('splash'))
  f.unload(); eq(f.resourcesLeft(),0)
end)
test('contact target reaction is distinct from bystander response and deduplicated',function()
  local m,f=boot(); local n=npc('target'); f.npcs={n}; f.hit=hit('npc'); f.hit.npc=n; f.hit.visibleClothing=true
  f.begin(); f.to(1200); eq(f.count('contactReaction'),1); eq(f.count('record'),0); assert(f.count('contact')>0)
end)
for _,change in ipairs({function(h) h.complete=false end,function(h) h.matchesVisibleStream=false end,
  function(h) h.sessionId='stale' end,function(h) h.worldId='stale' end,function(h) h.position.x=100 end,
  function(h) h.kind='vehicle' end,function(h) h.kind='npc'; h.npc=npc('protected',{missionProtected=true}); h.visibleClothing=true end,
  function(h) h.kind='npc'; h.npc=npc('hidden'); h.visibleClothing=false end}) do test('invalid contact rejected '..tostring(passed),function()
    local m,f=boot(); f.hit=hit(); change(f.hit); f.begin(); eq(f.count('contact'),0); eq(f.count('contactReaction'),0)
end) end
test('clothing contact needs localized effects and existing-wetness ownership',function()
  for _,field in ipairs({'localizedClothingReviewed','preservesExistingWetness'}) do
    local m,f=boot({change=function(p) p[field]=false end}); f.hit=hit('npc'); f.hit.npc=npc('a'); f.hit.visibleClothing=true
    f.begin(); eq(f.count('contact'),0)
  end
end)
test('invisible projected stream cannot create contact effects',function()
  local m,f=boot({occluded=true}); f.hit=hit(); f.begin()
  eq(f.count('trace'),0); eq(f.count('contact'),0)
end)
test('stale clothing target cannot receive wetness or a contact task',function()
  local m,f=boot(); f.hit=hit('npc'); f.hit.npc=npc('stale'); f.hit.visibleClothing=true
  f.validNpc=false; f.begin(); eq(f.count('contact'),0); eq(f.count('contactReaction'),0)
end)
test('degenerate contact normal cannot create an effect',function()
  local m,f=boot(); f.hit=hit(); f.hit.normal={x=0,y=0,z=0}; f.begin(); eq(f.count('contact'),0)
end)
for _,kind in ipairs({'request','animate','draw','emitter','release','stopAnimation'}) do
  test('partial SDK failure cleans up or blocks restart: '..kind,function()
    local m,f=boot({emitter=kind=='emitter'})
    if kind=='release' or kind=='stopAnimation' then
      f.begin(); f.fail[kind]=true; f.keys.P=true; f.frame(300)
      eq(m.status().gameplay.state,'faulted'); f.fail[kind]=false; f.frame(316)
    else
      f.fail[kind]=true; f.frame(0); f.keys.P=true; f.frame(16); f.keys.P=false; f.frame(32); f.frame(282)
    end
    eq(f.resourcesLeft(),0)
    if kind~='stopAnimation' then eq(f.animation,nil) end
  end)
end
test('all contact lifetime arguments are finite and within session remainder',function()
  local m,f=boot(); f.hit=hit(); f.begin(); f.to(7031)
  for _,c in ipairs(f.calls) do if c.kind=='contact' then assert(c.args[2]>0 and c.args[2]<=1200) end end
  f.to(7600); eq(f.resourcesLeft(),0)
end)
test('symbolic binder validates known names and literal/reference arguments',function()
  local m,f=boot(); local N=f.require('tal.native')
  local fn=N.bind(f.host,{name='TEST::KNOWN',source='https://example.invalid/documentation',args={{ref='ped'},{value=false}}})
  eq(fn({ped=101,worldId=f.world.worldId}),true); eq(f.nativeCalls,1); eq(f.first('native').args[2],101); eq(f.first('native').args[3],false)
  assert(not pcall(fn,{}))
  for _,name in ipairs({'TEST::MISSING',123,'_UNNAMED::_0x123'}) do
    assert(not pcall(N.bind,f.host,{name=name,source='https://example.invalid/documentation',args={}}))
  end
end)
test('2,000 mixed frames preserve bounded resources and cleanup',function()
  local m,f=boot(); f.npcs={npc('a'),npc('a'),npc('cop',{role='police'})}
  for i=0,1999 do
    f.keys.P=i%231==2 or i%231==3; f.world.paused=i%509==500
    f.frame(i*16); assert(f.resourcesLeft()<=128)
  end
  f.unload(); eq(f.resourcesLeft(),0); eq(f.animation,nil)
end)

local function policy(cfg)
  local m,f=boot({defaultProfile=true}); local R=f.require('tal.reactions')
  local c={seed=1337,encounterId=1,worldId='mock-world-1',playerId='player'}
  for k,v in pairs(cfg or {}) do c[k]=v end
  return R.new(c),R
end
local supported={hostile=true,flee=true,record=true,disgust=true}
local function enableAgency(p) p.npcAgencyReviewed=true; p.hostilityReviewed=true; p.fleeReviewed=true end
for _,probability in ipairs({0,1}) do for _,event in ipairs({'witness','contact'}) do
  test('exact hostility probability '..probability..' for '..event,function()
    for i=1,100 do
      local p=policy({witnessProbability=probability,victimProbability=probability})
      local result=p:resolve(npc('prob-'..i),event,0,supported,true,true)
      eq(result.action=='hostile',probability==1)
    end
  end)
end end
test('seeded Lua frequencies and UTF-8 vectors match portable implementation',function()
  local p,R=policy();local w,v=0,0
  for i=0,9999 do local r=R.actorRoll(1337,1,'mock-world-1','civilian-'..i)
    if r<.3 then w=w+1 end; if r<.6 then v=v+1 end
  end
  eq(w,3005);eq(v,5991)
  eq(R.actorRoll(1337,1,'mock-world-1','a'),0.013587058521807194)
  eq(R.actorRoll(1337,1,'mock-world-1','Unicode-å'),0.21351745421998203)
end)
test('Lua contact escalation reuses the roll and respects an active recording lease',function()
  local p=policy();local n=npc('victim-1')
  local a=p:resolve(n,'witness',0,{hostile=true,record=true},true,true);eq(a.action,'record')
  eq(p:resolve(n,'contact',100,supported,true,true).action,nil)
  local b=p:resolve(n,'contact',3000,supported,true,true);eq(b.action,'hostile');eq(a.roll,b.roll)
  eq(p:resolve(n,'contact',7000,supported,true,true).action,nil);eq(p:hostileCount(),1)
end)
test('resolved hostility cannot be rerolled by victim escalation or repeated frames',function()
  local p=policy({witnessProbability=1});local n=npc('a')
  eq(p:resolve(n,'witness',0,supported,true,true).action,'hostile')
  for i=1,100 do eq(p:resolve(n,'contact',4000+i,supported,true,true).action,nil) end
  eq(p:hostileCount(),1)
end)
test('Lua policy excludes unperceived events, cops, mission entities and existing hostiles',function()
  for _,changes in ipairs({{canSeePlayer=false},{witnessedAct=false},{missionProtected=true},
    {isPlayer=true},{role='police'},{role='hostile'}}) do
    local p=policy();eq(p:resolve(npc('a',changes),'witness',0,supported,true,true),nil);eq(p:has('a'),false)
  end
  local p=policy();eq(p:resolve(npc('a'),'witness',0,supported,true,false),nil)
  eq(p:resolve(npc('a',{perceivedContact=false}),'contact',0,supported,true,true),nil)
  eq(p:resolve(npc('a',{canSeePlayer=false,canIdentifySource=false}),'contact',0,supported,true,true),nil)
end)
test('Lua active or unknown task/context flags veto NPC task changes',function()
  for _,changes in ipairs({{taskAvailable=false},{reactionAllowed=false},{taskAvailable='unknown'}}) do
    local p=policy({witnessProbability=1});eq(p:resolve(npc('a',changes),'witness',0,supported,true,true).action,nil)
    eq(p:hostileCount(),0)
  end
end)
test('Lua cap covers the whole encounter and nonhostile alternatives stay distinct',function()
  local p=policy({witnessProbability=1});local hostile=0
  for i=0,99 do local r=p:resolve(npc('crowd-'..i),'witness',i*4000,supported,true,true)
    if r.action=='hostile' then hostile=hostile+1 end
  end;eq(hostile,1)
  local choices={}
  for i=0,99 do local q=policy({witnessProbability=0});local n=npc('actor-'..i)
    choices[q:resolve(n,'witness',0,supported,true,true).action]=true
    eq(q:resolve(n,'witness',5000,supported,true,true).action,nil)
  end
  eq(choices.record,true);eq(choices.disgust,true);eq(choices.flee,true)
  local q=policy({witnessProbability=1,maxHostile=0})
  assert(q:resolve(npc('a'),'witness',0,supported,true,true).action~='hostile')
end)
test('Lua entry point requests only one scoped hostile reaction in a crowd',function()
  local m,f=boot({change=function(p) enableAgency(p);p.settings={witnessHostilityProbability=1} end})
  for i=1,12 do f.npcs[i]=npc('crowd-'..i) end;f.npcs[13]=npc('cop',{role='police'})
  f.dispositions['crowd-1']='calm';f.begin();f.to(1200)
  eq(f.count('hostile'),1);eq(f.wanted,1);eq(f.count('wanted'),1)
  local spec=f.first('hostile').args[2];eq(spec.respectExistingTasks,true);eq(spec.forceDamage,false);eq(spec.allowWeapons,false)
  f.keys.P=true;f.frame(1216);eq(f.resourcesLeft(),0);eq(next(f.tasks),nil);eq(f.dispositions['crowd-1'],'calm')
end)
test('Lua direct victim default is 60 percent and uses the same actor sample',function()
  local m,f=boot({change=enableAgency});f.hit=hit('npc');f.hit.npc=npc('victim-1');f.hit.visibleClothing=true
  f.begin();f.to(900);eq(f.count('hostile'),1);eq(f.count('contactReaction'),0)
  f.unload();eq(next(f.tasks),nil);eq(f.resourcesLeft(),0)
end)
test('Lua victim escalation waits until the owned recording task ends',function()
  local m,f=boot({change=function(p) enableAgency(p);p.fleeReviewed=false;p.providers.offend=nil end})
  local n=npc('victim-1');f.npcs={n};f.begin();eq(f.count('record'),1)
  f.hit=hit('npc');f.hit.npc=n;f.hit.visibleClothing=true;f.to(1800);eq(f.count('hostile'),0)
  f.to(3500);eq(f.count('hostile'),1);f.unload();eq(f.resourcesLeft(),0)
end)
test('Lua SDK hostility requires both reviewed capability and scoped cleanup',function()
  for _,change in ipairs({function(p) p.hostilityReviewed=false end,function(p) p.providers.stopHostile=nil end,
    function(p) p.npcAgencyReviewed=false end,function(p) p.providers.clearAgency=nil end}) do
    local m,f=boot({change=function(p) enableAgency(p);p.settings={witnessHostilityProbability=1};change(p) end})
    f.npcs={npc('a')};f.begin();eq(f.count('hostile'),0);eq(m.getCapabilities().hostility,false)
  end
end)
test('Lua actor agency vetoes task replacement and police never use hostility',function()
  local m,f=boot({change=function(p) enableAgency(p);p.settings={witnessHostilityProbability=1} end})
  f.npcs={npc('busy',{taskAvailable=false}),npc('unknown',{reactionAllowed='unknown'}),npc('cop',{role='police'})}
  f.begin();eq(f.count('hostile'),0);eq(f.count('record'),0);eq(f.count('offend'),0);eq(f.wanted,1)
end)
test('Lua partially failed hostile dispatch is not replayed',function()
  local m,f=boot({change=function(p) enableAgency(p);p.settings={witnessHostilityProbability=1} end})
  f.npcs={npc('a')};f.fail.hostile=true;f.begin();f.to(1200);eq(f.count('hostile'),1)
  f.unload();eq(f.resourcesLeft(),0)
end)
test('Lua cleanup preserves a foreign task/disposition that replaced its own',function()
  local m,f=boot({change=function(p) enableAgency(p);p.settings={witnessHostilityProbability=1} end})
  f.npcs={npc('a')};f.begin();f.tasks.a='foreign';f.dispositions.a='foreign';f.unload()
  eq(f.tasks.a,'foreign');eq(f.dispositions.a,'foreign');eq(f.resourcesLeft(),0)
  local m2,f2=boot({change=function(p) enableAgency(p);p.settings={witnessHostilityProbability=1} end})
  f2.npcs={npc('a')};f2.begin();f2.tasks.a='foreign';f2.unload()
  eq(f2.tasks.a,'foreign');eq(f2.dispositions.a,nil)
end)
test('Lua cleanup backstop removes a hostile start that threw before returning its token',function()
  local m,f=boot({change=function(p)
    enableAgency(p);p.settings={witnessHostilityProbability=1}
    local original=p.providers.hostile
    p.providers.hostile=function(...) original(...); error('after acquiring owned lease') end
  end})
  f.npcs={npc('a')};f.begin();f.to(900);eq(f.count('hostile'),1)
  f.unload();eq(f.resourcesLeft(),0);eq(next(f.tasks),nil);eq(f.dispositions.a,nil)
end)
test('Lua native watchdog expires hostility without a script frame',function()
  local m,f=boot({change=function(p) enableAgency(p);p.settings={witnessHostilityProbability=1} end})
  f.npcs={npc('a')};f.begin();f.nativeSweep(4000);eq(next(f.tasks),nil);eq(f.dispositions.a,nil)
end)

test('production authorizer rejects enabled profiles and user-confirmed offline claims',function()
  local m,f=boot({productionAuthorization=true,change=function(p)
    p.userConfirmedAuthorized=true;p.authorization={authorized=true,mode='offline_single_player'}
    p.providers.world=function() error('must not query gameplay before host authorization') end
  end})
  f.frame(0);f.keys.P=true;f.frame(16)
  eq(m.status().configured,false);eq(m.getCapabilities().executionAuthorized,false)
  eq(f.count('request'),0);eq(f.count('animate'),0);eq(f.count('draw'),0);eq(f.count('fileAudio'),0);eq(f.count('block'),0)
  eq(f.inputPolls,0)
end)
test('production symbolic native helper cannot use a user/profile claim as authorization',function()
  local m,f=boot({productionAuthorization=true});local N=f.require('tal.native')
  local call=N.bind(f.host,{name='TEST::KNOWN',source='https://example.invalid/documented-mock',args={}})
  assert(not pcall(call,{}));eq(f.nativeCalls,0)
end)
for _,mode in ipairs({'online','unknown'}) do test('Lua '..mode..' transition permits only safe owned cleanup',function()
  local m,f=boot();f.begin();local before=#f.calls;local polls=f.inputPolls;f.world.mode=mode;f.frame(300)
  eq(f.inputPolls,polls)
  eq(f.resourcesLeft(),0)
  for i=before+1,#f.calls do local kind=f.calls[i].kind
    assert(kind=='stopResource' or kind=='stopAnimation' or kind=='release',kind)
  end
  before=#f.calls;f.frame(316);eq(#f.calls,before)
end) end
for _,field in ipairs({'authorized','storyMode','capability','transitioning'}) do test('Lua live authorization field loss: '..field,function()
  local m,f=boot();f.begin();local before=#f.calls;f.authorization[field]=field=='transitioning';f.frame(300)
  eq(f.resourcesLeft(),0)
  for i=before+1,#f.calls do local k=f.calls[i].kind;assert(k=='stopResource' or k=='stopAnimation' or k=='release',k) end
end) end
test('Lua authorization loss during drawing prevents the next native/effect call',function()
  local m,f=boot({change=function(p,f,vh)
    local original=vh.draw.line;vh.draw.line=function(...) original(...);f.authorization.capability=false end
  end})
  f.frame(0);f.keys.P=true;f.frame(16);f.keys.P=false;f.frame(32);f.frame(282)
  eq(f.count('draw'),1);eq(f.count('nearby'),0);eq(f.resourcesLeft(),0)
end)
test('Lua unavailable cleanup authorization leaves finite resources pending instead of touching a new context',function()
  local m,f=boot();f.begin();f.authorization.capability=false;f.authorization.cleanup=false
  local before=#f.calls;f.frame(300);eq(#f.calls,before);eq(m.status().gameplay.state,'faulted')
  f.authorization.cleanup=true;f.frame(316);eq(f.resourcesLeft(),0)
end)
test('Lua authorization revoked inside wanted read blocks the next provider dispatch',function()
  local m,f=boot({change=function(p,f)
    local original=p.providers.getWanted
    p.providers.getWanted=function(...) local value=original(...);f.authorization.capability=false;return value end
  end})
  f.npcs={npc('cop',{role='police'})};f.begin();eq(f.count('wanted'),0);eq(f.wanted,0)
end)
test('Lua symbolic native mapper rejects a missing or replaced world scope',function()
  local m,f=boot();local fn=f.require('tal.native').bind(f.host,
    {name='TEST::KNOWN',source='https://example.invalid/documentation',args={}})
  assert(not pcall(fn,{}));assert(not pcall(fn,{worldId='stale-world'}));eq(f.nativeCalls,0)
end)
print('SDK_TESTS passed='..passed..' failed='..failed)
if failed>0 then os.exit(1) end
