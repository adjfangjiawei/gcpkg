-- Active `use.lua` for `ports/optional-lite--martinmoene` (header-only library):
-- Exports include paths, CMake package prefix, and optional header-only pkg-config metadata (zero lib/bin pollution).
local util = require("gcpkg.util")
return {
    activate = function(ctx, env, m)
        if not m or not m.prefix then return end
        local sep = util.path_sep()
        local incDir = (m.includes and m.includes[1]) or util.join(m.prefix, "include")
        local sharePc = util.join(m.prefix, "share", "pkgconfig")
        env.CPATH = (env.CPATH and env.CPATH ~= "") and (incDir .. sep .. env.CPATH) or incDir
        env.CMAKE_PREFIX_PATH = (env.CMAKE_PREFIX_PATH and env.CMAKE_PREFIX_PATH ~= "")
            and (m.prefix .. sep .. env.CMAKE_PREFIX_PATH) or m.prefix
        env.PKG_CONFIG_PATH = (env.PKG_CONFIG_PATH and env.PKG_CONFIG_PATH ~= "")
            and (sharePc .. sep .. env.PKG_CONFIG_PATH) or sharePc
        if ctx and type(ctx.defines) == "table" then
            for _, d in ipairs(m.defines or {}) do ctx.defines[#ctx.defines + 1] = d end
        end
    end,
}
