-- Active `use.lua` for `ports/subversion`: exposes svn & svnadmin tools.
local util = require("gcpkg.util")
local _mod = (function()
return {
    activate = function(ctx, env, m)
        if not m or not m.prefix then return end
        local sep = util.path_sep()
        local binDir = util.join(m.prefix, "bin")
        env.PATH = (env.PATH and env.PATH ~= "") and (binDir .. sep .. env.PATH) or binDir
        local ext = (sep == ";") and ".cmd" or ""
        if ctx and type(ctx.tools) == "table" then
            ctx.tools.svn = util.join(binDir, "svn" .. ext)
            if not m.bin_map or m.bin_map.svnadmin then
                ctx.tools.svnadmin = util.join(binDir, "svnadmin" .. ext)
            end
        end
    end,
}
end)()
return {
    consume = _mod.consume or _mod.activate,
    activate = _mod.activate,
}
