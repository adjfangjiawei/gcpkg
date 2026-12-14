-- Active `use.lua` for `ports/android-platform-tools`: exposes adb & fastboot tools.
local util = require("gcpkg.util")
local _mod = (function()
return {
    activate = function(ctx, env, m)
        if not m or not m.prefix then return end
        local sep = util.path_sep()
        local binDir = (m.binaries and m.binaries[1]) or util.join(m.prefix, "bin")
        env.PATH = (env.PATH and env.PATH ~= "") and (binDir .. sep .. env.PATH) or binDir
        env.ANDROID_PLATFORM_TOOLS = binDir
        local ext = (sep == ";") and ((m.scope == "system") and ".cmd" or ".exe") or ""
        if ctx and type(ctx.tools) == "table" then
            ctx.tools.adb = (m.bin_map and m.bin_map.adb) or util.join(binDir, "adb" .. ext)
            if not m.bin_map or m.bin_map.fastboot then
                ctx.tools.fastboot = (m.bin_map and m.bin_map.fastboot) or util.join(binDir, "fastboot" .. ext)
            end
        end
    end,
}
end)()
return {
    consume = _mod.consume or _mod.activate,
    activate = _mod.activate,
}
