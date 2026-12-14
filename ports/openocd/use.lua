-- Active `use.lua` for `ports/openocd`: exposes openocd binary and relocatable scripts directory.
local util = require("gcpkg.util")
local _mod = (function()
return {
    activate = function(ctx, env, m)
        if not m or not m.prefix then return end
        local sep = util.path_sep()
        local binDir = util.join(m.prefix, "bin")
        env.PATH = (env.PATH and env.PATH ~= "") and (binDir .. sep .. env.PATH) or binDir
        local fs = (ctx and ctx.fs) or nil
        if ctx and type(ctx.tools) == "table" then
            if type(m.bin_map) == "table" and m.bin_map.openocd then
                ctx.tools.openocd = m.bin_map.openocd
            else
                local ext = (sep == ";") and ((m.mode == "source") and ".exe" or ".cmd") or ""
                ctx.tools.openocd = util.join(binDir, "openocd" .. ext)
            end
        end
        local scriptsDir = util.join(m.prefix, "share", "openocd", "scripts")
        if m.mode == "source" or (fs and type(fs.isdir) == "function" and fs.isdir(scriptsDir)) then
            env.OPENOCD_SCRIPTS = scriptsDir
        end
    end,
}
end)()
return {
    consume = _mod.consume or _mod.activate,
    activate = _mod.activate,
}
