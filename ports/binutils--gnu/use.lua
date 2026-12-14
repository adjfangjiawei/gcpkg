-- Active `use.lua` for `ports/binutils--gnu`: exposes GNU binutils (ar/ranlib/nm/strip/ld/as/objcopy/objdump/readelf).
local util = require("gcpkg.util")
local _mod = (function()
return {
    activate = function(ctx, env, m)
        if not m or not m.prefix then return end
        local sep = util.path_sep()
        local binDir = util.join(m.prefix, "bin")
        env.PATH = (env.PATH and env.PATH ~= "") and (binDir .. sep .. env.PATH) or binDir
        if ctx and type(ctx.tools) == "table" then
            for _, t in ipairs({ "ar", "ranlib", "nm", "strip", "objcopy", "objdump", "readelf", "as", "ld" }) do
                if not m.bin_map or m.bin_map[t] then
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
