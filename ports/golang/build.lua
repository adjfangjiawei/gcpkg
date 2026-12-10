-- golang 1.24.1 -- official standalone Go toolchain tool port.
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")

local function build(ctx)
    local on = ctx.features.enabled
    local prefix = ctx.prefix
    local bindir = prefix .. "/bin"
    fs.mkdirs(prefix)
    ctx.exec({ "cp", "-a", ctx.src .. "/.", prefix .. "/" }, { cwd = ctx.src, log = ctx.log })
    assert(fs.isfile(bindir .. "/go"), "gcpkg: golang: bin/go not found after install")
    if on["sanity"] then
        ctx.exec({ bindir .. "/go", "version" }, { cwd = ctx.build_dir, log = ctx.log, env = ctx.env })
    end
    return {
        includes = {}, libdirs = {}, libs = {},
        binaries = { bindir }, defines = {}, link_flags = {}, compdb_files = {},
    }
end

return recipe.define {
    name = "golang",
    version = "1.24.1",
    license = "BSD-3-Clause",
    homepage = "https://go.dev",
    description = "Official standalone Go programming language toolchain (go, gofmt)",
    source = {
        url = "https://go.dev/dl/go1.24.1.linux-amd64.tar.gz",
        strip = 1,
    },
    dependencies = {},
    build = build,
    exports = { binaries = { "@PREFIX@/bin" } },
}
