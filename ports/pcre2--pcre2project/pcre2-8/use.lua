-- Active `use.lua` for `ports/pcre2--pcre2project/pcre2-8`: exposes pcre2 headers, libpcre2-8, pkg-config, and CMake prefix.
local util = require("gcpkg.util")
return {
    activate = function(ctx, env, m)
        if not m or not m.prefix then return end
        local sep = util.path_sep()
        local isWin = (sep == ";")
        local incDir = (type(m.includes) == "table" and m.includes[1]) or util.join(m.prefix, "include")
        local libDir = (type(m.libdirs) == "table" and m.libdirs[1]) or util.join(m.prefix, "lib")
        local pcDir = util.join(libDir, "pkgconfig")
        local function prepend(k, v)
            if not v or v == "" then return end
            env[k] = (env[k] and env[k] ~= "") and (v .. sep .. env[k]) or v
        end
        prepend("CPATH", incDir)
        prepend("LIBRARY_PATH", libDir)
        prepend("PKG_CONFIG_PATH", pcDir)
        prepend("CMAKE_PREFIX_PATH", m.prefix)
        if m.linkage == "shared" or m.scope == "system" then
            if isWin then
                prepend("PATH", libDir)
            else
                local hostOs = (ctx and ctx.host_facts and ctx.host_facts.os) or ""
                prepend((hostOs == "macos" or hostOs == "darwin") and "DYLD_LIBRARY_PATH" or "LD_LIBRARY_PATH", libDir)
            end
        end
    end,
}
