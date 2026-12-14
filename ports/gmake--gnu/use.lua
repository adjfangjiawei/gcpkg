-- Active `use.lua` for `ports/gmake--gnu`: exposes make & gmake tools and sets MAKE env var.
local util = require("gcpkg.util")
local _mod = (function()
return {
    activate = function(ctx, env, m)
        if not m or not m.prefix then return end
        local sep = util.path_sep()
        local binDir = util.join(m.prefix, "bin")
        env.PATH = (env.PATH and env.PATH ~= "") and (binDir .. sep .. env.PATH) or binDir
        local ext = (sep == ";") and ".cmd" or ""
        local makeBin = util.join(binDir, "make" .. ext)
        if not env.MAKE or env.MAKE == "" then env.MAKE = makeBin end
        if ctx and type(ctx.tools) == "table" then
            ctx.tools.make = makeBin
            ctx.tools.gmake = (m.bin_map and m.bin_map.gmake) and util.join(binDir, "gmake" .. ext) or makeBin
        end
    end,
}
end)()
return {
    consume = _mod.consume or _mod.activate,
    activate = _mod.activate,
}
