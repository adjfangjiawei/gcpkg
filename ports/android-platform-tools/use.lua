-- Active `use.lua` for `ports/android-platform-tools`: exposes adb & fastboot tools.
local util = require("gcpkg.util")
return {
    activate = function(ctx, env, m)
        if not m or not m.prefix then return end
        local sep = util.path_sep()
        local binDir = util.join(m.prefix, "bin")
        env.PATH = (env.PATH and env.PATH ~= "") and (binDir .. sep .. env.PATH) or binDir
        env.ANDROID_PLATFORM_TOOLS = binDir
        local ext = (sep == ";") and ".cmd" or ""
        if ctx and type(ctx.tools) == "table" then
            ctx.tools.adb = util.join(binDir, "adb" .. ext)
            if not m.bin_map or m.bin_map.fastboot then
                ctx.tools.fastboot = util.join(binDir, "fastboot" .. ext)
            end
        end
    end,
}
