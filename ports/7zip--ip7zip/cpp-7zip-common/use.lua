-- Active `use.lua` for `ports/7zip--ip7zip/cpp-7zip-common`.
local util = require("gcpkg.util")
return {
    activate = function(ctx, env, m)
        if not m or not m.prefix then return end
        local libDir = util.join(m.prefix, "lib")
        local sep = util.path_sep()
        env.LIBRARY_PATH = (env.LIBRARY_PATH and env.LIBRARY_PATH ~= "") and (libDir .. sep .. env.LIBRARY_PATH) or libDir
    end,
}
