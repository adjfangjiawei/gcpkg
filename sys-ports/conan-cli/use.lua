-- Active `use.lua` for `sys-ports/conan-cli`: enforces non-interactive Conan CLI (ZERO `CANON_*`).
local util = require("gcpkg.util")
local _mod = (function()
return {
    activate = function(ctx, env, m)
        if not m or not m.prefix then return end
        local b = util.join(m.prefix, "bin")
        env.PATH = (env.PATH and env.PATH ~= "") and (b .. util.path_sep() .. env.PATH) or b
        env.CONAN_NON_INTERACTIVE = "1"
        if ctx and type(ctx.tools) == "table" and type(m.bin_map) == "table" then
            ctx.tools.conan = m.bin_map.conan
        end
    end,
}
end)()
return {
    consume = _mod.consume or _mod.activate,
    activate = _mod.activate,
}
