-- Active dual-contract `use.lua` for `ports/python` (§9.2).
local util = require("gcpkg.util")
local function _apply(ctx, env, m)
        if not m or not m.prefix then return end
        local sep = util.path_sep()
        local binDir = util.join(m.prefix, "bin")
        env.PATH = (env.PATH and env.PATH ~= "") and (binDir .. sep .. env.PATH) or binDir
        local ext = (sep == ";") and ".cmd" or ""
        if ctx and type(ctx.tools) == "table" then
            ctx.tools.python3 = util.join(binDir, "python3" .. ext)
            ctx.tools.python = ctx.tools.python3
        end
        if m.mode == "source" then
            local sitePkg = util.join(m.prefix, "lib", "python3", "site-packages")
            env.PYTHONPATH = (env.PYTHONPATH and env.PYTHONPATH ~= "") and (sitePkg .. sep .. env.PYTHONPATH) or sitePkg
            local libDir = util.join(m.prefix, "lib")
            env.LIBRARY_PATH = (env.LIBRARY_PATH and env.LIBRARY_PATH ~= "") and (libDir .. sep .. env.LIBRARY_PATH) or libDir
        end
end
return {
    consume = _apply,
    activate = _apply,
}
