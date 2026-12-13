-- Active `use.lua` lifecycle hook invoked automatically by `runner.lua` / `port.lua`
-- when any executable port declares `runtime_dependencies: ["plugins/runtime-hooks/xdg-session"]`
-- (Boundaries #73, #75, #76).
local util = require("gcpkg.util")

return {
    activate = function(ctx, env)
        if not ctx or not ctx.instance_dir or ctx.instance_dir == "" then return end
        local fs = ctx.fs
        local base = ctx.instance_dir
        local dirs = {
            home = util.join(base, "home"),
            cfg = util.join(base, "xdg-config"),
            cache = util.join(base, "xdg-cache"),
            data = util.join(base, "xdg-data"),
            runtime = util.join(base, "xdg-runtime"),
            tmp = util.join(base, "tmp"),
        }
        if fs then
            for _, d in pairs(dirs) do fs.mkdirs(d) end
            pcall(fs.chmod, dirs.runtime, 448)
        end
        env.HOME = dirs.home
        env.USERPROFILE = dirs.home
        env.XDG_CONFIG_HOME = dirs.cfg
        env.XDG_CACHE_HOME = dirs.cache
        env.XDG_DATA_HOME = dirs.data
        env.XDG_RUNTIME_DIR = dirs.runtime
        env.TMPDIR = dirs.tmp
        env.TEMP = dirs.tmp
        env.TMP = dirs.tmp
    end,
}
