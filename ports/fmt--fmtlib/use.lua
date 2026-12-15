-- Active dual-contract use.lua (Boundary #76: consume=dev/build, activate=runtime only; ZERO static values!)
local util = require("gcpkg.util")
local function add_runtime_loader(ctx, env, m)
    if m.linkage == "shared" or m.scope == "system" then
        local sep = util.path_sep()
        if sep == ";" then
            util.prepend(env, "PATH", util.join(m.prefix, "bin"))
            util.prepend(env, "PATH", m.libdirs)
        else
            local tgtOs = (ctx and ctx.target_facts and ctx.target_facts.os)
                or (ctx and ctx.host_facts and ctx.host_facts.os) or ""
            local key = (tgtOs == "macos" or tgtOs == "darwin") and "DYLD_LIBRARY_PATH" or "LD_LIBRARY_PATH"
            util.prepend(env, key, m.libdirs)
        end
    end
end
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
        add_runtime_loader(ctx, env, m)
    end,
    activate = function(ctx, env, m)
        m = m or (ctx and ctx.manifest) or {}
        if not m.prefix then return end
        add_runtime_loader(ctx, env, m)
    end,
}
