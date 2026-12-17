-- Active dual-contract `use.lua` for `ports/skia--google/config` (§9.2)
local util = require("gcpkg.util")
return {
    consume = function(ctx, env, m)
        if not m or not m.prefix then return end
        local incs = (type(m.includes) == "table" and #m.includes > 0) and m.includes or { util.join(m.prefix, "include", "skia") }
        for _, incDir in ipairs(incs) do
            util.prepend(env, "CPATH", incDir)
        end
        util.prepend(env, "CMAKE_PREFIX_PATH", m.prefix)
        util.prepend(env, "PKG_CONFIG_PATH", util.join(m.prefix, "lib", "pkgconfig"))
    end,
    activate = function(ctx, env, m)
        -- Header-only L0 config layer; no runtime shared library path mutation required.
    end,
}
