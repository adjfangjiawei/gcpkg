-- Active `use.lua` for `ports/patchelf--nixos`: exposes `patchelf` binary in PATH & `ctx.tools.patchelf`.
local util = require("gcpkg.util")
local _mod = (function()
return {
    activate = function(ctx, env, m)
        if not m or not m.prefix then return end
        local sep = util.path_sep()
        local binDir = util.join(m.prefix, "bin")
        env.PATH = (env.PATH and env.PATH ~= "") and (binDir .. sep .. env.PATH) or binDir
        if ctx and type(ctx.tools) == "table" then
            if type(m.bin_map) == "table" and m.bin_map.patchelf then
                ctx.tools.patchelf = m.bin_map.patchelf
            else
                local ext = (sep == ";") and ".exe" or ""
                ctx.tools.patchelf = util.join(binDir, "patchelf" .. ext)
            end
        end
    end,
}
end)()
return {
    consume = _mod.consume or _mod.activate,
    activate = _mod.activate,
}
