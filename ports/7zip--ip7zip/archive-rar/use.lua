-- Active dual-contract use.lua (Boundary #76: consume=dev/build, activate=runtime only)
local util = require("gcpkg.util")
local function prepend(env, key, val)
    if not val or val == "" then return end
    local sep = util.path_sep()
    env[key] = (env[key] and env[key] ~= "") and (val .. sep .. env[key]) or val
end
return {
    consume = function(ctx, env, m)
        m = m or (ctx and ctx.manifest) or {}
        if not m.prefix then return end
        for _, inc in ipairs(m.includes or {}) do prepend(env, "CPATH", inc) end
        for _, ld in ipairs(m.libdirs or {}) do
            prepend(env, "LIBRARY_PATH", ld)
            prepend(env, "PKG_CONFIG_PATH", util.join(ld, "pkgconfig"))
        end
        prepend(env, "CMAKE_PREFIX_PATH", m.prefix)
    end,
    activate = function(ctx, env, m)
        m = m or (ctx and ctx.manifest) or {}
        if not m.prefix then return end
        if m.linkage == "shared" then
            local tgtOs = (ctx and ctx.target_facts and ctx.target_facts.os) or ""
            local key = (tgtOs == "macos" or tgtOs == "darwin") and "DYLD_LIBRARY_PATH" or "LD_LIBRARY_PATH"
            for _, ld in ipairs(m.libdirs or {}) do prepend(env, key, ld) end
        end
    end,
}
