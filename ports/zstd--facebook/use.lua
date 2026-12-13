-- Active `use.lua` for `ports/zstd--facebook`: exposes zstd.h headers, libzstd, pkg-config, CMake prefix, and optional zstd CLI.
local util = require("gcpkg.util")
return {
    activate = function(ctx, env, m)
        if not m or not m.prefix then return end
        local sep = util.path_sep()
        local incDir = util.join(m.prefix, "include")
        local libDir = util.join(m.prefix, "lib")
        local binDir = util.join(m.prefix, "bin")
        local pcDir = util.join(libDir, "pkgconfig")
        env.CPATH = (env.CPATH and env.CPATH ~= "") and (incDir .. sep .. env.CPATH) or incDir
        env.LIBRARY_PATH = (env.LIBRARY_PATH and env.LIBRARY_PATH ~= "") and (libDir .. sep .. env.LIBRARY_PATH) or libDir
        env.PKG_CONFIG_PATH = (env.PKG_CONFIG_PATH and env.PKG_CONFIG_PATH ~= "") and (pcDir .. sep .. env.PKG_CONFIG_PATH) or pcDir
        env.CMAKE_PREFIX_PATH = (env.CMAKE_PREFIX_PATH and env.CMAKE_PREFIX_PATH ~= "") and (m.prefix .. sep .. env.CMAKE_PREFIX_PATH) or m.prefix
        if m.binaries and #m.binaries > 0 then
            env.PATH = (env.PATH and env.PATH ~= "") and (binDir .. sep .. env.PATH) or binDir
            if ctx and type(ctx.tools) == "table" then
                ctx.tools.zstd = util.join(binDir, (sep == ";") and "zstd.exe" or "zstd")
            end
        end
    end,
}
