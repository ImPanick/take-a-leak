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
    missionProtected=false,canSeePlayer=true,role='bystander'}
  for k,v in pairs(changes or {}) do n[k]=v end; return n
end
local function boot(options)
  options=options or {}
  local f={clock=0,world=world(),keys={},pad=nil,frames={},unloads={},calls={},blocks={},resources={},
    nextId=0,animation=nil,loaded=true,npcs={},wanted=options.wanted or 0,validActor=true,validNpc=true,
    drawCount=0,fail={},nativeCalls=0,profileLoads=0}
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
  vh.key_down=function(key) if options.keyError then error('key error') end; return f.keys[key]==true end
  vh.pad=function() return f.pad end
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
  local providers={
    world=function() if options.worldError then error('world read') end; return f.world end,
    sameActor=function(_,entity,id,epoch)
      return f.validActor and entity==f.world.player.entity and id==f.world.player.id and epoch==f.world.worldId
    end,
    project=function(pos) if options.badProjection then return 0/0,0/0 end; return .4+pos.x/10,.6-pos.z/10 end,
    visible=function() return not options.occluded end,
    nearby=function() call('nearby'); return f.npcs end,
    sameNpc=function() return f.validNpc end,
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
      if name=='profile' and not options.defaultProfile then modules[name]=profile
      else modules[name]=assert(loadfile(root..'/'..name:gsub('%.','/')..'.lua','t',env))(name) end
    end
    return modules[name]
  end
  setmetatable(env,{__index=function(_,key) error('unavailable sandbox global: '..tostring(key)) end,
    __newindex=function(_,key) error('unexpected global write: '..tostring(key)) end})
  local mod=assert(loadfile(root..'/main.lua','t',env))()
  f.frame=function(now)
    f.clock=now
    if type(now)=='number' then
      for id,item in pairs(f.resources) do if now>=item.expires then f.resources[id]=nil end end
      if f.animation and now>=f.animation.expires then f.animation=nil end
    end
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
  local m,f=boot({speechUnsupported=true})
  f.npcs={npc('civilian'),npc('cop',{role='police'})}
  f.begin()
  print('P press simulated -> animated start -> loop + clothed stylized arc')
  print('Stream duration: '..m.status().gameplay.streamDurationMs..' ms')
  f.to(7600)
  eq(m.status().gameplay.reason,'completed'); eq(f.resourcesLeft(),0)
  print('Animated phases: '..f.count('animate')..'; sound phases: '..f.count('fileAudio'))
  print('Civilian recordings: '..f.count('record')..'; caption fallback: '..f.count('caption'))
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
  eq(fn({ped=101}),true); eq(f.nativeCalls,1); eq(f.first('native').args[2],101); eq(f.first('native').args[3],false)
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
print('SDK_TESTS passed='..passed..' failed='..failed)
if failed>0 then os.exit(1) end
