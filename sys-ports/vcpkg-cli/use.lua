-- Active `use.lua` for `sys-ports/vcpkg-cli`: exports `VCPKG_ROOT` & disables telemetry.
local util = require("gcpkg.util")
local _mod = (function()
return {
    activate = function(ctx, env, m)
        if not m or not m.prefix then return end
        local b = util.join(m.prefix, "bin")
        env.PATH = (env.PATH and env.PATH ~= "") and (b .. util.path_sep() .. env.PATH) or b
        env.VCPKG_DISABLE_METRICS = "1"
        if m.sdk_root then env.VCPKG_ROOT = m.sdk_root end
        if ctx and type(ctx.tools) == "table" and type(m.bin_map) == "table" then
            ctx.tools.vcpkg = m.bin_map.vcpkg
        end
    end,
}
end)()
return {
    consume = _mod.consume or _mod.activate,
    activate = _mod.activate,
}
