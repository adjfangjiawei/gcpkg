-- Active `use.lua` for `ports/automake--gnu`: exposes automake/aclocal tools and share/aclocal macro directory.
local util = require("gcpkg.util")
local _mod = (function()
return {
    activate = function(ctx, env, m)
        if not m or not m.prefix then return end
        local sep = util.path_sep()
        local binDir = util.join(m.prefix, "bin")
        env.PATH = (env.PATH and env.PATH ~= "") and (binDir .. sep .. env.PATH) or binDir
        env.AUTOMAKE = util.join(binDir, "automake")
        env.ACLOCAL = util.join(binDir, "aclocal")
        local aclocalDir = util.join(m.prefix, "share", "aclocal")
        if m.mode == "source" then
            env.ACLOCAL_PATH = (env.ACLOCAL_PATH and env.ACLOCAL_PATH ~= "") and (aclocalDir .. sep .. env.ACLOCAL_PATH) or aclocalDir
        end
        if ctx and type(ctx.tools) == "table" then
            ctx.tools.automake = util.join(binDir, "automake")
            ctx.tools.aclocal = util.join(binDir, "aclocal")
        end
    end,
}
end)()
return {
    consume = _mod.consume or _mod.activate,
    activate = _mod.activate,
}
