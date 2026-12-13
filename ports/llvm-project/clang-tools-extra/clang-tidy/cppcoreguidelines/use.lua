-- Active `use.lua` for `ports/llvm-project/clang-tools-extra/clang-tidy/cppcoreguidelines` (compiled C/C++ library).
local util = require("gcpkg.util")
return {
    activate = function(_, env, m)
        if not m or not m.prefix then return end
        local sep = util.path_sep()
        local incDir = (m.includes and m.includes[1]) or util.join(m.prefix, "include")
        local libDir = (m.libdirs and m.libdirs[1]) or util.join(m.prefix, "lib")
        local pcDir = util.join(libDir, "pkgconfig")
        env.CPATH = (env.CPATH and env.CPATH ~= "") and (incDir .. sep .. env.CPATH) or incDir
        env.LIBRARY_PATH = (env.LIBRARY_PATH and env.LIBRARY_PATH ~= "") and (libDir .. sep .. env.LIBRARY_PATH) or libDir
        env.PKG_CONFIG_PATH = (env.PKG_CONFIG_PATH and env.PKG_CONFIG_PATH ~= "") and (pcDir .. sep .. env.PKG_CONFIG_PATH) or pcDir
        env.CMAKE_PREFIX_PATH = (env.CMAKE_PREFIX_PATH and env.CMAKE_PREFIX_PATH ~= "") and (m.prefix .. sep .. env.CMAKE_PREFIX_PATH) or m.prefix
        if m.linkage == "shared" then
            env.LD_LIBRARY_PATH = (env.LD_LIBRARY_PATH and env.LD_LIBRARY_PATH ~= "") and (libDir .. sep .. env.LD_LIBRARY_PATH) or libDir
        end
    end,
}
