-- Active `use.lua` for `ports/patch--gnu`: exposes patch binary tool path.
local util = require("gcpkg.util")
return {
    activate = function(ctx, env, m)
        if not m or not m.prefix then return end
        local sep = util.path_sep()
        local binDir = util.join(m.prefix, "bin")
        env.PATH = (env.PATH and env.PATH ~= "") and (binDir .. sep .. env.PATH) or binDir
        local ext = (sep == ";") and ".cmd" or ""
        if ctx and type(ctx.tools) == "table" then
            ctx.tools.patch = util.join(binDir, "patch" .. ext)
        end
    end,
}
