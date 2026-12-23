-- Original MIT adapter boundary. Public SDK pin and limitations: ../sdk.lock.json.
-- SDK 0.16.0 hosts Lua, not the JavaScript gameplay core. This is readiness only.
local M = {}
local EXPECTED_VERSION, EXPECTED_API = "0.16.0", 2

local function copy(value)
  if type(value) ~= "table" then return value end
  local result = {}
  for k, v in pairs(value) do result[k] = copy(v) end
  return result
end

local function member(host, name)
  local ok, value = pcall(function()
    local result = host
    for part in name:gmatch("[^.]+") do
      if type(result) ~= "table" then return nil end
      result = result[part]
    end
    return result
  end)
  return ok and value or nil
end

local function available(host, name)
  local has = member(host, "has")
  if type(has) ~= "function" or type(member(host, name)) ~= "function" then return false end
  local ok, found = pcall(has, name)
  return ok and found == true
end

function M.start(host)
  local state = { compatible = false, playable = false, coreExecuted = false,
    disposed = false, frames = 0, sdkVersion = "unknown", api = nil, reasons = {},
    capabilities = {} }
  local last_tick, owned_export = nil, nil
  local function reason(text) state.reasons[#state.reasons + 1] = text end
  local function log(text)
    local fn = member(host, "log")
    if type(fn) == "function" then pcall(fn, text) end
  end
  local function status() return copy(state) end
  local function cleanup(why)
    if state.disposed then return end
    state.disposed = true
    local exports = member(host, "exports")
    if owned_export and type(exports) == "table" and exports.take_a_leak_readiness == owned_export then
      exports.take_a_leak_readiness = nil
    end
    log("Take a Leak: readiness stopped (" .. tostring(why or "unload") .. ")")
  end
  local function raw_input()
    local raw = { keyboard = { available = false, down = {} },
      controller = { connected = false, down = {} } }
    if not state.compatible or state.disposed then return raw end
    if available(host, "key_down") then
      local ok_p, p = pcall(host.key_down, "P")
      local ok_esc, esc = pcall(host.key_down, "0x1B") -- documented hexadecimal VK form; Escape
      if ok_p and ok_esc and type(p) == "boolean" and type(esc) == "boolean" then
        raw.keyboard.available = true
        if p then raw.keyboard.down[#raw.keyboard.down + 1] = "KeyP" end
        if esc then raw.keyboard.down[#raw.keyboard.down + 1] = "Escape" end
      end
    end
    if available(host, "pad") then
      local ok, pad = pcall(host.pad)
      if ok and type(pad) == "table" and type(pad.lb) == "boolean" and type(pad.rs) == "boolean" then
        raw.controller.connected = true
        if pad.lb then raw.controller.down[#raw.controller.down + 1] = "leftShoulder" end
        if pad.rs then raw.controller.down[#raw.controller.down + 1] = "rightStickPress" end
      end
    end
    return raw
  end

  -- No unknown safety state, metadata-only SDK presence, or raw input can start the mod.
  local interface = { status = status, dispose = cleanup, readRawInput = raw_input,
    readInput = function() return { activate = false, cancel = false } end,
    consumeBindings = function() return false end,
    readWorld = function() return { mode = "unknown", ready = false, controlsAvailable = false } end,
    getCapabilities = function() return { nativeAnimation = false, stagedAnimation = false,
      localParticles = false, nonExplicitPresentation = false, nativeStreamSound = false,
      nativeSplashSound = false, streamTracing = false, wantedLevel = false,
      localizedClothingWetness = false, preservesExistingWetness = false } end }

  if _VERSION ~= "Lua 5.4" or type(math.maxinteger) ~= "number" or math.maxinteger < 9007199254740991 then
    reason("lua_5_4_with_64_bit_integers_required")
  end
  if type(host) ~= "table" then reason("vh_host_missing") end
  local version = member(host, "version")
  if type(version) == "function" then
    local ok, value = pcall(version)
    if ok and type(value) == "string" then state.sdkVersion = value end
  end
  if state.sdkVersion ~= EXPECTED_VERSION then reason("only_exact_vicehook_0_16_0_checked") end
  state.api = member(host, "api")
  if state.api ~= EXPECTED_API then reason("only_lua_api_level_2_checked") end
  for _, name in ipairs({ "has", "log", "on_frame", "on_unload", "ticks" }) do
    if not available(host, name) then reason("missing_sdk_function:" .. name) end
  end
  if #state.reasons > 0 then
    log("Take a Leak: incompatible SDK; gameplay disabled")
    return interface
  end

  state.compatible = true
  state.capabilities = {
    lifecycle = true,
    keyboardRead = available(host, "key_down"),
    keyboardBlockApi = available(host, "block_input"),
    controllerRead = available(host, "pad"),
    controllerCandidateConsume = false, -- 0.16 blocks d-pad/A/B, not LB/R3.
    animationApi = true,
    fileAudioApi = available(host, "audio.play") and available(host, "audio.stop"),
  }
  for _, name in ipairs({ "anim.exists", "anim.request", "anim.loaded", "anim.play", "anim.stop", "anim.playing", "anim.release" }) do
    if not available(host, name) then state.capabilities.animationApi = false end
  end
  reason("javascript_core_not_executed_by_lua_host_no_verified_bridge")
  reason("offline_safety_snapshot_and_entity_generations_unverified")
  reason("reviewed_clothed_start_loop_end_profile_missing")
  reason("anim_play_clears_ped_tasks_scoped_task_ownership_unverified")
  reason("particle_emitter_asset_and_owned_cleanup_mapping_unverified")
  reason("native_stream_splash_cues_unverified_sdk_audio_is_file_playback")
  reason("lb_r3_input_consumption_unsupported_by_documented_pad_blocking")
  reason("npc_witness_contact_wetness_and_monotonic_wanted_mappings_unverified")

  local unload_ok = pcall(host.on_unload, cleanup)
  if not unload_ok then
    state.compatible = false; reason("unload_registration_failed"); cleanup("startup_failed")
    return interface
  end
  local frame_ok = pcall(host.on_frame, function()
    if state.disposed then return end
    local ok, tick = pcall(host.ticks)
    if not ok or type(tick) ~= "number" or tick ~= tick or tick < 0 or tick == math.huge or
        (last_tick and tick < last_tick) then
      reason("invalid_sdk_clock"); cleanup("invalid_clock"); return
    end
    last_tick = tick; state.frames = state.frames + 1
  end)
  if not frame_ok then
    state.compatible = false; reason("frame_registration_failed"); cleanup("startup_failed")
    return interface
  end
  local exports = member(host, "exports")
  if type(exports) == "table" and exports.take_a_leak_readiness == nil then
    owned_export = status
    exports.take_a_leak_readiness = owned_export
  end
  if available(host, "page") then
    pcall(function()
      local page = host.page("Take a Leak: SDK readiness")
      page:info("Experimental SDK entry point; gameplay disabled")
      page:info("No native effect profile or core language bridge verified")
    end)
  end
  log("Take a Leak: ViceHook 0.16.0 / Lua API 2 entry point ready; gameplay DISABLED")
  return interface
end

return M
