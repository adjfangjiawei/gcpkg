-- Active `use.lua` for `ports/pkgconf/libpkgconf`: exposes C include, libdir, and relocatable pkg-config path.
local util = require("gcpkg.util")
return {
    activate = function(_, env, m)
        if not m or not m.prefix then return end
        local sep = util.path_sep()
        local inc = util.join(m.prefix, "include", "pkgconf")
        local lib = util.join(m.prefix, "lib")
        local pc = util.join(lib, "pkgconfig")
        env.CPATH = (env.CPATH and env.CPATH ~= "") and (inc .. sep .. env.CPATH) or inc
        env.LIBRARY_PATH = (env.LIBRARY_PATH and env.LIBRARY_PATH ~= "") and (lib .. sep .. env.LIBRARY_PATH) or lib
        env.PKG_CONFIG_PATH = (env.PKG_CONFIG_PATH and env.PKG_CONFIG_PATH ~= "") and (pc .. sep .. env.PKG_CONFIG_PATH) or pc
    end,
}
