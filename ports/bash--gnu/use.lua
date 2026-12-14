-- Active `use.lua` for `ports/bash--gnu`: exposes bash binary & default SHELL.
local util = require("gcpkg.util")
local _mod = (function()
return {
    activate = function(ctx, env, m)
        if not m or not m.prefix then return end
        local sep = util.path_sep()
        local binDir = util.join(m.prefix, "bin")
        local bashBin = util.join(binDir, "bash")
        env.PATH = (env.PATH and env.PATH ~= "") and (binDir .. sep .. env.PATH) or binDir
        if not env.SHELL or env.SHELL == "" then env.SHELL = bashBin end
        if ctx and type(ctx.tools) == "table" then
            ctx.tools.bash = bashBin
        end
    end,
}
end)()
return {
    consume = _mod.consume or _mod.activate,
    activate = _mod.activate,
}
