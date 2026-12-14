-- Active dual-contract use.lua for library/header/data atom (§9.2: zero dev-var leak in activate).
local util = require("gcpkg.util")
local function prepend(env, key, val)
    if not val or val == "" then return end
    local sep = util.path_sep()
    env[key] = (env[key] and env[key] ~= "") and (val .. sep .. env[key]) or val
end
return {
    consume = function(ctx, env, m)
        m = m or (ctx and ctx.manifest) or {}
        local isWin = (util.path_sep() == ";") or (ctx and ctx.target_facts and ctx.target_facts.os == "windows")
        local incVar = isWin and "INCLUDE" or "CPATH"
        local libVar = isWin and "LIB" or "LIBRARY_PATH"
        for _, inc in ipairs(m.includes or {}) do prepend(env, incVar, inc) end
        for _, ld in ipairs(m.libdirs or {}) do prepend(env, libVar, ld) end
        if m.prefix and m.prefix ~= "" and not isWin then
            prepend(env, "CMAKE_PREFIX_PATH", m.prefix)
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
        for _, ld in ipairs(rdirs or {}) do
            if isWin then
                prepend(env, "PATH", ld)
            else
                local ldKey = (ctx and ctx.target_facts and ctx.target_facts.os == "macos") and "DYLD_LIBRARY_PATH" or "LD_LIBRARY_PATH"
                prepend(env, ldKey, ld)
            end
        end
    end,
}
