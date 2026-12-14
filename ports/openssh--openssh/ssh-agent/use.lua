local util = require("gcpkg.util")
local _mod = (function()
return {
    activate = function(ctx, env, m)
        if not m or not m.prefix then return end
        local sep = util.path_sep()
        local binDir = (m.binaries and m.binaries[1]) or util.join(m.prefix, "bin")
        env.PATH = (env.PATH and env.PATH ~= "") and (binDir .. sep .. env.PATH) or binDir
        if ctx and type(ctx.tools) == "table" then
            ctx.tools["ssh-agent"] = (m.bin_map and m.bin_map["ssh-agent"]) or util.join(binDir, "ssh-agent")
            ctx.tools["ssh-add"] = (m.bin_map and m.bin_map["ssh-add"]) or util.join(binDir, "ssh-add")
        end
    end,
}
end)()
return {
    consume = _mod.consume or _mod.activate,
    activate = _mod.activate,
}
