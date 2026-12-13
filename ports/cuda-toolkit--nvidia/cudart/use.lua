-- Active `use.lua` for `ports/cuda-toolkit--nvidia/cudart`: injects lightweight libcudart libdir into runtime loader env.
local util = require("gcpkg.util")
return {
    activate = function(_, env, m)
        if not m or not m.prefix then return end
        local sep = util.path_sep()
        local libDir = util.join(m.prefix, "lib")
        env.LD_LIBRARY_PATH = (env.LD_LIBRARY_PATH and env.LD_LIBRARY_PATH ~= "")
            and (libDir .. sep .. env.LD_LIBRARY_PATH) or libDir
        env.LIBRARY_PATH = (env.LIBRARY_PATH and env.LIBRARY_PATH ~= "")
            and (libDir .. sep .. env.LIBRARY_PATH) or libDir
    end,
}
