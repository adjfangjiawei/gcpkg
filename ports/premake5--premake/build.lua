-- premake5 5.0.0-beta4 -- Lua-scripted build configuration generator.
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")

local function build(ctx)
    local bindir = ctx.prefix .. "/bin"
    fs.mkdirs(bindir)
    ctx.exec({ "cp", "-a", ctx.src .. "/premake5", bindir .. "/premake5" }, { cwd = ctx.src, log = ctx.log })
    ctx.exec({ "chmod", "+x", bindir .. "/premake5" }, { cwd = bindir, log = ctx.log })
    return { includes = {}, libdirs = {}, libs = {}, binaries = { bindir }, defines = {}, link_flags = {}, compdb_files = {} }
end

return recipe.define {
    name = "premake5--premake",
    version = "5.0.0-beta4",
    license = "BSD-3-Clause",
    homepage = "https://premake.github.io",
    description = "Powerfully simple build configuration generator powered by Lua",
    source = {
        url = "https://github.com/premake/premake-core/releases/download/v5.0.0-beta4/premake-5.0.0-beta4-linux.tar.gz",
        strip = 0,
    },
    dependencies = {},
    build = build,
    exports = { binaries = { "@PREFIX@/bin" } },
}
