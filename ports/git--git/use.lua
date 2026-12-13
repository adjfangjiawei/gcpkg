-- Active `use.lua` for `ports/git--git`: exposes git binary and relocatable git-core exec path when built from source.
local util = require("gcpkg.util")
return {
    activate = function(ctx, env, m)
        if not m or not m.prefix then return end
        local sep = util.path_sep()
        local binDir = util.join(m.prefix, "bin")
        env.PATH = (env.PATH and env.PATH ~= "") and (binDir .. sep .. env.PATH) or binDir
        local ext = (sep == ";") and ".cmd" or ""
        if ctx and type(ctx.tools) == "table" then
            ctx.tools.git = util.join(binDir, "git" .. ext)
            if m.bin_map and m.bin_map["git-lfs"] then
                ctx.tools["git-lfs"] = util.join(binDir, "git-lfs" .. ext)
            end
        end
        -- Source-built relocatable Git ships its own git-core helpers & templates inside prefix.
        if m.mode == "source" then
            env.GIT_EXEC_PATH = util.join(m.prefix, "libexec", "git-core")
            env.GIT_TEMPLATE_DIR = util.join(m.prefix, "share", "git-core", "templates")
        end
    end,
}
