-- Active dual-contract use.lua for library/header/data atom (§9.2: zero dev-var leak in activate).
local util = require("gcpkg.util")
return {
    consume = function(ctx, env, m)
        m = m or (ctx and ctx.manifest) or {}
        local isWin = (util.path_sep() == ";") or (ctx and ctx.target_facts and ctx.target_facts.os == "windows")
        local incVar = isWin and "INCLUDE" or "CPATH"
        local libVar = isWin and "LIB" or "LIBRARY_PATH"
        util.prepend(env, incVar, m.includes)
        util.prepend(env, libVar, m.libdirs)
        if m.prefix and m.prefix ~= "" and not isWin then
            util.prepend(env, "CMAKE_PREFIX_PATH", m.prefix)
        end
        return {
            includes = m.includes or {},
            libdirs = m.libdirs or {},
            runtime_libdirs = m.runtime_libdirs or {},
            libs = m.libs or {},
        }
    end,
    activate = function(ctx, env, m)
        m = m or (ctx and ctx.manifest) or {}
        local isWin = (util.path_sep() == ";") or (ctx and ctx.target_facts and ctx.target_facts.os == "windows")
        local rdirs = m.runtime_libdirs or ((m.linkage == "shared" or m.scope == "system") and m.libdirs or {})
        local ldKey = isWin and "PATH" or ((ctx and ctx.target_facts and ctx.target_facts.os == "macos") and "DYLD_LIBRARY_PATH" or "LD_LIBRARY_PATH")
        util.prepend(env, ldKey, rdirs)
    end,
}
