-- Active dual-contract `use.lua` for `ports/simplegpuhashtable--nosferalatu` (§9.2: separated `consume` dev vs `activate` runtime).
local util = require("gcpkg.util")
local function prepend(env, key, val)
    if not val or val == "" then return end
    local sep = util.path_sep()
    env[key] = (env[key] and env[key] ~= "") and (val .. sep .. env[key]) or val
end
local function add_runtime_loader(ctx, env, m)
    local libDir = (m.libdirs and m.libdirs[1]) or util.join(m.prefix, "lib")
    if m.linkage == "shared" or m.scope == "system" then
        local targetOs = (ctx and ctx.target_facts and ctx.target_facts.os) or ""
        local ldKey = (targetOs == "macos" or targetOs == "darwin") and "DYLD_LIBRARY_PATH" or "LD_LIBRARY_PATH"
        prepend(env, ldKey, libDir)
    end
end
return {
    consume = function(ctx, env, m)
        if not m or not m.prefix then return end
        local incDir = (m.includes and m.includes[1]) or util.join(m.prefix, "include")
        local libDir = (m.libdirs and m.libdirs[1]) or util.join(m.prefix, "lib")
        prepend(env, "CPATH", incDir)
        prepend(env, "LIBRARY_PATH", libDir)
        prepend(env, "PKG_CONFIG_PATH", util.join(libDir, "pkgconfig"))
        prepend(env, "CMAKE_PREFIX_PATH", m.prefix)
        prepend(env, "PATH", (m.binaries and m.binaries[1]) or util.join(m.prefix, "bin"))
        add_runtime_loader(ctx, env, m)
        if ctx and type(ctx.tools) == "table" then
            local ext = (util.path_sep() == ";") and ".exe" or ""
            ctx.tools["simplegpuhashtable"] = util.join((m.binaries and m.binaries[1]) or util.join(m.prefix, "bin"), "simplegpuhashtable" .. ext)
        end
    end,
    activate = function(ctx, env, m)
        if not m or not m.prefix then return end
        prepend(env, "PATH", (m.binaries and m.binaries[1]) or util.join(m.prefix, "bin"))
        add_runtime_loader(ctx, env, m)
        if ctx and type(ctx.tools) == "table" then
            local ext = (util.path_sep() == ";") and ".exe" or ""
            ctx.tools["simplegpuhashtable"] = util.join((m.binaries and m.binaries[1]) or util.join(m.prefix, "bin"), "simplegpuhashtable" .. ext)
        end
    end,
}
