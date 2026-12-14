-- Active `use.lua` for zero-recompile umbrella `ports/xxhash--cyan4973`.
local util = require("gcpkg.util")
return {
    consume = function(_ctx, env, m)
        if not m or not m.prefix then return end
        local sep = util.path_sep()
        env.CMAKE_PREFIX_PATH = (env.CMAKE_PREFIX_PATH and env.CMAKE_PREFIX_PATH ~= "")
            and (m.prefix .. sep .. env.CMAKE_PREFIX_PATH) or m.prefix
    end,
    activate = function() end,
}
