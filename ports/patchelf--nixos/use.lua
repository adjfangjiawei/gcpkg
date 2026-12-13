-- Active `use.lua` for `ports/patchelf--nixos`: exposes patchelf ELF relocator CLI tool.
local util = require("gcpkg.util")
return {
    activate = function(ctx, env, m)
        if not m or not m.prefix then return end
        local sep = util.path_sep()
        local binDir = util.join(m.prefix, "bin")
        env.PATH = (env.PATH and env.PATH ~= "") and (binDir .. sep .. env.PATH) or binDir
        if ctx and type(ctx.tools) == "table" then
            ctx.tools.patchelf = util.join(binDir, "patchelf")
        end
    end,
}
