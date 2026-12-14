-- Active dual-contract use.lua (§9.2: consume for dev/build vs activate for runtime).
local util = require("gcpkg.util")
local function prepend(env, key, val)
    if not val or val == "" then return end
    local sep = util.path_sep()
    env[key] = (env[key] and env[key] ~= "") and (val .. sep .. env[key]) or val
end
local function apply_runtime(ctx, env, m)
    if not m then return end
    for _, b in ipairs(m.binaries or {}) do prepend(env, "PATH", b) end
    if ctx and type(ctx.tools) == "table" and type(m.bin_map) == "table" then
        for k, v in pairs(m.bin_map) do
            if type(v) == "string" and v ~= "" then ctx.tools[k] = v end
        end
    end
    local isWin = (util.path_sep() == ";") or (ctx and ctx.target_facts and ctx.target_facts.os == "windows")
    for _, rd in ipairs(m.runtime_libdirs or {}) do
        if isWin then
            prepend(env, "PATH", rd)
        else
            local ldKey = (ctx and ctx.target_facts and ctx.target_facts.os == "macos") and "DYLD_LIBRARY_PATH" or "LD_LIBRARY_PATH"
            prepend(env, ldKey, rd)
        end
    end
end
return {
    consume = function(ctx, env, m)
        m = m or (ctx and ctx.manifest) or {}
        local isWin = (util.path_sep() == ";") or (ctx and ctx.target_facts and ctx.target_facts.os == "windows")
        local incVar = isWin and "INCLUDE" or "CPATH"
        local libVar = isWin and "LIB" or "LIBRARY_PATH"
        for _, inc in ipairs(m.includes or {}) do prepend(env, incVar, inc) end
        for _, ld in ipairs(m.libdirs or {}) do prepend(env, libVar, ld) end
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
