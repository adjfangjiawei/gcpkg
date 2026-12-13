-- Active `use.lua` for `ports/openocd`: exposes openocd binary and relocatable board/target scripts path.
local util = require("gcpkg.util")
return {
    activate = function(ctx, env, m)
        if not m or not m.prefix then return end
        local sep = util.path_sep()
        local binDir = util.join(m.prefix, "bin")
        env.PATH = (env.PATH and env.PATH ~= "") and (binDir .. sep .. env.PATH) or binDir
        local ext = (sep == ";") and ".cmd" or ""
        if ctx and type(ctx.tools) == "table" then
            ctx.tools.openocd = util.join(binDir, "openocd" .. ext)
        end
        if m.mode == "source" then
            env.OPENOCD_SCRIPTS = util.join(m.prefix, "share", "openocd", "scripts")
        end
    end,
}
