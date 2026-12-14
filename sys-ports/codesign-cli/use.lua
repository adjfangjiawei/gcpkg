-- Active `use.lua` for `sys-ports/codesign-cli`: exposes macOS `codesign`, `install_name_tool`, and `otool`.
local util = require("gcpkg.util")
local _mod = (function()
return {
    activate = function(ctx, env, m)
        if not m or not m.prefix then return end
        local b = util.join(m.prefix, "bin")
        env.PATH = (env.PATH and env.PATH ~= "") and (b .. util.path_sep() .. env.PATH) or b
        if ctx and type(ctx.tools) == "table" and type(m.bin_map) == "table" then
            ctx.tools.codesign = m.bin_map.codesign
            ctx.tools.install_name_tool = m.bin_map.install_name_tool
            ctx.tools.otool = m.bin_map.otool
        end
    end,
}
end)()
return {
    consume = _mod.consume or _mod.activate,
    activate = _mod.activate,
}
