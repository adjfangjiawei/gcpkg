-- Active `use.lua` for `sys-ports/pkg-config-cli`: exposes host `pkg-config` strictly for foreign imports.
local util = require("gcpkg.util")
local _mod = (function()
return {
    activate = function(ctx, env, m)
        if not m or not m.prefix then return end
        local b = util.join(m.prefix, "bin")
        env.PATH = (env.PATH and env.PATH ~= "") and (b .. util.path_sep() .. env.PATH) or b
        if ctx and type(ctx.tools) == "table" and type(m.bin_map) == "table" then
            ctx.tools["pkg-config"] = m.bin_map["pkg-config"] or m.bin_map.pkgconf
        end
    end,
}
end)()
return {
    consume = _mod.consume or _mod.activate,
    activate = _mod.activate,
}
