-- Active `use.lua` for `ports/m4--gnu`: exposes m4 binary & sets M4 env var for Autoconf/Bison.
local util = require("gcpkg.util")
local _mod = (function()
return {
    activate = function(ctx, env, m)
        if not m or not m.prefix then return end
        local sep = util.path_sep()
        local binDir = util.join(m.prefix, "bin")
        local m4Bin = util.join(binDir, "m4")
        env.PATH = (env.PATH and env.PATH ~= "") and (binDir .. sep .. env.PATH) or binDir
        env.M4 = m4Bin
        if ctx and type(ctx.tools) == "table" then ctx.tools.m4 = m4Bin end
    end,
}
end)()
return {
    consume = _mod.consume or _mod.activate,
    activate = _mod.activate,
}
