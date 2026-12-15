-- Active dual-contract `use.lua` for `ports/curl/libcurl` (§9.2: `consume` dev/build vs `activate` runtime).
local util = require("gcpkg.util")
local function add_runtime_loader(ctx, env, m)
    local libDir = (type(m.libdirs) == "table" and m.libdirs[1]) or util.join(m.prefix, "lib")
    if m.linkage == "shared" or m.scope == "system" then
        if util.path_sep() == ";" then
            util.prepend(env, "PATH", util.join(m.prefix, "bin"))
            util.prepend(env, "PATH", libDir)
        else
            local targetOs = (ctx and ctx.target_facts and ctx.target_facts.os) or (ctx and ctx.host_facts and ctx.host_facts.os) or ""
            local ldKey = (targetOs == "macos" or targetOs == "darwin") and "DYLD_LIBRARY_PATH" or "LD_LIBRARY_PATH"
            util.prepend(env, ldKey, libDir)
        end
    end
end
return {
    consume = function(ctx, env, m)
        if not m or not m.prefix then return end
        local incDir = (type(m.includes) == "table" and m.includes[1]) or util.join(m.prefix, "include")
        local libDir = (type(m.libdirs) == "table" and m.libdirs[1]) or util.join(m.prefix, "lib")
        util.prepend(env, "CPATH", incDir)
        util.prepend(env, "LIBRARY_PATH", libDir)
        util.prepend(env, "CMAKE_PREFIX_PATH", m.prefix)
        util.prepend(env, "PKG_CONFIG_PATH", util.join(libDir, "pkgconfig"))
        add_runtime_loader(ctx, env, m)
    end,
    activate = function(ctx, env, m)
        if not m or not m.prefix then return end
        add_runtime_loader(ctx, env, m)
    end,
}
