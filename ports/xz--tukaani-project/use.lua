-- Active `use.lua` for zero-recompile umbrella `ports/xz--tukaani-project`.
local util = require("gcpkg.util")
local function prepend(env, sep, k, v)
    if not v or v == "" then return end
    env[k] = (env[k] and env[k] ~= "") and (v .. sep .. env[k]) or v
end
return {
    consume = function(_ctx, env, m)
        if not m or not m.prefix then return end
        local sep = util.path_sep()
        for _, inc in ipairs(m.includes or {}) do prepend(env, sep, "CPATH", inc) end
        for _, ld in ipairs(m.libdirs or {}) do prepend(env, sep, "LIBRARY_PATH", ld) end
        for _, pc in ipairs(m.pkgconfig_dirs or {}) do prepend(env, sep, "PKG_CONFIG_PATH", pc) end
        prepend(env, sep, "CMAKE_PREFIX_PATH", m.prefix)
    end,
    activate = function(ctx, env, m)
        if not m or not m.prefix then return end
        if m.linkage == "shared" or m.scope == "system" then
            local sep = util.path_sep()
            local libDir = (type(m.libdirs) == "table" and m.libdirs[1]) or nil
            if libDir then
                if sep == ";" then
                    prepend(env, sep, "PATH", libDir)
                else
                    local hostOs = (ctx and ctx.host_facts and ctx.host_facts.os) or ""
                    prepend(env, sep, (hostOs == "macos" or hostOs == "darwin") and "DYLD_LIBRARY_PATH" or "LD_LIBRARY_PATH", libDir)
                end
            end
        end
    end,
}
