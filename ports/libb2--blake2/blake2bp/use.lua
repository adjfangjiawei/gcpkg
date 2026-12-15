-- Active dual-contract use.lua (Boundary #76: consume=dev/build, activate=runtime only; ZERO static values!)
local util = require("gcpkg.util")
local function prepend(env, key, val)
    if not val or val == "" then return end
    local sep = util.path_sep()
    env[key] = (env[key] and env[key] ~= "") and (val .. sep .. env[key]) or val
end
local function add_runtime_loader(ctx, env, m)
    if m.linkage == "shared" or m.scope == "system" then
        local sep = util.path_sep()
        if sep == ";" then
            prepend(env, "PATH", util.join(m.prefix, "bin"))
            for _, ld in ipairs(m.libdirs or {}) do prepend(env, "PATH", ld) end
        else
            local tgtOs = (ctx and ctx.target_facts and ctx.target_facts.os)
                or (ctx and ctx.host_facts and ctx.host_facts.os) or ""
            local key = (tgtOs == "macos" or tgtOs == "darwin") and "DYLD_LIBRARY_PATH" or "LD_LIBRARY_PATH"
            for _, ld in ipairs(m.libdirs or {}) do prepend(env, key, ld) end
        end
    end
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
        add_runtime_loader(ctx, env, m)
    end,
    activate = function(ctx, env, m)
        m = m or (ctx and ctx.manifest) or {}
        if not m.prefix then return end
        add_runtime_loader(ctx, env, m)
    end,
}
