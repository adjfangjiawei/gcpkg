-- Active `use.lua` for `ports/llvm-project/clang-tools-extra/clang-tidy` (meta umbrella aggregator):
-- Constituent subports activate their own artifacts in topological order; expose umbrella CMake prefix if present.
local util = require("gcpkg.util")
return {
    activate = function(_, env, m)
        if not m or not m.prefix then return end
        local sep = util.path_sep()
        if m.includes and #m.includes > 0 then
            for _, d in ipairs(m.includes) do
                env.CPATH = (env.CPATH and env.CPATH ~= "") and (d .. sep .. env.CPATH) or d
            end
        end
        if m.libdirs and #m.libdirs > 0 then
            for _, d in ipairs(m.libdirs) do
                env.LIBRARY_PATH = (env.LIBRARY_PATH and env.LIBRARY_PATH ~= "") and (d .. sep .. env.LIBRARY_PATH) or d
            end
        end
        env.CMAKE_PREFIX_PATH = (env.CMAKE_PREFIX_PATH and env.CMAKE_PREFIX_PATH ~= "")
            and (m.prefix .. sep .. env.CMAKE_PREFIX_PATH) or m.prefix
    end,
}
