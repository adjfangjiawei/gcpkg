-- Active `use.lua` for `ports/zig--ziglang`: exposes zig binary & isolated per-build cache directory hints.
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
            ctx.tools.zig = util.join(binDir, "zig" .. ext)
        end
        if ctx and ctx.build_dir then
            env.ZIG_LOCAL_CACHE_DIR = util.join(ctx.build_dir, ".zig-cache")
            env.ZIG_GLOBAL_CACHE_DIR = util.join(ctx.build_dir, ".zig-global-cache")
        end
    end,
}
end)()
return {
    consume = _mod.consume or _mod.activate,
    activate = _mod.activate,
}
