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
        local incDir = (m.includes and m.includes[1]) or util.join(m.prefix, "include")
        local libDir = (m.libdirs and m.libdirs[1]) or util.join(m.prefix, "lib")
        prepend(env, "CPATH", incDir)
        prepend(env, "LIBRARY_PATH", libDir)
        prepend(env, "CMAKE_PREFIX_PATH", m.prefix)
        prepend(env, "PKG_CONFIG_PATH", util.join(libDir, "pkgconfig"))
    end,
    activate = function(ctx, env, m)
        if not m or not m.prefix then return end
        local libDir = (m.libdirs and m.libdirs[1]) or util.join(m.prefix, "lib")
        if m.linkage == "shared" or m.scope == "system" then
            local ldKey = (ctx and ctx.target_facts and ctx.target_facts.os == "macos") and "DYLD_LIBRARY_PATH" or "LD_LIBRARY_PATH"
            prepend(env, ldKey, libDir)
        end
    end,
}
