-- Active `use.lua` for `ports/curl`: exposes curl CLI, libcurl headers/libs, pkg-config, and CMake prefix.
local util = require("gcpkg.util")
local _mod = (function()
return {
    activate = function(ctx, env, m)
        if not m or not m.prefix then return end
        local sep = util.path_sep()
        local isWin = (sep == ";")
        local binDir = (type(m.binaries) == "table" and m.binaries[1]) or util.join(m.prefix, "bin")
        local incDir = (type(m.includes) == "table" and m.includes[1]) or util.join(m.prefix, "include")
        local libDir = (type(m.libdirs) == "table" and m.libdirs[1]) or util.join(m.prefix, "lib")
        local pcDir = util.join(libDir, "pkgconfig")
        local function prepend(k, v)
            if not v or v == "" then return end
            env[k] = (env[k] and env[k] ~= "") and (v .. sep .. env[k]) or v
        end
        if m.binaries and #m.binaries > 0 then
            prepend("PATH", binDir)
            if ctx and type(ctx.tools) == "table" then
                if type(m.bin_map) == "table" and m.bin_map.curl then
                    ctx.tools.curl = m.bin_map.curl
                else
                    ctx.tools.curl = util.join(binDir, isWin and "curl.exe" or "curl")
                end
            end
        end
        if m.includes and #m.includes > 0 then
            prepend("CPATH", incDir)
        end
        if m.libdirs and #m.libdirs > 0 then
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
        end
    end,
}
end)()
return {
    consume = _mod.consume or _mod.activate,
    activate = _mod.activate,
}
