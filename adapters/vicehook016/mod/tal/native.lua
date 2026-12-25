-- Optional symbolic-native mapper. Supply legitimate documented mappings yourself.
-- No numeric IDs, raw-memory access, guessed buffers or native catalogue is bundled.
local Authorization=require("tal.authorization")
local M={}
function M.bind(vh, spec)
  assert(type(spec)=="table" and type(spec.name)=="string" and
    spec.name:match("^[A-Z][A-Z_0-9]*::[A-Z][A-Z_0-9]*$") and
    type(spec.source)=="string" and spec.source:match("^https://") and
    type(spec.args)=="table", "documented symbolic native descriptor required")
  assert(type(vh.native_id)=="function" and type(vh.native)=="function", "native SDK API absent")
  local nativeId=vh.native_id(spec.name)
  assert(math.type(nativeId)=="integer" and nativeId~=0, "native absent from checked SDK catalogue")
  for k in pairs(spec.args) do
    assert(type(k)=="number" and k%1==0 and k>=1 and k<=#spec.args,"native arguments must be contiguous")
  end
  local args={}
  for i,arg in ipairs(spec.args) do
    assert(type(arg)=="table" and ((type(arg.ref)=="string" and arg.value==nil) or
      (arg.ref==nil and arg.value~=nil)), "each argument needs a reference or literal")
    args[i]={ref=arg.ref,value=arg.value}
  end
  local name=spec.name
  return function(context)
    local values={}
    for i,arg in ipairs(args) do
      local value=arg.value
      if arg.ref then value=context[arg.ref]; assert(value~=nil,"missing native argument: "..arg.ref) end
      values[i]=value
    end
    local proof=Authorization.read(vh)
    assert(proof.allowed==true and type(proof.worldId)=="string" and #proof.worldId>0 and
      context.worldId==proof.worldId,"host_execution_authorization_unavailable_or_stale_scope")
    return vh.native(name,table.unpack(values,1,#args))
  end
end
return M
