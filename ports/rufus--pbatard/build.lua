-- rufus--pbatard 4.16 -- Windows desktop application port (managed by gcpkg).
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.define {
    name = "rufus--pbatard",
    version = "4.16",
    license = "GPL-3.0-or-later",
    homepage = "https://rufus.ie",
    description = "Rufus reliable bootable USB flash drive creation utility for Windows",
    abi_surface = "tool",
    source = {
        url = "https://codeload.github.com/pbatard/rufus/tar.gz/refs/tags/v4.16",
        strip = 1,
    },
    dependencies = {},
    build = function(ctx)
        local osName = (ctx.os or "linux"):lower()
        local bindir = util.join(ctx.prefix, "bin")
        local srcdir = util.join(ctx.prefix, "share", "rufus--pbatard", "src")
        fs.mkdirs(bindir)
        fs.mkdirs(srcdir)
        local extHome = os.getenv("GCPKG_RUFUS_HOME") or "C:/Program Files/Rufus"
        if osName:find("win") or osName:find("mingw") then
            if fs.isfile(util.join(extHome, "rufus.exe")) then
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
