-- zmath 0.1.0 -- SIMD vector/matrix math library for Zig.
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")

local function build(ctx)
    local out = ctx.prefix .. "/share/zig/zmath"
    fs.mkdirs(out)
    ctx.exec({ "cp", "-a", ctx.src .. "/.", out .. "/" }, { cwd = ctx.src, log = ctx.log })
    return { includes = {}, libdirs = {}, libs = {}, binaries = {}, defines = {}, link_flags = {}, compdb_files = {} }
end

return recipe.define {
    name = "zmath--zig-gamedev",
    version = "0.1.0",
    license = "MIT",
    homepage = "https://github.com/zig-gamedev/zmath",
    description = "SIMD math library for game developers in Zig",
    source = {
        url = "https://codeload.github.com/zig-gamedev/zmath/tar.gz/refs/heads/main",
        strip = 1,
    },
    dependencies = { "zig--ziglang" },
    build = build,
    exports = {},
}
