-- Active dual-contract use.lua (§9.2: consume for dev/build vs activate for runtime).
local util = require("gcpkg.util")
local function apply_runtime(ctx, env, m)
    if not m then return end
    util.prepend(env, "PATH", m.binaries)
    if ctx then util.merge_into(ctx.tools, m.bin_map) end
    local isWin = (util.path_sep() == ";") or (ctx and ctx.target_facts and ctx.target_facts.os == "windows")
    local ldKey = isWin and "PATH" or ((ctx and ctx.target_facts and ctx.target_facts.os == "macos") and "DYLD_LIBRARY_PATH" or "LD_LIBRARY_PATH")
    util.prepend(env, ldKey, m.runtime_libdirs)
end
return {
    consume = function(ctx, env, m)
        m = m or (ctx and ctx.manifest) or {}
        local isWin = (util.path_sep() == ";") or (ctx and ctx.target_facts and ctx.target_facts.os == "windows")
        local incVar = isWin and "INCLUDE" or "CPATH"
        local libVar = isWin and "LIB" or "LIBRARY_PATH"
        util.prepend(env, incVar, m.includes)
        util.prepend(env, libVar, m.libdirs)
        apply_runtime(ctx, env, m)
        return {
            binaries = m.binaries or {},
            bin_map = m.bin_map or {},
            includes = m.includes or {},
            libdirs = m.libdirs or {},
            runtime_libdirs = m.runtime_libdirs or {},
            libs = m.libs or {},
        }
    end,
    activate = function(ctx, env, m)
        m = m or (ctx and ctx.manifest) or {}
        apply_runtime(ctx, env, m)
    end,
}
