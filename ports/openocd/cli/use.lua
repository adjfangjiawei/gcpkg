-- Active `use.lua` for `ports/openocd/cli`: exposes `openocd` executable & relocatable `share/openocd/scripts`.
local util = require("gcpkg.util")
local _mod = (function()
return {
    activate = function(ctx, env, m)
        if not m or not m.prefix then return end
        local sep = util.path_sep()
        local binDir = util.join(m.prefix, "bin")
        env.PATH = (env.PATH and env.PATH ~= "") and (binDir .. sep .. env.PATH) or binDir
        if ctx and type(ctx.tools) == "table" then
            if type(m.bin_map) == "table" and m.bin_map.openocd then
                ctx.tools.openocd = m.bin_map.openocd
            else
                local ext = (sep == ";") and ".exe" or ""
                ctx.tools.openocd = util.join(binDir, "openocd" .. ext)
            end
        end
        env.OPENOCD_SCRIPTS = util.join(m.prefix, "share", "openocd", "scripts")
    end,
}
end)()
return {
    consume = _mod.consume or _mod.activate,
    activate = _mod.activate,
}
