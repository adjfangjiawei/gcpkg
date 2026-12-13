-- Per-Instance XDG / HOME / TMPDIR Isolation Hook (`plugins/runtime-hooks/xdg-session`)
-- (Boundaries #73, #75, #76).
-- Microkernel `runner.lua` provides ONLY generic `ctx.instance_dir`; THIS plugin's `use.lua`
-- and `plugin.lua` own the concrete `HOME`/`XDG_*`/`TMPDIR` session variables so the microkernel
-- stays 100% domain-agnostic!
local util = require("gcpkg.util")

local function apply_session(fs, instanceDir, env)
    if not instanceDir or instanceDir == "" then return env end
    local home = util.join(instanceDir, "home")
    local cfg = util.join(instanceDir, "xdg-config")
    local cache = util.join(instanceDir, "xdg-cache")
    local data = util.join(instanceDir, "xdg-data")
    local runtime = util.join(instanceDir, "xdg-runtime")
    local tmp = util.join(instanceDir, "tmp")
    for _, d in ipairs({ home, cfg, cache, data, runtime, tmp }) do
        fs.mkdirs(d)
    end
    pcall(fs.chmod, runtime, 448) -- 0700 (XDG Base Directory spec)
    env.HOME = home
    env.USERPROFILE = home
    env.XDG_CONFIG_HOME = cfg
    env.XDG_CACHE_HOME = cache
    env.XDG_DATA_HOME = data
    env.XDG_RUNTIME_DIR = runtime
    env.TMPDIR = tmp
    env.TEMP = tmp
    env.TMP = tmp
    return env
end

return {
    init = function(scope, _)
        local fs = scope:fs()
        local api = {
            apply_session = function(instanceDir, env)
                return apply_session(fs, instanceDir, env or {})
            end,
        }
        return {
            api = api,
            services = {
                runtime_hooks = {
                    xdg_session = { name = "xdg-session", impl = api, priority = 10 },
                },
            },
        }
    end,
}
