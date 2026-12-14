-- Active `use.lua` for `sys-ports/nvidia-driver`: prepends isolated driver runtime libdir & nvidia-smi tool.
local util = require("gcpkg.util")
local _mod = (function()
return {
    activate = function(ctx, env, m)
        if not m or not m.prefix then return end
        local sep = util.path_sep()
        local libDir = util.join(m.prefix, "lib")
        local binDir = util.join(m.prefix, "bin")
        if m.libdirs and #m.libdirs > 0 then
            env.LD_LIBRARY_PATH = (env.LD_LIBRARY_PATH and env.LD_LIBRARY_PATH ~= "")
                and (libDir .. sep .. env.LD_LIBRARY_PATH) or libDir
        end
        if m.binaries and #m.binaries > 0 then
            env.PATH = (env.PATH and env.PATH ~= "") and (binDir .. sep .. env.PATH) or binDir
        end
        if ctx and type(ctx.tools) == "table" and m.bin_map and m.bin_map["nvidia-smi"] then
            ctx.tools["nvidia-smi"] = util.join(binDir, "nvidia-smi")
        end
    end,
}
end)()
return {
    consume = _mod.consume or _mod.activate,
    activate = _mod.activate,
}
