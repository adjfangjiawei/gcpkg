-- Active `use.lua` for atomic library `ports/xz--tukaani-project/check-sha256`.
local util = require("gcpkg.util")
local function prepend(env, sep, k, v)
    if not v or v == "" then return end
    env[k] = (env[k] and env[k] ~= "") and (v .. sep .. env[k]) or v
end
local function add_runtime_loader(ctx, env, m, sep)
    local libDir = (type(m.libdirs) == "table" and m.libdirs[1]) or util.join(m.prefix, "lib")
    if m.linkage == "shared" or m.scope == "system" then
        if sep == ";" then
            prepend(env, sep, "PATH", util.join(m.prefix, "bin"))
            prepend(env, sep, "PATH", libDir)
        else
            local hostOs = (ctx and ctx.host_facts and ctx.host_facts.os) or ""
            prepend(env, sep, (hostOs == "macos" or hostOs == "darwin") and "DYLD_LIBRARY_PATH" or "LD_LIBRARY_PATH", libDir)
        end
    end
end
return {
    consume = function(ctx, env, m)
        if not m or not m.prefix then return end
        local sep = util.path_sep()
        local libDir = (type(m.libdirs) == "table" and m.libdirs[1]) or util.join(m.prefix, "lib")
        for _, inc in ipairs(m.includes or {}) do prepend(env, sep, "CPATH", inc) end
        prepend(env, sep, "LIBRARY_PATH", libDir)
        prepend(env, sep, "PKG_CONFIG_PATH", util.join(libDir, "pkgconfig"))
        prepend(env, sep, "CMAKE_PREFIX_PATH", m.prefix)
        add_runtime_loader(ctx, env, m, sep)
    end,
    activate = function(ctx, env, m)
        if not m or not m.prefix then return end
        add_runtime_loader(ctx, env, m, util.path_sep())
    end,
}
