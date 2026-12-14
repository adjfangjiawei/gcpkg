-- Active `use.lua` for `ports/gcc--gnu`: exposes gcc, g++, gfortran tool paths.
local util = require("gcpkg.util")
local _mod = (function()
return {
    activate = function(ctx, env, m)
        if not m or not m.prefix then return end
        local sep = util.path_sep()
        local binDir = util.join(m.prefix, "bin")
        env.PATH = (env.PATH and env.PATH ~= "") and (binDir .. sep .. env.PATH) or binDir
        local ext = (sep == ";") and ".cmd" or ""
        if ctx and type(ctx.tools) == "table" then
            for _, t in ipairs({ "gcc", "g++", "gfortran", "ar", "ranlib", "nm", "strip", "ld" }) do
                if not m.bin_map or m.bin_map[t] then
                    ctx.tools[t] = util.join(binDir, t .. ext)
                end
            end
        end
    end,
}
end)()
return {
    consume = _mod.consume or _mod.activate,
    activate = _mod.activate,
}
