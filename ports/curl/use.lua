-- Active dual-contract `use.lua` for `ports/curl` (§9.2: `consume` dev/build vs `activate` runtime).
local util = require("gcpkg.util")
local function prepend(env, k, v)
    if not v or v == "" then return end
    local sep = util.path_sep()
    env[k] = (env[k] and env[k] ~= "") and (v .. sep .. env[k]) or v
end
local function apply_runtime(ctx, env, m)
    if not m or not m.prefix then return end
    local sep = util.path_sep()
    local isWin = (sep == ";")
    local binDir = (type(m.binaries) == "table" and m.binaries[1]) or util.join(m.prefix, "bin")
    local libDir = (type(m.libdirs) == "table" and m.libdirs[1]) or util.join(m.prefix, "lib")
    if m.binaries and #m.binaries > 0 then
        prepend(env, "PATH", binDir)
        if ctx and type(ctx.tools) == "table" then
            if type(m.bin_map) == "table" and m.bin_map.curl then
                ctx.tools.curl = m.bin_map.curl
            else
                ctx.tools.curl = util.join(binDir, isWin and "curl.exe" or "curl")
            end
        end
    end
    if m.libdirs and #m.libdirs > 0 and (m.linkage == "shared" or m.scope == "system") then
        if isWin then
            prepend(env, "PATH", libDir)
        else
            local tgtOs = (ctx and ctx.target_facts and ctx.target_facts.os)
                or (ctx and ctx.host_facts and ctx.host_facts.os) or ""
            prepend((tgtOs == "macos" or tgtOs == "darwin") and "DYLD_LIBRARY_PATH" or "LD_LIBRARY_PATH", libDir)
        end
    end
end
return {
    consume = function(ctx, env, m)
        if not m or not m.prefix then return end
        local incDir = (type(m.includes) == "table" and m.includes[1]) or util.join(m.prefix, "include")
        local libDir = (type(m.libdirs) == "table" and m.libdirs[1]) or util.join(m.prefix, "lib")
        local pcDir = util.join(libDir, "pkgconfig")
        if m.includes and #m.includes > 0 then
            prepend(env, "CPATH", incDir)
        end
        if m.libdirs and #m.libdirs > 0 then
            prepend(env, "LIBRARY_PATH", libDir)
            prepend(env, "PKG_CONFIG_PATH", pcDir)
            prepend(env, "CMAKE_PREFIX_PATH", m.prefix)
        end
        apply_runtime(ctx, env, m)
    end,
    activate = apply_runtime,
}
