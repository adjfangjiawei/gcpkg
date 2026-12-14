-- Active `use.lua` for `ports/coreutils--gnu/sha256sum`: exposes `sha256sum` on PATH & `ctx.tools.sha256sum`.
local util = require("gcpkg.util")
local _mod = (function()
return {
    activate = function(ctx, env, m)
        if not m or not m.prefix then return end
        local sep = util.path_sep()
        local binDir = (type(m.binaries) == "table" and m.binaries[1]) or util.join(m.prefix, "bin")
        env.PATH = (env.PATH and env.PATH ~= "") and (binDir .. sep .. env.PATH) or binDir
        if ctx and type(ctx.tools) == "table" then
            local bm = type(m.bin_map) == "table" and m.bin_map or {}
            ctx.tools.sha256sum = bm.sha256sum or bm.gsha256sum or util.join(binDir, "sha256sum")
        end
    end,
}
end)()
return {
    consume = _mod.consume or _mod.activate,
    activate = _mod.activate,
}
