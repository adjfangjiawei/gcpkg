-- Active `use.lua` for `ports/perl`: exposes perl binary & PERL env var.
local util = require("gcpkg.util")
local _mod = (function()
return {
    activate = function(ctx, env, m)
        if not m or not m.prefix then return end
        local sep = util.path_sep()
        local binDir = util.join(m.prefix, "bin")
        local ext = (sep == ";") and ".cmd" or ""
        local perlBin = util.join(binDir, "perl" .. ext)
        env.PATH = (env.PATH and env.PATH ~= "") and (binDir .. sep .. env.PATH) or binDir
        if not env.PERL or env.PERL == "" then env.PERL = perlBin end
        if ctx and type(ctx.tools) == "table" then ctx.tools.perl = perlBin end
    end,
}
end)()
return {
    consume = _mod.consume or _mod.activate,
    activate = _mod.activate,
}
