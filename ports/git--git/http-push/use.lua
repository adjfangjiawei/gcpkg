-- Active dual-contract `use.lua` (§9.2: `consume` for dev/build + `activate` for runtime)
local util = require("gcpkg.util")
local function prepend(env, key, val)
    if not val or val == "" then return end
    local sep = util.path_sep()
    env[key] = (env[key] and env[key] ~= "") and (val .. sep .. env[key]) or val
end
return {
    consume = function(ctx, env, m)
        if not m or not m.prefix then return end
        local binDir = (type(m.binaries) == "table" and m.binaries[1]) or util.join(m.prefix, "bin")
        prepend(env, "PATH", binDir)
        prepend(env, "CMAKE_PREFIX_PATH", m.prefix)
    end,
    activate = function(ctx, env, m)
        if not m or not m.prefix then return end
        local binDir = (type(m.binaries) == "table" and m.binaries[1]) or util.join(m.prefix, "bin")
        prepend(env, "PATH", binDir)
    end,
}
