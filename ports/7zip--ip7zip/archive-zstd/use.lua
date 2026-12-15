-- Active dual-contract use.lua (Boundary #76: consume=dev/build, activate=runtime only)
local util = require("gcpkg.util")
return {
    consume = function(ctx, env, m)
        m = m or (ctx and ctx.manifest) or {}
        if not m.prefix then return end
        util.prepend(env, "CPATH", m.includes)
        for _, ld in ipairs(m.libdirs or {}) do
            util.prepend(env, "LIBRARY_PATH", ld)
            util.prepend(env, "PKG_CONFIG_PATH", util.join(ld, "pkgconfig"))
        end
        util.prepend(env, "CMAKE_PREFIX_PATH", m.prefix)
    end,
    activate = function(ctx, env, m)
        m = m or (ctx and ctx.manifest) or {}
        if not m.prefix then return end
        if m.linkage == "shared" then
            local tgtOs = (ctx and ctx.target_facts and ctx.target_facts.os) or ""
            local key = (tgtOs == "macos" or tgtOs == "darwin") and "DYLD_LIBRARY_PATH" or "LD_LIBRARY_PATH"
            util.prepend(env, key, m.libdirs)
        end
    end,
}
