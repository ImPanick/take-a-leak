-- Original MIT input mapper. No engine/runner assumptions.
local M = {}
local consumable = { a=true, b=true, up=true, down=true, left=true, right=true }

function M.new(config)
  config = config or {}
  local key, cancel = config.key or "P", config.cancel or "0x1B"
  assert(type(key)=="string" and type(cancel)=="string" and key~=cancel, "distinct keyboard keys required")
  local pad = config.controller or { modifier="lb", button="rs" }
  assert(type(pad)=="table" and type(pad.modifier)=="string" and type(pad.button)=="string" and
    pad.modifier~=pad.button, "distinct controller buttons required")
  local padSupported = consumable[pad.modifier]==true and consumable[pad.button]==true
  local previous, armed, connected = { key=false, mod=false, button=false, cancel=false }, false, false
  local object = { controllerSupported=padSupported }
  function object:reset() armed=false; previous={key=false,mod=false,button=false,cancel=false}; connected=false end
  function object:poll(raw, safe, consume)
    local r={activate=false,cancel=false,available=false}
    if not safe or type(raw)~="table" or type(raw.key)~="boolean" or type(raw.cancel)~="boolean" then
      self:reset(); return r
    end
    local hasPad=type(raw.pad)=="table" and type(raw.pad[pad.modifier])=="boolean" and
      type(raw.pad[pad.button])=="boolean"
    local modifier=hasPad and raw.pad[pad.modifier] or false
    local button=hasPad and raw.pad[pad.button] or false
    if hasPad~=connected then
      -- Reconnect while held cannot create an edge. Keyboard remains usable after a neutral frame.
      armed=false; previous.mod=modifier; previous.button=button
    end
    connected=hasPad
    local neutral=not raw.key and not raw.cancel and (not padSupported or (not modifier and not button))
    local trigger=armed and ((raw.key and not previous.key) or
      (padSupported and modifier and previous.mod and button and not previous.button))
    local cancelled=armed and raw.cancel and not previous.cancel
    if neutral then armed=true end
    previous={key=raw.key,cancel=raw.cancel,mod=modifier,button=button}
    -- Consumption happens before either action is returned, on every held frame.
    local keys={}
    if raw.key then keys[#keys+1]=key end
    if raw.cancel then keys[#keys+1]=cancel end
    if padSupported and (modifier or button) then keys[#keys+1]="pad" end
    for _,name in ipairs(keys) do
      if consume(name)~=true then self:reset(); return r end
    end
    r.available=true; r.cancel=cancelled; r.activate=trigger and not cancelled
    return r
  end
  object.key, object.cancelKey = key, cancel
  return object
end
return M
