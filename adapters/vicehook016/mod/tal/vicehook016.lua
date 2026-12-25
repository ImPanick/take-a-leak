-- Original MIT Lua entry-point host. No JavaScript bridge or game assets needed.
local Game=require("tal.gameplay")
local Input=require("tal.input")
local SDK=require("tal.sdk016")
local Authorization=require("tal.authorization")
local M={}
local function copy(v)
  if type(v)~="table" then return v end
  local out={}; for k,x in pairs(v) do out[k]=copy(x) end; return out
end
local function member(v,path)
  for k in path:gmatch("[^.]+") do if type(v)~="table" then return nil end; v=v[k] end
  return v
end
function M.start(vh,profile)
  local base={compatible=false,configured=false,playable=false,runtimeValidated=false,coreExecuted=false,
    disposed=false,frames=0,sdkVersion="unknown",api=nil,reasons={},capabilities={}}
  local api,engine,mapper,lastInput,lastTick,stopRequested=nil,nil,nil,{activate=false,cancel=false,available=false},nil,false
  local exportsOwned={}
  local function log(s) local fn=member(vh,"log"); if type(fn)=="function" then pcall(fn,s) end end
  local function reason(s) base.reasons[#base.reasons+1]=s end
  local function status()
    local s=copy(base); s.gameplay=engine and engine:status() or nil
    return s
  end
  local function unexport()
    local exports=member(vh,"exports")
    if type(exports)=="table" then for name,fn in pairs(exportsOwned) do
      if exports[name]==fn then exports[name]=nil end
    end end
  end
  local function stop(why)
    stopRequested=true
    if engine then engine:dispose(lastTick or 0); base.disposed=engine:status().state=="disposed"
    else base.disposed=true end
    if mapper then mapper:reset() end
    unexport(); log("Take a Leak: stopped ("..tostring(why or "unload")..")")
  end
  local function rawInput()
    local raw={key=false,cancel=false,pad=nil,available=false}
    if not base.compatible or base.disposed or not mapper or Authorization.read(vh).allowed~=true then return raw end
    if SDK.available(vh,"key_down") then
      local a,key=pcall(vh.key_down,mapper.key)
      if Authorization.read(vh).allowed~=true then return raw end
      local b,cancel=pcall(vh.key_down,mapper.cancelKey)
      if a and b and type(key)=="boolean" and type(cancel)=="boolean" then
        raw.key,raw.cancel,raw.available=key,cancel,true
      end
    end
    if Authorization.read(vh).allowed==true and SDK.available(vh,"pad") then
      local ok,pad=pcall(vh.pad); if ok and type(pad)=="table" then raw.pad=pad end
    end
    return raw
  end
  local interface={status=status,dispose=stop,readRawInput=rawInput,
    readInput=function() return copy(lastInput) end,
    getCapabilities=function() return api and api.capabilities() or {} end,
    readWorld=function() return api and api.readWorld(lastTick or 0) or {mode="unknown",ready=false} end,
    consumeBindings=function() return false end}
  if _VERSION~="Lua 5.4" or type(math.maxinteger)~="number" or math.maxinteger<9007199254740991 then
    reason("lua_5_4_with_64_bit_integers_required")
  end
  local version=member(vh,"version")
  if type(version)=="function" then local ok,v=pcall(version); if ok and type(v)=="string" then base.sdkVersion=v end end
  if base.sdkVersion~="0.16.0" then reason("only_exact_vicehook_0_16_0_checked") end
  base.api=member(vh,"api")
  if base.api~=2 then reason("only_lua_api_level_2_checked") end
  for _,name in ipairs({"has","log","on_frame","on_unload","ticks"}) do
    if type(member(vh,name))~="function" or not SDK.available(vh,name) then reason("missing_sdk_function:"..name) end
  end
  if #base.reasons>0 then log("Take a Leak: unsupported SDK"); return interface end
  base.compatible=true
  local ok,err=pcall(function()
    if type(profile)=="function" then profile=profile() end -- only load target code after host checks
    api=SDK.new(vh,profile)
    mapper=Input.new(profile.input)
    engine=Game.new(api,profile.settings)
    base.coreExecuted=true
    base.capabilities=api.capabilities()
    base.capabilities.controllerCandidateConsume=mapper.controllerSupported
    base.configured=base.capabilities.safety and base.capabilities.animation and base.capabilities.visibleStream
    for _,why in ipairs(api.reasons) do reason(why) end
  end)
  if not ok then reason("invalid_profile:"..tostring(err)); stop("invalid_profile"); return interface end
  if not mapper.controllerSupported then reason("configured_pad_chord_cannot_be_consumed_by_sdk_0_16") end
  local function frame()
    if base.disposed then return end
    local good,now=pcall(vh.ticks)
    if not good or type(now)~="number" or now~=now or now<0 or now==math.huge or (lastTick and now<lastTick) then
      reason("invalid_sdk_clock"); stop("invalid_clock"); return
    end
    lastTick=now
    if stopRequested then stop("cleanup_retry"); return end
    base.frames=base.frames+1
    local w=api.readWorld(now); local raw=rawInput()
    lastInput=mapper:poll(raw,raw.available and base.configured and Game.blocked(w)==nil,function(key)
      local proof=Authorization.read(vh)
      if proof.allowed~=true or proof.worldId~=w.worldId or not SDK.available(vh,"block_input") then return false end
      return pcall(vh.block_input,key)
    end)
    engine:tick(now,w,lastInput)
    local s=engine:status()
    if s.state=="faulted" or s.state=="cooldown" or s.state=="disposed" then mapper:reset() end
  end
  local unloadOK=pcall(vh.on_unload,stop)
  if not unloadOK then base.compatible=false; reason("unload_registration_failed"); stop("startup_failed"); return interface end
  local frameOK=pcall(vh.on_frame,frame)
  if not frameOK then base.compatible=false; reason("frame_registration_failed"); stop("startup_failed"); return interface end
  local exports=member(vh,"exports")
  if type(exports)=="table" and exports.take_a_leak_status==nil then
    exportsOwned.take_a_leak_status=status; exports.take_a_leak_status=status
  end
  if SDK.available(vh,"page") then pcall(function()
    local page=vh.page("Take a Leak")
    page:info(base.configured and "Experimental Lua gameplay profile configured" or "A documented target profile is required")
    page:info("P toggles / Escape cancels when the profile safely enables input")
  end) end
  log("Take a Leak: original Lua gameplay loaded; runtime validation pending")
  return interface
end
return M
