-- procfilter--godaddy 1.0.0-beta.5 -- Windows desktop application port (managed by gcpkg).
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.define {
    name = "procfilter--godaddy",
    version = "1.0.0-beta.5",
    license = "MIT",
    homepage = "https://github.com/godaddy/procfilter",
    description = "GoDaddy ProcFilter Windows process filtering framework with YARA integration",
    abi_surface = "tool",
    source = {
        url = "https://codeload.github.com/godaddy/procfilter/tar.gz/refs/tags/v1.0.0-beta.5",
        strip = 1,
    },
    dependencies = {},
    build = function(ctx)
        local osName = (ctx.os or "linux"):lower()
        local bindir = util.join(ctx.prefix, "bin")
        local srcdir = util.join(ctx.prefix, "share", "procfilter--godaddy", "src")
        fs.mkdirs(bindir)
        fs.mkdirs(srcdir)
        local extHome = os.getenv("GCPKG_PROCFILTER_HOME") or "C:/Program Files/ProcFilter"
        if osName:find("win") or osName:find("mingw") then
            if fs.isfile(util.join(extHome, "procfilter.exe")) then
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
