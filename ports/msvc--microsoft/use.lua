-- Active `use.lua` for `ports/msvc--microsoft`: exports MSVC_HOME, INCLUDE, LIB, PATH, and cl/link/lib tools.
local util = require("gcpkg.util")
local _mod = (function()
return {
    activate = function(ctx, env, m)
        if not m or not m.prefix then return end
        local sep = util.path_sep()
        local binDir = util.join(m.prefix, "bin")
        local incDir = util.join(m.prefix, "include")
        local libDir = util.join(m.prefix, "lib")
        env.MSVC_HOME = m.prefix
        if m.binaries and #m.binaries > 0 then
            env.PATH = (env.PATH and env.PATH ~= "") and (binDir .. sep .. env.PATH) or binDir
        end
        if m.includes and #m.includes > 0 then
            env.INCLUDE = (env.INCLUDE and env.INCLUDE ~= "") and (incDir .. sep .. env.INCLUDE) or incDir
        end
        if m.libdirs and #m.libdirs > 0 then
            env.LIB = (env.LIB and env.LIB ~= "") and (libDir .. sep .. env.LIB) or libDir
        end
        if ctx and type(ctx.tools) == "table" then
            for _, t in ipairs({ "cl", "link", "lib", "nmake" }) do
                if m.bin_map and m.bin_map[t] then ctx.tools[t] = util.join(binDir, t .. ".cmd") end
            end
        end
    end,
}
end)()
return {
    consume = _mod.consume or _mod.activate,
    activate = _mod.activate,
}
