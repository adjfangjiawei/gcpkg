-- nodejs 22.14.0 -- official standalone Node.js LTS toolchain tool port.
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")

local function build(ctx)
    local on = ctx.features.enabled
    local prefix = ctx.prefix
    local bindir = prefix .. "/bin"
    fs.mkdirs(prefix)
    ctx.exec({ "cp", "-a", ctx.src .. "/.", prefix .. "/" }, { cwd = ctx.src, log = ctx.log })
    assert(fs.isfile(bindir .. "/node"), "gcpkg: nodejs: bin/node not found after install")
    if on["sanity"] then
        ctx.exec({ bindir .. "/node", "--version" }, { cwd = ctx.build_dir, log = ctx.log, env = ctx.env })
    end
    return {
        includes = { prefix .. "/include" }, libdirs = { prefix .. "/lib" }, libs = {},
        binaries = { bindir }, defines = {}, link_flags = {}, compdb_files = {},
    }
end

return recipe.define {
    build = build,
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@PREFIX@/lib" },
        binaries = { "@PREFIX@/bin" },
    },
}
