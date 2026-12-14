-- Active `use.lua` for `ports/gn--timniederhausen`: exposes gn binary to PATH and ctx.tools.
local util = require("gcpkg.util")
local _mod = (function()
return {
    activate = function(ctx, env, m)
        if not m or not m.prefix then return end
        local sep = util.path_sep()
        local binDir = util.join(m.prefix, "bin")
        env.PATH = (env.PATH and env.PATH ~= "") and (binDir .. sep .. env.PATH) or binDir
        local ext = (sep == ";") and ".exe" or ""
        if ctx and type(ctx.tools) == "table" then
            ctx.tools.gn = util.join(binDir, "gn" .. ext)
        end
    end,
}
end)()
return {
    consume = _mod.consume or _mod.activate,
    activate = _mod.activate,
}
