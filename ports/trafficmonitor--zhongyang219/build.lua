-- trafficmonitor--zhongyang219 1.86 -- Windows desktop application port (managed by gcpkg).
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.define {
    name = "trafficmonitor--zhongyang219",
    version = "1.86",
    license = "MIT",
    homepage = "https://github.com/zhongyang219/TrafficMonitor",
    description = "TrafficMonitor Windows taskbar network speed, CPU, and RAM monitor",
    abi_surface = "tool",
    source = {
        url = "https://codeload.github.com/zhongyang219/TrafficMonitor/tar.gz/refs/tags/V1.86",
        strip = 1,
    },
    dependencies = {},
    build = function(ctx)
        local osName = (ctx.os or "linux"):lower()
        local bindir = util.join(ctx.prefix, "bin")
        local srcdir = util.join(ctx.prefix, "share", "trafficmonitor--zhongyang219", "src")
        fs.mkdirs(bindir)
        fs.mkdirs(srcdir)
        local extHome = os.getenv("GCPKG_TRAFFICMONITOR_HOME") or "C:/Program Files/TrafficMonitor"
        if osName:find("win") or osName:find("mingw") then
            if fs.isfile(util.join(extHome, "TrafficMonitor.exe")) then
                ctx.exec({ "cp", "-a", extHome .. "/.", bindir }, { log = ctx.log })
                return { includes = {}, libdirs = {}, libs = {}, binaries = { bindir } }
            end
        end
        -- Stage upstream source tree cleanly; native Windows MSVC/MSBuild build or binary release required for GUI executable.
        ctx.exec({ "cp", "-a", ctx.src .. "/.", srcdir }, { log = ctx.log })
        return { includes = {}, libdirs = {}, libs = {}, binaries = { bindir } }
    end,
    exports = { binaries = { "@PREFIX@/bin" } },
}
