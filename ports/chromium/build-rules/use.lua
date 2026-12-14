-- Active `use.lua` for `ports/chromium/build-rules`: exposes Chromium GN helper rules dir to dependent ports.
local util = require("gcpkg.util")
local _mod = (function()
return {
    activate = function(ctx, env, m)
        if not m or not m.prefix then return end
        env.GCPKG_CHROMIUM_RULES_DIR = util.join(m.prefix, "share", "gcpkg")
        if ctx and type(ctx.rules_dirs) == "table" then
            ctx.rules_dirs["chromium"] = env.GCPKG_CHROMIUM_RULES_DIR
        end
    end,
}
end)()
return {
    consume = _mod.consume or _mod.activate,
    activate = _mod.activate,
}
