-- Active `use.lua` for `ports/autoconf--gnu`: exposes autoconf/autoreconf/autoheader/autom4te tools.
local util = require("gcpkg.util")
local _mod = (function()
return {
    activate = function(ctx, env, m)
        if not m or not m.prefix then return end
        local sep = util.path_sep()
        local binDir = util.join(m.prefix, "bin")
        env.PATH = (env.PATH and env.PATH ~= "") and (binDir .. sep .. env.PATH) or binDir
        env.AUTOCONF = util.join(binDir, "autoconf")
        env.AUTOHEADER = util.join(binDir, "autoheader")
        env.AUTOM4TE = util.join(binDir, "autom4te")
        if ctx and type(ctx.tools) == "table" then
            for _, t in ipairs({ "autoconf", "autoheader", "autoreconf", "autom4te" }) do
                ctx.tools[t] = util.join(binDir, t)
            end
        end
    end,
}
end)()
return {
    consume = _mod.consume or _mod.activate,
    activate = _mod.activate,
}
