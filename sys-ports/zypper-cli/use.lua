-- Active `use.lua` for `sys-ports/zypper-cli`: exposes isolated `zypper` & `rpm` wrappers.
local util = require("gcpkg.util")
return {
    activate = function(ctx, env, m)
        if not m or not m.prefix then return end
        local b = util.join(m.prefix, "bin")
        env.PATH = (env.PATH and env.PATH ~= "") and (b .. util.path_sep() .. env.PATH) or b
        if ctx and type(ctx.tools) == "table" and type(m.bin_map) == "table" then
            ctx.tools.zypper = m.bin_map.zypper
            ctx.tools.rpm = m.bin_map.rpm
        end
    end,
}
