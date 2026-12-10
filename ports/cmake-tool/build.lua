-- cmake-tool 3.31.6 -- official standalone CMake/CTest/CPack tool port.
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")

local function build(ctx)
    local bindir = ctx.prefix .. "/bin"
    fs.mkdirs(ctx.prefix)
    ctx.exec({ "cp", "-a", ctx.src .. "/.", ctx.prefix .. "/" }, { cwd = ctx.src, log = ctx.log })
    assert(fs.isfile(bindir .. "/cmake"), "gcpkg: cmake-tool: bin/cmake not found")
    if ctx.features.enabled["sanity"] then
        ctx.exec({ bindir .. "/cmake", "--version" }, { cwd = ctx.build_dir, log = ctx.log, env = ctx.env })
    end
    return { includes = {}, libdirs = {}, libs = {}, binaries = { bindir }, defines = {}, link_flags = {}, compdb_files = {} }
end

return recipe.define {
    name = "cmake-tool",
    version = "3.31.6",
    license = "BSD-3-Clause",
    homepage = "https://cmake.org",
    description = "Self-contained CMake, CTest, and CPack build tool port",
    source = {
        url = "https://github.com/Kitware/CMake/releases/download/v3.31.6/cmake-3.31.6-linux-x86_64.tar.gz",
        strip = 1,
    },
    dependencies = {},
    build = build,
    exports = { binaries = { "@PREFIX@/bin" } },
}
