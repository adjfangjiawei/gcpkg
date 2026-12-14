-- Active `use.lua` for `ports/libtool--gnu`: exposes libtool/libtoolize tools and libtool aclocal m4 macros.
local util = require("gcpkg.util")
local _mod = (function()
return {
    activate = function(ctx, env, m)
        if not m or not m.prefix then return end
        local sep = util.path_sep()
        local binDir = util.join(m.prefix, "bin")
        env.PATH = (env.PATH and env.PATH ~= "") and (binDir .. sep .. env.PATH) or binDir
        env.LIBTOOLIZE = util.join(binDir, "libtoolize")
        local aclocalDir = util.join(m.prefix, "share", "aclocal")
        if m.mode == "source" then
            env.ACLOCAL_PATH = (env.ACLOCAL_PATH and env.ACLOCAL_PATH ~= "") and (aclocalDir .. sep .. env.ACLOCAL_PATH) or aclocalDir
        end
        if ctx and type(ctx.tools) == "table" then
            ctx.tools.libtoolize = util.join(binDir, "libtoolize")
            if not m.bin_map or m.bin_map.libtool then ctx.tools.libtool = util.join(binDir, "libtool") end
        end
    end,
}
end)()
return {
    consume = _mod.consume or _mod.activate,
    activate = _mod.activate,
}
