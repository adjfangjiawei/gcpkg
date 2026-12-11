-- virtualdub2--shekh 17 -- Windows desktop application port (managed by gcpkg).
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.define {
    name = "virtualdub2--shekh",
    version = "17",
    license = "GPL-2.0-or-later",
    homepage = "https://github.com/shekh/VirtualDub2",
    description = "VirtualDub2 streamlined video capture and linear processing utility for Windows",
    abi_surface = "tool",
    source = {
        url = "https://codeload.github.com/shekh/VirtualDub2/tar.gz/refs/tags/v17",
        strip = 1,
    },
    dependencies = {},
    build = function(ctx)
        local osName = (ctx.os or "linux"):lower()
        local bindir = util.join(ctx.prefix, "bin")
        local srcdir = util.join(ctx.prefix, "share", "virtualdub2--shekh", "src")
        fs.mkdirs(bindir)
        fs.mkdirs(srcdir)
        local extHome = os.getenv("GCPKG_VIRTUALDUB_HOME") or "C:/Program Files/VirtualDub2"
        if osName:find("win") or osName:find("mingw") then
            if fs.isfile(util.join(extHome, "VirtualDub64.exe")) then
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
