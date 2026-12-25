-- Original production authorization boundary; not a ViceHook API declaration.
-- The checked SDK exposes no documented proof of authorized offline story-mode.
-- A profile/user confirmation cannot add an approved reader. Authored tests replace
-- this module with an isolated in-memory host double, never shipped in the script ZIP.
local M={}
function M.read(vh)
  return {allowed=false,cleanup=false,reason="documented_host_authorization_unavailable"}
end
return M
