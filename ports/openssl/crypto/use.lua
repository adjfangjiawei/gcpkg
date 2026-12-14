-- Active `use.lua` for `ports/openssl/crypto` (compiled library: crypto):
-- Exports include paths, library dir, relocatable pkg-config, CMake prefix, and shared runtime loader path.
local util = require("gcpkg.util")
return {
    activate = function(ctx, env, m)
        if not m or not m.prefix then return end
        local sep = util.path_sep()
        local incDir = (m.includes and m.includes[1]) or util.join(m.prefix, "include")
        local libDir = (m.libdirs and m.libdirs[1]) or util.join(m.prefix, "lib")
        local pcDir = util.join(libDir, "pkgconfig")
        env.CPATH = (env.CPATH and env.CPATH ~= "") and (incDir .. sep .. env.CPATH) or incDir
        env.LIBRARY_PATH = (env.LIBRARY_PATH and env.LIBRARY_PATH ~= "") and (libDir .. sep .. env.LIBRARY_PATH) or libDir
        env.PKG_CONFIG_PATH = (env.PKG_CONFIG_PATH and env.PKG_CONFIG_PATH ~= "") and (pcDir .. sep .. env.PKG_CONFIG_PATH) or pcDir
        env.CMAKE_PREFIX_PATH = (env.CMAKE_PREFIX_PATH and env.CMAKE_PREFIX_PATH ~= "") and (m.prefix .. sep .. env.CMAKE_PREFIX_PATH) or m.prefix
        if m.linkage == "shared" or m.scope == "system" then
            if sep == ";" then
                env.PATH = (env.PATH and env.PATH ~= "") and (libDir .. sep .. env.PATH) or libDir
            else
                local hostOs = (ctx and ctx.host_facts and ctx.host_facts.os) or ""
                local ldKey = (hostOs == "macos" or hostOs == "darwin") and "DYLD_LIBRARY_PATH" or "LD_LIBRARY_PATH"
                env[ldKey] = (env[ldKey] and env[ldKey] ~= "") and (libDir .. sep .. env[ldKey]) or libDir
            end
        end
    end,
}
