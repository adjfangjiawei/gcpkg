-- Active `use.lua` for `ports/llvm-project/clang/config`: exports canonical clang/Config/* header path & ClangConfigHeaders CMake prefix.
local util = require("gcpkg.util")
return {
    activate = function(_, env, m)
        if not m or not m.prefix then return end
        local sep = util.path_sep()
        local incDir = util.join(m.prefix, "include")
        local pcDir = util.join(m.prefix, "lib", "pkgconfig")
        env.CPATH = (env.CPATH and env.CPATH ~= "") and (incDir .. sep .. env.CPATH) or incDir
        env.CMAKE_PREFIX_PATH = (env.CMAKE_PREFIX_PATH and env.CMAKE_PREFIX_PATH ~= "") and (m.prefix .. sep .. env.CMAKE_PREFIX_PATH) or m.prefix
        env.PKG_CONFIG_PATH = (env.PKG_CONFIG_PATH and env.PKG_CONFIG_PATH ~= "") and (pcDir .. sep .. env.PKG_CONFIG_PATH) or pcDir
    end,
}
