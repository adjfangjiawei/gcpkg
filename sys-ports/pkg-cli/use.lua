-- Active `use.lua` for `sys-ports/pkg-cli`: exposes FreeBSD `pkg(8)` with non-interactive `ASSUME_ALWAYS_YES`.
local util = require("gcpkg.util")
local _mod = (function()
return {
    activate = function(ctx, env, m)
        if not m or not m.prefix then return end
        local b = util.join(m.prefix, "bin")
        env.PATH = (env.PATH and env.PATH ~= "") and (b .. util.path_sep() .. env.PATH) or b
        env.ASSUME_ALWAYS_YES = env.ASSUME_ALWAYS_YES or "yes"
        if ctx and type(ctx.tools) == "table" and type(m.bin_map) == "table" then
            ctx.tools.pkg = m.bin_map.pkg
        end
    end,
}
end)()
return {
    consume = _mod.consume or _mod.activate,
    activate = _mod.activate,
}
