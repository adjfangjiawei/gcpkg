-- Active `use.lua` for `sys-ports/choco-cli`: exposes Windows `choco` wrapper.
local util = require("gcpkg.util")
return {
    activate = function(ctx, env, m)
        if not m or not m.prefix then return end
        local b = util.join(m.prefix, "bin")
        env.PATH = (env.PATH and env.PATH ~= "") and (b .. util.path_sep() .. env.PATH) or b
        if ctx and type(ctx.tools) == "table" and type(m.bin_map) == "table" then
            ctx.tools.choco = m.bin_map.choco
        end
    end,
}
