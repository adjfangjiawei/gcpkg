-- Active dual-contract `use.lua` for `ports/xz--tukaani-project/liblzma` (§9.2: `consume` dev/build vs `activate` runtime).
local util = require("gcpkg.util")
local function prepend(env, key, val)
    if not val or val == "" then return end
    local sep = util.path_sep()
    env[key] = (env[key] and env[key] ~= "") and (val .. sep .. env[key]) or val
end
local function add_runtime_loader(ctx, env, m)
    local libDir = (type(m.libdirs) == "table" and m.libdirs[1]) or util.join(m.prefix, "lib")
    if m.linkage == "shared" or m.scope == "system" then
        if util.path_sep() == ";" then
            prepend(env, "PATH", util.join(m.prefix, "bin"))
            prepend(env, "PATH", libDir)
        else
            local targetOs = (ctx and ctx.target_facts and ctx.target_facts.os) or (ctx and ctx.host_facts and ctx.host_facts.os) or ""
            local ldKey = (targetOs == "macos" or targetOs == "darwin") and "DYLD_LIBRARY_PATH" or "LD_LIBRARY_PATH"
            prepend(env, ldKey, libDir)
        end
    end
end
return {
    consume = function(ctx, env, m)
        if not m or not m.prefix then return end
        local incDir = (type(m.includes) == "table" and m.includes[1]) or util.join(m.prefix, "include")
        local libDir = (type(m.libdirs) == "table" and m.libdirs[1]) or util.join(m.prefix, "lib")
        prepend(env, "CPATH", incDir)
        prepend(env, "LIBRARY_PATH", libDir)
        prepend(env, "CMAKE_PREFIX_PATH", m.prefix)
        prepend(env, "PKG_CONFIG_PATH", util.join(libDir, "pkgconfig"))
        add_runtime_loader(ctx, env, m)
    end,
    activate = function(ctx, env, m)
        if not m or not m.prefix then return end
        add_runtime_loader(ctx, env, m)
    end,
}
