-- Active `use.lua` for `ports/posix-tools`: appends isolated POSIX utility wrappers to PATH and sets CONFIG_SHELL.
local util = require("gcpkg.util")
local _mod = (function()
return {
    activate = function(ctx, env, m)
        if not m or not m.prefix then return end
        local sep = util.path_sep()
        local binDir = util.join(m.prefix, "bin")
        -- Append (not prepend) so explicit higher-priority tool ports always win over base POSIX tools.
        env.PATH = (env.PATH and env.PATH ~= "") and (env.PATH .. sep .. binDir) or binDir
        local shBin = util.join(binDir, "sh")
        if not env.CONFIG_SHELL or env.CONFIG_SHELL == "" then
            env.CONFIG_SHELL = shBin
        end
        if ctx and type(ctx.tools) == "table" then
            for _, t in ipairs({ "sh", "sed", "awk", "grep", "find", "install", "diff", "xargs", "env" }) do
                if not ctx.tools[t] then
                    ctx.tools[t] = util.join(binDir, t)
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
