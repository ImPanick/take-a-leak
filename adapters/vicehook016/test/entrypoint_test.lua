-- Original fake SDK. Loads the same main.lua the documented Lua host loads.
-- No game, runner, SDK DLL, native table or third-party fake game is used.
local root = assert(arg[1], "mod root required")
local passed, failed = 0, 0
local function eq(a, b) assert(a == b, tostring(a) .. " ~= " .. tostring(b)) end
local function test(name, fn)
  local ok, message = pcall(fn)
  if ok then passed = passed + 1; print("PASS " .. name)
  else failed = failed + 1; print("FAIL " .. name .. ": " .. tostring(message)) end
end

local function boot(options)
  options = options or {}
  local fake = { frames = {}, unloads = {}, logs = {}, nativeCalls = 0,
    blockCalls = 0, clock = 0, keys = {}, padState = nil, pages = {} }
  local vh = { api = options.api or 2, exports = options.exports or {} }
  vh.version = function() if options.versionError then error("version failed") end; return options.version or "0.16.0" end
  vh.log = function(text) if options.logError then error("log failed") end; fake.logs[#fake.logs + 1] = text end
  vh.on_frame = function(fn) if options.frameError then error("frame failed") end; fake.frames[#fake.frames + 1] = fn end
  vh.on_unload = function(fn) if options.unloadError then error("unload failed") end; fake.unloads[#fake.unloads + 1] = fn end
  vh.ticks = function() return fake.clock end
  vh.key_down = function(key) assert(key == "P" or key == "0x1B", "unknown key"); return fake.keys[key] == true end
  vh.pad = function() return fake.padState end
  vh.block_input = function() fake.blockCalls = fake.blockCalls + 1; error("must not block game input") end
  local function forbidden() fake.nativeCalls = fake.nativeCalls + 1; error("unexpected native/effect call") end
  vh.native = forbidden
  vh.anim = { exists = forbidden, request = forbidden, loaded = forbidden, play = forbidden,
    stop = forbidden, playing = forbidden, release = forbidden }
  vh.audio = { play = forbidden, stop = forbidden, playing = forbidden, move = forbidden }
  vh.page = function(title)
    fake.pages[#fake.pages + 1] = title
    return { info = function(_, text) assert(type(text) == "string") end }
  end
  vh.has = function(path)
    if options.hasFalse == path then return false end
    local result = vh
    for part in path:gmatch("[^.]+") do
      if type(result) ~= "table" then return false end
      result = rawget(result, part)
    end
    return result ~= nil
  end
  if options.missing then
    local parent, name = vh, options.missing
    if name:find("%.") then
      local group, leaf = name:match("^(.-)%.(.*)$"); parent, name = vh[group], leaf
    end
    parent[name] = nil
  end
  local m = {}; for k, v in pairs(math) do m[k] = v end
  if options.smallIntegers then m.maxinteger = 2147483647 end
  local env = { _VERSION = options.luaVersion or "Lua 5.4", math = m, string = string,
    table = table, type = type, pairs = pairs, ipairs = ipairs, pcall = pcall,
    tostring = tostring, error = error, vh = vh }
  if options.noHost then env.vh = false end
  local modules = {}
  env.require = function(name)
    assert(name == "tal.vicehook016", "module outside the mod sandbox")
    if not modules[name] then
      modules[name] = assert(loadfile(root .. "/tal/vicehook016.lua", "t", env))(name)
    end
    return modules[name]
  end
  setmetatable(env, { __index = function(_, key) error("unavailable sandbox global: " .. tostring(key)) end,
    __newindex = function(_, key) error("unexpected global write: " .. tostring(key)) end })
  local instance = assert(loadfile(root .. "/main.lua", "t", env))()
  fake.host = vh
  fake.frame = function(tick) fake.clock = tick; for _, fn in ipairs(fake.frames) do fn() end end
  fake.unload = function(why) for _, fn in ipairs(fake.unloads) do fn(why) end end
  return instance, fake
end

test("real entrypoint loads exact 0.16.0/API 2 without executing gameplay core", function()
  local mod, fake = boot(); local s = mod.status()
  eq(s.compatible, true); eq(s.playable, false); eq(s.coreExecuted, false)
  eq(#fake.frames, 1); eq(#fake.unloads, 1)
  fake.frame(0); fake.frame(16); eq(mod.status().frames, 2)
  eq(fake.nativeCalls, 0); eq(fake.blockCalls, 0)
end)
for _, version in ipairs({ "0.15.0", "0.16.1", "0.17.0", "v0.16.0", "0.16.0 dev", "unknown" }) do
  test("unverified hook version " .. version .. " stays inert", function()
    local mod, fake = boot({ version = version }); eq(mod.status().compatible, false)
    eq(#fake.frames, 0); eq(fake.nativeCalls, 0)
  end)
end
for _, api in ipairs({ 0, 1, 3, "2" }) do
  test("unverified API level " .. tostring(api) .. " stays inert", function()
    local mod, fake = boot({ api = api }); eq(mod.status().compatible, false); eq(#fake.frames, 0)
  end)
end
for _, name in ipairs({ "version", "has", "log", "on_frame", "on_unload", "ticks" }) do
  test("missing required " .. name .. " stays inert", function()
    local mod, fake = boot({ missing = name }); eq(mod.status().compatible, false); eq(#fake.frames, 0)
  end)
end
test("unsupported Lua language version is refused", function()
  local mod = boot({ luaVersion = "Lua 5.3" }); eq(mod.status().compatible, false)
end)
test("insufficient entity integer precision is refused", function()
  local mod = boot({ smallIntegers = true }); eq(mod.status().compatible, false)
end)
test("missing host is reported without a native call", function()
  local mod, fake = boot({ noHost = true }); eq(mod.status().compatible, false); eq(fake.nativeCalls, 0)
end)
test("SDK has() must positively acknowledge a function", function()
  local mod = boot({ hasFalse = "on_frame" }); eq(mod.status().compatible, false)
end)
test("version query errors do not escape into the host", function()
  local mod = boot({ versionError = true }); eq(mod.status().compatible, false)
end)
test("documented animation API is not claimed as safe scoped animation", function()
  local mod, fake = boot(); eq(mod.status().capabilities.animationApi, true)
  eq(mod.getCapabilities().nativeAnimation, false); eq(mod.getCapabilities().stagedAnimation, false)
  eq(fake.nativeCalls, 0)
end)
test("missing optional animation API remains unsupported", function()
  local mod = boot({ missing = "anim.play" }); eq(mod.status().capabilities.animationApi, false)
end)
test("file playback is not passed off as native game sound", function()
  local mod, fake = boot(); eq(mod.status().capabilities.fileAudioApi, true)
  eq(mod.getCapabilities().nativeStreamSound, false); eq(fake.nativeCalls, 0)
end)
test("P and Escape raw data cannot activate or consume game inputs", function()
  local mod, fake = boot(); fake.keys.P = true; fake.keys["0x1B"] = true
  local raw = mod.readRawInput(); eq(raw.keyboard.available, true)
  eq(raw.keyboard.down[1], "KeyP"); eq(raw.keyboard.down[2], "Escape")
  eq(mod.readInput().activate, false); eq(mod.readInput().cancel, false)
  eq(mod.consumeBindings({source="keyboard"}), false); eq(fake.blockCalls, 0)
end)
test("LB/R3 pad state is readable but cannot be safely consumed", function()
  local mod, fake = boot(); fake.padState = { lb = true, rs = true, kind = "playstation" }
  local raw = mod.readRawInput(); eq(raw.controller.connected, true)
  eq(raw.controller.down[1], "leftShoulder"); eq(raw.controller.down[2], "rightStickPress")
  eq(mod.status().capabilities.controllerCandidateConsume, false)
  eq(mod.consumeBindings({source="controller"}), false); eq(fake.blockCalls, 0)
end)
test("malformed controller snapshot fails closed", function()
  local mod, fake = boot(); fake.padState = {lb=1, rs=true}
  eq(mod.readRawInput().controller.connected, false)
end)
test("unknown world facts never become offline safety facts", function()
  local mod = boot(); eq(mod.readWorld().mode, "unknown"); eq(mod.readWorld().ready, false)
end)
for _, clock in ipairs({ -1, math.huge, "16" }) do
  test("invalid clock " .. tostring(clock) .. " stops callbacks", function()
    local mod, fake = boot(); fake.frame(clock); eq(mod.status().disposed, true)
    fake.frame(32); eq(mod.status().frames, 0)
  end)
end
test("regressing clock stops callbacks", function()
  local mod, fake = boot(); fake.frame(10); fake.frame(9); eq(mod.status().disposed, true)
end)
test("unload is idempotent and makes retained callbacks inert", function()
  local mod, fake = boot(); fake.unload("reload"); fake.unload("shutdown"); mod.dispose()
  fake.frame(16); eq(mod.status().disposed, true); eq(mod.status().frames, 0)
  eq(fake.host.exports.take_a_leak_readiness, nil); eq(fake.nativeCalls, 0)
end)
test("existing export is preserved", function()
  local existing = function() return "other" end
  local mod, fake = boot({ exports = {take_a_leak_readiness = existing} })
  fake.unload("reload"); eq(fake.host.exports.take_a_leak_readiness, existing)
end)
test("replacement export is not removed during cleanup", function()
  local mod, fake = boot(); local replacement = function() end
  fake.host.exports.take_a_leak_readiness = replacement; mod.dispose()
  eq(fake.host.exports.take_a_leak_readiness, replacement)
end)
test("readiness snapshots cannot mutate internal capability gates", function()
  local mod = boot(); local s = mod.status(); s.playable = true; s.capabilities.controllerCandidateConsume = true
  eq(mod.status().playable, false); eq(mod.status().capabilities.controllerCandidateConsume, false)
  local c = mod.getCapabilities(); c.nativeAnimation = true; eq(mod.getCapabilities().nativeAnimation, false)
end)
test("partial frame registration failure stays stopped", function()
  local mod, fake = boot({ frameError = true }); eq(mod.status().compatible, false)
  eq(mod.status().disposed, true); eq(fake.nativeCalls, 0)
end)
test("unload registration failure prevents frame registration", function()
  local mod, fake = boot({ unloadError = true }); eq(mod.status().compatible, false); eq(#fake.frames, 0)
end)
test("missing optional menu remains safe", function()
  local mod = boot({ missing = "page" }); eq(mod.status().compatible, true); eq(mod.status().playable, false)
end)
test("logging failure cannot enable gameplay or crash another mod", function()
  local mod = boot({ logError = true }); eq(mod.status().playable, false)
end)

print(string.format("SDK_TESTS passed=%d failed=%d", passed, failed))
os.exit(failed == 0 and passed > 0 and 0 or 1)
