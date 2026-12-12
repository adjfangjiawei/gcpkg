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
    build = build,
    exports = {},
}
