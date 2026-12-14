-- Active `use.lua` for `ports/git--git/cli`: exposes relocatable git binary, git-core exec path & templates.
local util = require("gcpkg.util")
local _mod = (function()
return {
    activate = function(ctx, env, m)
        if not m or not m.prefix then return end
        local sep = util.path_sep()
        local binDir = util.join(m.prefix, "bin")
        env.PATH = (env.PATH and env.PATH ~= "") and (binDir .. sep .. env.PATH) or binDir
        local ext = (sep == ";") and ".exe" or ""
        if ctx and type(ctx.tools) == "table" then
            ctx.tools.git = (type(m.bin_map) == "table" and m.bin_map.git) or util.join(binDir, "git" .. ext)
        end
        env.GIT_EXEC_PATH = util.join(m.prefix, "libexec", "git-core")
        env.GIT_TEMPLATE_DIR = util.join(m.prefix, "share", "git-core", "templates")
    end,
}
end)()
return {
    consume = _mod.consume or _mod.activate,
    activate = _mod.activate,
}
