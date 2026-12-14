-- Active `use.lua` for `ports/cuda-toolkit--nvidia`: configures CUDA_HOME, CUDACXX, PATH, CPATH, LIBRARY_PATH, and ctx.tools.nvcc.
local util = require("gcpkg.util")
local _mod = (function()
return {
    activate = function(ctx, env, m)
        if not m or not m.prefix then return end
        local sep = util.path_sep()
        local binDir = util.join(m.prefix, "bin")
        local incDir = util.join(m.prefix, "include")
        local libDir = util.join(m.prefix, "lib")
        local ext = (sep == ";") and ".cmd" or ""
        local nvccBin = util.join(binDir, "nvcc" .. ext)

        env.CUDA_HOME = m.prefix
        env.CUDA_PATH = m.prefix
        env.CUDACXX = nvccBin
        env.PATH = (env.PATH and env.PATH ~= "") and (binDir .. sep .. env.PATH) or binDir
        env.CPATH = (env.CPATH and env.CPATH ~= "") and (incDir .. sep .. env.CPATH) or incDir
        env.LIBRARY_PATH = (env.LIBRARY_PATH and env.LIBRARY_PATH ~= "") and (libDir .. sep .. env.LIBRARY_PATH) or libDir
        if ctx and type(ctx.tools) == "table" then
            ctx.tools.nvcc = nvccBin
            if not m.bin_map or m.bin_map.ptxas then ctx.tools.ptxas = util.join(binDir, "ptxas" .. ext) end
        end
    end,
}
end)()
return {
    consume = _mod.consume or _mod.activate,
    activate = _mod.activate,
}
