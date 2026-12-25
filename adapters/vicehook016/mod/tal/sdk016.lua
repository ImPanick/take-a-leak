-- Original SDK backend. High-level calls below are documented in the pinned Lua API.
-- Unmapped native operations are opt-in profile providers, never guessed hashes.
local Game=require("tal.gameplay")
local Authorization=require("tal.authorization")
local M={}
local function available(vh,path)
  local item=vh
  for part in path:gmatch("[^.]+") do if type(item)~="table" then return false end; item=item[part] end
  local ok,has=pcall(vh.has,path)
  return ok and has==true and type(item)=="function"
end
M.available=available
local function text(s) return type(s)=="string" and #s>0 and #s<=128 and not s:find("[%c]") end
local function file(s)
  if not text(s) or s:find("..",1,true) or not s:match("^[%w_-][%w_.-]*[%w_]$") then return false end
  local stem=s:upper():match("^([^.]+)")
  return not ({CON=true,PRN=true,AUX=true,NUL=true})[stem] and not stem:match("^COM[1-9]$") and
    not stem:match("^LPT[1-9]$")
end
local function number(n) return type(n)=="number" and n==n and math.abs(n)<1e8 end
function M.new(vh,profile)
  local dispatchWorld=nil
  local game={}
  local cleanupCalls={ ["anim.stop"]=true,["anim.release"]=true,["audio.stop"]=true,["hud.clear"]=true }
  for _,group in ipairs({"anim","audio","draw","hud"}) do
    game[group]={}
    if type(vh[group])=="table" then
      for name,fn in pairs(vh[group]) do if type(fn)=="function" then
        local path=group.."."..name
        game[group][name]=function(...)
          local proof=Authorization.read(vh)
          local permitted=cleanupCalls[path] and proof.cleanup==true or
            (not cleanupCalls[path] and proof.allowed==true and (not dispatchWorld or proof.worldId==dispatchWorld))
          assert(permitted,"host_dispatch_authorization_unavailable:"..path)
          return fn(...)
        end
      end end
    end
  end
  assert(type(profile)=="table","profile table required")
  local providers=profile.providers or {}; assert(type(providers)=="table","provider table required")
  local p={}
  local cleanupProviders={stopEmitter=true,stopSound=true,stopRecord=true,stopSpeech=true,
    stopOffense=true,stopContact=true,stopContactReaction=true,stopSplash=true,
    stopHostile=true,stopFlee=true,clearAgency=true}
  for name,fn in pairs(providers) do
    if type(fn)=="function" then
      p[name]=function(...)
        local proof=Authorization.read(vh)
        local inspection=name=="sameActor" or name=="sameNpc"
        local permitted=cleanupProviders[name] and proof.cleanup==true or
          (not cleanupProviders[name] and proof.allowed==true and (not dispatchWorld or proof.worldId==dispatchWorld)) or
          (inspection and proof.cleanup==true)
        assert(permitted,"provider_dispatch_authorization_unavailable:"..name)
        return fn(...)
      end
    else p[name]=fn end
  end
  local anim=profile.animation or {}; local sound=profile.sound or {}; local stream=profile.stream or {}
  local reasons={}
  local function missing(why) reasons[#reasons+1]=why end
  local animation=true
  for _,name in ipairs({"exists","request","loaded","play","stop","playing","release"}) do
    if not available(vh,"anim."..name) then animation=false end
  end
  for _,phase in ipairs({"start","loop","ending"}) do
    local clip=anim[phase]
    if type(clip)~="table" or not text(clip.dict) or not text(clip.clip) then animation=false end
  end
  if not animation then missing("reviewed_start_loop_end_clip_mapping_required") end
  local safety=profile.enabled==true and profile.reviewedClothedAnimation==true and profile.idleTaskHandoff==true and
    type(p.world)=="function" and type(p.sameActor)=="function" and
    type(profile.mappingSource)=="string" and profile.mappingSource:match("^https://")~=nil
  if not safety then missing("enabled_documented_offline_safety_and_idle_handoff_profile_required") end
  local arc=stream.kind=="projected_arc" and type(p.project)=="function" and type(p.visible)=="function" and available(vh,"draw.line")
  local emitter=stream.kind=="native_emitter" and profile.finiteEmitterReviewed==true and
    type(p.startEmitter)=="function" and type(p.updateEmitter)=="function" and type(p.stopEmitter)=="function"
  if not arc and not emitter then missing("visible_stream_mapping_required") end
  local caps={animation=animation,visibleStream=arc or emitter,safety=safety,nativeParticles=emitter,
    nativeStreamSound=profile.nativeSoundReviewed==true and type(p.sound)=="function" and type(p.stopSound)=="function",
    fileAudio=available(vh,"audio.play_at") and available(vh,"audio.stop") and available(vh,"audio.move"),
    captions=available(vh,"hud.subtitle") and available(vh,"hud.clear"),
    nearby=type(p.nearby)=="function",trace=type(p.trace)=="function"}
  caps.recording=caps.nearby and profile.npcTasksReviewed==true and type(p.record)=="function" and type(p.stopRecord)=="function" and type(p.sameNpc)=="function"
  caps.speech=caps.nearby and profile.originalSpeechReviewed==true and type(p.speak)=="function" and type(p.stopSpeech)=="function" and type(p.sameNpc)=="function"
  caps.offense=caps.nearby and profile.npcTasksReviewed==true and type(p.offend)=="function" and type(p.stopOffense)=="function" and type(p.sameNpc)=="function"
  caps.wanted=caps.nearby and profile.raiseOnlyWantedReviewed==true and type(p.getWanted)=="function" and type(p.raiseWanted)=="function" and type(p.sameNpc)=="function"
  caps.groundContact=caps.trace and profile.finiteOwnedContactReviewed==true and type(p.contact)=="function" and type(p.stopContact)=="function"
  caps.clothingContact=caps.groundContact and profile.localizedClothingReviewed==true and profile.preservesExistingWetness==true and type(p.sameNpc)=="function"
  caps.contactReaction=caps.trace and profile.npcTasksReviewed==true and type(p.contactReaction)=="function" and type(p.stopContactReaction)=="function" and type(p.sameNpc)=="function"
  caps.splash=profile.nativeSplashReviewed==true and type(p.splash)=="function" and type(p.stopSplash)=="function"
  caps.agency=profile.npcAgencyReviewed==true and profile.npcTasksReviewed==true and type(p.sameNpc)=="function" and type(p.clearAgency)=="function"
  caps.hostility=caps.agency and profile.hostilityReviewed==true and type(p.hostile)=="function" and type(p.stopHostile)=="function"
  caps.flee=caps.agency and profile.fleeReviewed==true and type(p.flee)=="function" and type(p.stopFlee)=="function"
  local owned={}; local currentWorld=nil
  local api={reasons=reasons}
  function api.capabilities()
    local out={}; for k,v in pairs(caps) do out[k]=v==true end
    out.executionAuthorized=Authorization.read(vh).allowed==true
    out.safety=out.safety and out.executionAuthorized
    return out
  end
  function api.readWorld(now)
    local proof=Authorization.read(vh)
    if not safety or proof.allowed~=true then currentWorld=nil; return {mode="unknown",ready=false} end
    local ok,w=pcall(p.world,vh,now)
    if ok and type(w)=="table" and w.mode=="offline_single_player" and w.worldId==proof.worldId then currentWorld=w; return w end
    currentWorld=nil; return {mode="unknown",ready=false}
  end
  local function resource(s,kind,token,stop,expires)
    if token==nil or token==false then return false end
    local r=assert(owned[s.id],"session resources absent")
    if #r.items>=128 then
      -- Stop a newly rejected handle immediately; retain failed stops for retry.
      local ok=pcall(stop,token)
      if ok then return false end
    end
    r.items[#r.items+1]={kind=kind,token=token,stop=stop,expires=expires}
    return true
  end
  local function clear(r,kind,now)
    local errors={}
    for i=#r.items,1,-1 do
      local item=r.items[i]
      if (not kind or item.kind==kind) and (not now or now>=item.expires) then
        local ok,err=pcall(item.stop,item.token)
        if ok then table.remove(r.items,i) else errors[#errors+1]=tostring(err) end
      end
    end
    if #errors>0 then error(table.concat(errors,"; ")) end
  end
  local function same(s)
    local ok,result=pcall(p.sameActor,vh,s.entity,s.playerId,s.worldId)
    return ok and result==true
  end
  function api.prepare(s,w)
    assert(safety and animation and (arc or emitter),"required SDK mapping absent")
    owned[s.id]={items={},dicts={},session=s} -- own partial starts before calling any loader
    local r=owned[s.id]
    for _,phase in ipairs({"start","loop","ending"}) do
      local dict=anim[phase].dict
      if not r.dicts[dict] then
        assert(game.anim.exists(dict)==true,"animation dictionary absent")
        r.dicts[dict]=true; game.anim.request(dict)
      end
    end
  end
  function api.ready(s)
    local r=assert(owned[s.id]); for dict in pairs(r.dicts) do if game.anim.loaded(dict)~=true then return false end end
    return true
  end
  function api.animate(s,phase,lifetime,now)
    assert(same(s),"actor generation changed")
    local r=assert(owned[s.id]); local clip=assert(anim[phase])
    if r.clip then
      assert(game.anim.playing(s.entity,r.clip.dict,r.clip.clip)==true,"owned animation interrupted")
      -- Only the exact owned clip is stopped; never anim.stop(ped) or clear-all tasks.
      game.anim.stop(s.entity,r.clip.dict,r.clip.clip,0.125); r.clip=nil
    end
    r.clip={dict=clip.dict,clip=clip.clip} -- retain a partial start for cleanup
    local ok=game.anim.play(s.entity,clip.dict,clip.clip,{loop=phase=="loop",duration=lifetime,
      blend_in=0.125,blend_out=0.125})
    return ok==true
  end
  function api.playing(s)
    local r=owned[s.id]
    return r and r.clip and same(s) and game.anim.playing(s.entity,r.clip.dict,r.clip.clip)==true or false
  end
  function api.startStream(s,w,now,ms)
    local r=assert(owned[s.id]); r.streamEnd=now+ms
    if emitter then
      local token=p.startEmitter(s,w,ms,now)
      assert(resource(s,"stream",token,p.stopEmitter,now+ms),"emitter rejected")
      r.emitter=token
    else r.arc=true end
    return true
  end
  function api.render(s,w,now)
    local r=assert(owned[s.id]); if now>=r.streamEnd then return true end
    if emitter then return p.updateEmitter(r.emitter,s,w,now)==true end
    r.visibleSegments={}
    local a,f=w.player.streamOrigin,w.player.streamForward
    assert(Game.position(a) and Game.position(f),"clothed stream origin/direction absent")
    local length=math.sqrt(f.x*f.x+f.y*f.y+f.z*f.z)
    assert(length>0.5 and length<1.5,"stream direction must be a unit vector")
    local previous=a
    for i=1,14 do
      local t=i/14
      local wobble=math.sin(t*12+now/110)*0.015*t
      local at={x=a.x+f.x/length*1.3*t-f.y/length*wobble,
        y=a.y+f.y/length*1.3*t+f.x/length*wobble,z=a.z+f.z/length*1.3*t-0.85*t*t}
      -- Projection alone is not LOS. Unknown/occluded points draw nothing.
      if p.visible(previous,at,w)==true then
        local x1,y1=p.project(previous,w); local x2,y2=p.project(at,w)
        if number(x1) and number(y1) and number(x2) and number(y2) and
          x1>=0 and x1<=1 and y1>=0 and y1<=1 and x2>=0 and x2<=1 and y2>=0 and y2<=1 then
          game.draw.line(x1,y1,x2,y2,0.002,0xFFD428C0)
          r.visibleSegments[#r.visibleSegments+1]={from=previous,to=at}
        end
      end
      previous=at
    end
    return true
  end
  function api.stopStream(s)
    local r=owned[s.id]; if not r then return end
    r.arc=false; clear(r,"stream"); r.emitter=nil
  end
  function api.sound(s,phase,ms,now)
    local r=owned[s.id]; clear(r,"sound")
    if caps.nativeStreamSound then
      return resource(s,"sound",p.sound(s,phase,currentWorld,ms,now),p.stopSound,now+ms)
    end
    local path=sound[phase]
    if caps.fileAudio and file(path) then
      -- A finite loop-bed file plays once; never leave an unbounded Windows loop behind.
      local token=game.audio.play_at(path,currentWorld.player.position,18,{volume=0.65,loop=false})
      return resource(s,"sound",token,game.audio.stop,now+ms)
    end
    return false
  end
  function api.expire(now)
    for _,r in pairs(owned) do
      clear(r,nil,now)
      if Authorization.read(vh).allowed==true and caps.fileAudio and not caps.nativeStreamSound and currentWorld and currentWorld.player and same(r.session) then
        for _,item in ipairs(r.items) do if item.kind=="sound" then game.audio.move(item.token,currentWorld.player.position) end end
      end
    end
  end
  function api.nearby(w,radius,limit) if caps.nearby then return p.nearby(w,radius,limit) end; return {} end
  local function npcTask(s,n,w,ms,now,start,stop,kind)
    if n.taskAvailable~=true or n.reactionAllowed~=true or p.sameNpc(vh,n,w.worldId)~=true then return false end
    return resource(s,kind,start(s,n,w,ms,now),stop,now+ms)
  end
  function api.record(s,n,w,ms,now) return npcTask(s,n,w,ms,now,p.record,p.stopRecord,"record") end
  function api.offend(s,n,w,ms,now) return npcTask(s,n,w,ms,now,p.offend,p.stopOffense,"offense") end
  function api.hostile(s,n,w,ms,now)
    if n.hostilityAllowed~=true then return false end
    return npcTask(s,n,w,ms,now,function(ss,nn,ww,ttl,at)
      return p.hostile(ss,nn,ww,ttl,at,{respectExistingTasks=true,allowWeapons=false,forceDamage=false,
        changeWantedLevel=false,maxDistanceMeters=8,scopedDisposition=true})
    end,p.stopHostile,"hostile")
  end
  function api.flee(s,n,w,ms,now)
    if n.fleeAllowed~=true then return false end
    return npcTask(s,n,w,ms,now,function(ss,nn,ww,ttl,at)
      return p.flee(ss,nn,ww,ttl,at,{respectExistingTasks=true,allowWeapons=false,forceDamage=false,
        changeWantedLevel=false,maxDistanceMeters=8,scopedDisposition=true})
    end,p.stopFlee,"flee")
  end
  function api.speak(s,n,line,ms,now)
    return npcTask(s,n,currentWorld,ms,now,function(ss,nn,ww,tt,at) return p.speak(ss,nn,line,tt,at) end,p.stopSpeech,"speech")
  end
  function api.caption(s,n,line,ms,now)
    return resource(s,"caption",game.hud.subtitle("Bystander: "..line,ms/1000),
      function(token) game.hud.clear(token,"subtitle") end,now+ms)
  end
  function api.wantedAtLeast(s,w,minimum,witness)
    if p.sameNpc(vh,witness,w.worldId)~=true then return false end
    local before=p.getWanted(w.player)
    assert(type(before)=="number" and before%1==0 and before>=0 and before<=5,"unknown wanted rating")
    if before<minimum then p.raiseWanted(w.player,minimum-before) end
    local after=p.getWanted(w.player)
    assert(type(after)=="number" and after%1==0 and after<=5 and after>=math.max(before,minimum),"raise-only wanted mapping failed")
    return after
  end
  function api.trace(s,w,range)
    local r=owned[s.id]
    if not r or (arc and (not r.visibleSegments or #r.visibleSegments==0)) then return nil end
    return p.trace(s,w,range,r.visibleSegments)
  end
  function api.contact(s,hit,ms,now)
    if hit.kind=="npc" and p.sameNpc(vh,hit.npc,s.worldId)~=true then return false end
    return resource(s,"contact",p.contact(s,hit,ms,now),p.stopContact,now+ms)
  end
  function api.splash(s,hit,ms,now) return resource(s,"splash",p.splash(s,hit,ms,now),p.stopSplash,now+ms) end
  function api.contactReaction(s,n,w,ms,now)
    return npcTask(s,n,w,ms,now,p.contactReaction,p.stopContactReaction,"contactReaction")
  end
  function api.clearContact(s)
    local r=owned[s.id]; if not r then return end
    local ok1,e1=pcall(clear,r,"contact"); local ok2,e2=pcall(clear,r,"splash")
    if not ok1 or not ok2 then error(tostring(e1 or e2)) end
  end
  function api.cleanup(s)
    local r=owned[s.id]; if not r then return end
    local failures={}
    local ok,err=pcall(clear,r)
    if not ok then failures[#failures+1]=tostring(err) end
    if caps.agency then
      local good,msg=pcall(p.clearAgency,s.id) -- Backstop for starts that threw before returning a handle.
      if not good then failures[#failures+1]=tostring(msg) end
    end
    r.arc=false
    if r.clip then
      if same(s) then
        local good,msg=pcall(game.anim.stop,s.entity,r.clip.dict,r.clip.clip,0.125)
        if good then r.clip=nil else failures[#failures+1]=tostring(msg) end
      else r.clip=nil end -- stale entities are never mutated; finite native duration still applies
    end
    if not r.clip then
      for dict in pairs(r.dicts) do
        local good,msg=pcall(game.anim.release,dict)
        if good then r.dicts[dict]=nil else failures[#failures+1]=tostring(msg) end
      end
    end
    if #failures>0 then error(table.concat(failures,"; ")) end
    owned[s.id]=nil
  end
  if Authorization.read(vh).allowed~=true then missing("documented_host_authorization_unavailable") end
  local cleanup={cleanup=true,stopStream=true,clearContact=true}
  for name,fn in pairs(api) do
    if type(fn)=="function" and name~="capabilities" and name~="readWorld" then
      api[name]=function(...)
        local proof=Authorization.read(vh)
        local first=(...)
        if name=="expire" then
          if proof.allowed~=true and proof.cleanup~=true then return end
        elseif cleanup[name] then
          if proof.cleanup~=true then error("owned_cleanup_authorization_unavailable") end
        elseif proof.allowed~=true then error("host_execution_authorization_unavailable") end
        if not cleanup[name] and name~="expire" and type(first)=="table" and first.worldId and first.worldId~=proof.worldId then
          error("host_world_scope_changed")
        end
        local previous=dispatchWorld
        dispatchWorld=type(first)=="table" and first.worldId or nil
        local result=table.pack(pcall(fn,...))
        dispatchWorld=previous
        if not result[1] then error(result[2]) end
        return table.unpack(result,2,result.n)
      end
    end
  end
  return api
end
return M
