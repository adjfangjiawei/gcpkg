-- crystaldiskinfo--hiyohiyo 9.5.0-cabe686 -- Windows desktop application port (managed by gcpkg).
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.define {
    name = "crystaldiskinfo--hiyohiyo",
    version = "9.5.0-cabe686",
    license = "MIT",
    homepage = "https://crystalmark.info/en/software/crystaldiskinfo/",
    description = "CrystalDiskInfo HDD/SSD SMART health monitoring utility for Windows",
    abi_surface = "tool",
    source = {
        url = "https://codeload.github.com/hiyohiyo/CrystalDiskInfo/tar.gz/cabe686f0b09",
        strip = 1,
    },
    dependencies = {},
    build = function(ctx)
        local osName = (ctx.os or "linux"):lower()
        local bindir = util.join(ctx.prefix, "bin")
        local srcdir = util.join(ctx.prefix, "share", "crystaldiskinfo--hiyohiyo", "src")
        fs.mkdirs(bindir)
        fs.mkdirs(srcdir)
        local extHome = os.getenv("GCPKG_CRYSTALDISKINFO_HOME") or "C:/Program Files/CrystalDiskInfo"
        if osName:find("win") or osName:find("mingw") then
            if fs.isfile(util.join(extHome, "DiskInfo64.exe")) then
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
