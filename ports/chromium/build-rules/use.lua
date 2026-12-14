-- Active dual-contract `use.lua` for `ports/chromium/build-rules` (§9.2).
local util = require("gcpkg.util")
local function _apply(ctx, env, m)
        if not m or not m.prefix then return end
        env.GCPKG_CHROMIUM_RULES_DIR = util.join(m.prefix, "share", "gcpkg")
        if ctx and type(ctx.rules_dirs) == "table" then
            ctx.rules_dirs["chromium"] = env.GCPKG_CHROMIUM_RULES_DIR
        end
end
return {
    consume = _apply,
    activate = _apply,
}
