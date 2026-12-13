-- Active `use.lua` for `ports/curl/libcurl`: exposes libcurl headers, library, pkg-config, and CMake prefix.
local util = require("gcpkg.util")
return {
    activate = function(_, env, m)
        if not m or not m.prefix then return end
        local sep = util.path_sep()
        local incDir = (type(m.includes) == "table" and m.includes[1]) or util.join(m.prefix, "include")
        local libDir = (type(m.libdirs) == "table" and m.libdirs[1]) or util.join(m.prefix, "lib")
        local pcDir = util.join(libDir, "pkgconfig")
        env.CPATH = (env.CPATH and env.CPATH ~= "") and (incDir .. sep .. env.CPATH) or incDir
        env.LIBRARY_PATH = (env.LIBRARY_PATH and env.LIBRARY_PATH ~= "") and (libDir .. sep .. env.LIBRARY_PATH) or libDir
        env.PKG_CONFIG_PATH = (env.PKG_CONFIG_PATH and env.PKG_CONFIG_PATH ~= "") and (pcDir .. sep .. env.PKG_CONFIG_PATH) or pcDir
        env.CMAKE_PREFIX_PATH = (env.CMAKE_PREFIX_PATH and env.CMAKE_PREFIX_PATH ~= "") and (m.prefix .. sep .. env.CMAKE_PREFIX_PATH) or m.prefix
    end,
}
