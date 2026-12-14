-- Active `use.lua` for `ports/nodejs`: exposes node/npm/npx tools and isolated npm cache inside build_dir.
local util = require("gcpkg.util")
local _mod = (function()
return {
    activate = function(ctx, env, m)
        if not m or not m.prefix then return end
        local sep = util.path_sep()
        local binDir = util.join(m.prefix, "bin")
        env.PATH = (env.PATH and env.PATH ~= "") and (binDir .. sep .. env.PATH) or binDir
        if ctx and ctx.build_dir then
            env.npm_config_cache = util.join(ctx.build_dir, ".npm-cache")
        end
        local ext = (sep == ";") and ".cmd" or ""
        if ctx and type(ctx.tools) == "table" then
            ctx.tools.node = util.join(binDir, "node" .. ext)
            ctx.tools.npm = util.join(binDir, "npm" .. ext)
            ctx.tools.npx = util.join(binDir, "npx" .. ext)
        end
    end,
}
end)()
return {
    consume = _mod.consume or _mod.activate,
    activate = _mod.activate,
}
