-- Active `use.lua` for `ports/fortran`: exposes FC compiler and fpm binary paths.
local util = require("gcpkg.util")
local _mod = (function()
return {
    activate = function(ctx, env, m)
        if not m or not m.prefix then return end
        if m.binaries and #m.binaries > 0 then
            local sep = util.path_sep()
            local binDir = util.join(m.prefix, "bin")
            env.PATH = (env.PATH and env.PATH ~= "") and (binDir .. sep .. env.PATH) or binDir
            if ctx and type(ctx.tools) == "table" then
                if m.bin_map and m.bin_map.flang then ctx.tools.flang = util.join(binDir, "flang"); env.FC = ctx.tools.flang
                elseif m.bin_map and m.bin_map.gfortran then ctx.tools.gfortran = util.join(binDir, "gfortran"); env.FC = ctx.tools.gfortran end
                if m.bin_map and m.bin_map.fpm then ctx.tools.fpm = util.join(binDir, "fpm") end
            end
        end
    end,
}
end)()
return {
    consume = _mod.consume or _mod.activate,
    activate = _mod.activate,
}
