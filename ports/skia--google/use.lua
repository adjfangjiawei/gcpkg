-- Active dual-contract `use.lua` for `ports/skia--google` (§9.2: `consume` dev/build vs `activate` runtime).
local util = require("gcpkg.util")
local function apply_runtime(ctx, env, m)
    if not m or not m.prefix then return end
    local libDir = (type(m.libdirs) == "table" and m.libdirs[1]) or util.join(m.prefix, "lib")
    if m.libdirs and #m.libdirs > 0 and (m.linkage == "shared" or m.scope == "system") then
        local sep = util.path_sep()
        if sep == ";" then
            util.prepend(env, "PATH", libDir)
        else
            local tgtOs = (ctx and ctx.target_facts and ctx.target_facts.os)
                or (ctx and ctx.host_facts and ctx.host_facts.os) or ""
            util.prepend(env, (tgtOs == "macos" or tgtOs == "darwin") and "DYLD_LIBRARY_PATH" or "LD_LIBRARY_PATH", libDir)
        end
    end
end
return {
    consume = function(ctx, env, m)
        if not m or not m.prefix then return end
        local incs = (type(m.includes) == "table" and #m.includes > 0) and m.includes or { util.join(m.prefix, "include", "skia") }
        for _, incDir in ipairs(incs) do
            util.prepend(env, "CPATH", incDir)
        end
        local libDir = (type(m.libdirs) == "table" and m.libdirs[1]) or util.join(m.prefix, "lib")
        if m.libdirs and #m.libdirs > 0 then
            util.prepend(env, "LIBRARY_PATH", libDir)
            util.prepend(env, "PKG_CONFIG_PATH", util.join(libDir, "pkgconfig"))
            util.prepend(env, "CMAKE_PREFIX_PATH", m.prefix)
        end
        apply_runtime(ctx, env, m)
    end,
    activate = apply_runtime,
}
