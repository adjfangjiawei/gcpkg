-- Active `use.lua` for `sys-ports/dnf-cli`: exposes isolated `dnf` & `rpm` wrappers.
local util = require("gcpkg.util")
local _mod = (function()
return {
    activate = function(ctx, env, m)
        if not m or not m.prefix then return end
        local b = util.join(m.prefix, "bin")
        env.PATH = (env.PATH and env.PATH ~= "") and (b .. util.path_sep() .. env.PATH) or b
        if ctx and type(ctx.tools) == "table" and type(m.bin_map) == "table" then
            ctx.tools.dnf = m.bin_map.dnf
            ctx.tools.rpm = m.bin_map.rpm
        end
    end,
}
end)()
return {
    consume = _mod.consume or _mod.activate,
    activate = _mod.activate,
}
