-- Active `use.lua` for `ports/patch--gnu`: exposes patch binary tool path.
local util = require("gcpkg.util")
local _mod = (function()
return {
    activate = function(ctx, env, m)
        if not m or not m.prefix then return end
        local sep = util.path_sep()
        local binDir = (type(m.binaries) == "table" and m.binaries[1]) or util.join(m.prefix, "bin")
        env.PATH = (env.PATH and env.PATH ~= "") and (binDir .. sep .. env.PATH) or binDir
        if ctx and type(ctx.tools) == "table" then
            if type(m.bin_map) == "table" and (m.bin_map.patch or m.bin_map.gpatch) then
                ctx.tools.patch = m.bin_map.patch or m.bin_map.gpatch
            else
                local ext = (sep == ";") and ".exe" or ""
                ctx.tools.patch = util.join(binDir, "patch" .. ext)
            end
        end
    end,
}
end)()
return {
    consume = _mod.consume or _mod.activate,
    activate = _mod.activate,
}
