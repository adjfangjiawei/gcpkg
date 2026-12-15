-- Active dual-contract `use.lua` (§9.2: `consume` for dev/build + `activate` for runtime)
local util = require("gcpkg.util")
return {
    consume = function(ctx, env, m)
        if not m or not m.prefix then return end
        local incs = (type(m.includes) == "table" and #m.includes > 0) and m.includes or { util.join(m.prefix, "include") }
        for _, incDir in ipairs(incs) do
            util.prepend(env, "CPATH", incDir)
        end
        local libDir = (type(m.libdirs) == "table" and m.libdirs[1]) or util.join(m.prefix, "lib")
        util.prepend(env, "LIBRARY_PATH", libDir)
        util.prepend(env, "CMAKE_PREFIX_PATH", m.prefix)
        util.prepend(env, "PKG_CONFIG_PATH", util.join(libDir, "pkgconfig"))
    end,
    activate = function(ctx, env, m)
        if not m or not m.prefix then return end
        local libDir = (type(m.libdirs) == "table" and m.libdirs[1]) or util.join(m.prefix, "lib")
        if m.linkage == "shared" or m.scope == "system" then
            local ldKey = (ctx and ctx.target_facts and ctx.target_facts.os == "macos") and "DYLD_LIBRARY_PATH" or "LD_LIBRARY_PATH"
            util.prepend(env, ldKey, libDir)
        end
    end,
}
