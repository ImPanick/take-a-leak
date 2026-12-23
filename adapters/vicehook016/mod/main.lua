-- ViceHook's documented scripts/<id>/main.lua entry point.
-- This bootstrap never invokes game natives or starts gameplay effects.
return require("tal.vicehook016").start(vh, function() return require("profile") end)
