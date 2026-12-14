-- Active `use.lua` for `ports/openssl` (C/C++ library [ssl, crypto] + CLI tools):
-- Exports headers, libraries, pkg-config, CMake prefix, runtime loader path (for shared builds), and bin PATH.
local util = require("gcpkg.util")
local _mod = (function()
return {
    activate = function(ctx, env, m)
        if not m or not m.prefix then return end
        local sep = util.path_sep()
        local incDir = (m.includes and m.includes[1]) or util.join(m.prefix, "include")
        local libDir = (m.libdirs and m.libdirs[1]) or util.join(m.prefix, "lib")
        local binDir = (m.binaries and m.binaries[1]) or util.join(m.prefix, "bin")
        local pcDir = util.join(libDir, "pkgconfig")
        env.CPATH = (env.CPATH and env.CPATH ~= "") and (incDir .. sep .. env.CPATH) or incDir
        env.LIBRARY_PATH = (env.LIBRARY_PATH and env.LIBRARY_PATH ~= "") and (libDir .. sep .. env.LIBRARY_PATH) or libDir
        env.PKG_CONFIG_PATH = (env.PKG_CONFIG_PATH and env.PKG_CONFIG_PATH ~= "") and (pcDir .. sep .. env.PKG_CONFIG_PATH) or pcDir
        env.CMAKE_PREFIX_PATH = (env.CMAKE_PREFIX_PATH and env.CMAKE_PREFIX_PATH ~= "") and (m.prefix .. sep .. env.CMAKE_PREFIX_PATH) or m.prefix
        env.PATH = (env.PATH and env.PATH ~= "") and (binDir .. sep .. env.PATH) or binDir
        if m.linkage == "shared" or m.scope == "system" then
            if sep == ";" then
                env.PATH = (env.PATH and env.PATH ~= "") and (libDir .. sep .. env.PATH) or libDir
            else
                local hostOs = (ctx and ctx.host_facts and ctx.host_facts.os) or ""
                local ldKey = (hostOs == "macos" or hostOs == "darwin") and "DYLD_LIBRARY_PATH" or "LD_LIBRARY_PATH"
                env[ldKey] = (env[ldKey] and env[ldKey] ~= "") and (libDir .. sep .. env[ldKey]) or libDir
            end
        end
        if ctx and type(ctx.tools) == "table" then
            local ext = (sep == ";") and ".exe" or ""
            ctx.tools["openssl"] = util.join(binDir, "openssl" .. ext)
        end
    end,
}
end)()
return {
    consume = _mod.consume or _mod.activate,
    activate = _mod.activate,
}
