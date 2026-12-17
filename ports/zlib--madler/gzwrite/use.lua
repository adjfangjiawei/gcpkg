-- Active dual-contract use.lua for atomic library/header port (§9.2: zero dev-var leak in activate).
local util = require("gcpkg.util")
return {
    consume = function(ctx, env, m)
        m = m or (ctx and ctx.manifest) or {}
        util.prepend(env, "PATH", m.binaries)
        util.prepend(env, "CPATH", m.includes)
        util.prepend(env, "LIBRARY_PATH", m.libdirs)
        util.prepend(env, "CMAKE_PREFIX_PATH", m.cmake_dirs or (m.prefix and { m.prefix } or nil))
        util.prepend(env, "PKG_CONFIG_PATH", m.pkgconfig_dirs)
        if ctx and type(ctx.tools) == "table" and type(m.bin_map) == "table" then
            for k, v in pairs(m.bin_map) do ctx.tools[k] = v end
        end
        return {
            binaries = m.binaries or {},
            bin_map = m.bin_map or {},
            includes = m.includes or {},
            libdirs = m.libdirs or {},
            runtime_libdirs = m.runtime_libdirs or {},
            libs = m.libs or {},
        }
    end,
    activate = function(ctx, env, m)
        m = m or (ctx and ctx.manifest) or {}
        util.prepend(env, "PATH", m.binaries)
        local isWin = (util.path_sep() == ";") or (ctx and ctx.target_facts and ctx.target_facts.os == "windows")
        local rdirs = m.runtime_libdirs or ((m.linkage == "shared" or m.scope == "system") and m.libdirs or {})
        local ldKey = isWin and "PATH" or ((ctx and ctx.target_facts and ctx.target_facts.os == "macos") and "DYLD_LIBRARY_PATH" or "LD_LIBRARY_PATH")
        util.prepend(env, ldKey, rdirs)
    end,
}
