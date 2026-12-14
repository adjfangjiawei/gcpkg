-- Active `use.lua` for `ports/7zip--ip7zip`: exposes 7zz / 7z / 7za archiver tools.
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
            local ext = (sep == ";") and ".exe" or ""
            ctx.tools["7zz"] = bm["7zz"] or bm["7z"] or bm["7za"] or util.join(binDir, "7zz" .. ext)
            ctx.tools["7z"] = bm["7z"] or bm["7zz"] or bm["7za"] or util.join(binDir, "7z" .. ext)
        end
    end,
}
end)()
return {
    consume = _mod.consume or _mod.activate,
    activate = _mod.activate,
}
